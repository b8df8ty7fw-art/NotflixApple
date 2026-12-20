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

@objc(TopShelfContentProvider)
final class TopShelfContentProvider: TVTopShelfContentProvider {
    private let baseAppGroup = "group.com.yanis.notflix.tvos"

    override func loadTopShelfContent() async -> (any TVTopShelfContent)? {
        let payload = loadCachedPayload()
        var entries: [TopShelfEntry] = []

        if let payload {
            // Priorité absolue à l'historique « Reprendre la lecture » lorsqu'il est disponible
            entries.append(contentsOf: payload.history.prefix(6))
            let seen = Set(entries.map { "\($0.type):\($0.id)" })
            for item in payload.featured where !seen.contains("\(item.type):\(item.id)") {
                entries.append(item)
                if entries.count >= 12 { break }
            }
        }

        // Si aucun cache n'a encore été écrit (premier démarrage), charge dynamiquement les tendances films/séries
        if entries.isEmpty {
            entries = await fetchLiveFallbackFeatured()
        }

        let carouselItems: [TVTopShelfCarouselItem] = entries.compactMap { entry in
            makeCarouselItem(from: entry)
        }

        guard !carouselItems.isEmpty else { return nil }
        return TVTopShelfCarouselContent(style: .details, items: carouselItems)
    }

    private func loadCachedPayload() -> TopShelfPayload? {
        guard let url = sharedCacheURL(),
              let data = try? Data(contentsOf: url) else {
            return nil
        }
        return try? JSONDecoder().decode(TopShelfPayload.self, from: data)
    }

    private func sharedCacheURL() -> URL? {
        var candidates: [String] = [baseAppGroup]
        if let custom = Bundle.main.object(forInfoDictionaryKey: "AppGroupIdentifier") as? String, !custom.isEmpty {
            candidates.insert(custom, at: 0)
        }
        for group in candidates {
            if let dir = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group) {
                return dir.appendingPathComponent("topshelf_cache.json")
            }
        }
        return nil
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

        if let playURL = makeDeepLinkURL(action: "play", entry: entry) {
            item.playAction = TVTopShelfAction(url: playURL)
        }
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
            URLQueryItem(name: "name", value: entry.name)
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
        async let movies = fetchCinemeta(type: "movie")
        async let series = fetchCinemeta(type: "series")
        let (m, s) = await (movies, series)
        var merged: [TopShelfEntry] = []
        for i in 0..<5 {
            if i < m.count { merged.append(m[i]) }
            if i < s.count { merged.append(s[i]) }
        }
        return merged
    }

    private func fetchCinemeta(type: String) async -> [TopShelfEntry] {
        guard let url = URL(string: "https://v3-cinemeta.strem.io/catalog/\(type)/top.json") else { return [] }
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
