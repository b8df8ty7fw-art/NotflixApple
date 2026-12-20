import Foundation
import SwiftUI
#if os(tvOS)
import TVServices
#endif

struct DeepLinkTarget: Identifiable {
    let id = UUID()
    let preview: MetaPreview
    let episodeId: String?
    let autoPlay: Bool
}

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
    @Published var heroSlides: [HeroSlide] = []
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
    @Published var subtitleReadMode: SubtitleReadMode = .voiceOver
    @Published var subtitleSpeechRate: Float = 0.54
    @Published var subtitleFontScale: Double = 1.15
    @Published var showProfilePicker: Bool = true
    @Published var showIntroNow: Bool = true
    @Published var pendingDeepLink: DeepLinkTarget?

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
    private let voMigratedV31Key = "notflix_apple_vo_migrated_v31"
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
        if !UserDefaults.standard.bool(forKey: voMigratedV31Key) {
            subtitleReadMode = .voiceOver
            UserDefaults.standard.set(SubtitleReadMode.voiceOver.rawValue, forKey: readModeKey)
            UserDefaults.standard.set(true, forKey: voMigratedV31Key)
        } else if let rawMode = UserDefaults.standard.string(forKey: readModeKey),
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
        syncTopShelfCache()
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
        syncTopShelfCache()
    }

    func handleDeepLink(_ url: URL) {
        guard url.scheme?.lowercased() == "pinceflix",
              let comps = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return }
        let items = comps.queryItems ?? []
        func val(_ name: String) -> String? { items.first(where: { $0.name == name })?.value }
        guard let id = val("id"), !id.isEmpty,
              let type = val("type"), !type.isEmpty else { return }

        let name = val("name") ?? "Contenu"
        let ep = val("ep")
        let bg = val("bg")
        let poster = val("poster")
        let autoPlay = (url.host?.lowercased() == "play")

        let existing = watchHistory.first(where: { $0.item.id == id && $0.item.type == type })?.item
            ?? heroSlides.first(where: { $0.item.id == id && $0.item.type == type })?.item
            ?? homeRows.flatMap(\.items).first(where: { $0.id == id && $0.type == type })

        let preview = existing ?? MetaPreview(
            id: id,
            type: type,
            name: name,
            poster: poster,
            background: bg,
            description: nil,
            releaseInfo: nil,
            imdbRating: nil,
            genres: nil
        )

        showIntroNow = false
        if activeProfile != nil {
            showProfilePicker = false
        }
        pendingDeepLink = DeepLinkTarget(preview: preview, episodeId: ep, autoPlay: autoPlay)
    }

    func syncTopShelfCache() {
        #if os(tvOS)
        struct TSEntry: Codable {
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
        struct TSPayload: Codable {
            let history: [TSEntry]
            let featured: [TSEntry]
        }

        let histEntries: [TSEntry] = continueWatchingItems.prefix(8).map { prog in
            let pct = Int((prog.progressFraction * 100).rounded())
            let epPart = prog.episodeTitle.map { " • \($0)" } ?? ""
            return TSEntry(
                id: prog.item.id,
                type: prog.item.type,
                name: prog.item.name,
                episodeId: prog.episodeId,
                episodeTitle: prog.episodeTitle,
                contextBadge: "Reprendre\(epPart) • \(pct) %",
                summary: prog.item.description,
                backdropURL: prog.item.background ?? prog.item.poster,
                posterURL: prog.item.poster,
                genre: prog.item.genres?.prefix(2).joined(separator: " • "),
                year: prog.item.releaseInfo,
                progressPercent: pct
            )
        }

        let featEntries: [TSEntry] = heroSlides.prefix(10).map { slide in
            TSEntry(
                id: slide.item.id,
                type: slide.item.type,
                name: slide.item.name,
                episodeId: nil,
                episodeTitle: nil,
                contextBadge: slide.badge,
                summary: slide.item.description,
                backdropURL: slide.item.background ?? slide.item.poster,
                posterURL: slide.item.poster,
                genre: slide.item.genres?.prefix(2).joined(separator: " • "),
                year: slide.item.releaseInfo,
                progressPercent: nil
            )
        }

        let payload = TSPayload(history: histEntries, featured: featEntries)
        guard let data = try? JSONEncoder().encode(payload) else { return }

        var groups = ["group.com.yanis.notflix.tvos"]
        if let custom = Bundle.main.object(forInfoDictionaryKey: "AppGroupIdentifier") as? String, !custom.isEmpty {
            groups.insert(custom, at: 0)
        }
        for grp in groups {
            if let dir = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: grp) {
                let file = dir.appendingPathComponent("topshelf_cache.json")
                try? data.write(to: file, options: .atomic)
                TVTopShelfContentProvider.topShelfContentDidChange()
                break
            }
        }
        #endif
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

            // Carrousel Hero évolutif : dernières sorties cinéma & plateformes streaming (TMDB) + fallback catalogues récents
            var slides = await StremioClient.shared.fetchHeroReleases(apiKey: profile.tmdbApiKey)
            if slides.count < 4 {
                var seen = Set(slides.map(\.id))
                let allItems = rows.flatMap(\.items)
                    .sorted { StremioClient.releaseYear(from: $0.releaseInfo) > StremioClient.releaseYear(from: $1.releaseInfo) }
                for item in allItems {
                    if slides.count >= 8 { break }
                    guard !seen.contains(item.uniqueKey) else { continue }
                    seen.insert(item.uniqueKey)
                    let yr = StremioClient.releaseYear(from: item.releaseInfo)
                    let badge = item.type == "series"
                        ? (yr >= 2025 ? "Série récente • Streaming" : "Série à la une")
                        : (yr >= 2025 ? "Sortie récente" : "Film à la une")
                    slides.append(HeroSlide(item: item, badge: badge))
                }
            }

            self.heroSlides = slides
            self.homeHero = slides.first?.item ?? rows.first?.items.first
            syncTopShelfCache()
        } catch {
            self.errorMessage = error.localizedDescription
        }
    }
}
