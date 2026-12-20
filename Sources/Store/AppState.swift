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
    @Published var nuvioEmail: String? = nil
    @Published var isSyncingNuvio: Bool = false
    @Published var nuvioSyncStatus: String = ""
    @Published var nuvioQRSession: NuvioQRLoginSession? = nil
    @Published var nuvioQRStatus: String = ""
    private var nuvioQRPollTask: Task<Void, Never>?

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
        nuvioEmail = NuvioSyncService.shared.loadSavedSession()?.email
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

        if nuvioEmail != nil {
            let profIdx = activeProfile?.nuvioProfileIndex ?? 1
            Task {
                try? await NuvioSyncService.shared.pushWatchProgress(profileIndex: profIdx, progress: entry)
            }
        }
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
        if nuvioEmail != nil {
            await syncWithNuvio(pullProfiles: false)
        }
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
        if nuvioEmail != nil {
            let profIdx = activeProfile?.nuvioProfileIndex ?? 1
            let favSnapshot = favorites
            Task {
                try? await NuvioSyncService.shared.pushLibrary(profileIndex: profIdx, items: favSnapshot)
            }
        }
    }

    // MARK: - Synchronisation Compte Nuvio (Apple TV / iPhone / iPad / Mac / Web)
    func signInNuvio(email: String, password: String) async {
        isSyncingNuvio = true
        nuvioSyncStatus = "Connexion à Nuvio..."
        defer { isSyncingNuvio = false }
        do {
            let sess = try await NuvioSyncService.shared.signIn(email: email, password: password)
            nuvioEmail = sess.email
            nuvioSyncStatus = "Connecté ! Import des profils et de l'historique..."
            await syncWithNuvio(pullProfiles: true)
            if activeProfile != nil {
                showProfilePicker = false
                await refreshHome()
            }
        } catch {
            nuvioSyncStatus = "Erreur : \(error.localizedDescription)"
        }
    }

    func signOutNuvio() {
        cancelNuvioQRLogin()
        NuvioSyncService.shared.signOut()
        nuvioEmail = nil
        nuvioSyncStatus = "Déconnecté de Nuvio."
    }

    func cancelNuvioQRLogin() {
        nuvioQRPollTask?.cancel()
        nuvioQRPollTask = nil
        nuvioQRSession = nil
        nuvioQRStatus = ""
    }

    func startNuvioQRLogin() {
        cancelNuvioQRLogin()
        nuvioQRStatus = "Génération du QR code Nuvio..."
        #if os(tvOS)
        let devName = "Pinceflix Apple TV"
        #else
        let devName = "Pinceflix iOS/iPadOS"
        #endif

        nuvioQRPollTask = Task {
            do {
                let qr = try await NuvioSyncService.shared.startQRLogin(deviceName: devName)
                guard !Task.isCancelled else { return }
                nuvioQRSession = qr
                nuvioQRStatus = "Scannez le QR code avec votre téléphone ou allez sur \(qr.verificationURI) et entrez le code \(qr.userCode)."

                let intervalNs = UInt64(max(2, qr.pollIntervalSeconds)) * 1_000_000_000
                for _ in 0..<120 {
                    try? await Task.sleep(nanoseconds: intervalNs)
                    guard !Task.isCancelled else { return }
                    let st = (try? await NuvioSyncService.shared.pollQRLogin(qr: qr)) ?? "pending"
                    if st == "approved" {
                        nuvioQRStatus = "Autorisation reçue ! Connexion en cours..."
                        let sess = try await NuvioSyncService.shared.exchangeQRLogin(qr: qr)
                        guard !Task.isCancelled else { return }
                        nuvioEmail = sess.email
                        nuvioQRSession = nil
                        nuvioQRStatus = ""
                        nuvioSyncStatus = "Connecté par QR code (\(sess.email)) ! Import des profils..."
                        await syncWithNuvio(pullProfiles: true)
                        if activeProfile != nil {
                            showProfilePicker = false
                            await refreshHome()
                        }
                        return
                    } else if st == "expired" || st == "denied" || st == "cancelled" {
                        nuvioQRSession = nil
                        nuvioQRStatus = "Code expiré ou refusé. Générez un nouveau QR code."
                        return
                    }
                }
                nuvioQRSession = nil
                nuvioQRStatus = "Délai dépassé. Cliquez sur Générer un QR code pour réessayer."
            } catch {
                if !Task.isCancelled {
                    nuvioQRSession = nil
                    nuvioQRStatus = "Erreur QR code : \(error.localizedDescription)"
                }
            }
        }
    }

    func syncWithNuvio(pullProfiles: Bool = false) async {
        guard nuvioEmail != nil else { return }
        isSyncingNuvio = true
        defer { isSyncingNuvio = false }

        do {
            if pullProfiles {
                let imported = try await NuvioSyncService.shared.pullProfilesWithAddons()
                if !imported.isEmpty {
                    let palette = ["#B91C1C", "#1D4ED8", "#15803D", "#B45309", "#7E22CE", "#334155"]
                    let previouslyMissingPrimary = !profiles.contains(where: { $0.nuvioProfileIndex == 1 })

                    for (rp, manifestURL) in imported {
                        let cleanName = rp.name.trimmingCharacters(in: .whitespacesAndNewlines)
                        let displayName = cleanName.isEmpty
                            ? (rp.profileIndex == 1 ? "Profil principal" : "Profil \(rp.profileIndex)")
                            : cleanName
                        let fallbackColor = palette[max(0, rp.profileIndex - 1) % palette.count]
                        let colorHex = (rp.avatarColorHex?.isEmpty == false) ? rp.avatarColorHex! : fallbackColor

                        // 1) Correspondance stricte par index Nuvio (#1, #2, #3...) :
                        // ne jamais écraser un autre profil Nuvio même s'ils partagent la même URL AIOStreams !
                        if let idx = profiles.firstIndex(where: { $0.nuvioProfileIndex == rp.profileIndex }) {
                            profiles[idx].name = displayName
                            profiles[idx].manifestURL = manifestURL
                            if let c = rp.avatarColorHex, !c.isEmpty { profiles[idx].colorHex = c }
                        }
                        // 2) Rattachement d'un ancien profil local sans index Nuvio ayant exactement le même nom
                        else if !cleanName.isEmpty,
                                let idx = profiles.firstIndex(where: {
                                    $0.nuvioProfileIndex == nil && $0.name.caseInsensitiveCompare(cleanName) == .orderedSame
                                }) {
                            profiles[idx].name = displayName
                            profiles[idx].manifestURL = manifestURL
                            if let c = rp.avatarColorHex, !c.isEmpty { profiles[idx].colorHex = c }
                            profiles[idx].nuvioProfileIndex = rp.profileIndex
                        }
                        // 3) Création d'un profil Nuvio distinct (ex. restauration du profil #1 en tête)
                        else {
                            profiles.append(AddonProfile(
                                name: displayName,
                                manifestURL: manifestURL,
                                colorHex: colorHex,
                                tmdbApiKey: nil,
                                nuvioProfileIndex: rp.profileIndex
                            ))
                        }
                    }

                    // Toujours ordonner les profils Nuvio par index croissant (#1 en premier, puis #2, #3...)
                    profiles.sort { ($0.nuvioProfileIndex ?? 999) < ($1.nuvioProfileIndex ?? 999) }

                    if activeProfileId == nil
                        || !profiles.contains(where: { $0.id == activeProfileId })
                        || previouslyMissingPrimary {
                        activeProfileId = profiles.first(where: { $0.nuvioProfileIndex == 1 })?.id ?? profiles.first?.id
                    }
                    persist()
                }
            }

            let profIdx = activeProfile?.nuvioProfileIndex ?? 1

            // 1) Synchronisation « Ma liste » (Library)
            if let remoteLib = try? await NuvioSyncService.shared.pullLibrary(profileIndex: profIdx), !remoteLib.isEmpty {
                var byKey: [String: MetaPreview] = Dictionary(uniqueKeysWithValues: favorites.map { ($0.uniqueKey, $0) })
                for item in remoteLib {
                    let preview = MetaPreview(
                        id: item.contentId,
                        type: item.contentType,
                        name: item.name.isEmpty ? item.contentId : item.name,
                        poster: item.poster,
                        background: item.background,
                        description: item.description,
                        releaseInfo: item.releaseInfo,
                        imdbRating: item.imdbRating.map { String(format: "%.1f", $0) },
                        genres: item.genres
                    )
                    if byKey[preview.uniqueKey] == nil {
                        byKey[preview.uniqueKey] = preview
                        favorites.append(preview)
                    }
                }
            }

            // 2) Synchronisation « Reprendre la lecture » (WatchProgress)
            if let remoteProgress = try? await NuvioSyncService.shared.pullWatchProgress(profileIndex: profIdx) {
                let localMap = Dictionary(uniqueKeysWithValues: watchHistory.map { ($0.item.uniqueKey, $0) })
                let catalogPool = homeRows.flatMap(\.items) + heroSlides.map(\.item) + favorites
                let catalogByKey = Dictionary(catalogPool.map { ($0.uniqueKey, $0) }, uniquingKeysWith: { first, _ in first })

                var merged: [String: WatchProgress] = localMap
                for rec in remoteProgress {
                    let posSec = Double(rec.position) / 1000.0
                    let durSec = Double(rec.duration) / 1000.0
                    guard posSec >= 10, durSec > 30 else { continue }
                    let frac = posSec / durSec
                    guard frac < 0.94 else { continue }

                    let key = "\(rec.contentType):\(rec.contentId)"
                    let remoteDate = Date(timeIntervalSince1970: Double(rec.lastWatched) / 1000.0)
                    if let existing = merged[key], existing.updatedAt >= remoteDate {
                        continue
                    }

                    let epId: String?
                    let epTitle: String?
                    if rec.contentType == "series" || rec.season != nil || rec.episode != nil {
                        if let s = rec.season, let e = rec.episode {
                            epId = rec.videoId.contains(":") ? rec.videoId : "\(rec.contentId):\(s):\(e)"
                            epTitle = String(format: "S%02dE%02d", s, e)
                        } else {
                            epId = rec.videoId
                            epTitle = nil
                        }
                    } else {
                        epId = nil
                        epTitle = nil
                    }

                    var preview = localMap[key]?.item ?? catalogByKey[key]
                    if preview == nil, let base = activeBaseURL,
                       let meta = try? await StremioClient.shared.fetchMeta(base: base, type: rec.contentType, id: rec.contentId) {
                        preview = MetaPreview(
                            id: meta.id,
                            type: meta.type,
                            name: meta.name,
                            poster: meta.poster,
                            background: meta.background,
                            description: meta.description,
                            releaseInfo: meta.releaseInfo,
                            imdbRating: meta.imdbRating,
                            genres: meta.genres
                        )
                    }
                    let finalPreview = preview ?? MetaPreview(
                        id: rec.contentId,
                        type: rec.contentType,
                        name: rec.contentId,
                        poster: nil,
                        background: nil,
                        description: nil,
                        releaseInfo: nil,
                        imdbRating: nil,
                        genres: nil
                    )

                    merged[key] = WatchProgress(
                        item: finalPreview,
                        episodeId: epId,
                        episodeTitle: epTitle,
                        positionSeconds: posSec,
                        durationSeconds: durSec,
                        updatedAt: remoteDate
                    )
                }

                watchHistory = Array(merged.values.sorted { $0.updatedAt > $1.updatedAt }.prefix(25))
            }

            persist()
            syncTopShelfCache()
            let fmt = DateFormatter()
            fmt.timeStyle = .short
            nuvioSyncStatus = "Synchronisé avec Nuvio (\(profiles.count) profil(s) • \(fmt.string(from: Date())))"
        } catch {
            nuvioSyncStatus = "Synchro Nuvio : \(error.localizedDescription)"
        }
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
            if nuvioEmail != nil {
                Task { await syncWithNuvio(pullProfiles: false) }
            }
        } catch {
            self.errorMessage = error.localizedDescription
        }
    }
}
