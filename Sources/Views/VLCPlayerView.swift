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

    override init() {
        super.init()
        mediaPlayer.delegate = self
    }

    func play(url: URL, startAtSeconds: Double = 0, preferFrenchAudio: Bool = true, hasExternalSubtitles: Bool = false) {
        mediaPlayer.stop()
        didFail = false
        isBuffering = true
        isPlaying = false
        currentTimeSeconds = 0
        durationSeconds = 0
        audioTracks = []
        currentAudioTrackName = ""
        embeddedSubtitleTracks = []
        currentEmbeddedSubName = ""
        pendingSeekSeconds = startAtSeconds
        hasAppliedInitialTrackPrefs = false
        self.preferFrenchAudio = preferFrenchAudio
        self.disableEmbeddedSubsByDefault = hasExternalSubtitles

        let media = VLCMedia(url: url)
        media.addOptions([
            "network-caching": 1500,
            "http-reconnect": true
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

    private func refreshTracksAndApplyPrefs() {
        if let names = mediaPlayer.audioTrackNames as? [String],
           let indexes = mediaPlayer.audioTrackIndexes as? [NSNumber] {
            var list: [MediaTrackOption] = []
            for (i, num) in indexes.enumerated() {
                let idx = num.int32Value
                guard idx >= 0 else { continue }
                let label = i < names.count ? names[i] : "Piste \(idx)"
                list.append(MediaTrackOption(id: idx, name: label))
            }
            audioTracks = list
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
            embeddedSubtitleTracks = list
            currentEmbeddedSubId = mediaPlayer.currentVideoSubTitleIndex
            currentEmbeddedSubName = list.first(where: { $0.id == currentEmbeddedSubId })?.name ?? ""
        }

        if !hasAppliedInitialTrackPrefs && (!audioTracks.isEmpty || !embeddedSubtitleTracks.isEmpty) {
            hasAppliedInitialTrackPrefs = true

            // Préfère automatiquement la piste audio française (VF/VFF) si présente dans le MKV
            if preferFrenchAudio {
                if let frTrack = audioTracks.first(where: { isFrenchTrackName($0.name) && !$0.name.lowercased().contains("comment") }) {
                    selectAudioTrack(frTrack.id)
                }
            }

            // Évite les doubles sous-titres quand nos sous-titres adaptés/VoiceOver externes sont actifs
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
        Task { @MainActor in
            let st = mediaPlayer.state
            isPlaying = mediaPlayer.isPlaying
            switch st {
            case .playing:
                isBuffering = false
                didFail = false
                refreshTracksAndApplyPrefs()
                if pendingSeekSeconds > 15 {
                    let target = pendingSeekSeconds
                    pendingSeekSeconds = 0
                    mediaPlayer.time = VLCTime(int: Int32(target * 1000))
                }
            case .buffering, .opening:
                if currentTimeSeconds < 0.5 {
                    isBuffering = true
                }
            case .error:
                isBuffering = false
                isPlaying = false
                didFail = true
            case .paused, .stopped, .ended:
                isBuffering = false
                isPlaying = false
            default:
                break
            }
        }
    }

    nonisolated func mediaPlayerTimeChanged(_ aNotification: Notification) {
        Task { @MainActor in
            let ms = Double(mediaPlayer.time.intValue)
            let durMs = Double(mediaPlayer.media?.length.intValue ?? 0)
            let secs = max(0, ms / 1000.0)
            let dur = max(0, durMs / 1000.0)
            currentTimeSeconds = secs
            if dur > 0 { durationSeconds = dur }
            if secs > 0.2 {
                isBuffering = false
                isPlaying = mediaPlayer.isPlaying
                if !hasAppliedInitialTrackPrefs {
                    refreshTracksAndApplyPrefs()
                }
            }
            onTimeUpdate?(secs, dur, mediaPlayer.isPlaying)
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
}
