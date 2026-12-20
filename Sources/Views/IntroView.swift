import SwiftUI
import AVFoundation

struct IntroView: View {
    let onFinish: () -> Void

    @State private var scale: CGFloat = 0.72
    @State private var opacity: Double = 0.0
    @State private var ribbonSpread: CGFloat = 0.4
    @State private var ribbonOpacity: Double = 0.0
    @State private var audioPlayer: AVAudioPlayer?
    @State private var finished = false

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            // Faisceaux lumineux cinématiques
            HStack(spacing: 22) {
                ribbon(color: Color(red: 0.90, green: 0.04, blue: 0.08))
                ribbon(color: .orange)
                ribbon(color: .white)
                ribbon(color: .blue)
                ribbon(color: Color(red: 0.90, green: 0.04, blue: 0.08))
            }
            .scaleEffect(x: ribbonSpread, y: 1.0)
            .opacity(ribbonOpacity)
            .blur(radius: 12)
            .accessibilityHidden(true)

            Text("NOTFLIX")
                .font(.system(size: logoSize, weight: .black, design: .default))
                .tracking(10)
                .foregroundStyle(Color(red: 0.90, green: 0.04, blue: 0.08))
                .shadow(color: Color(red: 0.90, green: 0.04, blue: 0.08).opacity(0.75), radius: 28)
                .scaleEffect(scale)
                .opacity(opacity)
                .accessibilityLabel("Notflix")

            VStack {
                Spacer()
                HStack {
                    Spacer()
                    Button("Passer") {
                        completeIntro()
                    }
                    .foregroundStyle(.secondary)
                    .padding(24)
                }
            }
        }
        .onAppear {
            playSynthesizedTudum()
            withAnimation(.easeOut(duration: 0.6)) {
                opacity = 1.0
                scale = 1.05
                ribbonOpacity = 0.25
                ribbonSpread = 0.7
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.1) {
                withAnimation(.timingCurve(0.32, 0.0, 0.18, 1.0, duration: 1.2)) {
                    scale = 12.0
                    opacity = 0.0
                    ribbonSpread = 5.5
                    ribbonOpacity = 0.95
                }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.9) {
                withAnimation(.easeOut(duration: 0.45)) {
                    ribbonOpacity = 0.0
                }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.4) {
                completeIntro()
            }
        }
        .onDisappear {
            audioPlayer?.stop()
        }
    }

    private var logoSize: CGFloat {
        #if os(tvOS)
        return 120
        #else
        return 62
        #endif
    }

    private func ribbon(color: Color) -> some View {
        LinearGradient(
            colors: [.clear, color, .clear],
            startPoint: .top,
            endPoint: .bottom
        )
        .frame(width: 18)
        .ignoresSafeArea()
    }

    private func completeIntro() {
        guard !finished else { return }
        finished = true
        onFinish()
    }

    private func playSynthesizedTudum() {
        let wavData = Self.makeTudumWavData()
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .moviePlayback, options: [.mixWithOthers])
            try session.setActive(true)
            let p = try AVAudioPlayer(data: wavData)
            p.volume = 0.85
            p.prepareToPlay()
            p.play()
            audioPlayer = p
        } catch {
            // Silencieux si audio indisponible
        }
    }

    /// Synthétise un son d'ouverture cinématique grave "Tu-dum" en WAV PCM 16-bit mono
    private static func makeTudumWavData() -> Data {
        let sampleRate = 44100
        let duration = 1.7
        let totalSamples = Int(Double(sampleRate) * duration)
        var pcm = [Int16](repeating: 0, count: totalSamples)

        for i in 0..<totalSamples {
            let t = Double(i) / Double(sampleRate)
            var sample = 0.0

            // Premier impact grave (0.05s -> 0.33s)
            if t >= 0.05 && t <= 0.35 {
                let dt = t - 0.05
                let env = min(dt / 0.02, 1.0) * exp(-dt * 9.5)
                let freq = 115.0 - 55.0 * min(dt / 0.25, 1.0)
                sample += sin(2.0 * .pi * freq * dt) * env * 0.55
            }
            // Second impact profond + résonance harmonique (0.34s -> 1.65s)
            if t >= 0.34 {
                let dt = t - 0.34
                let env1 = min(dt / 0.025, 1.0) * exp(-dt * 2.8)
                let freq1 = 92.0 - 44.0 * min(dt / 0.8, 1.0)
                sample += sin(2.0 * .pi * freq1 * dt) * env1 * 0.72

                let env2 = min(dt / 0.05, 1.0) * exp(-dt * 1.9)
                sample += sin(2.0 * .pi * 138.6 * dt) * env2 * 0.22
                sample += sin(2.0 * .pi * 207.6 * dt) * env2 * 0.12
            }

            let clamped = max(-1.0, min(1.0, sample))
            pcm[i] = Int16(clamped * 32000.0)
        }

        var data = Data()
        let byteRate = UInt32(sampleRate * 2)
        let dataSize = UInt32(totalSamples * 2)
        let chunkSize = UInt32(36 + dataSize)

        data.append("RIFF".data(using: .ascii)!)
        data.append(withUnsafeBytes(of: chunkSize.littleEndian) { Data($0) })
        data.append("WAVE".data(using: .ascii)!)
        data.append("fmt ".data(using: .ascii)!)
        data.append(withUnsafeBytes(of: UInt32(16).littleEndian) { Data($0) })
        data.append(withUnsafeBytes(of: UInt16(1).littleEndian) { Data($0) }) // PCM
        data.append(withUnsafeBytes(of: UInt16(1).littleEndian) { Data($0) }) // Mono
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
