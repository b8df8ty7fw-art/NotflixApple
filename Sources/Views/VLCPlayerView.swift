import SwiftUI
import UIKit
import VLCKit

struct AudioTrackOption: Identifiable, Equatable {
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
    @Published var audioTracks: [AudioTrackOption] = []
    @Published var currentAudioTrackId: Int32 = -1

    var onTimeUpdate: ((Double, Bool) -> Void)?

    override init() {
        super.init()
        mediaPlayer.delegate = self
    }

    func play(url: URL) {
        mediaPlayer.stop()
        didFail = false
        isBuffering = true
        isPlaying = false
        currentTimeSeconds = 0
        durationSeconds = 0
        audioTracks = []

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
    }

    func stop() {
        mediaPlayer.stop()
        isPlaying = false
    }

    private func refreshAudioTracks() {
        guard let names = mediaPlayer.audioTrackNames as? [String],
              let indexes = mediaPlayer.audioTrackIndexes as? [NSNumber] else { return }
        var list: [AudioTrackOption] = []
        for (i, num) in indexes.enumerated() {
            let idx = num.int32Value
            guard idx >= 0 else { continue }
            let label = i < names.count ? names[i] : "Piste \(idx)"
            list.append(AudioTrackOption(id: idx, name: label))
        }
        audioTracks = list
        currentAudioTrackId = mediaPlayer.currentAudioTrackIndex
    }

    nonisolated func mediaPlayerStateChanged(_ aNotification: Notification) {
        Task { @MainActor in
            let st = mediaPlayer.state
            isPlaying = mediaPlayer.isPlaying
            switch st {
            case .playing:
                isBuffering = false
                didFail = false
                refreshAudioTracks()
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
            }
            onTimeUpdate?(secs, mediaPlayer.isPlaying)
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
