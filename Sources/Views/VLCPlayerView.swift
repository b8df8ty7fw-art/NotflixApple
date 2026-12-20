import SwiftUI
import UIKit
import VLCKit

struct MediaTrackOption: Identifiable, Equatable {
    let id: Int32
    let name: String
}

@MainActor
final class VLCPlayerController: NSObject, ObservableObject, VLCMediaPlayerDelegate {
    let mediaPlayer = VLCMediaPlayer()

    @Published var isPlaying: Bool = false
    @Published var isBuffering: Bool = true
    @Published var didFail: Bool = false
    @Published var currentTimeSeconds: Double = 0
    @Published var durationSeconds: Double = 0
    @Published var audioTracks: [MediaTrackOption] = []
    @Published var currentAudioTrackId: Int32 = -1
    @Published var currentAudioTrackName: String = ""
    @Published var embeddedSubtitleTracks: [MediaTrackOption] = []
    @Published var currentEmbeddedSubId: Int32 = -1
    @Published var currentEmbeddedSubName: String = ""

    var onTimeUpdate: ((Double, Double, Bool) -> Void)?

    private var pendingSeekSeconds: Double = 0
    private var hasAppliedInitialTrackPrefs = false
    private var preferFrenchAudio = true
    private var disableEmbeddedSubsByDefault = false
    private var isShutDown = false
    private var lastPublishedTime: Double = -10

    override init() {
        super.init()
        mediaPlayer.delegate = self
    }

    func play(url: URL, startAtSeconds: Double = 0, preferFrenchAudio: Bool = true, hasExternalSubtitles: Bool = false) {
        isShutDown = false
        mediaPlayer.delegate = self
        mediaPlayer.stop()
        didFail = false
        isBuffering = true
        isPlaying = false
        currentTimeSeconds = 0
        durationSeconds = 0
        lastPublishedTime = -10
        audioTracks = []
        currentAudioTrackName = ""
        embeddedSubtitleTracks = []
        currentEmbeddedSubName = ""
        pendingSeekSeconds = startAtSeconds
        hasAppliedInitialTrackPrefs = false
        self.preferFrenchAudio = preferFrenchAudio
        self.disableEmbeddedSubsByDefault = hasExternalSubtitles

        let media = VLCMedia(url: url)
        // Décodage matériel VideoToolbox 4K HDR complet + cache réseau fluide sans saccade
        media.addOptions([
            "network-caching": 1500,
            "http-reconnect": true,
            "avcodec-hw": "any",
            "videotoolbox": true
        ])
        mediaPlayer.media = media
        mediaPlayer.play()
    }

    func togglePlayPause() {
        if mediaPlayer.isPlaying {
            mediaPlayer.pause()
            isPlaying = false
        } else {
            mediaPlayer.play()
            isPlaying = true
        }
    }

    func seek(by deltaSeconds: Int32) {
        if deltaSeconds >= 0 {
            mediaPlayer.jumpForward(deltaSeconds)
        } else {
            mediaPlayer.jumpBackward(abs(deltaSeconds))
        }
    }

    func seek(toSeconds target: Double) {
        guard durationSeconds > 0 else { return }
        let clamped = max(0, min(target, durationSeconds))
        mediaPlayer.time = VLCTime(int: Int32(clamped * 1000))
        currentTimeSeconds = clamped
        lastPublishedTime = clamped
    }

    func selectAudioTrack(_ trackId: Int32) {
        mediaPlayer.currentAudioTrackIndex = trackId
        currentAudioTrackId = trackId
        currentAudioTrackName = audioTracks.first(where: { $0.id == trackId })?.name ?? ""
    }

    func selectEmbeddedSubtitle(_ trackId: Int32) {
        disableEmbeddedSubsByDefault = false
        mediaPlayer.currentVideoSubTitleIndex = trackId
        currentEmbeddedSubId = trackId
        currentEmbeddedSubName = embeddedSubtitleTracks.first(where: { $0.id == trackId })?.name ?? ""
    }

    func disableEmbeddedSubtitles() {
        disableEmbeddedSubsByDefault = true
        mediaPlayer.currentVideoSubTitleIndex = -1
        currentEmbeddedSubId = -1
        currentEmbeddedSubName = ""
    }

    func stop() {
        mediaPlayer.stop()
        isPlaying = false
    }

    /// Arrêt propre et non-bloquant à la fermeture du lecteur :
    /// détache delegate + surface Metal HDR immédiatement pour éviter tout crash EXC_BAD_ACCESS ou écran noir HDR différé.
    func shutdown() {
        guard !isShutDown else { return }
        isShutDown = true
        onTimeUpdate = nil
        isPlaying = false
        let player = mediaPlayer
        player.delegate = nil
        player.drawable = nil
        DispatchQueue.global(qos: .userInitiated).async {
            player.stop()
            player.media = nil
        }
    }

    private func refreshTracksAndApplyPrefs() {
        guard !isShutDown else { return }
        if let names = mediaPlayer.audioTrackNames as? [String],
           let indexes = mediaPlayer.audioTrackIndexes as? [NSNumber] {
            var list: [MediaTrackOption] = []
            for (i, num) in indexes.enumerated() {
                let idx = num.int32Value
                guard idx >= 0 else { continue }
                let label = i < names.count ? names[i] : "Piste \(idx)"
                list.append(MediaTrackOption(id: idx, name: label))
            }
            if audioTracks != list { audioTracks = list }
            currentAudioTrackId = mediaPlayer.currentAudioTrackIndex
            currentAudioTrackName = list.first(where: { $0.id == currentAudioTrackId })?.name ?? ""
        }

        if let subNames = mediaPlayer.videoSubTitlesNames as? [String],
           let subIndexes = mediaPlayer.videoSubTitlesIndexes as? [NSNumber] {
            var list: [MediaTrackOption] = []
            for (i, num) in subIndexes.enumerated() {
                let idx = num.int32Value
                guard idx >= 0 else { continue }
                let label = i < subNames.count ? subNames[i] : "Sous-titre \(idx)"
                list.append(MediaTrackOption(id: idx, name: label))
            }
            if embeddedSubtitleTracks != list { embeddedSubtitleTracks = list }
            currentEmbeddedSubId = mediaPlayer.currentVideoSubTitleIndex
            currentEmbeddedSubName = list.first(where: { $0.id == currentEmbeddedSubId })?.name ?? ""
        }

        if !hasAppliedInitialTrackPrefs && (!audioTracks.isEmpty || !embeddedSubtitleTracks.isEmpty) {
            hasAppliedInitialTrackPrefs = true

            if preferFrenchAudio {
                if let frTrack = audioTracks.first(where: { isFrenchTrackName($0.name) && !$0.name.lowercased().contains("comment") }) {
                    selectAudioTrack(frTrack.id)
                }
            }

            if disableEmbeddedSubsByDefault {
                disableEmbeddedSubtitles()
            } else if let frFull = embeddedSubtitleTracks.first(where: { isFrenchTrackName($0.name) && !isForcedTrackName($0.name) }) {
                selectEmbeddedSubtitle(frFull.id)
            } else if let frAny = embeddedSubtitleTracks.first(where: { isFrenchTrackName($0.name) }) {
                selectEmbeddedSubtitle(frAny.id)
            }
        }
    }

    private func isForcedTrackName(_ name: String) -> Bool {
        let l = name.lowercased()
        let keys = ["forced", "forc", "signs", "songs", "panneau", "chanson", "texte", "ecrit", "écrit"]
        return keys.contains { l.contains($0) }
    }

    private func isFrenchTrackName(_ name: String) -> Bool {
        let l = name.lowercased()
        return l.contains("french") || l.contains("français") || l.contains("francais")
            || l.contains("[fr]") || l.contains("(fr)") || l.contains("vff") || l.contains("truefrench")
            || l == "fr" || l == "fre" || l == "fra" || l.hasPrefix("fr ") || l.hasPrefix("fre ")
    }

    nonisolated func mediaPlayerStateChanged(_ aNotification: Notification) {
        Task { @MainActor [weak self] in
            guard let self, !self.isShutDown else { return }
            let st = self.mediaPlayer.state
            let nowPlaying = self.mediaPlayer.isPlaying
            if self.isPlaying != nowPlaying { self.isPlaying = nowPlaying }
            switch st {
            case .playing:
                if self.isBuffering { self.isBuffering = false }
                if self.didFail { self.didFail = false }
                self.refreshTracksAndApplyPrefs()
                if self.pendingSeekSeconds > 15 {
                    let target = self.pendingSeekSeconds
                    self.pendingSeekSeconds = 0
                    self.mediaPlayer.time = VLCTime(int: Int32(target * 1000))
                }
            case .buffering, .opening:
                if self.currentTimeSeconds < 0.5 && !self.isBuffering {
                    self.isBuffering = true
                }
            case .error:
                self.isBuffering = false
                self.isPlaying = false
                self.didFail = true
            case .paused, .stopped, .ended:
                self.isBuffering = false
                self.isPlaying = false
            default:
                break
            }
        }
    }

    nonisolated func mediaPlayerTimeChanged(_ aNotification: Notification) {
        Task { @MainActor [weak self] in
            guard let self, !self.isShutDown else { return }
            let ms = Double(self.mediaPlayer.time.intValue)
            let durMs = Double(self.mediaPlayer.media?.length.intValue ?? 0)
            let secs = max(0, ms / 1000.0)
            let dur = max(0, durMs / 1000.0)
            let playing = self.mediaPlayer.isPlaying

            // Limiter les re-rendus SwiftUI à 2x/sec (fluide 4K HDR) tout en gardant les sous-titres synchronisés à chaque tick !
            if abs(secs - self.lastPublishedTime) >= 0.5 || secs < 1.0 {
                self.lastPublishedTime = secs
                self.currentTimeSeconds = secs
            }
            if dur > 0 && abs(dur - self.durationSeconds) >= 1.0 {
                self.durationSeconds = dur
            }
            if secs > 0.2 {
                if self.isBuffering { self.isBuffering = false }
                if self.isPlaying != playing { self.isPlaying = playing }
                if !self.hasAppliedInitialTrackPrefs {
                    self.refreshTracksAndApplyPrefs()
                }
            }
            self.onTimeUpdate?(secs, dur, playing)
        }
    }
}

struct VLCVideoSurface: UIViewRepresentable {
    let controller: VLCPlayerController

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.backgroundColor = .black
        controller.mediaPlayer.drawable = view
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        if (controller.mediaPlayer.drawable as? UIView) !== uiView {
            controller.mediaPlayer.drawable = uiView
        }
    }

    static func dismantleUIView(_ uiView: UIView, coordinator: ()) {
        // Libère immédiatement la référence UIView/Metal quand le lecteur se ferme
        uiView.removeFromSuperview()
    }
}
