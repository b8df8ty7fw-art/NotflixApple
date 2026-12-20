import Foundation

enum StremioClientError: LocalizedError {
    case invalidURL
    case badResponse(Int)

    var errorDescription: String? {
        switch self {
        case .invalidURL: return "URL de manifeste invalide."
        case .badResponse(let code): return "Erreur serveur HTTP \(code)."
        }
    }
}

final class StremioClient {
    static let shared = StremioClient()
    private let session: URLSession

    private init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 20
        config.timeoutIntervalForResource = 30
        self.session = URLSession(configuration: config)
    }

    func baseURL(from manifestURL: String) -> String {
        let trimmed = manifestURL.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasSuffix("/manifest.json") {
            return String(trimmed.dropLast("/manifest.json".count))
        }
        if trimmed.hasSuffix("/") {
            return String(trimmed.dropLast())
        }
        return trimmed
    }

    private func fetch<T: Decodable>(_ urlString: String) async throws -> T {
        guard let url = URL(string: urlString) else { throw StremioClientError.invalidURL }
        let (data, response) = try await session.data(from: url)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw StremioClientError.badResponse(http.statusCode)
        }
        return try JSONDecoder().decode(T.self, from: data)
    }

    func fetchManifest(manifestURL: String) async throws -> StremioManifest {
        let trimmed = manifestURL.trimmingCharacters(in: .whitespacesAndNewlines)
        let full = trimmed.hasSuffix("/manifest.json") ? trimmed : "\(baseURL(from: trimmed))/manifest.json"
        return try await fetch(full)
    }

    func fetchCatalog(base: String, type: String, catalogId: String, search: String? = nil) async throws -> [MetaPreview] {
        let encodedId = catalogId.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? catalogId
        let url: String
        if let search, !search.isEmpty {
            let encodedQ = search.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? search
            url = "\(base)/catalog/\(type)/\(encodedId)/search=\(encodedQ).json"
        } else {
            url = "\(base)/catalog/\(type)/\(encodedId).json"
        }
        let resp: CatalogResponse = try await fetch(url)
        return resp.metas ?? []
    }

    func fetchMeta(base: String, type: String, id: String) async throws -> MetaDetail? {
        let encodedId = id.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? id
        let url = "\(base)/meta/\(type)/\(encodedId).json"
        let resp: MetaResponse = try await fetch(url)
        return resp.meta
    }

    func fetchStreams(base: String, type: String, id: String) async throws -> [StremioStream] {
        let encodedId = id.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? id
        let url = "\(base)/stream/\(type)/\(encodedId).json"
        let resp: StreamsResponse = try await fetch(url)
        return (resp.streams ?? []).filter { $0.playableURL != nil }
    }

    func fetchSubtitles(base: String, type: String, id: String) async throws -> [StremioSubtitle] {
        let encodedId = id.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? id
        let url = "\(base)/subtitles/\(type)/\(encodedId).json"
        var list = (try? await fetch(url) as SubtitlesResponse)?.subtitles ?? []

        // Complément automatique OpenSubtitles v3 public si aucun sous-titre FR trouvé via l'addon
        if !list.contains(where: \.isFrench), id.hasPrefix("tt") {
            let osURL = "https://opensubtitles-v3.strem.io/subtitles/\(type)/\(encodedId).json"
            if let osResp: SubtitlesResponse = try? await fetch(osURL),
               let osSubs = osResp.subtitles {
                let frOnly = osSubs.filter(\.isFrench)
                let existing = Set(list.map(\.url))
                list.append(contentsOf: frOnly.filter { !existing.contains($0.url) })
            }
        }

        return list.sorted { lhs, rhs in
            if lhs.isFrench != rhs.isFrench { return lhs.isFrench }
            return lhs.id < rhs.id
        }
    }

    private var cachedGatewayURL: String?

    func downloadSubtitleText(from urlString: String) async throws -> String {
        guard let url = URL(string: urlString) else { throw StremioClientError.invalidURL }
        let (data, response) = try await session.data(from: url)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw StremioClientError.badResponse(http.statusCode)
        }
        // Si le serveur distant renvoie un fichier compressé gzip (0x1f 0x8b), passer par /proxy/sub
        if data.count >= 2, data[data.startIndex] == 0x1F, data[data.index(after: data.startIndex)] == 0x8B,
           let gw = await fetchGatewayURL(),
           !urlString.hasPrefix(gw),
           var comps = URLComponents(string: "\(gw)/proxy/sub") {
            comps.queryItems = [URLQueryItem(name: "url", value: urlString)]
            if let proxyURL = comps.url,
               let (pData, pResp) = try? await session.data(from: proxyURL),
               let pHttp = pResp as? HTTPURLResponse, (200...299).contains(pHttp.statusCode),
               let pStr = String(data: pData, encoding: .utf8) {
                return pStr
            }
        }
        if let utf8 = String(data: data, encoding: .utf8) {
            return utf8
        }
        if let cp1252 = String(data: data, encoding: .windowsCP1252) {
            return cp1252
        }
        if let latin1 = String(data: data, encoding: .isoLatin1) {
            return latin1
        }
        return String(decoding: data, as: UTF8.self)
    }

    func fetchGatewayURL() async -> String? {
        if let cachedGatewayURL { return cachedGatewayURL }
        let defaultCloud = "https://pinceflix-hls.onrender.com"
        guard let url = URL(string: "https://b8df8ty7fw-art.github.io/NotflixApple/gateway.json?ts=\(Int(Date().timeIntervalSince1970))") else {
            cachedGatewayURL = defaultCloud
            return defaultCloud
        }
        if let resp: GatewayConfig = try? await fetch(url.absoluteString) {
            let clean = (resp.remuxUrl ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if clean.hasPrefix("https://") {
                let trimmed = clean.hasSuffix("/") ? String(clean.dropLast()) : clean
                cachedGatewayURL = trimmed
                return trimmed
            }
        }
        cachedGatewayURL = defaultCloud
        return defaultCloud
    }

    func extractEmbeddedSubtitlesViaGateway(streamURL: String) async -> [StremioSubtitle] {
        guard let gw = await fetchGatewayURL(),
              var comps = URLComponents(string: "\(gw)/sub/extract") else { return [] }
        comps.queryItems = [URLQueryItem(name: "url", value: streamURL)]
        guard let reqURL = comps.url else { return [] }

        // Jusqu'à 2 essais avec timeout 35s pour absorber un réveil à froid du serveur Cloud gratuit
        for attempt in 0..<2 {
            var req = URLRequest(url: reqURL)
            req.timeoutInterval = 35
            req.cachePolicy = .reloadIgnoringLocalCacheData
            if let (data, response) = try? await session.data(for: req),
               let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode),
               let resp = try? JSONDecoder().decode(SubExtractResponse.self, from: data),
               resp.ok == true,
               let tracks = resp.subtitleTracks, !tracks.isEmpty {
                return tracks.map { tr in
                    StremioSubtitle(
                        id: "mkv_\(tr.index)",
                        url: "\(gw)\(tr.url)",
                        lang: tr.label
                    )
                }
            }
            if attempt == 0 {
                try? await Task.sleep(nanoseconds: 2_000_000_000)
            }
        }
        return []
    }

    // MARK: - Enrichissement TMDB en français (fr-FR)
    func enrichFrench(meta: MetaDetail, apiKey: String?) async -> (detail: MetaDetail, streamId: String, tmdbId: Int?) {
        let translatedGenres = Self.translateGenres(meta.genres)
        let baseDetail = MetaDetail(
            id: meta.id,
            type: meta.type,
            name: meta.name,
            poster: meta.poster,
            background: meta.background,
            description: meta.description,
            releaseInfo: meta.releaseInfo,
            imdbRating: meta.imdbRating,
            genres: translatedGenres,
            runtime: meta.runtime,
            videos: meta.videos
        )

        guard let rawKey = apiKey?.trimmingCharacters(in: .whitespacesAndNewlines), !rawKey.isEmpty else {
            return (baseDetail, meta.id, nil)
        }

        let isMovie = meta.type == "movie"
        var tmdbId: Int?
        var imdbId: String? = meta.id.hasPrefix("tt") ? meta.id : nil

        do {
            if meta.id.hasPrefix("tmdb:") {
                tmdbId = Int(meta.id.dropFirst(5))
            } else if let imdb = imdbId {
                let findURL = "https://api.themoviedb.org/3/find/\(imdb)?api_key=\(rawKey)&external_source=imdb_id&language=fr-FR"
                let find: TMDBFindResponse = try await fetch(findURL)
                tmdbId = isMovie ? find.movie_results?.first?.id : find.tv_results?.first?.id
            }

            guard let resolvedTmdbId = tmdbId else { return (baseDetail, meta.id, nil) }
            let endpoint = isMovie ? "movie" : "tv"
            let detURL = "https://api.themoviedb.org/3/\(endpoint)/\(resolvedTmdbId)?api_key=\(rawKey)&language=fr-FR&append_to_response=external_ids"
            let det: TMDBDetailResponse = try await fetch(detURL)
            let resolvedImdb = imdbId ?? det.external_ids?.imdb_id ?? det.imdb_id

            let frDetail = MetaDetail(
                id: meta.id,
                type: meta.type,
                name: det.title ?? det.name ?? baseDetail.name,
                poster: det.poster_path.map { "https://image.tmdb.org/t/p/w500\($0)" } ?? baseDetail.poster,
                background: det.backdrop_path.map { "https://image.tmdb.org/t/p/w1280\($0)" } ?? baseDetail.background,
                description: (det.overview?.isEmpty == false ? det.overview : nil) ?? baseDetail.description,
                releaseInfo: String((det.release_date ?? det.first_air_date ?? "").prefix(4)).nilIfEmpty ?? baseDetail.releaseInfo,
                imdbRating: baseDetail.imdbRating,
                genres: (det.genres?.isEmpty == false ? det.genres?.map(\.name) : nil) ?? translatedGenres,
                runtime: baseDetail.runtime,
                videos: baseDetail.videos
            )
            return (frDetail, resolvedImdb ?? meta.id, resolvedTmdbId)
        } catch {
            return (baseDetail, meta.id, tmdbId)
        }
    }

    func fetchSeasonFrench(tmdbId: Int, season: Int, apiKey: String?) async -> [Int: TMDBFrenchEpisode] {
        guard let rawKey = apiKey?.trimmingCharacters(in: .whitespacesAndNewlines), !rawKey.isEmpty else {
            return [:]
        }
        let url = "https://api.themoviedb.org/3/tv/\(tmdbId)/season/\(season)?api_key=\(rawKey)&language=fr-FR"
        guard let resp: TMDBSeasonResponse = try? await fetch(url) else { return [:] }
        var map: [Int: TMDBFrenchEpisode] = [:]
        for ep in (resp.episodes ?? []) {
            if let num = ep.episode_number {
                map[num] = ep
            }
        }
        return map
    }

    // MARK: - Dernières sorties cinéma & plateformes streaming (Carrousel Hero)
    func fetchHeroReleases(apiKey: String?) async -> [HeroSlide] {
        guard let rawKey = apiKey?.trimmingCharacters(in: .whitespacesAndNewlines), !rawKey.isEmpty else {
            return []
        }
        async let trMov: TMDBListResponse? = try? fetch("https://api.themoviedb.org/3/trending/movie/week?api_key=\(rawKey)&language=fr-FR")
        async let nowMov: TMDBListResponse? = try? fetch("https://api.themoviedb.org/3/movie/now_playing?api_key=\(rawKey)&language=fr-FR&region=FR")
        async let trTv: TMDBListResponse? = try? fetch("https://api.themoviedb.org/3/trending/tv/week?api_key=\(rawKey)&language=fr-FR")
        async let airTv: TMDBListResponse? = try? fetch("https://api.themoviedb.org/3/tv/on_the_air?api_key=\(rawKey)&language=fr-FR")

        let a = (await trMov?.results ?? []).map { HeroSlide(item: $0.toMetaPreview(type: "movie"), badge: "Tendance • Streaming & Ciné") }
        let b = (await trTv?.results ?? []).map { HeroSlide(item: $0.toMetaPreview(type: "series"), badge: "Série tendance • Streaming") }
        let c = (await nowMov?.results ?? []).map { HeroSlide(item: $0.toMetaPreview(type: "movie"), badge: "Sortie cinéma") }
        let d = (await airTv?.results ?? []).map { HeroSlide(item: $0.toMetaPreview(type: "series"), badge: "Nouveauté • Plateformes") }

        var slides: [HeroSlide] = []
        var seen = Set<String>()
        func appendIfNew(_ s: HeroSlide) {
            guard s.item.poster != nil || s.item.background != nil else { return }
            guard !seen.contains(s.id) else { return }
            seen.insert(s.id)
            slides.append(s)
        }
        for i in 0..<4 {
            if i < a.count { appendIfNew(a[i]) }
            if i < b.count { appendIfNew(b[i]) }
            if i < c.count { appendIfNew(c[i]) }
            if i < d.count { appendIfNew(d[i]) }
            if slides.count >= 8 { break }
        }
        return Array(slides.prefix(8))
    }

    // MARK: - Découverte aléatoire mondiale hors bulle (« Au hasard » — Cinemeta + TMDB profond)
    func fetchRandomDiscovery(type: String, apiKey: String?) async -> [MetaPreview] {
        let genres = [
            "Action", "Adventure", "Animation", "Biography", "Comedy", "Crime",
            "Documentary", "Drama", "Family", "Fantasy", "History", "Horror",
            "Mystery", "Romance", "Sci-Fi", "Thriller", "War", "Western"
        ]
        let chosenGenre = genres.randomElement() ?? "Drama"
        let encodedGenre = chosenGenre.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? chosenGenre
        let skipGenre = Int.random(in: 0...13) * 20
        let skipRated = Int.random(in: 0...23) * 20

        let genreURL = "https://v3-cinemeta.strem.io/catalog/\(type)/top/genre=\(encodedGenre)&skip=\(skipGenre).json"
        let ratedURL = "https://v3-cinemeta.strem.io/catalog/\(type)/imdbRating/skip=\(skipRated).json"

        async let genreResp: CatalogResponse? = try? fetch(genreURL)
        async let ratedResp: CatalogResponse? = try? fetch(ratedURL)
        async let tmdbResp: [MetaPreview] = fetchRandomTMDB(type: type, apiKey: apiKey)

        var pool: [MetaPreview] = []
        if let metas = await genreResp?.metas {
            pool.append(contentsOf: metas.filter { $0.poster != nil || $0.background != nil })
        }
        if let metas = await ratedResp?.metas {
            pool.append(contentsOf: metas.filter { $0.poster != nil || $0.background != nil })
        }
        pool.append(contentsOf: await tmdbResp)
        return pool
    }

    func fetchRandomTMDB(type: String, apiKey: String?) async -> [MetaPreview] {
        guard let rawKey = apiKey?.trimmingCharacters(in: .whitespacesAndNewlines), !rawKey.isEmpty else {
            return []
        }
        let endpoint = type == "movie" ? "movie" : "tv"
        let genreIds = type == "movie"
            ? [28, 12, 16, 35, 80, 99, 18, 10751, 14, 36, 27, 10402, 9648, 10749, 878, 53, 10752, 37]
            : [10759, 16, 35, 80, 99, 18, 10751, 9648, 10765, 10768, 37]
        let gId = genreIds.randomElement() ?? 18
        let sorts = ["vote_average.desc", "vote_count.desc", "popularity.desc"]
        let sortBy = sorts.randomElement() ?? "vote_average.desc"
        let page = Int.random(in: 1...45)
        let minYear = Int.random(in: 1975...2020)
        let dateParam = type == "movie" ? "primary_release_date.gte=\(minYear)-01-01" : "first_air_date.gte=\(minYear)-01-01"
        let url = "https://api.themoviedb.org/3/discover/\(endpoint)?api_key=\(rawKey)&language=fr-FR&with_genres=\(gId)&sort_by=\(sortBy)&vote_count.gte=30&\(dateParam)&page=\(page)"
        guard let resp: TMDBListResponse = try? await fetch(url) else { return [] }
        return (resp.results ?? []).map { $0.toMetaPreview(type: type) }
    }

    static func releaseYear(from str: String?) -> Int {
        guard let str else { return 0 }
        let digits = str.prefix(4)
        if digits.count == 4, let y = Int(digits) { return y }
        return 0
    }

    static func translateCatalogTitle(_ raw: String, type: String) -> String {
        let lower = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let exact: [String: String] = [
            "popular": type == "series" ? "Séries populaires" : "Films populaires",
            "top": type == "series" ? "Séries les mieux notées" : "Films les mieux notés",
            "featured": type == "series" ? "Séries à la une" : "Films à la une",
            "trending": type == "series" ? "Séries tendances" : "Films tendances",
            "new": type == "series" ? "Nouvelles séries" : "Nouveaux films",
            "popular - movies": "Films populaires",
            "popular - series": "Séries populaires",
            "top - movies": "Films les mieux notés",
            "top - series": "Séries les mieux notées"
        ]
        if let hit = exact[lower] { return hit }
        var out = raw
        let replacements: [(String, String)] = [
            ("Popular", "Populaires"),
            ("Trending", "Tendances"),
            ("Featured", "À la une"),
            ("Top Rated", "Mieux notés"),
            ("Movies", "Films"),
            ("Movie", "Film"),
            ("Series", "Séries")
        ]
        for (en, fr) in replacements {
            out = out.replacingOccurrences(of: en, with: fr)
        }
        return out
    }

    static func translateGenres(_ genres: [String]?) -> [String]? {
        guard let genres else { return nil }
        let map: [String: String] = [
            "Adventure": "Aventure",
            "Action & Adventure": "Action & Aventure",
            "Biography": "Biographie",
            "Comedy": "Comédie",
            "Crime": "Policier",
            "Documentary": "Documentaire",
            "Drama": "Drame",
            "Family": "Familial",
            "Fantasy": "Fantastique",
            "History": "Histoire",
            "Horror": "Horreur",
            "Kids": "Enfants",
            "Music": "Musique",
            "Mystery": "Mystère",
            "News": "Actualités",
            "Reality": "Téléréalité",
            "Reality-TV": "Téléréalité",
            "Sci-Fi": "Science-Fiction",
            "Science Fiction": "Science-Fiction",
            "Sci-Fi & Fantasy": "Science-Fiction & Fantastique",
            "War": "Guerre",
            "War & Politics": "Guerre & Politique"
        ]
        return genres.map { map[$0] ?? $0 }
    }
}

private struct TMDBFindResponse: Codable {
    let movie_results: [TMDBHit]?
    let tv_results: [TMDBHit]?
}

private struct TMDBHit: Codable {
    let id: Int
}

private struct TMDBDetailResponse: Codable {
    let title: String?
    let name: String?
    let overview: String?
    let poster_path: String?
    let backdrop_path: String?
    let release_date: String?
    let first_air_date: String?
    let imdb_id: String?
    let genres: [TMDBGenre]?
    let external_ids: TMDBExternalIds?
}

private struct TMDBGenre: Codable {
    let name: String
}

struct TMDBFrenchEpisode: Codable {
    let episode_number: Int?
    let name: String?
    let overview: String?
    let still_path: String?
    let runtime: Int?

    var stillURL: String? {
        still_path.map { "https://image.tmdb.org/t/p/w500\($0)" }
    }
}

private struct TMDBSeasonResponse: Codable {
    let episodes: [TMDBFrenchEpisode]?
}

struct HeroSlide: Identifiable, Hashable {
    let item: MetaPreview
    let badge: String
    var id: String { item.uniqueKey }
}

private struct TMDBListResponse: Codable {
    let results: [TMDBListItem]?
}

private struct TMDBListItem: Codable {
    let id: Int
    let title: String?
    let name: String?
    let overview: String?
    let poster_path: String?
    let backdrop_path: String?
    let release_date: String?
    let first_air_date: String?
    let vote_average: Double?

    func toMetaPreview(type: String) -> MetaPreview {
        let year = String((release_date ?? first_air_date ?? "").prefix(4))
        let rating = vote_average.map { String(format: "%.1f", $0) }
        return MetaPreview(
            id: "tmdb:\(id)",
            type: type,
            name: title ?? name ?? "Sans titre",
            poster: poster_path.map { "https://image.tmdb.org/t/p/w500\($0)" },
            background: backdrop_path.map { "https://image.tmdb.org/t/p/w1280\($0)" },
            description: overview,
            releaseInfo: year.isEmpty ? nil : year,
            imdbRating: rating,
            genres: nil
        )
    }
}

private struct TMDBExternalIds: Codable {
    let imdb_id: String?
}

private struct GatewayConfig: Codable {
    let remuxUrl: String?
}

private struct SubExtractResponse: Codable {
    let ok: Bool?
    let subtitleTracks: [GatewaySubTrack]?
}

private struct GatewaySubTrack: Codable {
    let index: Int
    let lang: String
    let label: String
    let isFrench: Bool?
    let isForced: Bool?
    let url: String
}

private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}
