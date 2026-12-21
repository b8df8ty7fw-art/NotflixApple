import Foundation
import TVServices

private struct TopShelfEntry: Codable {
    let id: String
    let type: String
    let name: String
    let episodeId: String?
    let episodeTitle: String?
    let contextBadge: String
    let summary: String?
    let backdropURL: String?
    let posterURL: String?
    let genre: String?
    let year: String?
    let progressPercent: Int?
}

private struct TopShelfPayload: Codable {
    let profileName: String?
    let history: [TopShelfEntry]
    let featured: [TopShelfEntry]
}

private struct FallbackCatalogResponse: Decodable {
    let metas: [FallbackMeta]?
}

private struct FallbackMeta: Decodable {
    let id: String
    let type: String?
    let name: String
    let poster: String?
    let background: String?
    let description: String?
    let releaseInfo: String?
    let genres: [String]?
}

/// IMPORTANT : NE PAS mettre `@objc(TopShelfContentProvider)` ici !
/// Info.plist déclare `$(PRODUCT_MODULE_NAME).TopShelfContentProvider` (`TopShelf.TopShelfContentProvider`),
/// ce qui correspond au nom Swift natif de la classe (sans renommage `@objc` nu).
final class TopShelfContentProvider: TVTopShelfContentProvider {
    private let baseAppGroup = "group.com.yanis.notflix.tvos"
    private let cacheFileName = "topshelf_cache.json"
    private let defaultsPayloadKey = "pinceflix_topshelf_payload_v2"

    override func loadTopShelfContent() async -> (any TVTopShelfContent)? {
        let payload = loadCachedPayload()
        var entries: [TopShelfEntry] = []

        if let payload {
            // Priorité absolue à « Reprendre » du profil principal Yanis uniquement
            entries.append(contentsOf: payload.history.prefix(6))
            let seen = Set(entries.map { "\($0.type):\($0.id)" })
            for item in payload.featured where !seen.contains("\(item.type):\(item.id)") {
                entries.append(item)
                if entries.count >= 12 { break }
            }
        }

        // Si le cache ne contient pas encore d'éléments « À l'affiche » (1er lancement), charger en direct en français !
        if entries.count < 4 {
            let live = await fetchLiveFallbackFeatured()
            let seen = Set(entries.map { "\($0.type):\($0.id)" })
            for item in live where !seen.contains("\(item.type):\(item.id)") {
                entries.append(item)
                if entries.count >= 12 { break }
            }
        }

        let carouselItems: [TVTopShelfCarouselItem] = entries.compactMap { entry in
            makeCarouselItem(from: entry)
        }

        guard !carouselItems.isEmpty else { return nil }
        return TVTopShelfCarouselContent(style: .details, items: carouselItems)
    }

    private func loadCachedPayload() -> TopShelfPayload? {
        let groups = resolveCandidateAppGroups()

        // 1) Fichier JSON dans le conteneur App Group (prioritaire)
        for group in groups {
            if let dir = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group) {
                let fileURL = dir.appendingPathComponent(cacheFileName)
                if let data = try? Data(contentsOf: fileURL),
                   let decoded = try? JSONDecoder().decode(TopShelfPayload.self, from: data) {
                    return decoded
                }
            }
        }

        // 2) Repli UserDefaults(suiteName:) pour le même App Group signé
        for group in groups {
            if let ud = UserDefaults(suiteName: group),
               let data = ud.data(forKey: defaultsPayloadKey),
               let decoded = try? JSONDecoder().decode(TopShelfPayload.self, from: data) {
                return decoded
            }
        }
        return nil
    }

    /// Résout dynamiquement l'App Group réel signé par Xcode ou `atvloadly`/`plumesign` (avec suffixe TeamID).
    private func resolveCandidateAppGroups() -> [String] {
        var result: [String] = []
        func appendUnique(_ g: String?) {
            guard let clean = g?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !clean.isEmpty,
                  !result.contains(clean) else { return }
            result.append(clean)
        }

        // 1) Lire directement `com.apple.security.application-groups` depuis embedded.mobileprovision
        if let provURL = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
           let raw = try? Data(contentsOf: provURL),
           let start = raw.range(of: Data("<plist".utf8)),
           let end = raw.range(of: Data("</plist>".utf8), in: start.lowerBound..<raw.endIndex) {
            let plistData = raw[start.lowerBound..<end.upperBound]
            if let plist = try? PropertyListSerialization.propertyList(from: plistData, options: [], format: nil) as? [String: Any],
               let ents = plist["Entitlements"] as? [String: Any],
               let groups = ents["com.apple.security.application-groups"] as? [String] {
                for g in groups { appendUnique(g) }
            }
        }

        // 2) Dériver `group.<mainBundleId>` (ex. `com.yanis.notflix.tvos.8ZLDZAT9B7.TopShelf` -> `group.com.yanis.notflix.tvos.8ZLDZAT9B7`)
        if let bid = Bundle.main.bundleIdentifier {
            let mainBid = bid.hasSuffix(".TopShelf") ? String(bid.dropLast(".TopShelf".count)) : bid
            appendUnique("group.\(mainBid)")
        }

        // 3) Info.plist éventuel + App Group de base
        appendUnique(Bundle.main.object(forInfoDictionaryKey: "AppGroupIdentifier") as? String)
        appendUnique(baseAppGroup)
        return result
    }

    private func makeCarouselItem(from entry: TopShelfEntry) -> TVTopShelfCarouselItem? {
        let identifier = "\(entry.type):\(entry.id):\(entry.episodeId ?? "main")"
        let item = TVTopShelfCarouselItem(identifier: identifier)
        item.title = entry.name
        item.contextTitle = entry.contextBadge
        item.summary = entry.summary
        item.genre = entry.genre

        let imgStr = entry.backdropURL ?? entry.posterURL
        if let imgStr, let imgURL = URL(string: imgStr) {
            item.setImageURL(imgURL, for: .screenScale1x)
            item.setImageURL(imgURL, for: .screenScale2x)
        }

        // Clic sur « Regarder / Reprendre » -> lance directement sous le profil principal Yanis
        if let playURL = makeDeepLinkURL(action: "play", entry: entry) {
            item.playAction = TVTopShelfAction(url: playURL)
        }
        // Clic sur la fiche / « Infos » -> ouvre la fiche directement sous le profil principal Yanis
        if let openURL = makeDeepLinkURL(action: "open", entry: entry) {
            item.displayAction = TVTopShelfAction(url: openURL)
        }
        return item
    }

    private func makeDeepLinkURL(action: String, entry: TopShelfEntry) -> URL? {
        var comps = URLComponents()
        comps.scheme = "pinceflix"
        comps.host = action
        var query: [URLQueryItem] = [
            URLQueryItem(name: "type", value: entry.type),
            URLQueryItem(name: "id", value: entry.id),
            URLQueryItem(name: "name", value: entry.name),
            URLQueryItem(name: "profile", value: "primary")
        ]
        if let ep = entry.episodeId, !ep.isEmpty {
            query.append(URLQueryItem(name: "ep", value: ep))
        }
        if let bg = entry.backdropURL, !bg.isEmpty {
            query.append(URLQueryItem(name: "bg", value: bg))
        }
        if let poster = entry.posterURL, !poster.isEmpty {
            query.append(URLQueryItem(name: "poster", value: poster))
        }
        comps.queryItems = query
        return comps.url
    }

    private func fetchLiveFallbackFeatured() async -> [TopShelfEntry] {
        async let frMovies = fetchCatalog(
            urlStr: "https://tmdb.elfhosted.com/%7B%22language%22%3A%22fr-FR%22%7D/catalog/movie/tmdb.trending.json",
            type: "movie"
        )
        async let frSeries = fetchCatalog(
            urlStr: "https://tmdb.elfhosted.com/%7B%22language%22%3A%22fr-FR%22%7D/catalog/series/tmdb.trending.json",
            type: "series"
        )
        let (tm, ts) = await (frMovies, frSeries)
        var m = tm
        var s = ts
        if m.isEmpty { m = await fetchCatalog(urlStr: "https://v3-cinemeta.strem.io/catalog/movie/top.json", type: "movie") }
        if s.isEmpty { s = await fetchCatalog(urlStr: "https://v3-cinemeta.strem.io/catalog/series/top.json", type: "series") }

        var merged: [TopShelfEntry] = []
        for i in 0..<6 {
            if i < m.count { merged.append(m[i]) }
            if i < s.count { merged.append(s[i]) }
        }
        return merged
    }

    private func fetchCatalog(urlStr: String, type: String) async -> [TopShelfEntry] {
        guard let url = URL(string: urlStr) else { return [] }
        var req = URLRequest(url: url)
        req.timeoutInterval = 8
        guard let (data, _) = try? await URLSession.shared.data(for: req),
              let resp = try? JSONDecoder().decode(FallbackCatalogResponse.self, from: data),
              let metas = resp.metas else {
            return []
        }
        let badge = type == "series" ? "À l'affiche • Série" : "À l'affiche • Film"
        return metas.prefix(6).compactMap { m in
            guard (m.background ?? m.poster) != nil else { return nil }
            return TopShelfEntry(
                id: m.id,
                type: m.type ?? type,
                name: m.name,
                episodeId: nil,
                episodeTitle: nil,
                contextBadge: badge,
                summary: m.description,
                backdropURL: m.background ?? m.poster,
                posterURL: m.poster,
                genre: m.genres?.prefix(2).joined(separator: " • "),
                year: m.releaseInfo,
                progressPercent: nil
            )
        }
    }
}
