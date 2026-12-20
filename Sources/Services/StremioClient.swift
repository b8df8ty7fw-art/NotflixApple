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
        let resp: SubtitlesResponse = try await fetch(url)
        let list = resp.subtitles ?? []
        return list.sorted { lhs, rhs in
            if lhs.isFrench != rhs.isFrench { return lhs.isFrench }
            return lhs.id < rhs.id
        }
    }

    func downloadSubtitleText(from urlString: String) async throws -> String {
        guard let url = URL(string: urlString) else { throw StremioClientError.invalidURL }
        let (data, response) = try await session.data(from: url)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw StremioClientError.badResponse(http.statusCode)
        }
        if let utf8 = String(data: data, encoding: .utf8) {
            return utf8
        }
        if let latin1 = String(data: data, encoding: .isoLatin1) {
            return latin1
        }
        return String(decoding: data, as: UTF8.self)
    }
}
