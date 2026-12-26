import Foundation

struct WatchProgress: Codable, Identifiable, Equatable {
    var id: String { episodeId ?? item.uniqueKey }
    let item: MetaPreview
    let episodeId: String?
    let episodeTitle: String?
    let positionSeconds: Double
    let durationSeconds: Double
    let updatedAt: Date
    var isUpNext: Bool? = nil

    var progressFraction: Double {
        if isUpNext == true { return 0.04 }
        guard durationSeconds > 1 else { return 0 }
        return min(max(positionSeconds / durationSeconds, 0), 1)
    }
}

struct AddonProfile: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var name: String
    var manifestURL: String
    var colorHex: String? = "#B91C1C"
    var tmdbApiKey: String? = nil
    var nuvioProfileIndex: Int? = nil
    var isTvMode: Bool? = nil
    var isKidsMode: Bool? = nil
    var extraManifestURLs: [String]? = nil
    var avatarImageBase64: String? = nil
    var avatarImageUrl: String? = nil
}

struct TvChannelItem: Codable, Identifiable, Hashable {
    let id: String
    let type: String
    let name: String
    let logo: String?
    let category: String
    let genres: [String]
    let channelNumber: Int
    let sourceBaseUrl: String

    var uniqueKey: String { "\(type):\(id)" }

    func toMetaPreview() -> MetaPreview {
        MetaPreview(
            id: id,
            type: type,
            name: name,
            poster: logo,
            background: logo,
            description: category,
            releaseInfo: nil,
            imdbRating: nil,
            genres: genres
        )
    }
}

struct StremioManifest: Codable {
    let id: String
    let name: String
    let version: String?
    let description: String?
    let catalogs: [CatalogDescriptor]?
}

struct CatalogDescriptor: Codable, Identifiable, Hashable {
    let type: String
    let id: String
    let name: String?
    let extra: [CatalogExtra]?

    var uniqueKey: String { "\(type)|\(id)" }
    var displayName: String { name ?? id }

    var isSearchable: Bool {
        guard let extra else { return false }
        let hasSearch = extra.contains { $0.name.lowercased() == "search" }
        let hasOtherRequired = extra.contains { ($0.isRequired ?? false) && $0.name.lowercased() != "search" }
        return hasSearch && !hasOtherRequired
    }

    var isHomeVisible: Bool {
        guard let extra else { return true }
        return !extra.contains { $0.isRequired ?? false }
    }

    var isTvCatalog: Bool {
        let t = type.lowercased()
        let n = "\(name ?? "") \(id)".lowercased()
        let tvTypes: Set<String> = ["tv", "channel", "channels", "live", "iptv", "radio", "events", "sports"]
        if tvTypes.contains(t) { return true }
        if t == "movie" || t == "series" || t == "anime" {
            let keywords = ["tv", "tnt", "chaîne", "chaine", "live", "direct", "iptv", "canal+", "bein", "rmc", "tf1"]
            return keywords.contains { n.contains($0) }
        }
        return true
    }
}

struct CatalogExtra: Codable, Hashable {
    let name: String
    let isRequired: Bool?
    let options: [String]?
}

struct CatalogResponse: Codable {
    let metas: [MetaPreview]?
}

struct MetaPreview: Codable, Identifiable, Hashable {
    let id: String
    let type: String
    let name: String
    let poster: String?
    let background: String?
    let description: String?
    let releaseInfo: String?
    let imdbRating: String?
    let genres: [String]?
    var logo: String? = nil

    var uniqueKey: String { "\(type):\(id)" }

    /// Détecte une fiche incomplète (titre brut type `tmdb:12345` / `tt12345` ou affiche absente)
    var needsMetadataRepair: Bool {
        let trimmedPoster = poster?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if trimmedPoster.isEmpty { return true }
        return Self.looksLikeRawID(name, id: id)
    }

    static func looksLikeRawID(_ title: String, id: String? = nil) -> Bool {
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.isEmpty { return true }
        if let id, !id.isEmpty, t.caseInsensitiveCompare(id) == .orderedSame { return true }
        let low = t.lowercased()
        if low.hasPrefix("tmdb:") || low.hasPrefix("imdb:") || low.hasPrefix("kitsu:") || low.hasPrefix("mal:") || low.hasPrefix("trakt:") {
            return true
        }
        if low.hasPrefix("tt"), low.count >= 6, low.dropFirst(2).allSatisfy(\.isNumber) {
            return true
        }
        if t.allSatisfy(\.isNumber) { return true }
        return false
    }
}

struct MetaResponse: Codable {
    let meta: MetaDetail?
}

struct MetaDetail: Codable, Identifiable {
    let id: String
    let type: String
    let name: String
    let poster: String?
    let background: String?
    let description: String?
    let releaseInfo: String?
    let imdbRating: String?
    let genres: [String]?
    let runtime: String?
    let videos: [VideoEpisode]?
    let imdb_id: String?
    let original_language: String?
    let country: String?
    let language: String?

    init(
        id: String,
        type: String,
        name: String,
        poster: String?,
        background: String?,
        description: String?,
        releaseInfo: String?,
        imdbRating: String?,
        genres: [String]?,
        runtime: String?,
        videos: [VideoEpisode]?,
        imdb_id: String? = nil,
        original_language: String? = nil,
        country: String? = nil,
        language: String? = nil
    ) {
        self.id = id
        self.type = type
        self.name = name
        self.poster = poster
        self.background = background
        self.description = description
        self.releaseInfo = releaseInfo
        self.imdbRating = imdbRating
        self.genres = genres
        self.runtime = runtime
        self.videos = videos
        self.imdb_id = imdb_id
        self.original_language = original_language
        self.country = country
        self.language = language
    }
}

struct VideoEpisode: Codable, Identifiable, Hashable {
    let id: String
    let title: String?
    let name: String?
    let season: Int?
    let episode: Int?
    let released: String?
    let overview: String?
    let thumbnail: String?

    var displayTitle: String {
        let epTitle = title ?? name ?? "Épisode \(episode ?? 0)"
        if let s = season, let e = episode {
            return String(format: "S%02dE%02d • %@", s, e, epTitle)
        }
        return epTitle
    }
}

struct StreamsResponse: Codable {
    let streams: [StremioStream]?
}

struct StremioStream: Codable, Identifiable {
    var id: String { (url ?? "") + (name ?? "") + (title ?? "") + (description ?? "") }
    let name: String?
    let title: String?
    let description: String?
    let url: String?

    var displayName: String {
        (name ?? "Flux").replacingOccurrences(of: "\n", with: " ")
    }

    var displayDetails: String {
        (description ?? title ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var playableURL: URL? {
        guard let url, let parsed = URL(string: url),
              let scheme = parsed.scheme?.lowercased(),
              scheme == "http" || scheme == "https" else {
            return nil
        }
        return parsed
    }
}

struct SubtitlesResponse: Codable {
    let subtitles: [StremioSubtitle]?
}

struct StremioSubtitle: Codable, Identifiable, Hashable {
    let id: String
    let url: String
    let lang: String?

    var isFrench: Bool {
        let l = (lang ?? "").lowercased()
        return l == "fre" || l == "fra" || l == "fr" || l.hasPrefix("fr-") || l.contains("french") || l.contains("fran")
    }

    var displayLabel: String {
        let l = (lang ?? "Inconnu").uppercased()
        return isFrench ? "Français (\(l))" : l
    }
}

struct CastMember: Identifiable, Hashable {
    let id: String
    let name: String
    let roleFr: String
    let character: String?
    let photoUrl: String?
    let tmdbPersonId: Int?
    let wikidataId: String?
}

struct PersonCredit: Identifiable, Hashable {
    var id: String { "\(preview.uniqueKey)_\(year ?? "")" }
    let preview: MetaPreview
    let roleFr: String?
    let year: String?
}

struct PersonProfile {
    let name: String
    let photoUrl: String?
    let professionFr: String?
    let birthInfoFr: String?
    let biographyFr: String?
    let filmography: [PersonCredit]
}

