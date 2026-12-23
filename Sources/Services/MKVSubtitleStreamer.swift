import Foundation
import Compression

struct MKVSubtitleTrackInfo: Identifiable, Equatable {
    let trackNumber: Int
    let codecID: String
    let language: String
    let name: String
    let isForced: Bool
    let compAlgo: Int?
    let compPrefix: Data

    var id: String { "mkv_native_\(trackNumber)" }

    var isFrench: Bool {
        let l = language.lowercased()
        let n = name.lowercased()
        let frLang = l == "fr" || l == "fre" || l == "fra" || l.hasPrefix("fr-")
        let frName = n.contains("french") || n.contains("français") || n.contains("francais")
            || n.contains("vff") || n.contains("truefrench") || n.contains("vf")
        return (frLang || frName) && !n.contains("comment")
    }

    var isEffectivelyForced: Bool {
        if isForced { return true }
        let n = name.lowercased()
        let keywords = ["forced", "forc", "signs", "songs", "panneau", "chanson", "texte", "ecrit", "écrit"]
        return keywords.contains { n.contains($0) }
    }

    var displayLabel: String {
        let base: String
        switch language.lowercased() {
        case "fre", "fra", "fr": base = "Français"
        case "eng", "en": base = "Anglais"
        case "jpn", "ja": base = "Japonais"
        case "spa", "es": base = "Espagnol"
        case "ger", "deu", "de": base = "Allemand"
        case "ita", "it": base = "Italien"
        case "por", "pt": base = "Portugais"
        case "kor", "ko": base = "Coréen"
        case "", "und": base = "Sous-titre #\(trackNumber)"
        default: base = language.uppercased()
        }
        if isEffectivelyForced {
            return "\(base) — Forcés / Panneaux (MKV)"
        }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let low = trimmed.lowercased()
        if !trimmed.isEmpty && !["full", "complet", "complete", "normal", "standard", base.lowercased(), language.lowercased()].contains(low) {
            return "\(base) — \(String(trimmed.prefix(28))) (MKV)"
        }
        return "\(base) — Complet (MKV)"
    }
}

/// Extracteur Matroska/MKV en streaming pur Swift (zéro serveur externe, 0 blocage AllDebrid, < 2 Mo RAM).
/// Lit les pistes sous-titres texte (S_TEXT/ASS, S_TEXT/SSA, S_TEXT/UTF8) directement sur la connexion de l'Apple TV / iPhone / iPad.
final class MKVSubtitleStreamer: NSObject, URLSessionDataDelegate {
    private let parseQueue = DispatchQueue(label: "com.pinceflix.mkv.substreamer", qos: .utility)
    private var session: URLSession?
    private var dataTask: URLSessionDataTask?
    private var isStopped = false

    private var onTracksDiscovered: (([MKVSubtitleTrackInfo]) -> Void)?
    private var onCuesBatch: ((Int, [SubtitleCue]) -> Void)?
    private var onFinished: ((Int) -> Void)?

    // État streaming EBML
    private var buffer = Data()
    private var skipBytesRemaining: Int64 = 0
    private var enteredSegment = false
    private var timecodeScale: UInt64 = 1_000_000
    private var currentClusterTimecode: UInt64 = 0
    private var subTracksByNumber: [Int: MKVSubtitleTrackInfo] = [:]
    private var nextCueId = 0
    private var pendingBatches: [Int: [SubtitleCue]] = [:]
    private var lastFlushTime: Date = .distantPast
    private var totalDecodedCues = 0

    func start(
        url: URL,
        onTracks: @escaping ([MKVSubtitleTrackInfo]) -> Void,
        onBatch: @escaping (Int, [SubtitleCue]) -> Void,
        onFinished: @escaping (Int) -> Void
    ) {
        stop()
        parseQueue.async { [weak self] in
            guard let self else { return }
            self.isStopped = false
            self.buffer.removeAll(keepingCapacity: false)
            self.skipBytesRemaining = 0
            self.enteredSegment = false
            self.timecodeScale = 1_000_000
            self.currentClusterTimecode = 0
            self.subTracksByNumber = [:]
            self.nextCueId = 0
            self.pendingBatches = [:]
            self.lastFlushTime = Date()
            self.totalDecodedCues = 0

            self.onTracksDiscovered = onTracks
            self.onCuesBatch = onBatch
            self.onFinished = onFinished

            let cfg = URLSessionConfiguration.ephemeral
            cfg.timeoutIntervalForRequest = 30
            cfg.timeoutIntervalForResource = 1800
            cfg.requestCachePolicy = .reloadIgnoringLocalCacheData
            cfg.networkServiceType = .background
            cfg.httpAdditionalHeaders = ["User-Agent": "Mozilla/5.0"]

            let sess = URLSession(configuration: cfg, delegate: self, delegateQueue: nil)
            self.session = sess
            var req = URLRequest(url: url)
            req.setValue("Mozilla/5.0", forHTTPHeaderField: "User-Agent")
            let task = sess.dataTask(with: req)
            task.priority = URLSessionTask.lowPriority
            self.dataTask = task
            task.resume()
        }
    }

    func stop() {
        parseQueue.async { [weak self] in
            guard let self else { return }
            self.isStopped = true
            self.dataTask?.cancel()
            self.dataTask = nil
            self.session?.invalidateAndCancel()
            self.session = nil
            self.buffer.removeAll(keepingCapacity: false)
            self.pendingBatches.removeAll()
            self.onTracksDiscovered = nil
            self.onCuesBatch = nil
            self.onFinished = nil
        }
    }

    deinit {
        dataTask?.cancel()
        session?.invalidateAndCancel()
    }

    // MARK: - URLSessionDataDelegate
    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        parseQueue.async { [weak self] in
            guard let self, !self.isStopped else { return }
            var incoming = data
            if self.skipBytesRemaining > 0 {
                let toDrop = Int(min(Int64(incoming.count), self.skipBytesRemaining))
                self.skipBytesRemaining -= Int64(toDrop)
                if toDrop >= incoming.count {
                    return
                }
                incoming = incoming.subdata(in: toDrop..<incoming.count)
            }
            self.buffer.append(incoming)
            self.processBuffer()
            self.flushBatchesIfNeeded(force: false)
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        parseQueue.async { [weak self] in
            guard let self, !self.isStopped else { return }
            self.processBuffer()
            self.flushBatchesIfNeeded(force: true)
            let total = self.totalDecodedCues
            let fin = self.onFinished
            DispatchQueue.main.async {
                fin?(total)
            }
        }
    }

    // MARK: - Streaming EBML State Machine
    private func processBuffer() {
        var offset = 0
        let count = buffer.count

        // Vérifier magie EBML au tout début si pas encore entré dans Segment
        if !enteredSegment && count >= 4 && offset == 0 {
            let b0 = buffer[0], b1 = buffer[1], b2 = buffer[2], b3 = buffer[3]
            if !(b0 == 0x1A && b1 == 0x45 && b2 == 0xDF && b3 == 0xA3) {
                // Pas un fichier MKV/EBML (ex. MP4) -> arrêter proprement sans gaspiller de bande passante
                self.dataTask?.cancel()
                return
            }
        }

        while offset + 2 <= count {
            guard let (eid, afterId) = readVInt(buffer, at: offset, keepMarker: true) else { break }
            guard let (size, afterSize, isUnknown) = readDataSize(buffer, at: afterId) else { break }

            // Conteneurs dans lesquels on descend immédiatement sans attendre leur fin : Segment & Cluster
            if eid == 0x18538067 { // Segment
                enteredSegment = true
                offset = afterSize
                continue
            }
            if eid == 0x1F43B675 { // Cluster
                offset = afterSize
                continue
            }

            // Si taille inconnue sur un autre élément inconnu, avancer prudemment
            if isUnknown {
                offset = afterSize
                continue
            }

            let elemSize = Int64(size)
            let available = Int64(count - afterSize)

            // Éléments utiles qu'on parse entièrement en mémoire (toujours petits : < 4 Mo)
            let isUseful =
                eid == 0x1549A966 || // Info
                eid == 0x1654AE6B || // Tracks
                eid == 0xE7 ||       // Cluster Timecode
                eid == 0xA0 ||       // BlockGroup (contient les sous-titres + durée)
                (eid == 0xA3 && !subTracksByNumber.isEmpty && elemSize <= 65536) // SimpleBlock potentiellement sous-titre

            if !isUseful || elemSize > 8_000_000 {
                // Sauter cet élément (vidéo, audio, attachments, etc.) en O(1) zéro-RAM !
                if available >= elemSize {
                    offset = afterSize + Int(elemSize)
                    continue
                } else {
                    skipBytesRemaining = elemSize - available
                    offset = count
                    break
                }
            }

            // Pour SimpleBlock, on peut vérifier le numéro de piste dès qu'on a 2 octets pour sauter la vidéo/audio !
            if eid == 0xA3 && available >= 2 {
                if let (trackNum, _) = readVInt(buffer, at: afterSize, keepMarker: false),
                   subTracksByNumber[Int(trackNum)] == nil {
                    if available >= elemSize {
                        offset = afterSize + Int(elemSize)
                        continue
                    } else {
                        skipBytesRemaining = elemSize - available
                        offset = count
                        break
                    }
                }
            }

            // Attendre que l'élément complet soit dans buffer
            if available < elemSize {
                break
            }

            let elemEnd = afterSize + Int(elemSize)
            switch eid {
            case 0x1549A966: // Info
                parseInfo(buffer, start: afterSize, end: elemEnd)
            case 0x1654AE6B: // Tracks
                parseTracks(buffer, start: afterSize, end: elemEnd)
            case 0xE7: // Cluster Timecode
                currentClusterTimecode = readUInt(buffer, start: afterSize, length: elemEnd - afterSize)
            case 0xA0: // BlockGroup
                parseBlockGroup(buffer, start: afterSize, end: elemEnd)
            case 0xA3: // SimpleBlock
                parseBlockPayload(buffer, start: afterSize, end: elemEnd, durationTicks: nil)
            default:
                break
            }
            offset = elemEnd
        }

        if offset > 0 {
            if offset >= buffer.count {
                buffer.removeAll(keepingCapacity: true)
            } else {
                buffer = Data(buffer.subdata(in: offset..<buffer.count))
            }
        }
    }

    private func parseInfo(_ data: Data, start: Int, end: Int) {
        var p = start
        while p < end {
            guard let (eid, p1) = readVInt(data, at: p, keepMarker: true),
                  let (sz, p2, _) = readDataSize(data, at: p1) else { break }
            let elemEnd = min(end, p2 + Int(sz))
            if eid == 0x2AD7B1 { // TimecodeScale
                let scale = readUInt(data, start: p2, length: elemEnd - p2)
                if scale > 0 { timecodeScale = scale }
            }
            p = elemEnd
        }
    }

    private func parseTracks(_ data: Data, start: Int, end: Int) {
        var discovered: [MKVSubtitleTrackInfo] = []
        var p = start
        while p < end {
            guard let (eid, p1) = readVInt(data, at: p, keepMarker: true),
                  let (sz, p2, _) = readDataSize(data, at: p1) else { break }
            let elemEnd = min(end, p2 + Int(sz))
            if eid == 0xAE { // TrackEntry
                if let tr = parseTrackEntry(data, start: p2, end: elemEnd) {
                    discovered.append(tr)
                }
            }
            p = elemEnd
        }

        // Priorité : 0 = Français complet, 1 = Français forcé, 2 = autre langue complète, 3 = autre forcé
        discovered.sort { a, b in
            let ra = (a.isFrench && !a.isEffectivelyForced) ? 0 : (a.isFrench ? 1 : (!a.isEffectivelyForced ? 2 : 3))
            let rb = (b.isFrench && !b.isEffectivelyForced) ? 0 : (b.isFrench ? 1 : (!b.isEffectivelyForced ? 2 : 3))
            if ra != rb { return ra < rb }
            return a.trackNumber < b.trackNumber
        }

        var map: [Int: MKVSubtitleTrackInfo] = [:]
        for tr in discovered {
            map[tr.trackNumber] = tr
        }
        subTracksByNumber = map

        if !discovered.isEmpty {
            let cb = onTracksDiscovered
            DispatchQueue.main.async {
                cb?(discovered)
            }
        }
    }

    private func parseTrackEntry(_ data: Data, start: Int, end: Int) -> MKVSubtitleTrackInfo? {
        var num = 0
        var type = 0
        var codec = ""
        var lang = "und"
        var name = ""
        var forced = false
        var compAlgo: Int? = nil
        var compPrefix = Data()

        var p = start
        while p < end {
            guard let (tid, p1) = readVInt(data, at: p, keepMarker: true),
                  let (tsz, p2, _) = readDataSize(data, at: p1) else { break }
            let te = min(end, p2 + Int(tsz))
            switch tid {
            case 0xD7: num = Int(readUInt(data, start: p2, length: te - p2))
            case 0x83: type = Int(readUInt(data, start: p2, length: te - p2))
            case 0x86: codec = String(data: data.subdata(in: p2..<te), encoding: .utf8) ?? ""
            case 0x22B59C, 0x22B59D:
                let s = (String(data: data.subdata(in: p2..<te), encoding: .utf8) ?? "").lowercased()
                if !s.isEmpty { lang = s }
            case 0x536E: name = String(data: data.subdata(in: p2..<te), encoding: .utf8) ?? ""
            case 0x55AA: forced = readUInt(data, start: p2, length: te - p2) != 0
            case 0x6D80: // ContentEncodings
                var q = p2
                while q < te {
                    guard let (cid, q1) = readVInt(data, at: q, keepMarker: true),
                          let (csz, q2, _) = readDataSize(data, at: q1) else { break }
                    let ce = min(te, q2 + Int(csz))
                    if cid == 0x6240 { // ContentEncoding
                        var r = q2
                        while r < ce {
                            guard let (xid, r1) = readVInt(data, at: r, keepMarker: true),
                                  let (xsz, r2, _) = readDataSize(data, at: r1) else { break }
                            let xe = min(ce, r2 + Int(xsz))
                            if xid == 0x5034 { // ContentCompression
                                compAlgo = 0 // défaut zlib si absent
                                var k = r2
                                while k < xe {
                                    guard let (yid, k1) = readVInt(data, at: k, keepMarker: true),
                                          let (ysz, k2, _) = readDataSize(data, at: k1) else { break }
                                    let ke = min(xe, k2 + Int(ysz))
                                    if yid == 0x4254 { compAlgo = Int(readUInt(data, start: k2, length: ke - k2)) }
                                    else if yid == 0x4255 { compPrefix = data.subdata(in: k2..<ke) }
                                    k = ke
                                }
                            }
                            r = xe
                        }
                    }
                    q = ce
                }
            default:
                break
            }
            p = te
        }

        guard type == 17 else { return nil }
        let upper = codec.uppercased()
        guard upper.hasPrefix("S_TEXT/") || upper == "S_UTF8" || upper == "S_ASS" || upper == "S_SSA" else {
            return nil
        }
        return MKVSubtitleTrackInfo(
            trackNumber: num,
            codecID: codec,
            language: lang,
            name: name,
            isForced: forced,
            compAlgo: compAlgo,
            compPrefix: compPrefix
        )
    }

    private func parseBlockGroup(_ data: Data, start: Int, end: Int) {
        var blockRange: Range<Int>? = nil
        var durationTicks: UInt64? = nil
        var p = start
        while p < end {
            guard let (bid, p1) = readVInt(data, at: p, keepMarker: true),
                  let (bsz, p2, _) = readDataSize(data, at: p1) else { break }
            let be = min(end, p2 + Int(bsz))
            if bid == 0xA1 { // Block
                blockRange = p2..<be
            } else if bid == 0x9B { // BlockDuration
                durationTicks = readUInt(data, start: p2, length: be - p2)
            }
            p = be
        }
        if let r = blockRange {
            parseBlockPayload(data, start: r.lowerBound, end: r.upperBound, durationTicks: durationTicks)
        }
    }

    private func parseBlockPayload(_ data: Data, start: Int, end: Int, durationTicks: UInt64?) {
        guard end - start >= 4 else { return }
        guard let (trackNum64, afterTrack) = readVInt(data, at: start, keepMarker: false) else { return }
        let trackNum = Int(trackNum64)
        guard let track = subTracksByNumber[trackNum], afterTrack + 3 <= end else { return }

        let hi = UInt16(data[afterTrack])
        let lo = UInt16(data[afterTrack + 1])
        let relTc = Int16(bitPattern: (hi << 8) | lo)
        var payload = data.subdata(in: (afterTrack + 3)..<end)

        if let algo = track.compAlgo {
            if algo == 0 {
                if let inflated = decompressZlib(payload) {
                    payload = inflated
                }
            } else if algo == 3 && !track.compPrefix.isEmpty {
                var combined = track.compPrefix
                combined.append(payload)
                payload = combined
            }
        }

        let rawText = String(data: payload, encoding: .utf8)
            ?? String(data: payload, encoding: .windowsCP1252)
            ?? String(decoding: payload, as: UTF8.self)

        let upperCodec = track.codecID.uppercased()
        let isAss = upperCodec.contains("ASS") || upperCodec.contains("SSA")
        let cleaned = cleanMKVSubtitleText(rawText, isASS: isAss)
        guard !cleaned.isEmpty else { return }

        let scaleSec = Double(timecodeScale) / 1_000_000_000.0
        let absTicks = max(0, Int64(currentClusterTimecode) + Int64(relTc))
        let startSec = Double(absTicks) * scaleSec
        let durSec = durationTicks.map { max(0.5, Double($0) * scaleSec) } ?? 3.5

        let cue = SubtitleCue(id: nextCueId, startTime: startSec, endTime: startSec + durSec, text: cleaned)
        nextCueId += 1
        totalDecodedCues += 1
        pendingBatches[trackNum, default: []].append(cue)
    }

    private func flushBatchesIfNeeded(force: Bool) {
        guard !pendingBatches.isEmpty else { return }
        let now = Date()
        if !force && now.timeIntervalSince(lastFlushTime) < 0.35 {
            return
        }
        lastFlushTime = now
        let snapshot = pendingBatches
        pendingBatches.removeAll(keepingCapacity: true)
        let cb = onCuesBatch
        DispatchQueue.main.async {
            for (trackNum, batch) in snapshot {
                cb?(trackNum, batch)
            }
        }
    }

    private func cleanMKVSubtitleText(_ raw: String, isASS: Bool) -> String {
        var s = raw
        if isASS {
            // Format bloc MKV S_TEXT/ASS : ReadOrder,Layer,Style,Name,MarginL,MarginR,MarginV,Effect,Text (8 virgules)
            let parts = s.split(separator: ",", maxSplits: 8, omittingEmptySubsequences: false)
            if parts.count == 9 {
                s = String(parts[8])
            }
        }
        s = s
            .replacingOccurrences(of: "\\N", with: " ")
            .replacingOccurrences(of: "\\n", with: " ")
            .replacingOccurrences(of: "\\h", with: " ")
            .replacingOccurrences(of: "\r\n", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
        s = s.replacingOccurrences(of: "\\{[^}]*\\}", with: "", options: .regularExpression)
        s = s.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
        s = s.replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#39;", with: "'")
            .replacingOccurrences(of: "&nbsp;", with: " ")
        s = s.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
        return s.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func decompressZlib(_ input: Data) -> Data? {
        guard input.count > 2 else { return nil }
        // Apple COMPRESSION_ZLIB attend du raw deflate (sans l'entête zlib de 2 octets 0x78 ...)
        let sourceData = (input[0] == 0x78) ? input.subdata(in: 2..<input.count) : input
        let dstCapacity = max(4096, sourceData.count * 12)
        var dst = Data(count: dstCapacity)
        let decodedSize = dst.withUnsafeMutableBytes { dstPtr in
            sourceData.withUnsafeBytes { srcPtr in
                guard let dBase = dstPtr.bindMemory(to: UInt8.self).baseAddress,
                      let sBase = srcPtr.bindMemory(to: UInt8.self).baseAddress else { return 0 }
                return compression_decode_buffer(dBase, dstCapacity, sBase, sourceData.count, nil, COMPRESSION_ZLIB)
            }
        }
        guard decodedSize > 0 else { return nil }
        dst.count = decodedSize
        return dst
    }

    // MARK: - Primitives EBML
    private func readVInt(_ data: Data, at pos: Int, keepMarker: Bool) -> (UInt64, Int)? {
        guard pos < data.count else { return nil }
        let b0 = data[pos]
        guard b0 != 0 else { return nil }
        var length = 1
        var mask: UInt8 = 0x80
        while (b0 & mask) == 0 && length <= 8 {
            mask >>= 1
            length += 1
        }
        guard length <= 8, pos + length <= data.count else { return nil }
        var value: UInt64 = keepMarker ? UInt64(b0) : UInt64(b0 & (mask - 1))
        for i in 1..<length {
            value = (value << 8) | UInt64(data[pos + i])
        }
        return (value, pos + length)
    }

    private func readDataSize(_ data: Data, at pos: Int) -> (UInt64, Int, Bool)? {
        guard pos < data.count else { return nil }
        let b0 = data[pos]
        guard b0 != 0 else { return nil }
        var length = 1
        var mask: UInt8 = 0x80
        while (b0 & mask) == 0 && length <= 8 {
            mask >>= 1
            length += 1
        }
        guard length <= 8, pos + length <= data.count else { return nil }
        var value: UInt64 = UInt64(b0 & (mask - 1))
        for i in 1..<length {
            value = (value << 8) | UInt64(data[pos + i])
        }
        let allOnesMask: UInt64 = (UInt64(1) << UInt64(7 * length)) - 1
        let isUnknown = (value == allOnesMask)
        return (value, pos + length, isUnknown)
    }

    private func readUInt(_ data: Data, start: Int, length: Int) -> UInt64 {
        guard length > 0, start + length <= data.count else { return 0 }
        var v: UInt64 = 0
        for i in 0..<min(length, 8) {
            v = (v << 8) | UInt64(data[start + i])
        }
        return v
    }
}
