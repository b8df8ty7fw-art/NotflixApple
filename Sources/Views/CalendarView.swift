import SwiftUI

struct CalendarEntry: Identifiable, Hashable {
    let id: String
    let kind: String // "episode" | "movie"
    let dateIso: String // YYYY-MM-DD
    let airTime: String? // "HH:mm" heure locale France (séries uniquement, nil pour cinéma)
    let title: String
    let subtitle: String?
    let episodeCode: String?
    let overview: String?
    let poster: String?
    let isFollowed: Bool
    let isRecommended: Bool
    let preview: MetaPreview
}

enum CalendarService {
    private static let publicTmdbFr = "https://tmdb.elfhosted.com/%7B%22language%22%3A%22fr-FR%22%7D"

    static func parseIsoDate(_ iso: String?) -> Date? {
        guard let raw = iso?.trimmingCharacters(in: .whitespacesAndNewlines), raw.count >= 10 else { return nil }
        let prefix = String(raw.prefix(10))
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone.current
        f.dateFormat = "yyyy-MM-dd"
        return f.date(from: prefix)
    }

    static func todayStart() -> Date {
        Calendar.current.startOfDay(for: Date())
    }

    static func formatFrenchDateHeader(_ iso: String) -> String {
        guard let date = parseIsoDate(iso) else { return iso }
        let diff = Calendar.current.dateComponents([.day], from: todayStart(), to: Calendar.current.startOfDay(for: date)).day ?? 0
        let f = DateFormatter()
        f.locale = Locale(identifier: "fr_FR")
        f.dateFormat = "EEEE d MMMM yyyy"
        let raw = f.string(from: date)
        let full = raw.prefix(1).uppercased() + raw.dropFirst()
        switch diff {
        case 0: return "Aujourd'hui • \(full)"
        case 1: return "Demain • \(full)"
        case -1: return "Hier • \(full)"
        default: return full
        }
    }

    static func countdownLabel(_ iso: String) -> String {
        guard let date = parseIsoDate(iso) else { return "" }
        let diff = Calendar.current.dateComponents([.day], from: todayStart(), to: Calendar.current.startOfDay(for: date)).day ?? 0
        switch diff {
        case 0: return "Aujourd'hui"
        case 1: return "Demain"
        case 2...13: return "Dans \(diff) jours"
        case 14...55: return "Dans \(diff / 7) semaines"
        case let d where d > 55: return "Dans \(max(2, d / 30)) mois"
        case -1: return "Hier"
        default: return "Il y a \(-diff) j"
        }
    }

    private static func todayIsoString() -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: Date())
    }

    static func formatShortFrenchDate(_ iso: String) -> String {
        guard let date = parseIsoDate(iso) else { return iso }
        let f = DateFormatter()
        f.locale = Locale(identifier: "fr_FR")
        f.dateFormat = "d MMM"
        return f.string(from: date)
    }

    static func extractParisTimeFromIso(_ raw: String?) -> String? {
        guard let s = raw?.trimmingCharacters(in: .whitespacesAndNewlines), s.contains("T"), s.count >= 16 else { return nil }
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        var parsed = iso.date(from: s)
        if parsed == nil {
            iso.formatOptions = [.withInternetDateTime]
            parsed = iso.date(from: s)
        }
        guard let date = parsed else { return nil }
        let f = DateFormatter()
        f.locale = Locale(identifier: "fr_FR")
        f.timeZone = TimeZone(identifier: "Europe/Paris") ?? .current
        f.dateFormat = "HH:mm"
        let out = f.string(from: date)
        return (out == "00:00" || out == "01:00" || out == "02:00") ? nil : out
    }

    static func inferSeriesAirTimeFr(networkNames: [String] = [], originCountries: [String] = [], originalLanguage: String? = nil) -> String {
        let joined = networkNames.joined(separator: " ").lowercased()
        let countries = Set(originCountries.map { $0.uppercased() })
        let lang = (originalLanguage ?? "").lowercased()
        if joined.contains("netflix") || joined.contains("prime") || joined.contains("amazon")
            || joined.contains("disney") || joined.contains("apple") || joined.contains("paramount") {
            return "09:00"
        }
        if joined.contains("hbo") || joined.contains("max") || joined.contains("showtime")
            || joined.contains("starz") || joined.contains("amc") || joined.contains("fx")
            || joined.contains("cbs") || joined.contains("nbc") || joined.contains("abc") || joined.contains("fox") {
            return "03:00"
        }
        if joined.contains("tf1") || joined.contains("france ") || joined.contains("m6")
            || joined.contains("arte") || joined.contains("canal") || joined.contains("ocs")
            || countries.contains("FR") || lang == "fr" {
            return "21:10"
        }
        if joined.contains("crunchyroll") || joined.contains("tokyo") || joined.contains("mbs")
            || joined.contains("fuji") || joined.contains("nhk") || countries.contains("JP") || lang == "ja" {
            return "18:00"
        }
        if countries.contains("KR") || lang == "ko" {
            return "15:00"
        }
        return "09:00"
    }

    private static func matchesUserTaste(genres: [String]?, genreWeights: [String: Double]) -> Bool {
        guard !genreWeights.isEmpty else { return false }
        let translated = StremioClient.translateGenres(genres) ?? genres ?? []
        var score: Double = 0
        for g in translated {
            score += genreWeights[g.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()] ?? 0
        }
        return score >= 1.0
    }

    static func loadCalendar(
        followedSeries: [MetaPreview],
        followedMovies: [MetaPreview],
        tmdbApiKey: String?,
        genreWeights: [String: Double] = [:],
        kidsMode: Bool = false
    ) async -> [CalendarEntry] {
        let today = todayStart()
        let recentCutoff = Calendar.current.date(byAdding: .day, value: -7, to: today) ?? today
        let maxFuture = Calendar.current.date(byAdding: .day, value: 365, to: today) ?? today
        let followedIds = Set((followedSeries + followedMovies).map { ($0.id.components(separatedBy: ":").first ?? $0.id).lowercased() })
        let followedNames = Set((followedSeries + followedMovies).map { $0.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() })
        let key = tmdbApiKey?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty

        actor Collector {
            var list: [CalendarEntry] = []
            var seen = Set<String>()
            func add(_ e: CalendarEntry, cutoff: Date, maxF: Date, kidsOnly: Bool) {
                guard let d = CalendarService.parseIsoDate(e.dateIso), d >= cutoff, d <= maxF else { return }
                if kidsOnly && !StremioClient.isAllowedInKidsMode(e.preview) { return }
                let k = "\(e.kind):\(e.title.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)):\(e.dateIso):\(e.episodeCode ?? "")"
                if seen.insert(k).inserted { list.append(e) }
            }
            func movieCount() -> Int { list.filter { $0.kind == "movie" }.count }
            func all() -> [CalendarEntry] { list }
        }
        let collector = Collector()

        // Dédupliquer les séries suivies
        var uniqSeries: [MetaPreview] = []
        var seenSer = Set<String>()
        for s in followedSeries {
            let b = s.id.components(separatedBy: ":").first ?? s.id
            if seenSer.insert(b).inserted { uniqSeries.append(s) }
            if uniqSeries.count >= 14 { break }
        }

        await withTaskGroup(of: Void.self) { group in
            // 1) Épisodes à venir des séries suivies
            for ser in uniqSeries {
                group.addTask {
                    let baseId = ser.id.components(separatedBy: ":").first ?? ser.id
                    var found = false
                    if let key {
                        if let tid = await resolveTmdbTvId(baseId: baseId, apiKey: key),
                           let txt = await StremioClient.shared.fetchRawString("https://api.themoviedb.org/3/tv/\(tid)?api_key=\(key)&language=fr-FR"),
                           let d = txt.data(using: .utf8),
                           let obj = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
                           let nxt = obj["next_episode_to_air"] as? [String: Any],
                           let air = (nxt["air_date"] as? String).map({ String($0.prefix(10)) }),
                           let airDate = parseIsoDate(air), airDate >= recentCutoff {
                            let sNum = nxt["season_number"] as? Int ?? 1
                            let eNum = nxt["episode_number"] as? Int ?? 1
                            let rawT = (nxt["name"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                            let epT = (!rawT.isEmpty && StremioClient.needsFrenchTranslation(rawT)) ? await StremioClient.shared.translateToFrench(rawT) : rawT
                            let rawOv = ((nxt["overview"] as? String)?.nilIfEmpty ?? (obj["overview"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                            let ov = (!rawOv.isEmpty && StremioClient.needsFrenchTranslation(rawOv)) ? await StremioClient.shared.translateToFrench(rawOv) : rawOv
                            let poster = (obj["poster_path"] as? String)?.nilIfEmpty.map { "https://image.tmdb.org/t/p/w500\($0)" } ?? ser.poster
                            let code = String(format: "S%02dE%02d", sNum, eNum)
                            let sName = (obj["name"] as? String)?.nilIfEmpty ?? ser.name
                            let netNames = ((obj["networks"] as? [[String: Any]]) ?? []).compactMap { $0["name"] as? String }
                            let originC = (obj["origin_country"] as? [String]) ?? []
                            let origLang = obj["original_language"] as? String
                            let airTime = inferSeriesAirTimeFr(networkNames: netNames, originCountries: originC, originalLanguage: origLang)
                            let tmdbGenres = ((obj["genres"] as? [[String: Any]]) ?? []).compactMap { $0["name"] as? String }
                            let prev = MetaPreview(id: ser.id, type: ser.type, name: sName, poster: poster, background: ser.background, description: ov.nilIfEmpty ?? ser.description, releaseInfo: ser.releaseInfo, imdbRating: ser.imdbRating, genres: tmdbGenres.isEmpty ? ser.genres : tmdbGenres)
                            await collector.add(
                                CalendarEntry(id: "fep_\(baseId)_\(code)", kind: "episode", dateIso: air, airTime: airTime, title: sName, subtitle: epT.isEmpty ? code : "\(code) • \(epT)", episodeCode: code, overview: ov.nilIfEmpty, poster: poster, isFollowed: true, isRecommended: true, preview: prev),
                                cutoff: recentCutoff, maxF: maxFuture, kidsOnly: kidsMode
                            )
                            found = true
                        }
                    }

                    if !found && (baseId.hasPrefix("tt") || baseId.hasPrefix("tmdb:")) {
                        let enc = baseId.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? baseId
                        if let txt = await StremioClient.shared.fetchRawString("\(publicTmdbFr)/meta/series/\(enc).json"),
                           let d = txt.data(using: .utf8),
                           let root = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
                           let meta = root["meta"] as? [String: Any],
                           let videos = meta["videos"] as? [[String: Any]] {
                            let sName = (meta["name"] as? String)?.nilIfEmpty ?? ser.name
                            let poster = (meta["poster"] as? String)?.hasPrefix("http") == true ? (meta["poster"] as? String) : ser.poster
                            var added = 0
                            for v in videos {
                                guard let relRaw = v["released"] as? String, relRaw.count >= 10 else { continue }
                                let rel = String(relRaw.prefix(10))
                                guard let rd = parseIsoDate(rel), rd >= recentCutoff else { continue }
                                let sNum = v["season"] as? Int ?? 1
                                let eNum = v["episode"] as? Int ?? 1
                                if sNum <= 0 { continue }
                                let rawT = ((v["title"] as? String)?.nilIfEmpty ?? (v["name"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                                let epT = (!rawT.isEmpty && StremioClient.needsFrenchTranslation(rawT)) ? await StremioClient.shared.translateToFrench(rawT) : rawT
                                let rawOv = (v["overview"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                                let ov = (!rawOv.isEmpty && StremioClient.needsFrenchTranslation(rawOv)) ? await StremioClient.shared.translateToFrench(rawOv) : rawOv
                                let code = String(format: "S%02dE%02d", sNum, eNum)
                                let metaGenres = (meta["genres"] as? [String]) ?? ser.genres
                                let airTime = extractParisTimeFromIso(relRaw) ?? inferSeriesAirTimeFr(networkNames: [(meta["country"] as? String) ?? ""], originCountries: [], originalLanguage: nil)
                                let prev = MetaPreview(id: ser.id, type: ser.type, name: sName, poster: poster, background: ser.background, description: ser.description, releaseInfo: ser.releaseInfo, imdbRating: ser.imdbRating, genres: metaGenres)
                                await collector.add(
                                    CalendarEntry(id: "efep_\(baseId)_\(code)_\(rel)", kind: "episode", dateIso: rel, airTime: airTime, title: sName, subtitle: epT.isEmpty ? code : "\(code) • \(epT)", episodeCode: code, overview: ov.nilIfEmpty, poster: poster, isFollowed: true, isRecommended: true, preview: prev),
                                    cutoff: recentCutoff, maxF: maxFuture, kidsOnly: kidsMode
                                )
                                found = true
                                added += 1
                                if added >= 3 { break }
                            }
                        }
                    }

                    if !found && baseId.hasPrefix("tt") {
                        if let txt = await StremioClient.shared.fetchRawString("https://api.tvmaze.com/lookup/shows?imdb=\(baseId)&embed=nextepisode"),
                           let d = txt.data(using: .utf8),
                           let obj = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
                           let emb = obj["_embedded"] as? [String: Any],
                           let nxt = emb["nextepisode"] as? [String: Any],
                           let air = (nxt["airdate"] as? String).map({ String($0.prefix(10)) }),
                           let ad = parseIsoDate(air), ad >= recentCutoff {
                            let sNum = nxt["season"] as? Int ?? 1
                            let eNum = nxt["number"] as? Int ?? 1
                            let rawT = (nxt["name"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                            let epT = (!rawT.isEmpty && StremioClient.needsFrenchTranslation(rawT)) ? await StremioClient.shared.translateToFrench(rawT) : rawT
                            let code = String(format: "S%02dE%02d", sNum, eNum)
                            let airTime = extractParisTimeFromIso(nxt["airstamp"] as? String)
                                ?? (nxt["airtime"] as? String)?.nilIfEmpty
                                ?? inferSeriesAirTimeFr(networkNames: [((obj["webChannel"] as? [String: Any])?["name"] as? String) ?? ((obj["network"] as? [String: Any])?["name"] as? String) ?? ""], originCountries: [], originalLanguage: nil)
                            await collector.add(
                                CalendarEntry(id: "tvm_\(baseId)_\(code)", kind: "episode", dateIso: air, airTime: airTime, title: ser.name, subtitle: epT.isEmpty ? code : "\(code) • \(epT)", episodeCode: code, overview: nil, poster: ser.poster, isFollowed: true, isRecommended: true, preview: ser),
                                cutoff: recentCutoff, maxF: maxFuture, kidsOnly: kidsMode
                            )
                        }
                    }
                }
            }

            // 2) Films annoncés / sorties cinéma en France
            group.addTask {
                if let key {
                    let urls = [
                        "https://api.themoviedb.org/3/movie/upcoming?api_key=\(key)&language=fr-FR&region=FR&page=1",
                        "https://api.themoviedb.org/3/movie/upcoming?api_key=\(key)&language=fr-FR&region=FR&page=2",
                        "https://api.themoviedb.org/3/discover/movie?api_key=\(key)&language=fr-FR&region=FR&primary_release_date.gte=\(todayIsoString())&sort_by=popularity.desc&page=1"
                    ]
                    for u in urls {
                        guard let txt = await StremioClient.shared.fetchRawString(u),
                              let d = txt.data(using: .utf8),
                              let root = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
                              let arr = root["results"] as? [[String: Any]] else { continue }
                        for o in arr {
                            guard let relRaw = o["release_date"] as? String, relRaw.count >= 10 else { continue }
                            let rel = String(relRaw.prefix(10))
                            guard let rd = parseIsoDate(rel), rd >= recentCutoff,
                                  let tid = o["id"] as? Int, tid > 0 else { continue }
                            let title = ((o["title"] as? String)?.nilIfEmpty ?? (o["original_title"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !title.isEmpty else { continue }
                            let poster = (o["poster_path"] as? String)?.nilIfEmpty.map { "https://image.tmdb.org/t/p/w500\($0)" }
                            let bg = (o["backdrop_path"] as? String)?.nilIfEmpty.map { "https://image.tmdb.org/t/p/w1280\($0)" }
                            let rawOv = (o["overview"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                            let ov = (!rawOv.isEmpty && StremioClient.needsFrenchTranslation(rawOv)) ? await StremioClient.shared.translateToFrench(rawOv) : rawOv
                            let idStr = "tmdb:\(tid)"
                            let isFol = followedIds.contains(idStr.lowercased()) || followedNames.contains(title.lowercased())
                            let gIds = (o["genre_ids"] as? [Int]) ?? []
                            let gNames = gIds.compactMap { StremioClient.tmdbGenreNameFr($0) }
                            let isRec = isFol || matchesUserTaste(genres: gNames, genreWeights: genreWeights)
                            let prev = MetaPreview(id: idStr, type: "movie", name: title, poster: poster, background: bg, description: ov.nilIfEmpty, releaseInfo: String(rel.prefix(4)), imdbRating: nil, genres: gNames.isEmpty ? nil : gNames)
                            await collector.add(
                                CalendarEntry(id: "mov_\(tid)", kind: "movie", dateIso: rel, airTime: nil, title: title, subtitle: "Sortie cinéma en France", episodeCode: nil, overview: ov.nilIfEmpty, poster: poster, isFollowed: isFol, isRecommended: isRec, preview: prev),
                                cutoff: recentCutoff, maxF: maxFuture, kidsOnly: kidsMode
                            )
                        }
                    }
                }

                // Secours 100 % gratuit TMDB Elfhosted FR (sans clé API)
                if await collector.movieCount() < 8 {
                    let yNow = Calendar.current.component(.year, from: Date())
                    let catUrls = [
                        "\(publicTmdbFr)/catalog/movie/tmdb.latest.json",
                        "\(publicTmdbFr)/catalog/movie/tmdb.year/genre=\(yNow).json",
                        "\(publicTmdbFr)/catalog/movie/tmdb.year/genre=\(yNow + 1).json"
                    ]
                    var cands: [(String, String?)] = []
                    var seenC = Set<String>()
                    for u in catUrls {
                        guard let txt = await StremioClient.shared.fetchRawString(u),
                              let d = txt.data(using: .utf8),
                              let root = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
                              let metas = root["metas"] as? [[String: Any]] else { continue }
                        for m in metas {
                            guard let id = m["id"] as? String, !id.isEmpty, id != "tmdb:no-content", seenC.insert(id).inserted else { continue }
                            cands.append((id, m["poster"] as? String))
                        }
                    }
                    await withTaskGroup(of: Void.self) { mg in
                        for (cid, fallbackPoster) in cands.prefix(20) {
                            mg.addTask {
                                let enc = cid.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? cid
                                guard let txt = await StremioClient.shared.fetchRawString("\(publicTmdbFr)/meta/movie/\(enc).json"),
                                      let d = txt.data(using: .utf8),
                                      let root = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
                                      let meta = root["meta"] as? [String: Any],
                                      let relRaw = meta["released"] as? String, relRaw.count >= 10 else { return }
                                let rel = String(relRaw.prefix(10))
                                guard let rd = parseIsoDate(rel), rd >= recentCutoff else { return }
                                let title = (meta["name"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                                guard !title.isEmpty else { return }
                                let poster = (meta["poster"] as? String)?.hasPrefix("http") == true ? (meta["poster"] as? String) : fallbackPoster
                                let bg = (meta["background"] as? String)?.hasPrefix("http") == true ? (meta["background"] as? String) : nil
                                let rawOv = (meta["description"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                                let ov = (!rawOv.isEmpty && StremioClient.needsFrenchTranslation(rawOv)) ? await StremioClient.shared.translateToFrench(rawOv) : rawOv
                                let imdb = (meta["imdb_id"] as? String)?.hasPrefix("tt") == true ? (meta["imdb_id"] as? String) : nil
                                let finalId = imdb ?? cid
                                let isFol = followedIds.contains(finalId.lowercased()) || followedIds.contains(cid.lowercased()) || followedNames.contains(title.lowercased())
                                let mGenres = meta["genres"] as? [String]
                                let isRec = isFol || matchesUserTaste(genres: mGenres, genreWeights: genreWeights)
                                let prev = MetaPreview(id: finalId, type: "movie", name: title, poster: poster, background: bg, description: ov.nilIfEmpty, releaseInfo: String(rel.prefix(4)), imdbRating: nil, genres: mGenres)
                                await collector.add(
                                    CalendarEntry(id: "emov_\(cid)", kind: "movie", dateIso: rel, airTime: nil, title: title, subtitle: "Sortie cinéma", episodeCode: nil, overview: ov.nilIfEmpty, poster: poster, isFollowed: isFol, isRecommended: isRec, preview: prev),
                                    cutoff: recentCutoff, maxF: maxFuture, kidsOnly: kidsMode
                                )
                            }
                        }
                    }
                }
            }

            // 3) Nouveautés séries avec épisodes à venir
            group.addTask {
                guard let txt = await StremioClient.shared.fetchRawString("\(publicTmdbFr)/catalog/series/tmdb.latest.json"),
                      let d = txt.data(using: .utf8),
                      let root = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
                      let metas = root["metas"] as? [[String: Any]] else { return }
                await withTaskGroup(of: Void.self) { sg in
                    for m in metas.prefix(10) {
                        guard let cid = m["id"] as? String, !cid.isEmpty, cid != "tmdb:no-content" else { continue }
                        let fbPoster = m["poster"] as? String
                        sg.addTask {
                            let enc = cid.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? cid
                            guard let mTxt = await StremioClient.shared.fetchRawString("\(publicTmdbFr)/meta/series/\(enc).json"),
                                  let md = mTxt.data(using: .utf8),
                                  let mRoot = try? JSONSerialization.jsonObject(with: md) as? [String: Any],
                                  let meta = mRoot["meta"] as? [String: Any],
                                  let videos = meta["videos"] as? [[String: Any]] else { return }
                            let sName = (meta["name"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !sName.isEmpty else { return }
                            let poster = (meta["poster"] as? String)?.hasPrefix("http") == true ? (meta["poster"] as? String) : fbPoster
                            let imdb = (meta["imdb_id"] as? String)?.hasPrefix("tt") == true ? (meta["imdb_id"] as? String) : nil
                            let finalId = imdb ?? cid
                            let isFol = followedIds.contains(finalId.lowercased()) || followedIds.contains(cid.lowercased()) || followedNames.contains(sName.lowercased())
                            var added = 0
                            for v in videos {
                                guard let relRaw = v["released"] as? String, relRaw.count >= 10 else { continue }
                                let rel = String(relRaw.prefix(10))
                                guard let rd = parseIsoDate(rel), rd >= today else { continue }
                                let sNum = v["season"] as? Int ?? 1
                                let eNum = v["episode"] as? Int ?? 1
                                if sNum <= 0 { continue }
                                let rawT = ((v["title"] as? String)?.nilIfEmpty ?? (v["name"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                                let epT = (!rawT.isEmpty && StremioClient.needsFrenchTranslation(rawT)) ? await StremioClient.shared.translateToFrench(rawT) : rawT
                                let code = String(format: "S%02dE%02d", sNum, eNum)
                                let sGenres = meta["genres"] as? [String]
                                let isRec = isFol || matchesUserTaste(genres: sGenres, genreWeights: genreWeights)
                                let airTime = extractParisTimeFromIso(relRaw) ?? inferSeriesAirTimeFr(networkNames: [(meta["country"] as? String) ?? ""], originCountries: [], originalLanguage: nil)
                                let prev = MetaPreview(id: finalId, type: "series", name: sName, poster: poster, background: meta["background"] as? String, description: meta["description"] as? String, releaseInfo: nil, imdbRating: nil, genres: sGenres)
                                await collector.add(
                                    CalendarEntry(id: "tep_\(cid)_\(code)_\(rel)", kind: "episode", dateIso: rel, airTime: airTime, title: sName, subtitle: epT.isEmpty ? code : "\(code) • \(epT)", episodeCode: code, overview: (v["overview"] as? String)?.nilIfEmpty, poster: poster, isFollowed: isFol, isRecommended: isRec, preview: prev),
                                    cutoff: recentCutoff, maxF: maxFuture, kidsOnly: kidsMode
                                )
                                added += 1
                                if added >= 2 { break }
                            }
                        }
                    }
                }
            }
        }

        let all = await collector.all()
        return all.sorted { a, b in
            let da = parseIsoDate(a.dateIso) ?? Date.distantFuture
            let db = parseIsoDate(b.dateIso) ?? Date.distantFuture
            let pastA = da < today
            let pastB = db < today
            if pastA != pastB { return !pastA }
            if da != db { return da < db }
            if a.isFollowed != b.isFollowed { return a.isFollowed }
            return a.title.localizedCaseInsensitiveCompare(b.title) == .orderedAscending
        }
    }

    private static func resolveTmdbTvId(baseId: String, apiKey: String) async -> Int? {
        if baseId.lowercased().hasPrefix("tmdb:") { return Int(baseId.dropFirst(5)) }
        guard baseId.hasPrefix("tt"),
              let txt = await StremioClient.shared.fetchRawString("https://api.themoviedb.org/3/find/\(baseId)?api_key=\(apiKey)&external_source=imdb_id&language=fr-FR"),
              let d = txt.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
              let arr = obj["tv_results"] as? [[String: Any]],
              let id = arr.first?["id"] as? Int, id > 0 else { return nil }
        return id
    }
}

private extension String {
    var nilIfEmpty: String? {
        let t = trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? nil : t
    }
}

struct CalendarView: View {
    @EnvironmentObject var appState: AppState
    @State private var filter: String = "all" // all | followed | episode | movie

    private var isTV: Bool {
        #if os(tvOS)
        return true
        #else
        return false
        #endif
    }

    private var allEntries: [CalendarEntry] { appState.calendarEntries }
    private var followedCount: Int { allEntries.filter(\.isFollowed).count }
    private var forYouCount: Int { allEntries.filter(\.isRecommended).count }
    private var epCount: Int { allEntries.filter { $0.kind == "episode" }.count }
    private var movCount: Int { allEntries.filter { $0.kind == "movie" }.count }

    private var visibleEntries: [CalendarEntry] {
        switch filter {
        case "followed": return allEntries.filter(\.isFollowed)
        case "foryou": return allEntries.filter(\.isRecommended)
        case "episode": return allEntries.filter { $0.kind == "episode" }
        case "movie": return allEntries.filter { $0.kind == "movie" }
        default: return allEntries
        }
    }

    private var groupedDates: [(String, [CalendarEntry])] {
        var order: [String] = []
        var map: [String: [CalendarEntry]] = [:]
        for e in visibleEntries {
            if map[e.dateIso] == nil { order.append(e.dateIso) }
            map[e.dateIso, default: []].append(e)
        }
        return order.map { ($0, map[$0] ?? []) }
    }

    var body: some View {
        #if os(tvOS)
        contentBody
        #else
        NavigationStack {
            contentBody
                .navigationTitle("Calendrier")
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        TopBarProfileButton(compact: true)
                    }
                }
        }
        #endif
    }

    private var contentBody: some View {
        ZStack {
            Color(red: 0.05, green: 0.05, blue: 0.07).ignoresSafeArea()

            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Calendrier des sorties")
                            .font(isTV ? .title2.weight(.black) : .title3.weight(.black))
                            .foregroundStyle(.white)
                        Text("Prochains épisodes de vos séries & sorties cinéma à venir")
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.68))
                    }
                    Spacer()
                    Button {
                        Task { await appState.refreshCalendar(force: true) }
                    } label: {
                        Label(appState.isLoadingCalendar ? "Mise à jour..." : "Actualiser", systemImage: "arrow.clockwise")
                            .font(.caption.bold())
                    }
                    #if os(tvOS)
                    .buttonStyle(PinceflixFocusPillButtonStyle(horizontalPadding: 14, verticalPadding: 8))
                    #else
                    .buttonStyle(.bordered)
                    .tint(.white.opacity(0.85))
                    #endif
                }
                .padding(.horizontal, isTV ? 42 : 16)
                .padding(.top, isTV ? 14 : 8)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        filterPill(id: "all", label: "Tout (\(allEntries.count))", icon: "calendar")
                        filterPill(id: "followed", label: "Mes suivis (\(followedCount))", icon: "star.fill")
                        filterPill(id: "foryou", label: "Pour vous (\(forYouCount))", icon: "sparkles")
                        filterPill(id: "episode", label: "Séries (\(epCount))", icon: "tv")
                        filterPill(id: "movie", label: "Films cinéma (\(movCount))", icon: "film")
                    }
                    .padding(.horizontal, isTV ? 42 : 16)
                    .padding(.vertical, 2)
                }

                if appState.isLoadingCalendar && allEntries.isEmpty {
                    Spacer()
                    VStack(spacing: 12) {
                        ProgressView().tint(.red)
                        Text("Chargement du calendrier des séries et sorties cinéma...")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    Spacer()
                } else if visibleEntries.isEmpty {
                    Spacer()
                    Text(
                        filter == "followed"
                        ? "Aucun prochain épisode ou film détecté pour vos séries/films suivis (historique & Ma liste)."
                        : (filter == "foryou"
                            ? "Aucune sortie personnalisée pour l'instant. Regardez, ajoutez à Ma liste ou aimez des titres pour affiner vos goûts."
                            : "Aucune sortie trouvée pour ce filtre.")
                    )
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 28)
                    .frame(maxWidth: .infinity)
                    Spacer()
                } else {
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 12) {
                            ForEach(groupedDates, id: \.0) { dateIso, items in
                                HStack(spacing: 10) {
                                    Text(CalendarService.formatFrenchDateHeader(dateIso))
                                        .font(isTV ? .headline.weight(.black) : .subheadline.weight(.black))
                                        .foregroundStyle(.white)
                                    let cd = CalendarService.countdownLabel(dateIso)
                                    if !cd.isEmpty {
                                        Text(cd)
                                            .font(.caption2.weight(.bold))
                                            .foregroundStyle(Color(red: 0.99, green: 0.65, blue: 0.65))
                                            .padding(.horizontal, 9)
                                            .padding(.vertical, 3)
                                            .background(Color(red: 0.90, green: 0.04, blue: 0.08).opacity(0.24))
                                            .clipShape(Capsule())
                                    }
                                }
                                .padding(.top, 8)

                                ForEach(items) { entry in
                                    NavigationLink(destination: DetailView(preview: entry.preview)) {
                                        calendarRowCard(entry)
                                    }
                                    #if os(tvOS)
                                    .buttonStyle(PinceflixFocusCardButtonStyle(cornerRadius: 16))
                                    #else
                                    .buttonStyle(.plain)
                                    #endif
                                    .contextMenu {
                                        Button {
                                            appState.toggleFavorite(entry.preview)
                                        } label: {
                                            Label(
                                                appState.isFavorite(entry.preview) ? "Retirer de Ma liste" : "+ Ajouter à Ma liste",
                                                systemImage: appState.isFavorite(entry.preview) ? "bookmark.slash" : "bookmark.fill"
                                            )
                                        }
                                    }
                                }
                            }
                        }
                        .padding(.horizontal, isTV ? 42 : 16)
                        .padding(.bottom, 36)
                    }
                }
            }
        }
        .task(id: appState.activeProfileId) {
            if appState.calendarEntries.isEmpty && !appState.isLoadingCalendar {
                await appState.refreshCalendar()
            }
        }
    }

    @ViewBuilder
    private func filterPill(id: String, label: String, icon: String) -> some View {
        Button { filter = id } label: {
            Label(label, systemImage: icon).font(.caption.bold())
        }
        .buttonStyle(PinceflixFocusPillButtonStyle(isSelected: filter == id, horizontalPadding: 14, verticalPadding: 8))
    }

    @ViewBuilder
    private func calendarRowCard(_ entry: CalendarEntry) -> some View {
        let badgeColor: Color = entry.isFollowed ? Color(red: 0.90, green: 0.04, blue: 0.08) : (entry.kind == "movie" ? .green : .blue)
        let badgeText: String = {
            if entry.isFollowed { return entry.kind == "episode" ? "★ MA SÉRIE" : "★ MON FILM" }
            return entry.kind == "movie" ? "🎬 CINÉMA" : "📺 SÉRIE"
        }()

        HStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 10)
                    .fill(Color(red: 0.14, green: 0.15, blue: 0.22))
                if let p = entry.poster, let url = URL(string: p) {
                    AsyncImage(url: url) { phase in
                        if case .success(let img) = phase {
                            img.resizable().scaledToFill()
                        } else {
                            Image(systemName: entry.kind == "movie" ? "film" : "tv").foregroundStyle(.white.opacity(0.45))
                        }
                    }
                } else {
                    Image(systemName: entry.kind == "movie" ? "film" : "tv").foregroundStyle(.white.opacity(0.45))
                }
            }
            .frame(width: isTV ? 68 : 54, height: isTV ? 98 : 78)
            .clipShape(RoundedRectangle(cornerRadius: 10))

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text(badgeText)
                        .font(.system(size: 10, weight: .black))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(badgeColor)
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                    Text(entry.title)
                        .font(isTV ? .headline.weight(.black) : .subheadline.weight(.black))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                }
                if let sub = entry.subtitle, !sub.isEmpty {
                    Text(sub)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color(red: 0.58, green: 0.77, blue: 0.99))
                        .lineLimit(1)
                }
                HStack(spacing: 6) {
                    Text(CalendarService.formatShortFrenchDate(entry.dateIso))
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.75))
                    if entry.kind == "episode", let t = entry.airTime, !t.isEmpty {
                        Text("🕒 \(t)")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(Color(red: 0.99, green: 0.88, blue: 0.48))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.yellow.opacity(0.16))
                            .clipShape(Capsule())
                    }
                    let cd = CalendarService.countdownLabel(entry.dateIso)
                    if !cd.isEmpty {
                        Text("• \(cd)")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(Color(red: 0.99, green: 0.65, blue: 0.65))
                    }
                }
                if let ov = entry.overview, !ov.isEmpty {
                    Text(ov)
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.72))
                        .lineLimit(2)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(isTV ? 14 : 10)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color(red: 0.08, green: 0.09, blue: 0.14))
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color.white.opacity(0.10), lineWidth: 1))
        )
    }
}
