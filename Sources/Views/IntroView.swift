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

    @State private var bannerOpacity: Double = 0.0
    @State private var bannerScaleX: CGFloat = 0.85
    @State private var bannerScaleY: CGFloat = 0.85
    @State private var pOpacity: Double = 0.0
    @State private var pScale: CGFloat = 0.75
    @State private var ribbonSpread: CGFloat = 0.25
    @State private var ribbonOpacity: Double = 0.0
    @State private var audioPlayer: AVAudioPlayer?
    @State private var speechSynthesizer = AVSpeechSynthesizer()
    @State private var finished = false

    private var logoImage: UIImage? {
        guard let url = Bundle.main.url(forResource: "pinceflix-logo", withExtension: "jpg"),
              let data = try? Data(contentsOf: url) else { return nil }
        return UIImage(data: data)
    }

    private var clawCropImage: UIImage? {
        guard let full = logoImage, let cg = full.cgImage else { return nil }
        // Découpe la pince de crabe rouge à gauche du logo (x: 13%..29%, y: 24%..76%)
        let w = CGFloat(cg.width)
        let h = CGFloat(cg.height)
        let rect = CGRect(x: w * 0.13, y: h * 0.24, width: w * 0.16, height: h * 0.52)
        guard let cropped = cg.cropping(to: rect) else { return nil }
        return UIImage(cgImage: cropped)
    }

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

            // Phase 1 -> 2 : Logo PINCEFLIX qui apparaît puis se resserre au centre
            Group {
                if let uiImg = logoImage {
                    Image(uiImage: uiImg)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(maxWidth: bannerWidth)
                } else {
                    Text("PINCEFLIX")
                        .font(.system(size: logoSize, weight: .black))
                        .tracking(8)
                        .foregroundStyle(Color(red: 0.90, green: 0.04, blue: 0.08))
                }
            }
            .scaleEffect(x: bannerScaleX, y: bannerScaleY)
            .opacity(bannerOpacity)
            .accessibilityLabel("Pinceflix")

            // Phase 2 -> 3 : La vraie pince de crabe rouge au centre qui fait le grand zoom Netflix
            Group {
                if let clawImg = clawCropImage {
                    Image(uiImage: clawImg)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(height: pFontSize * 1.15)
                        .shadow(color: Color(red: 0.90, green: 0.04, blue: 0.08).opacity(0.85), radius: 28)
                } else {
                    Text("P")
                        .font(.system(size: pFontSize, weight: .black))
                        .foregroundStyle(Color(red: 0.90, green: 0.04, blue: 0.08))
                        .shadow(color: Color(red: 0.90, green: 0.04, blue: 0.08).opacity(0.85), radius: 30)
                }
            }
            .scaleEffect(pScale)
            .opacity(pOpacity)
            .accessibilityHidden(true)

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
            playIntroSound()

            // Phase 1 : Apparition de PINCEFLIX
            withAnimation(.easeOut(duration: 0.55)) {
                bannerOpacity = 1.0
                bannerScaleX = 1.0
                bannerScaleY = 1.0
            }

            // Phase 2 : Resserrement au milieu -> apparition du P central
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.05) {
                withAnimation(.easeInOut(duration: 0.4)) {
                    bannerScaleX = 0.08
                    bannerOpacity = 0.0
                    pOpacity = 1.0
                    pScale = 1.05
                    ribbonOpacity = 0.55
                    ribbonSpread = 1.2
                }
            }

            // Phase 3 : Grand zoom profond dans le P + faisceaux
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.48) {
                withAnimation(.timingCurve(0.32, 0.0, 0.16, 1.0, duration: 1.05)) {
                    pScale = 14.0
                    pOpacity = 0.0
                    ribbonSpread = 5.8
                    ribbonOpacity = 0.95
                }
            }

            DispatchQueue.main.asyncAfter(deadline: .now() + 2.15) {
                withAnimation(.easeOut(duration: 0.4)) {
                    ribbonOpacity = 0.0
                }
            }

            DispatchQueue.main.asyncAfter(deadline: .now() + 2.6) {
                completeIntro()
            }
        }
        .onDisappear {
            audioPlayer?.stop()
            speechSynthesizer.stopSpeaking(at: .immediate)
        }
    }

    private var bannerWidth: CGFloat {
        #if os(tvOS)
        return 760
        #else
        return 340
        #endif
    }

    private var logoSize: CGFloat {
        #if os(tvOS)
        return 110
        #else
        return 54
        #endif
    }

    private var pFontSize: CGFloat {
        #if os(tvOS)
        return 220
        #else
        return 125
        #endif
    }

    private func ribbon(color: Color) -> some View {
        LinearGradient(colors: [.clear, color, .clear], startPoint: .top, endPoint: .bottom)
            .frame(width: 18)
            .ignoresSafeArea()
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
                playWav(data)
            } else {
                playWav(Self.makeTudumWavData())
            }
        case .tudum:
            playWav(Self.makeTudumWavData())
        }
    }

    private func playWav(_ wavData: Data) {
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .moviePlayback, options: [.mixWithOthers])
            try session.setActive(true)
            let p = try AVAudioPlayer(data: wavData)
            p.volume = 0.9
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
        return encodeWav(pcm: pcm, sampleRate: sampleRate)
    }

    private static func makeCashRegisterWavData() -> Data {
        let sampleRate = 44100
        let totalSamples = Int(Double(sampleRate) * 0.8)
        var pcm = [Int16](repeating: 0, count: totalSamples)
        let freqs = [1318.5, 1760.0, 2637.0]
        for i in 0..<totalSamples {
            let t = Double(i) / Double(sampleRate)
            var s = 0.0
            for (idx, f) in freqs.enumerated() {
                let start = 0.05 + Double(idx) * 0.05
                if t >= start {
                    let dt = t - start
                    let env = min(dt / 0.01, 1.0) * exp(-dt * 6.5)
                    s += sin(2.0 * .pi * f * dt) * env * 0.25
                }
            }
            pcm[i] = Int16(max(-1.0, min(1.0, s)) * 32000.0)
        }
        return encodeWav(pcm: pcm, sampleRate: sampleRate)
    }

    private static func encodeWav(pcm: [Int16], sampleRate: Int) -> Data {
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
