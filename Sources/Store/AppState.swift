import Foundation
import SwiftUI

struct HomeRow: Identifiable {
    let id: String
    let title: String
    let type: String
    let items: [MetaPreview]
}

@MainActor
final class AppState: ObservableObject {
    @Published var profiles: [AddonProfile] = []
    @Published var activeProfileId: UUID?
    @Published var manifest: StremioManifest?
    @Published var homeHero: MetaPreview?
    @Published var homeRows: [HomeRow] = []
    @Published var isLoadingHome = false
    @Published var errorMessage: String?
    @Published var favorites: [MetaPreview] = []
    @Published var watchHistory: [WatchProgress] = []
    @Published var recentSearches: [String] = []

    @Published var playIntroOnLaunch: Bool = true
    @Published var introSoundMode: IntroSoundMode = .custom
    @Published var autoPlayFirstStream: Bool = true
    @Published var preferFrenchAudio: Bool = true
    @Published var autoReadSubtitles: Bool = true
    @Published var subtitleReadMode: SubtitleReadMode = .frenchSpeech
    @Published var subtitleSpeechRate: Float = 0.54
    @Published var subtitleFontScale: Double = 1.15
    @Published var showProfilePicker: Bool = true
    @Published var showIntroNow: Bool = true

    private let profilesKey = "notflix_apple_profiles_v1"
    private let activeKey = "notflix_apple_active_profile_v1"
    private let favsKey = "notflix_apple_favorites_v1"
    private let historyKey = "notflix_apple_history_v1"
    private let searchesKey = "notflix_apple_recent_searches_v1"
    private let introKey = "notflix_apple_play_intro_v1"
    private let introSoundKey = "notflix_apple_intro_sound_v1"
    private let autoPlayKey = "notflix_apple_auto_play_v1"
    private let preferFrAudioKey = "notflix_apple_prefer_fr_audio_v1"
    private let autoReadKey = "notflix_apple_auto_read_subs_v1"
    private let readModeKey = "notflix_apple_read_mode_v1"
    private let speechRateKey = "notflix_apple_speech_rate_v1"
    private let subScaleKey = "notflix_apple_sub_scale_v1"

    init() {
        loadSaved()
    }

    var activeProfile: AddonProfile? {
        profiles.first { $0.id == activeProfileId } ?? profiles.first
    }

    var activeBaseURL: String? {
        activeProfile.map { StremioClient.shared.baseURL(from: $0.manifestURL) }
    }

    var continueWatchingItems: [WatchProgress] {
        watchHistory
            .filter { $0.positionSeconds >= 15 && $0.progressFraction < 0.94 }
            .sorted { $0.updatedAt > $1.updatedAt }
    }

    func loadSaved() {
        if let data = UserDefaults.standard.data(forKey: profilesKey),
           let decoded = try? JSONDecoder().decode([AddonProfile].self, from: data) {
            profiles = decoded
        }
        if let idStr = UserDefaults.standard.string(forKey: activeKey),
           let uuid = UUID(uuidString: idStr) {
            activeProfileId = uuid
        } else {
            activeProfileId = profiles.first?.id
        }
        if let data = UserDefaults.standard.data(forKey: favsKey),
           let decoded = try? JSONDecoder().decode([MetaPreview].self, from: data) {
            favorites = decoded
        }
        if let data = UserDefaults.standard.data(forKey: historyKey),
           let decoded = try? JSONDecoder().decode([WatchProgress].self, from: data) {
            watchHistory = decoded
        }
        if let arr = UserDefaults.standard.stringArray(forKey: searchesKey) {
            recentSearches = arr
        }
        if UserDefaults.standard.object(forKey: introKey) != nil {
            playIntroOnLaunch = UserDefaults.standard.bool(forKey: introKey)
        }
        if let rawSound = UserDefaults.standard.string(forKey: introSoundKey),
           let sm = IntroSoundMode(rawValue: rawSound) {
            introSoundMode = sm
        }
        showIntroNow = playIntroOnLaunch
        if UserDefaults.standard.object(forKey: autoPlayKey) != nil {
            autoPlayFirstStream = UserDefaults.standard.bool(forKey: autoPlayKey)
        }
        if UserDefaults.standard.object(forKey: preferFrAudioKey) != nil {
            preferFrenchAudio = UserDefaults.standard.bool(forKey: preferFrAudioKey)
        }
        if UserDefaults.standard.object(forKey: autoReadKey) != nil {
            autoReadSubtitles = UserDefaults.standard.bool(forKey: autoReadKey)
        }
        if let rawMode = UserDefaults.standard.string(forKey: readModeKey),
           let mode = SubtitleReadMode(rawValue: rawMode) {
            subtitleReadMode = mode
        }
        let savedRate = UserDefaults.standard.float(forKey: speechRateKey)
        if savedRate > 0 {
            subtitleSpeechRate = savedRate
        }
        let savedScale = UserDefaults.standard.double(forKey: subScaleKey)
        if savedScale > 0 {
            subtitleFontScale = savedScale
        }
    }

    func saveAccessibilitySettings() {
        UserDefaults.standard.set(playIntroOnLaunch, forKey: introKey)
        UserDefaults.standard.set(introSoundMode.rawValue, forKey: introSoundKey)
        UserDefaults.standard.set(autoPlayFirstStream, forKey: autoPlayKey)
        UserDefaults.standard.set(preferFrenchAudio, forKey: preferFrAudioKey)
        UserDefaults.standard.set(autoReadSubtitles, forKey: autoReadKey)
        UserDefaults.standard.set(subtitleReadMode.rawValue, forKey: readModeKey)
        UserDefaults.standard.set(subtitleSpeechRate, forKey: speechRateKey)
        UserDefaults.standard.set(subtitleFontScale, forKey: subScaleKey)
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(profiles) {
            UserDefaults.standard.set(data, forKey: profilesKey)
        }
        if let id = activeProfileId {
            UserDefaults.standard.set(id.uuidString, forKey: activeKey)
        }
        if let data = try? JSONEncoder().encode(favorites) {
            UserDefaults.standard.set(data, forKey: favsKey)
        }
        if let data = try? JSONEncoder().encode(watchHistory) {
            UserDefaults.standard.set(data, forKey: historyKey)
        }
        UserDefaults.standard.set(recentSearches, forKey: searchesKey)
    }

    func saveProgress(item: MetaPreview, episodeId: String?, episodeTitle: String?, position: Double, duration: Double) {
        guard position >= 10, duration > 30 else { return }
        let entry = WatchProgress(
            item: item,
            episodeId: episodeId,
            episodeTitle: episodeTitle,
            positionSeconds: position,
            durationSeconds: duration,
            updatedAt: Date()
        )
        watchHistory.removeAll { $0.item.uniqueKey == item.uniqueKey }
        watchHistory.insert(entry, at: 0)
        if watchHistory.count > 25 {
            watchHistory = Array(watchHistory.prefix(25))
        }
        persist()
    }

    func savedPosition(for itemKey: String, episodeId: String?) -> Double {
        if let ep = episodeId,
           let match = watchHistory.first(where: { $0.episodeId == ep && $0.progressFraction < 0.94 }) {
            return match.positionSeconds
        }
        if let match = watchHistory.first(where: { $0.item.uniqueKey == itemKey && $0.episodeId == episodeId && $0.progressFraction < 0.94 }) {
            return match.positionSeconds
        }
        return 0
    }

    func clearWatchHistory() {
        watchHistory = []
        persist()
    }

    func addRecentSearch(_ term: String) {
        let clean = term.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        recentSearches.removeAll { $0.caseInsensitiveCompare(clean) == .orderedSame }
        recentSearches.insert(clean, at: 0)
        if recentSearches.count > 8 {
            recentSearches = Array(recentSearches.prefix(8))
        }
        persist()
    }

    func addProfile(name: String, manifestURL: String, colorHex: String = "#B91C1C", tmdbApiKey: String? = nil) async {
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanURL = manifestURL.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanKey = tmdbApiKey?.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanURL.isEmpty else { return }
        let profile = AddonProfile(
            name: cleanName.isEmpty ? "Profil AIOStreams" : cleanName,
            manifestURL: cleanURL,
            colorHex: colorHex,
            tmdbApiKey: (cleanKey?.isEmpty == false) ? cleanKey : nil
        )
        profiles.append(profile)
        activeProfileId = profile.id
        showProfilePicker = false
        persist()
        await refreshHome()
    }

    func updateProfile(_ profile: AddonProfile, name: String, manifestURL: String, colorHex: String, tmdbApiKey: String?) {
        guard let idx = profiles.firstIndex(where: { $0.id == profile.id }) else { return }
        profiles[idx].name = name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? profile.name : name.trimmingCharacters(in: .whitespacesAndNewlines)
        profiles[idx].manifestURL = manifestURL.trimmingCharacters(in: .whitespacesAndNewlines)
        profiles[idx].colorHex = colorHex
        let cleanKey = tmdbApiKey?.trimmingCharacters(in: .whitespacesAndNewlines)
        profiles[idx].tmdbApiKey = (cleanKey?.isEmpty == false) ? cleanKey : nil
        persist()
    }

    func selectProfile(_ profile: AddonProfile) async {
        activeProfileId = profile.id
        showProfilePicker = false
        persist()
        await refreshHome()
    }

    func deleteProfile(_ profile: AddonProfile) {
        profiles.removeAll { $0.id == profile.id }
        if activeProfileId == profile.id {
            activeProfileId = profiles.first?.id
        }
        persist()
    }

    func toggleFavorite(_ item: MetaPreview) {
        if let idx = favorites.firstIndex(where: { $0.uniqueKey == item.uniqueKey }) {
            favorites.remove(at: idx)
        } else {
            favorites.insert(item, at: 0)
        }
        persist()
    }

    func isFavorite(_ item: MetaPreview) -> Bool {
        favorites.contains { $0.uniqueKey == item.uniqueKey }
    }

    func refreshHome() async {
        guard let profile = activeProfile else {
            manifest = nil
            homeHero = nil
            homeRows = []
            return
        }
        isLoadingHome = true
        errorMessage = nil
        defer { isLoadingHome = false }

        do {
            let loadedManifest = try await StremioClient.shared.fetchManifest(manifestURL: profile.manifestURL)
            self.manifest = loadedManifest
            let base = StremioClient.shared.baseURL(from: profile.manifestURL)
            let visibleCatalogs = Array((loadedManifest.catalogs ?? [])
                .filter { $0.isHomeVisible && ($0.type == "movie" || $0.type == "series" || $0.type == "anime") }
                .prefix(18))

            // Chargement parallèle des catalogues (5x plus rapide) en conservant l'ordre exact
            let indexedRows: [(Int, HomeRow)] = await withTaskGroup(of: (Int, HomeRow?).self) { group in
                for (index, cat) in visibleCatalogs.enumerated() {
                    group.addTask {
                        if let metas = try? await StremioClient.shared.fetchCatalog(base: base, type: cat.type, catalogId: cat.id),
                           !metas.isEmpty {
                            let frTitle = StremioClient.translateCatalogTitle(cat.displayName, type: cat.type)
                            let row = HomeRow(id: cat.uniqueKey, title: frTitle, type: cat.type, items: Array(metas.prefix(25)))
                            return (index, row)
                        }
                        return (index, nil)
                    }
                }
                var collected: [(Int, HomeRow)] = []
                for await (idx, row) in group {
                    if let row { collected.append((idx, row)) }
                }
                return collected.sorted { $0.0 < $1.0 }
            }

            let rows = indexedRows.map(\.1)
            self.homeRows = rows

            if let firstItem = rows.first?.items.first {
                self.homeHero = firstItem
                // Enrichissement français du Hero en arrière-plan
                if let tmdbKey = profile.tmdbApiKey, !tmdbKey.isEmpty {
                    let metaStub = MetaDetail(
                        id: firstItem.id,
                        type: firstItem.type,
                        name: firstItem.name,
                        poster: firstItem.poster,
                        background: firstItem.background,
                        description: firstItem.description,
                        releaseInfo: firstItem.releaseInfo,
                        imdbRating: firstItem.imdbRating,
                        genres: firstItem.genres,
                        runtime: nil,
                        videos: nil
                    )
                    let enriched = await StremioClient.shared.enrichFrench(meta: metaStub, apiKey: tmdbKey)
                    self.homeHero = MetaPreview(
                        id: firstItem.id,
                        type: firstItem.type,
                        name: enriched.detail.name,
                        poster: enriched.detail.poster,
                        background: enriched.detail.background,
                        description: enriched.detail.description,
                        releaseInfo: enriched.detail.releaseInfo,
                        imdbRating: enriched.detail.imdbRating,
                        genres: enriched.detail.genres
                    )
                }
            } else {
                self.homeHero = nil
            }
        } catch {
            self.errorMessage = error.localizedDescription
        }
    }
}
