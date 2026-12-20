import Foundation

struct NuvioSession: Codable, Equatable {
    let email: String
    var accessToken: String
    var refreshToken: String
    var expiresAt: Date
}

struct NuvioRemoteProfile: Decodable {
    let id: String?
    let profileIndex: Int
    let name: String
    let avatarColorHex: String?
    let usesPrimaryAddons: Bool?

    enum CodingKeys: String, CodingKey {
        case id
        case profileIndex = "profile_index"
        case name
        case avatarColorHex = "avatar_color_hex"
        case usesPrimaryAddons = "uses_primary_addons"
    }
}

struct NuvioAddonRow: Decodable {
    let url: String
}

struct NuvioWatchProgressRecord: Codable {
    let contentId: String
    let contentType: String
    let videoId: String
    let season: Int?
    let episode: Int?
    let position: Int64
    let duration: Int64
    let lastWatched: Int64
    let progressKey: String

    enum CodingKeys: String, CodingKey {
        case contentId = "content_id"
        case contentType = "content_type"
        case videoId = "video_id"
        case season
        case episode
        case position
        case duration
        case lastWatched = "last_watched"
        case progressKey = "progress_key"
    }
}

struct NuvioLibraryItemRecord: Codable {
    let contentId: String
    let contentType: String
    let name: String
    let poster: String?
    let posterShape: String?
    let background: String?
    let description: String?
    let releaseInfo: String?
    let imdbRating: Double?
    let genres: [String]?
    let addonBaseUrl: String?
    let addedAt: Int64?

    enum CodingKeys: String, CodingKey {
        case contentId = "content_id"
        case contentType = "content_type"
        case name
        case poster
        case posterShape = "poster_shape"
        case background
        case description
        case releaseInfo = "release_info"
        case imdbRating = "imdb_rating"
        case genres
        case addonBaseUrl = "addon_base_url"
        case addedAt = "added_at"
    }
}

private struct SupabaseAuthResponse: Decodable {
    let accessToken: String
    let refreshToken: String
    let expiresIn: Int?
    let user: SupabaseUser?

    struct SupabaseUser: Decodable {
        let email: String?
    }

    enum CodingKeys: String, CodingKey {
        case accessToken = "access_token"
        case refreshToken = "refresh_token"
        case expiresIn = "expires_in"
        case user
    }
}

private struct SupabaseErrorResponse: Decodable {
    let errorDescription: String?
    let msg: String?
    let message: String?

    enum CodingKeys: String, CodingKey {
        case errorDescription = "error_description"
        case msg
        case message
    }
}

enum NuvioSyncError: LocalizedError {
    case notAuthenticated
    case authFailed(String)
    case networkFailed(String)

    var errorDescription: String? {
        switch self {
        case .notAuthenticated: return "Compte Nuvio non connecté."
        case .authFailed(let m): return m
        case .networkFailed(let m): return m
        }
    }
}

/// Synchronisation officielle avec le backend Supabase Nuvio (`https://api.nuvio.tv`) :
/// - Profils + Addons AIOStreams
/// - Historique « Reprendre la lecture » (bidirectionnel)
/// - Bibliothèque « Ma liste » (bidirectionnel)
final class NuvioSyncService {
    static let shared = NuvioSyncService()

    private let baseURL = "https://api.nuvio.tv"
    private let apiKey = "sb_publishable_1Clq8rlTVACkdcZuqr6_AD__xUUC_EN"
    private let sessionKey = "pinceflix_nuvio_session_v1"

    private let urlSession: URLSession = {
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 18
        cfg.timeoutIntervalForResource = 30
        return URLSession(configuration: cfg)
    }()

    private init() {}

    func loadSavedSession() -> NuvioSession? {
        guard let data = UserDefaults.standard.data(forKey: sessionKey) else { return nil }
        return try? JSONDecoder().decode(NuvioSession.self, from: data)
    }

    func saveSession(_ session: NuvioSession?) {
        if let session, let data = try? JSONEncoder().encode(session) {
            UserDefaults.standard.set(data, forKey: sessionKey)
        } else {
            UserDefaults.standard.removeObject(forKey: sessionKey)
        }
    }

    func signIn(email: String, password: String) async throws -> NuvioSession {
        let cleanEmail = email.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanEmail.isEmpty, !password.isEmpty else {
            throw NuvioSyncError.authFailed("E-mail et mot de passe requis.")
        }
        guard let url = URL(string: "\(baseURL)/auth/v1/token?grant_type=password") else {
            throw NuvioSyncError.networkFailed("URL invalide")
        }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue(apiKey, forHTTPHeaderField: "apikey")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONSerialization.data(withJSONObject: [
            "email": cleanEmail,
            "password": password
        ])

        let (data, resp) = try await urlSession.data(for: req)
        let status = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard (200...299).contains(status) else {
            let errObj = try? JSONDecoder().decode(SupabaseErrorResponse.self, from: data)
            let msg = errObj?.errorDescription ?? errObj?.msg ?? errObj?.message ?? "Identifiants Nuvio invalides (HTTP \(status))."
            throw NuvioSyncError.authFailed(msg)
        }

        let auth = try JSONDecoder().decode(SupabaseAuthResponse.self, from: data)
        let ttl = TimeInterval(max(60, (auth.expiresIn ?? 3600) - 60))
        let session = NuvioSession(
            email: auth.user?.email ?? cleanEmail,
            accessToken: auth.accessToken,
            refreshToken: auth.refreshToken,
            expiresAt: Date().addingTimeInterval(ttl)
        )
        saveSession(session)
        return session
    }

    func signOut() {
        saveSession(nil)
    }

    private func validAccessToken() async throws -> String {
        guard var sess = loadSavedSession() else {
            throw NuvioSyncError.notAuthenticated
        }
        if sess.expiresAt > Date().addingTimeInterval(30) {
            return sess.accessToken
        }
        guard let url = URL(string: "\(baseURL)/auth/v1/token?grant_type=refresh_token") else {
            throw NuvioSyncError.networkFailed("URL invalide")
        }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue(apiKey, forHTTPHeaderField: "apikey")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONSerialization.data(withJSONObject: [
            "refresh_token": sess.refreshToken
        ])

        let (data, resp) = try await urlSession.data(for: req)
        let status = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard (200...299).contains(status) else {
            saveSession(nil)
            throw NuvioSyncError.notAuthenticated
        }
        let refreshed = try JSONDecoder().decode(SupabaseAuthResponse.self, from: data)
        let ttl = TimeInterval(max(60, (refreshed.expiresIn ?? 3600) - 60))
        sess.accessToken = refreshed.accessToken
        sess.refreshToken = refreshed.refreshToken
        sess.expiresAt = Date().addingTimeInterval(ttl)
        saveSession(sess)
        return sess.accessToken
    }

    private func callRPC<T: Decodable>(_ name: String, params: [String: Any] = [:]) async throws -> T {
        let token = try await validAccessToken()
        guard let url = URL(string: "\(baseURL)/rest/v1/rpc/\(name)") else {
            throw NuvioSyncError.networkFailed("URL RPC invalide")
        }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue(apiKey, forHTTPHeaderField: "apikey")
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONSerialization.data(withJSONObject: params)

        let (data, resp) = try await urlSession.data(for: req)
        let status = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard (200...299).contains(status) else {
            throw NuvioSyncError.networkFailed("Erreur RPC \(name) (HTTP \(status))")
        }
        return try JSONDecoder().decode(T.self, from: data)
    }

    private func callRPCVoid(_ name: String, bodyData: Data) async throws {
        let token = try await validAccessToken()
        guard let url = URL(string: "\(baseURL)/rest/v1/rpc/\(name)") else {
            throw NuvioSyncError.networkFailed("URL RPC invalide")
        }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue(apiKey, forHTTPHeaderField: "apikey")
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = bodyData

        let (_, resp) = try await urlSession.data(for: req)
        let status = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard (200...299).contains(status) else {
            throw NuvioSyncError.networkFailed("Erreur push RPC \(name) (HTTP \(status))")
        }
    }

    func fetchAddons(forProfileIndex profileIndex: Int) async throws -> [String] {
        let token = try await validAccessToken()
        guard let url = URL(string: "\(baseURL)/rest/v1/addons?profile_id=eq.\(profileIndex)&order=sort_order.asc&select=url") else {
            return []
        }
        var req = URLRequest(url: url)
        req.httpMethod = "GET"
        req.setValue(apiKey, forHTTPHeaderField: "apikey")
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")

        let (data, resp) = try await urlSession.data(for: req)
        let status = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard (200...299).contains(status) else { return [] }
        let rows = (try? JSONDecoder().decode([NuvioAddonRow].self, from: data)) ?? []
        return rows.map { ensureManifestURL($0.url) }
    }

    func pullProfilesWithAddons() async throws -> [(profile: NuvioRemoteProfile, manifestURL: String)] {
        let remoteProfiles: [NuvioRemoteProfile] = try await callRPC("sync_pull_profiles")
        let sorted = remoteProfiles.sorted { $0.profileIndex < $1.profileIndex }
        var addonsByIdx: [Int: [String]] = [:]
        var result: [(NuvioRemoteProfile, String)] = []

        for rp in sorted {
            let effIdx = (rp.usesPrimaryAddons == true) ? 1 : rp.profileIndex
            let urls: [String]
            if let cached = addonsByIdx[effIdx] {
                urls = cached
            } else {
                let fetched = (try? await fetchAddons(forProfileIndex: effIdx)) ?? []
                addonsByIdx[effIdx] = fetched
                urls = fetched
            }
            // Priorité à AIOStreams si plusieurs addons sont installés dans le profil Nuvio
            let chosen = urls.first(where: { $0.lowercased().contains("aiostreams") })
                ?? urls.first(where: { !$0.lowercased().contains("cinemeta") })
                ?? urls.first
            if let chosen, !chosen.isEmpty {
                result.append((rp, chosen))
            }
        }
        return result
    }

    func pullWatchProgress(profileIndex: Int) async throws -> [NuvioWatchProgressRecord] {
        return try await callRPC("sync_pull_watch_progress", params: [
            "p_profile_id": profileIndex,
            "p_limit": 60
        ])
    }

    func pushWatchProgress(profileIndex: Int, progress: WatchProgress) async throws {
        let parsed = parseSeasonEpisode(from: progress.episodeId)
        let key: String
        if let s = parsed.season, let e = parsed.episode {
            key = "\(progress.item.id)_s\(s)e\(e)"
        } else {
            key = progress.item.id
        }
        let record = NuvioWatchProgressRecord(
            contentId: progress.item.id,
            contentType: progress.item.type,
            videoId: progress.episodeId ?? progress.item.id,
            season: parsed.season,
            episode: parsed.episode,
            position: Int64((progress.positionSeconds * 1000.0).rounded()),
            duration: Int64((progress.durationSeconds * 1000.0).rounded()),
            lastWatched: Int64((progress.updatedAt.timeIntervalSince1970 * 1000.0).rounded()),
            progressKey: key
        )
        struct PushPayload: Encodable {
            let p_profile_id: Int
            let p_entries: [NuvioWatchProgressRecord]
        }
        let body = try JSONEncoder().encode(PushPayload(p_profile_id: profileIndex, p_entries: [record]))
        try await callRPCVoid("sync_push_watch_progress", bodyData: body)
    }

    func pullLibrary(profileIndex: Int) async throws -> [NuvioLibraryItemRecord] {
        return try await callRPC("sync_pull_library", params: [
            "p_profile_id": profileIndex,
            "p_limit": 200,
            "p_offset": 0
        ])
    }

    func pushLibrary(profileIndex: Int, items: [MetaPreview]) async throws {
        guard !items.isEmpty else { return }
        let nowMs = Int64(Date().timeIntervalSince1970 * 1000.0)
        let mapped = items.map { item in
            NuvioLibraryItemRecord(
                contentId: item.id,
                contentType: item.type,
                name: item.name,
                poster: item.poster,
                posterShape: "POSTER",
                background: item.background,
                description: item.description,
                releaseInfo: item.releaseInfo,
                imdbRating: item.imdbRating.flatMap(Double.init),
                genres: item.genres ?? [],
                addonBaseUrl: nil,
                addedAt: nowMs
            )
        }
        struct PushLibPayload: Encodable {
            let p_profile_id: Int
            let p_items: [NuvioLibraryItemRecord]
        }
        let body = try JSONEncoder().encode(PushLibPayload(p_profile_id: profileIndex, p_items: mapped))
        try await callRPCVoid("sync_push_library", bodyData: body)
    }

    private func ensureManifestURL(_ raw: String) -> String {
        let t = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.hasSuffix("/manifest.json") { return t }
        return t.trimmingCharacters(in: CharacterSet(charactersIn: "/")) + "/manifest.json"
    }

    private func parseSeasonEpisode(from episodeId: String?) -> (season: Int?, episode: Int?) {
        guard let episodeId else { return (nil, nil) }
        let parts = episodeId.split(separator: ":")
        if parts.count >= 3, let s = Int(parts[parts.count - 2]), let e = Int(parts[parts.count - 1]) {
            return (s, e)
        }
        return (nil, nil)
    }
}
