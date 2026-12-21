import Foundation
import AVFoundation
import UIKit

enum SubtitleReadMode: String, Codable, CaseIterable, Identifiable {
    case voiceOver = "voiceover"
    case frenchSpeech = "speech"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .voiceOver: return "VoiceOver Apple (votre voix, ne coupe pas le son — recommandé)"
        case .frenchSpeech: return "Synthèse vocale intégrée (secours)"
        }
    }
}

struct SubtitleCue: Identifiable, Equatable {
    let id: Int
    let startTime: Double
    let endTime: Double
    let text: String
}

enum SubtitleParser {
    static func parse(_ raw: String) -> [SubtitleCue] {
        let normalized = raw
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .replacingOccurrences(of: "\u{FEFF}", with: "")

        // Détection ASS/SSA (très fréquent sur les animes type Hajime no Ippo)
        if normalized.contains("[Events]") || normalized.contains("Dialogue:") {
            let assCues = parseASS(normalized)
            if !assCues.isEmpty { return assCues }
        }

        let blocks = normalized.components(separatedBy: "\n\n")
        var cues: [SubtitleCue] = []
        var nextId = 0

        for block in blocks {
            let lines = block
                .split(separator: "\n", omittingEmptySubsequences: true)
                .map { String($0).trimmingCharacters(in: .whitespaces) }
            guard !lines.isEmpty else { continue }

            guard let timeIdx = lines.firstIndex(where: { $0.contains("-->") }) else { continue }
            let timeLine = lines[timeIdx]
            let parts = timeLine.components(separatedBy: "-->")
            guard parts.count >= 2,
                  let start = parseTimestamp(parts[0]),
                  let end = parseTimestamp(parts[1]) else { continue }

            let textLines = lines.dropFirst(timeIdx + 1)
            let cleaned = cleanText(textLines.joined(separator: " "))
            guard !cleaned.isEmpty else { continue }

            cues.append(SubtitleCue(id: nextId, startTime: start, endTime: end, text: cleaned))
            nextId += 1
        }
        return cues.sorted { $0.startTime < $1.startTime }
    }

    private static func parseASS(_ text: String) -> [SubtitleCue] {
        var cues: [SubtitleCue] = []
        var nextId = 0
        for rawLine in text.split(separator: "\n") {
            let line = String(rawLine).trimmingCharacters(in: .whitespaces)
            guard line.hasPrefix("Dialogue:") else { continue }
            let payload = String(line.dropFirst("Dialogue:".count))
            // Format ASS standard : Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text (9 virgules avant le texte)
            let parts = payload.split(separator: ",", maxSplits: 9, omittingEmptySubsequences: false)
            guard parts.count >= 10,
                  let start = parseTimestamp(String(parts[1])),
                  let end = parseTimestamp(String(parts[2])) else { continue }
            let rawDialogue = String(parts[9])
                .replacingOccurrences(of: "\\N", with: " ")
                .replacingOccurrences(of: "\\n", with: " ")
                .replacingOccurrences(of: "\\h", with: " ")
            let cleaned = cleanText(rawDialogue)
            guard !cleaned.isEmpty else { continue }
            cues.append(SubtitleCue(id: nextId, startTime: start, endTime: end, text: cleaned))
            nextId += 1
        }
        return cues.sorted { $0.startTime < $1.startTime }
    }

    private static func parseTimestamp(_ raw: String) -> Double? {
        let token = raw.trimmingCharacters(in: .whitespaces).split(separator: " ").first.map(String.init) ?? ""
        let fixed = token.replacingOccurrences(of: ",", with: ".")
        let comps = fixed.split(separator: ":")
        if comps.count == 3,
           let h = Double(comps[0]),
           let m = Double(comps[1]),
           let s = Double(comps[2]) {
            return h * 3600 + m * 60 + s
        } else if comps.count == 2,
                  let m = Double(comps[0]),
                  let s = Double(comps[1]) {
            return m * 60 + s
        }
        return nil
    }

    private static func cleanText(_ text: String) -> String {
        var s = text
        s = s.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
        s = s.replacingOccurrences(of: "\\{[^}]+\\}", with: "", options: .regularExpression)
        s = s.replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#39;", with: "'")
            .replacingOccurrences(of: "&apos;", with: "'")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&nbsp;", with: " ")
        s = s.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
        return s.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

/// Détecte la sortie audio active (Casque filaire, AirPods, Bluetooth A2DP/LE, USB, ou TV/HDMI)
/// pour adapter automatiquement la session audio et le downmix stéréo VLCKit.
enum AudioOutputRouteHelper {
    static func isHeadphoneRoute() -> Bool {
        let outputs = AVAudioSession.sharedInstance().currentRoute.outputs
        for out in outputs {
            switch out.portType {
            case .headphones, .bluetoothA2DP, .bluetoothHFP, .bluetoothLE, .usbAudio:
                return true
            default:
                let n = out.portName.lowercased()
                if n.contains("airpods") || n.contains("beats") || n.contains("headphone")
                    || n.contains("casque") || n.contains("écouteur") || n.contains("ecouteur")
                    || n.contains("buds") || n.contains("bose") || n.contains("sony")
                    || n.contains("wh-") || n.contains("wf-") || n.contains("jbl")
                    || n.contains("sennheiser") || n.contains("marshall") {
                    return true
                }
            }
        }
        return false
    }

    static func activeOutputSummary() -> String {
        let outputs = AVAudioSession.sharedInstance().currentRoute.outputs
        let names = outputs.map(\.portName).filter { !$0.isEmpty }
        let nameStr = names.isEmpty ? "Sortie système" : names.joined(separator: ", ")
        if isHeadphoneRoute() {
            return "\(nameStr) (Casque détecté — downmix stéréo & voix claires)"
        }
        return "\(nameStr) (TV / Haut-parleurs)"
    }
}

@MainActor
final class SubtitleVoiceController: ObservableObject {
    @Published var currentText: String = ""
    @Published var cuesCount: Int = 0
    @Published var isLoadingSubtitles: Bool = false
    @Published var statusMessage: String = ""
    @Published var isReadingEnabled: Bool = true
    @Published var readMode: SubtitleReadMode = .voiceOver {
        didSet {
            if oldValue != readMode {
                configureAudioSession()
            }
        }
    }
    @Published var speechRate: Float = 0.54
    @Published var timeOffset: Double = 0.0
    @Published var nativeMKVTracks: [MKVSubtitleTrackInfo] = []
    @Published var selectedNativeMKVTrackNumber: Int? = nil

    private var cues: [SubtitleCue] = []
    private var nativeMKVCuesByTrack: [Int: [SubtitleCue]] = [:]
    private let mkvStreamer = MKVSubtitleStreamer()
    private var lastSpokenCueId: Int?
    private let synthesizer = AVSpeechSynthesizer()
    private var timeObserver: Any?
    private weak var observedPlayer: AVPlayer?
    private var growingRefreshTask: Task<Void, Never>?
    private var routeObserver: NSObjectProtocol?

    init() {
        routeObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.routeChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.configureAudioSession()
            }
        }
    }

    deinit {
        if let obs = routeObserver {
            NotificationCenter.default.removeObserver(obs)
        }
    }

    func configure(enabled: Bool, mode: SubtitleReadMode, rate: Float, offset: Double = 0.0) {
        self.isReadingEnabled = enabled
        self.readMode = mode
        self.speechRate = rate
        self.timeOffset = offset
    }

    func clearSubtitles() {
        growingRefreshTask?.cancel()
        growingRefreshTask = nil
        selectedNativeMKVTrackNumber = nil
        cues = []
        cuesCount = 0
        currentText = ""
        lastSpokenCueId = nil
        statusMessage = ""
        stopSpeaking()
    }

    func stopNativeMKVStream() {
        mkvStreamer.stop()
        nativeMKVTracks = []
        nativeMKVCuesByTrack = [:]
        selectedNativeMKVTrackNumber = nil
    }

    func startNativeMKVStream(url: URL, autoSelectIfNoExternalFR: Bool, onAutoSelected: @escaping () -> Void) {
        mkvStreamer.stop()
        nativeMKVTracks = []
        nativeMKVCuesByTrack = [:]
        selectedNativeMKVTrackNumber = nil

        if autoSelectIfNoExternalFR {
            statusMessage = "Analyse sous-titres MKV..."
        }

        mkvStreamer.start(
            url: url,
            onTracks: { [weak self] tracks in
                guard let self else { return }
                self.nativeMKVTracks = tracks
                let bestFrenchFull = tracks.first(where: { $0.isFrench && !$0.isEffectivelyForced })
                    ?? tracks.first(where: \.isFrench)
                if autoSelectIfNoExternalFR, let best = bestFrenchFull ?? (self.cues.isEmpty ? tracks.first : nil) {
                    self.selectedNativeMKVTrackNumber = best.trackNumber
                    self.lastSpokenCueId = nil
                    self.currentText = ""
                    let existing = self.nativeMKVCuesByTrack[best.trackNumber] ?? []
                    if !existing.isEmpty {
                        self.cues = existing
                        self.cuesCount = existing.count
                        self.statusMessage = "\(best.displayLabel) • \(existing.count) lignes"
                    } else {
                        self.statusMessage = "\(best.displayLabel) (chargement...)"
                    }
                    onAutoSelected()
                }
            },
            onBatch: { [weak self] trackNum, batch in
                guard let self, !batch.isEmpty else { return }
                var list = self.nativeMKVCuesByTrack[trackNum] ?? []
                list.append(contentsOf: batch)
                if list.count > 1 {
                    list.sort { $0.startTime < $1.startTime }
                }
                self.nativeMKVCuesByTrack[trackNum] = list

                if self.selectedNativeMKVTrackNumber == trackNum {
                    self.cues = list
                    self.cuesCount = list.count
                    let lbl = self.nativeMKVTracks.first(where: { $0.trackNumber == trackNum })?.displayLabel ?? "MKV"
                    self.statusMessage = "\(lbl) • \(list.count) lignes"
                }
            },
            onFinished: { [weak self] total in
                guard let self else { return }
                if let sel = self.selectedNativeMKVTrackNumber {
                    let cnt = self.nativeMKVCuesByTrack[sel]?.count ?? 0
                    if cnt > 0 {
                        let lbl = self.nativeMKVTracks.first(where: { $0.trackNumber == sel })?.displayLabel ?? "MKV"
                        self.statusMessage = "\(lbl) • \(cnt) lignes (complet)"
                    }
                } else if total == 0 && self.cues.isEmpty {
                    self.statusMessage = ""
                }
            }
        )
    }

    func selectNativeMKVTrack(_ trackNumber: Int) {
        growingRefreshTask?.cancel()
        growingRefreshTask = nil
        selectedNativeMKVTrackNumber = trackNumber
        lastSpokenCueId = nil
        currentText = ""
        let list = nativeMKVCuesByTrack[trackNumber] ?? []
        cues = list
        cuesCount = list.count
        let lbl = nativeMKVTracks.first(where: { $0.trackNumber == trackNumber })?.displayLabel ?? "MKV"
        statusMessage = list.isEmpty ? "\(lbl) (chargement...)" : "\(lbl) • \(list.count) lignes"
    }

    func load(from urlString: String, isGrowingVTT: Bool = false) async {
        growingRefreshTask?.cancel()
        growingRefreshTask = nil
        isLoadingSubtitles = true
        statusMessage = "Chargement des sous-titres..."
        defer { isLoadingSubtitles = false }

        do {
            let raw = try await StremioClient.shared.downloadSubtitleText(from: urlString)
            let parsed = SubtitleParser.parse(raw)
            self.cues = parsed
            self.cuesCount = parsed.count
            self.currentText = ""
            self.lastSpokenCueId = nil
            self.statusMessage = parsed.isEmpty ? "Sous-titres en cours d'extraction..." : "\(parsed.count) lignes chargées"

            if isGrowingVTT || (urlString.contains("/hls/") && urlString.hasSuffix(".vtt")) {
                growingRefreshTask = Task { [weak self] in
                    let delays: [UInt64] = [
                        1_500_000_000, 2_500_000_000, 3_500_000_000, 4_500_000_000,
                        5_000_000_000, 5_000_000_000, 6_000_000_000, 6_000_000_000,
                        8_000_000_000, 8_000_000_000, 10_000_000_000, 10_000_000_000
                    ]
                    for ns in delays {
                        try? await Task.sleep(nanoseconds: ns)
                        guard !Task.isCancelled, let self else { return }
                        if let updatedRaw = try? await StremioClient.shared.downloadSubtitleText(from: urlString) {
                            let updated = SubtitleParser.parse(updatedRaw)
                            if updated.count > self.cues.count {
                                self.cues = updated
                                self.cuesCount = updated.count
                                self.statusMessage = "\(updated.count) lignes chargées"
                            }
                        }
                    }
                }
            }
        } catch {
            self.cues = []
            self.cuesCount = 0
            self.currentText = ""
            self.statusMessage = "Erreur sous-titres"
        }
    }

    func attach(to player: AVPlayer) {
        detach()
        configureAudioSession()
        observedPlayer = player
        let interval = CMTime(seconds: 0.25, preferredTimescale: 600)
        timeObserver = player.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] time in
            Task { @MainActor in
                self?.handleTimeUpdate(seconds: time.seconds, isPlaying: player.rate > 0)
            }
        }
    }

    func detach() {
        growingRefreshTask?.cancel()
        growingRefreshTask = nil
        mkvStreamer.stop()
        nativeMKVTracks = []
        nativeMKVCuesByTrack = [:]
        selectedNativeMKVTrackNumber = nil
        if let obs = timeObserver, let player = observedPlayer {
            player.removeTimeObserver(obs)
        }
        timeObserver = nil
        observedPlayer = nil
        currentText = ""
        stopSpeaking()
    }

    func prepareAudioSession() {
        configureAudioSession()
    }

    func resetSpokenTracking() {
        lastSpokenCueId = nil
    }

    func updateExternalTime(seconds: Double, isPlaying: Bool) {
        handleTimeUpdate(seconds: seconds, isPlaying: isPlaying)
    }

    func testFrenchVoice() {
        configureAudioSession()
        speak("Bonjour, la lecture vocale des sous-titres en français est prête.")
    }

    func stopSpeaking() {
        if synthesizer.isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
        }
    }

    private func configureAudioSession() {
        do {
            let session = AVAudioSession.sharedInstance()
            let isHeadphones = AudioOutputRouteHelper.isHeadphoneRoute()

            // CRITIQUE QUALITÉ CASQUE / AIRPODS :
            // - En mode VoiceOver (par défaut) : VoiceOver passe sur le canal système Accessibilité et
            //   n'a PAS besoin de `.mixWithOthers`. Retirer `.mixWithOthers` + utiliser `.longFormVideo`
            //   rend la pleine qualité stéréo / Audio Spatial Apple sur AirPods & casques Bluetooth
            //   (sans jamais rétrograder en profil mains-libres HFP 8 kHz ni brider la dynamique).
            // - En mode Synthèse FR (AVSpeechSynthesizer) : `.mixWithOthers` (jamais `.duckOthers`).
            if readMode == .frenchSpeech {
                try session.setCategory(.playback, mode: .moviePlayback, options: [.mixWithOthers])
            } else {
                #if os(iOS)
                try session.setCategory(.playback, mode: .moviePlayback, policy: .longFormVideo, options: [])
                #else
                // Sur Apple TV (tvOS), `.mixWithOthers` garantit que les annonces VoiceOver FR ne sont JAMAIS bloquées par VLCKit
                try session.setCategory(.playback, mode: .moviePlayback, options: [.mixWithOthers])
                #endif
            }

            // Force 2 canaux propres sur casque/Bluetooth (évite la perte du canal central 5.1)
            // tout en préservant le multicanal HDMI sur TV / Home Cinéma.
            let maxCh = session.maximumOutputNumberOfChannels
            if maxCh > 0 {
                let targetCh = isHeadphones ? min(2, maxCh) : maxCh
                try? session.setPreferredOutputNumberOfChannels(targetCh)
            }

            try session.setActive(true)
        } catch {
            // Repli sûr sans bloquer la lecture
            try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback, options: [])
            try? AVAudioSession.sharedInstance().setActive(true)
        }
    }

    private func handleTimeUpdate(seconds: Double, isPlaying: Bool) {
        guard seconds.isFinite, !cues.isEmpty else { return }

        if !isPlaying {
            stopSpeaking()
            return
        }

        let targetTime = seconds + timeOffset
        if let cue = findCue(at: targetTime) {
            if currentText != cue.text {
                currentText = cue.text
            }
            if isReadingEnabled && lastSpokenCueId != cue.id {
                lastSpokenCueId = cue.id
                speak(cue.text)
            }
        } else {
            if !currentText.isEmpty {
                currentText = ""
            }
        }
    }

    private func findCue(at time: Double) -> SubtitleCue? {
        // Recherche binaire rapide (O(log n)) pour des fichiers de 1500+ lignes
        var low = 0
        var high = cues.count - 1
        var candidate = -1
        while low <= high {
            let mid = (low + high) / 2
            if cues[mid].startTime <= time {
                candidate = mid
                low = mid + 1
            } else {
                high = mid - 1
            }
        }
        guard candidate >= 0 else { return nil }
        // Vérifie la ligne candidate et jusqu'à 2 précédentes en cas de chevauchement
        for idx in stride(from: candidate, through: max(0, candidate - 2), by: -1) {
            let c = cues[idx]
            if time >= c.startTime && time <= c.endTime {
                return c
            }
        }
        return nil
    }

    private func speak(_ text: String) {
        switch readMode {
        case .voiceOver:
            // Utilise EXCLUSIVEMENT le vrai VoiceOver Apple forcé en français (fr-FR), sans file bloquante ni latence
            if UIAccessibility.isVoiceOverRunning {
                let attributed = NSAttributedString(
                    string: text,
                    attributes: [
                        .accessibilitySpeechLanguage: "fr-FR",
                        .accessibilitySpeechQueueAnnouncement: false
                    ]
                )
                UIAccessibility.post(notification: .announcement, argument: attributed)
            }
        case .frenchSpeech:
            speakWithSynthesizer(text)
        }
    }

    private func speakWithSynthesizer(_ text: String) {
        if synthesizer.isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
        }
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = bestFrenchVoice()
        utterance.rate = min(max(speechRate, AVSpeechUtteranceMinimumSpeechRate), AVSpeechUtteranceMaximumSpeechRate)
        utterance.volume = 1.0
        synthesizer.speak(utterance)
    }

    private func bestFrenchVoice() -> AVSpeechSynthesisVoice? {
        let voices = AVSpeechSynthesisVoice.speechVoices().filter { $0.language.lowercased().hasPrefix("fr") }
        if let premium = voices.first(where: { $0.quality == .premium }) { return premium }
        if let enhanced = voices.first(where: { $0.quality == .enhanced }) { return enhanced }
        return AVSpeechSynthesisVoice(language: "fr-FR")
    }
}
