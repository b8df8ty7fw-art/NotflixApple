import SwiftUI
import AVFoundation
import UIKit

enum IntroSoundMode: String, Codable, CaseIterable, Identifiable {
    case custom = "custom"
    case tudum = "tudum"
    case mute = "mute"

    var id: String { rawValue }
    var label: String {
        switch self {
        case .custom: return "Audio PINCEFLIX (« J'aime l'argent »)"
        case .tudum: return "Tu-dum Cinéma"
        case .mute: return "Muet"
        }
    }
}

struct IntroView: View {
    @EnvironmentObject var appState: AppState
    let onFinish: () -> Void

    @State private var stageOpacity: Double = 0.0
    @State private var stageScale: CGFloat = 0.84
    @State private var showLetters: Bool = true
    @State private var lettersOpacity: Double = 1.0
    @State private var ribbonSpread: CGFloat = 0.15
    @State private var ribbonOpacity: Double = 0.0
    @State private var audioPlayer: AVAudioPlayer?
    @State private var finished = false

    private let spectrumColors: [Color] = [
        Color(red: 0.6, green: 0.1, blue: 0.1),
        Color(red: 0.9, green: 0.04, blue: 0.08),
        .orange, .yellow, .white, .cyan, .blue, .purple, .pink,
        Color(red: 0.9, green: 0.04, blue: 0.08), .orange, .purple
    ]

    private var clawImage: UIImage? {
        guard let url = Bundle.main.url(forResource: "pince-claw", withExtension: "png"),
              let data = try? Data(contentsOf: url) else { return nil }
        return UIImage(data: data)
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            // Spectre lumineux façon Netflix (12 faisceaux colorés)
            HStack(spacing: 10) {
                ForEach(Array(spectrumColors.enumerated()), id: \.offset) { _, color in
                    LinearGradient(colors: [.clear, color, .clear], startPoint: .top, endPoint: .bottom)
                        .frame(width: 12)
                        .ignoresSafeArea()
                }
            }
            .scaleEffect(x: ribbonSpread, y: 1.1)
            .opacity(ribbonOpacity)
            .blur(radius: 7)
            .accessibilityHidden(true)

            // Lockup [Pince]INCEFLIX : les lettres se rétractent dans la pince au centre, puis zoom x20 sur la pince
            HStack(spacing: showLetters ? 6 : 0) {
                if let img = clawImage {
                    Image(uiImage: img)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(height: clawHeight)
                        .shadow(color: Color(red: 0.90, green: 0.04, blue: 0.08).opacity(0.85), radius: 24)
                } else {
                    Text("P")
                        .font(.system(size: lettersSize * 1.15, weight: .black))
                        .foregroundStyle(Color(red: 0.90, green: 0.04, blue: 0.08))
                }

                if showLetters {
                    Text("INCEFLIX")
                        .font(.system(size: lettersSize, weight: .black))
                        .tracking(4)
                        .foregroundStyle(Color(red: 0.90, green: 0.04, blue: 0.08))
                        .shadow(color: Color(red: 0.90, green: 0.04, blue: 0.08).opacity(0.65), radius: 20)
                        .opacity(lettersOpacity)
                        .transition(.asymmetric(insertion: .opacity, removal: .move(edge: .leading).combined(with: .opacity)))
                }
            }
            .scaleEffect(stageScale)
            .opacity(stageOpacity)
            .accessibilityLabel("Pinceflix")

            VStack {
                Spacer()
                HStack {
                    Spacer()
                    Button("Passer") { completeIntro() }
                        .foregroundStyle(.secondary)
                        .padding(24)
                }
            }
        }
        .onAppear {
            playIntroSound()

            // Phase 1 : Apparition PINCEFLIX
            withAnimation(.easeOut(duration: 0.5)) {
                stageOpacity = 1.0
                stageScale = 1.0
            }

            // Phase 2 : Rétraction de INCEFLIX dans la pince -> pince centrée
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.92) {
                withAnimation(.easeInOut(duration: 0.45)) {
                    lettersOpacity = 0.0
                    showLetters = false
                    stageScale = 1.14
                    ribbonOpacity = 0.75
                    ribbonSpread = 1.3
                }
            }

            // Phase 3 : Grand zoom droit à travers la pince P + éclatement du spectre
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.42) {
                withAnimation(.timingCurve(0.32, 0.0, 0.12, 1.0, duration: 1.15)) {
                    stageScale = 20.0
                    stageOpacity = 0.0
                    ribbonSpread = 6.8
                    ribbonOpacity = 0.95
                }
            }

            DispatchQueue.main.asyncAfter(deadline: .now() + 2.15) {
                withAnimation(.easeOut(duration: 0.45)) {
                    ribbonOpacity = 0.0
                }
            }

            DispatchQueue.main.asyncAfter(deadline: .now() + 2.65) {
                completeIntro()
            }
        }
        .onDisappear {
            audioPlayer?.stop()
        }
    }

    private var clawHeight: CGFloat {
        #if os(tvOS)
        return 190
        #else
        return 96
        #endif
    }

    private var lettersSize: CGFloat {
        #if os(tvOS)
        return 112
        #else
        return 46
        #endif
    }

    private func completeIntro() {
        guard !finished else { return }
        finished = true
        onFinish()
    }

    private func playIntroSound() {
        switch appState.introSoundMode {
        case .mute:
            return
        case .custom:
            if let mp3Url = Bundle.main.url(forResource: "intro-audio", withExtension: "mp3"),
               let data = try? Data(contentsOf: mp3Url) {
                playAudioData(data)
            } else {
                playAudioData(Self.makeTudumWavData())
            }
        case .tudum:
            playAudioData(Self.makeTudumWavData())
        }
    }

    private func playAudioData(_ data: Data) {
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .moviePlayback, options: [.mixWithOthers])
            try session.setActive(true)
            let p = try AVAudioPlayer(data: data)
            p.volume = 0.95
            p.prepareToPlay()
            p.play()
            audioPlayer = p
        } catch {}
    }

    private static func makeTudumWavData() -> Data {
        let sampleRate = 44100
        let totalSamples = Int(Double(sampleRate) * 1.85)
        var pcm = [Int16](repeating: 0, count: totalSamples)
        for i in 0..<totalSamples {
            let t = Double(i) / Double(sampleRate)
            var sample = 0.0
            if t >= 0.05 && t <= 0.36 {
                let dt = t - 0.05
                let env = min(dt / 0.018, 1.0) * exp(-dt * 9.0)
                let freq = 122.0 - 58.0 * min(dt / 0.25, 1.0)
                sample += sin(2.0 * .pi * freq * dt) * env * 0.62
                sample += sin(2.0 * .pi * 58.0 * dt) * env * 0.32
            }
            if t >= 0.35 {
                let dt = t - 0.35
                let env1 = min(dt / 0.022, 1.0) * exp(-dt * 2.5)
                let freq1 = 96.0 - 48.0 * min(dt / 0.85, 1.0)
                sample += sin(2.0 * .pi * freq1 * dt) * env1 * 0.78
                let env2 = min(dt / 0.05, 1.0) * exp(-dt * 1.7)
                sample += sin(2.0 * .pi * 138.6 * dt) * env2 * 0.22
                sample += sin(2.0 * .pi * 207.6 * dt) * env2 * 0.14
            }
            pcm[i] = Int16(max(-1.0, min(1.0, sample)) * 32000.0)
        }
        var data = Data()
        let byteRate = UInt32(sampleRate * 2)
        let dataSize = UInt32(pcm.count * 2)
        let chunkSize = UInt32(36 + dataSize)
        data.append("RIFF".data(using: .ascii)!)
        data.append(withUnsafeBytes(of: chunkSize.littleEndian) { Data($0) })
        data.append("WAVE".data(using: .ascii)!)
        data.append("fmt ".data(using: .ascii)!)
        data.append(withUnsafeBytes(of: UInt32(16).littleEndian) { Data($0) })
        data.append(withUnsafeBytes(of: UInt16(1).littleEndian) { Data($0) })
        data.append(withUnsafeBytes(of: UInt16(1).littleEndian) { Data($0) })
        data.append(withUnsafeBytes(of: UInt32(sampleRate).littleEndian) { Data($0) })
        data.append(withUnsafeBytes(of: byteRate.littleEndian) { Data($0) })
        data.append(withUnsafeBytes(of: UInt16(2).littleEndian) { Data($0) })
        data.append(withUnsafeBytes(of: UInt16(16).littleEndian) { Data($0) })
        data.append("data".data(using: .ascii)!)
        data.append(withUnsafeBytes(of: dataSize.littleEndian) { Data($0) })
        pcm.withUnsafeBytes { data.append(contentsOf: $0) }
        return data
    }
}
