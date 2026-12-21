import SwiftUI

struct FavoritesView: View {
    @EnvironmentObject var appState: AppState

    private var columns: [GridItem] {
        #if os(tvOS)
        return [GridItem(.adaptive(minimum: 220), spacing: 30)]
        #else
        return [GridItem(.adaptive(minimum: 124), spacing: 14)]
        #endif
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Color(red: 0.05, green: 0.05, blue: 0.07).ignoresSafeArea()

                if appState.favorites.isEmpty {
                    Text("Votre liste est vide.")
                        .foregroundStyle(.secondary)
                } else {
                    ScrollView {
                        LazyVGrid(columns: columns, spacing: 20) {
                            ForEach(appState.favorites, id: \.uniqueKey) { item in
                                NavigationLink(destination: DetailView(preview: item)) {
                                    PosterCardView(item: item)
                                }
                                #if os(tvOS)
                                .buttonStyle(.card)
                                #else
                                .buttonStyle(.plain)
                                #endif
                            }
                        }
                        .padding()
                    }
                }
            }
            .navigationTitle("Ma liste")
        }
    }
}

struct SettingsView: View {
    @EnvironmentObject var appState: AppState
    @StateObject private var updateService = UpdateService()
    @StateObject private var voiceTester = SubtitleVoiceController()
    @Environment(\.openURL) private var openURL
    @State private var newName = ""
    @State private var newURL = ""
    @State private var nuvioEmailInput = ""
    @State private var nuvioPasswordInput = ""
    @State private var tmdbKeyInput = ""
    @State private var traktIdInput = ""
    @State private var traktSecretInput = ""
    @State private var simklIdInput = ""

    var body: some View {
        #if os(tvOS)
        settingsForm
        #else
        NavigationStack {
            settingsForm
                .navigationTitle("Mon Pinceflix")
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        TopBarProfileButton(compact: true)
                    }
                }
        }
        #endif
    }

    private var settingsForm: some View {
        Form {
                Section("Synchronisation Compte Nuvio (Apple TV / iPhone / iPad / Mac / Web)") {
                    if let email = appState.nuvioEmail {
                        HStack {
                            Label(email, systemImage: "checkmark.icloud.fill")
                                .foregroundStyle(.green)
                            Spacer()
                            if appState.isSyncingNuvio {
                                ProgressView()
                            }
                        }
                        if !appState.nuvioSyncStatus.isEmpty {
                            Text(appState.nuvioSyncStatus)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Button("Synchroniser profils, historique et liste maintenant") {
                            Task { await appState.syncWithNuvio(pullProfiles: true) }
                        }
                        .disabled(appState.isSyncingNuvio)

                        Button("Déconnecter le compte Nuvio", role: .destructive) {
                            appState.signOutNuvio()
                        }
                    } else {
                        Text("Scannez le QR code avec votre téléphone (recommandé) ou connectez-vous par e-mail Nuvio pour retrouver automatiquement tous vos profils, addons AIOStreams et « Reprendre la lecture » sur tous vos appareils.")
                            .font(.caption)
                            .foregroundStyle(.secondary)

                        if let qr = appState.nuvioQRSession {
                            VStack(spacing: 12) {
                                if let uiImg = NuvioQRCodeGenerator.image(for: qr.verificationURIComplete) {
                                    Image(uiImage: uiImg)
                                        .interpolation(.none)
                                        .resizable()
                                        .scaledToFit()
                                        .frame(width: 200, height: 200)
                                        .padding(12)
                                        .background(Color.white)
                                        .clipShape(RoundedRectangle(cornerRadius: 14))
                                        .accessibilityLabel("QR code Nuvio. Ouvrez \(qr.verificationURI) avec le code \(qr.userCode)")
                                }
                                Text(qr.userCode)
                                    .font(.system(size: 30, weight: .black, design: .monospaced))
                                    .kerning(4)
                                Text("Scannez avec votre téléphone ou ouvrez \(qr.verificationURI)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .multilineTextAlignment(.center)
                                HStack(spacing: 8) {
                                    ProgressView()
                                    Text("En attente de validation sur Nuvio...")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)

                            Button("Générer un nouveau QR Code") {
                                appState.startNuvioQRLogin()
                            }
                            Button("Annuler le QR Code", role: .destructive) {
                                appState.cancelNuvioQRLogin()
                            }
                        } else {
                            if !appState.nuvioQRStatus.isEmpty {
                                Text(appState.nuvioQRStatus)
                                    .font(.caption)
                                    .foregroundStyle(.orange)
                            }
                            Button {
                                appState.startNuvioQRLogin()
                            } label: {
                                Label("Se connecter par QR Code (téléphone)", systemImage: "qrcode")
                            }
                        }

                        TextField("Ou e-mail du compte Nuvio", text: $nuvioEmailInput)
                            #if os(iOS)
                            .keyboardType(.emailAddress)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            #endif
                        SecureField("Mot de passe Nuvio", text: $nuvioPasswordInput)
                        if !appState.nuvioSyncStatus.isEmpty {
                            Text(appState.nuvioSyncStatus)
                                .font(.caption)
                                .foregroundStyle(.orange)
                        }
                        Button(appState.isSyncingNuvio ? "Connexion..." : "Se connecter par e-mail") {
                            let e = nuvioEmailInput
                            let p = nuvioPasswordInput
                            nuvioPasswordInput = ""
                            Task { await appState.signInNuvio(email: e, password: p) }
                        }
                        .disabled(appState.isSyncingNuvio || nuvioEmailInput.trimmingCharacters(in: .whitespaces).isEmpty || nuvioPasswordInput.isEmpty)
                    }
                }

                Section("Liaison Trakt par QR Code (Multi-appareils)") {
                    if let user = appState.traktUsername {
                        HStack {
                            Label("Connecté : @\(user)", systemImage: "checkmark.seal.fill")
                                .foregroundStyle(.green)
                            Spacer()
                            if appState.isSyncingTrakt {
                                ProgressView()
                            }
                        }
                        if !appState.traktStatus.isEmpty {
                            Text(appState.traktStatus)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Button("Synchroniser Trakt maintenant") {
                            Task { await appState.syncWithTrakt() }
                        }
                        .disabled(appState.isSyncingTrakt)

                        Button("Déconnecter Trakt", role: .destructive) {
                            appState.signOutTrakt()
                        }
                    } else {
                        Text("Suivez automatiquement films et séries sur tous vos appareils (Apple TV, iPhone, iPad, Mac, Web) via Trakt.")
                            .font(.caption)
                            .foregroundStyle(.secondary)

                        if let qr = appState.traktQRSession {
                            VStack(spacing: 12) {
                                if let uiImg = NuvioQRCodeGenerator.image(for: qr.qrURL) {
                                    Image(uiImage: uiImg)
                                        .interpolation(.none)
                                        .resizable()
                                        .scaledToFit()
                                        .frame(width: 200, height: 200)
                                        .padding(12)
                                        .background(Color.white)
                                        .clipShape(RoundedRectangle(cornerRadius: 14))
                                        .accessibilityLabel("QR code Trakt. Ouvrez \(qr.verificationURI) avec le code \(qr.userCode)")
                                }
                                Text(qr.userCode)
                                    .font(.system(size: 30, weight: .black, design: .monospaced))
                                    .kerning(4)
                                Text("Scannez avec votre téléphone ou ouvrez \(qr.verificationURI)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .multilineTextAlignment(.center)
                                HStack(spacing: 8) {
                                    ProgressView()
                                    Text("En attente de validation sur Trakt...")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)

                            Button("Générer un nouveau QR Code Trakt") {
                                appState.startTraktQRLogin()
                            }
                            Button("Annuler la liaison Trakt", role: .destructive) {
                                appState.cancelTraktQRLogin()
                            }
                        } else {
                            if !appState.traktStatus.isEmpty {
                                Text(appState.traktStatus)
                                    .font(.caption)
                                    .foregroundStyle(.orange)
                            }
                            if !appState.traktClientId.isEmpty && !appState.traktClientSecret.isEmpty {
                                Button {
                                    appState.startTraktQRLogin()
                                } label: {
                                    Label("Lier Trakt par QR Code (téléphone)", systemImage: "qrcode")
                                }
                            } else {
                                Text("Créez ou collez vos clés Trakt (trakt.tv/oauth/applications) sur iPhone/Web ou via Nuvio : elles se synchronisent automatiquement sur l'Apple TV.")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }

                        TextField("Trakt Client ID", text: $traktIdInput)
                            #if os(iOS)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            #endif
                        SecureField("Trakt Client Secret", text: $traktSecretInput)

                        Button("Enregistrer les clés Trakt et générer le QR Code") {
                            appState.saveTrackerCredentials(
                                traktId: traktIdInput,
                                traktSecret: traktSecretInput,
                                pushToNuvio: true
                            )
                            if !appState.traktClientId.isEmpty && !appState.traktClientSecret.isEmpty {
                                appState.startTraktQRLogin()
                            }
                        }
                        .disabled(traktIdInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || traktSecretInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }

                Section("Liaison Simkl par QR Code (Films, Séries & Animés)") {
                    if let user = appState.simklUsername {
                        HStack {
                            Label("Connecté : @\(user)", systemImage: "checkmark.seal.fill")
                                .foregroundStyle(.green)
                            Spacer()
                            if appState.isSyncingSimkl {
                                ProgressView()
                            }
                        }
                        if !appState.simklStatus.isEmpty {
                            Text(appState.simklStatus)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Button("Synchroniser Simkl maintenant") {
                            Task { await appState.syncWithSimkl() }
                        }
                        .disabled(appState.isSyncingSimkl)

                        Button("Déconnecter Simkl", role: .destructive) {
                            appState.signOutSimkl()
                        }
                    } else {
                        Text("Suivi universel films, séries et animés (IMDb, TMDB, MAL, Kitsu) synchronisé sur tous vos appareils via Simkl.")
                            .font(.caption)
                            .foregroundStyle(.secondary)

                        if let qr = appState.simklQRSession {
                            VStack(spacing: 12) {
                                if let uiImg = NuvioQRCodeGenerator.image(for: qr.qrURL) {
                                    Image(uiImage: uiImg)
                                        .interpolation(.none)
                                        .resizable()
                                        .scaledToFit()
                                        .frame(width: 200, height: 200)
                                        .padding(12)
                                        .background(Color.white)
                                        .clipShape(RoundedRectangle(cornerRadius: 14))
                                        .accessibilityLabel("QR code Simkl. Ouvrez \(qr.verificationURI) avec le code \(qr.userCode)")
                                }
                                Text(qr.userCode)
                                    .font(.system(size: 30, weight: .black, design: .monospaced))
                                    .kerning(4)
                                Text("Scannez avec votre téléphone ou ouvrez \(qr.verificationURI)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .multilineTextAlignment(.center)
                                HStack(spacing: 8) {
                                    ProgressView()
                                    Text("En attente de validation sur Simkl...")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)

                            Button("Générer un nouveau QR Code Simkl") {
                                appState.startSimklQRLogin()
                            }
                            Button("Annuler la liaison Simkl", role: .destructive) {
                                appState.cancelSimklQRLogin()
                            }
                        } else {
                            if !appState.simklStatus.isEmpty {
                                Text(appState.simklStatus)
                                    .font(.caption)
                                    .foregroundStyle(.orange)
                            }
                            if !appState.simklClientId.isEmpty {
                                Button {
                                    appState.startSimklQRLogin()
                                } label: {
                                    Label("Lier Simkl par QR Code (téléphone)", systemImage: "qrcode")
                                }
                            } else {
                                Text("Collez votre Client ID Simkl (simkl.com/settings/developer) sur iPhone/Web ou via Nuvio : il se synchronise automatiquement sur l'Apple TV.")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }

                        TextField("Simkl Client ID", text: $simklIdInput)
                            #if os(iOS)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            #endif

                        Button("Enregistrer la clé Simkl et générer le QR Code") {
                            appState.saveTrackerCredentials(
                                simklId: simklIdInput,
                                pushToNuvio: true
                            )
                            if !appState.simklClientId.isEmpty {
                                appState.startSimklQRLogin()
                            }
                        }
                        .disabled(simklIdInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }

                Section("Affiches & Métadonnées (Reprendre la lecture / TMDB)") {
                    Text(appState.effectiveTmdbApiKey != nil
                         ? "Clé TMDB active : titres, synopsis et affiches HD en français."
                         : "Résolution automatique des affiches et titres active (TMDB Public + Cinemeta). Ajoutez une clé TMDB optionnelle pour 100 % des titres et résumés en français.")
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    TextField("Clé API TMDB (optionnelle, partagée pour tous les profils)", text: $tmdbKeyInput)
                        #if os(iOS)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        #endif

                    Button("Enregistrer la clé TMDB et réparer l'historique") {
                        appState.saveGlobalTmdbApiKey(tmdbKeyInput)
                        Task { await appState.repairWatchHistoryMetadata(force: true) }
                    }

                    Button(appState.isRepairingMetadata ? "Actualisation des affiches en cours..." : "Actualiser les affiches et titres (Reprendre la lecture)") {
                        Task { await appState.repairWatchHistoryMetadata(force: true) }
                    }
                    .disabled(appState.isRepairingMetadata)

                    if !appState.metadataRepairStatus.isEmpty {
                        Text(appState.metadataRepairStatus)
                            .font(.caption)
                            .foregroundStyle(.green)
                    }
                }

                Section("Ma liste (\(appState.favorites.count))") {
                    if appState.favorites.isEmpty {
                        Text("Votre liste est vide.")
                            .foregroundStyle(.secondary)
                    } else {
                        NavigationLink(destination: FavoritesView()) {
                            Label("Voir mes \(appState.favorites.count) titres enregistrés", systemImage: "bookmark.fill")
                        }
                    }
                }

                Section("Ajouter un profil AIOStreams") {
                    TextField("Nom du profil (ex. Salon, Famille, Invité...)", text: $newName)
                    TextField("URL manifest.json (https://.../manifest.json)", text: $newURL)
                        #if os(iOS)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        #endif

                    Button("Ajouter et activer") {
                        let n = newName
                        let u = newURL
                        newName = ""
                        newURL = ""
                        Task { await appState.addProfile(name: n, manifestURL: u) }
                    }
                    .disabled(newURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }

                if !appState.profiles.isEmpty {
                    Section("Profils enregistrés") {
                        ForEach(appState.profiles) { profile in
                            HStack {
                                Button {
                                    Task { await appState.selectProfile(profile) }
                                } label: {
                                    VStack(alignment: .leading) {
                                        Text(profile.name)
                                            .font(.headline)
                                        Text(profile.manifestURL)
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                    }
                                }
                                Spacer()
                                if appState.activeProfileId == profile.id {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundStyle(.red)
                                }
                            }
                        }
                        .onDelete { offsets in
                            for idx in offsets {
                                appState.deleteProfile(appState.profiles[idx])
                            }
                        }
                    }

                    Section("Actions") {
                        Button("Actualiser les catalogues") {
                            Task { await appState.refreshHome() }
                        }
                        Button("Changer / Gérer les profils") {
                            appState.showProfilePicker = true
                        }
                        if !appState.watchHistory.isEmpty {
                            Button("Effacer l'historique « Reprendre la lecture »", role: .destructive) {
                                appState.clearWatchHistory()
                            }
                        }
                    }
                }

                Section("Lecture vidéo (VLCKit MKV) & Intro") {
                    Toggle("Jouer l'intro PINCEFLIX au démarrage", isOn: $appState.playIntroOnLaunch)
                        .onChange(of: appState.playIntroOnLaunch) { _, _ in
                            appState.saveAccessibilitySettings()
                        }

                    Picker("Son de l'intro", selection: $appState.introSoundMode) {
                        ForEach(IntroSoundMode.allCases) { m in
                            Text(m.label).tag(m)
                        }
                    }
                    .onChange(of: appState.introSoundMode) { _, _ in
                        appState.saveAccessibilitySettings()
                    }

                    Toggle("Lancer automatiquement la 1re source", isOn: $appState.autoPlayFirstStream)
                        .onChange(of: appState.autoPlayFirstStream) { _, _ in
                            appState.saveAccessibilitySettings()
                        }

                    Picker("Mode langue par défaut", selection: $appState.playbackLanguageMode) {
                        ForEach(PlaybackLanguageMode.allCases) { mode in
                            Text(mode.label).tag(mode)
                        }
                    }
                    .onChange(of: appState.playbackLanguageMode) { _, _ in
                        appState.saveAccessibilitySettings()
                    }

                    Picker("Audio Casque / AirPods", selection: $appState.headphoneAudioMode) {
                        ForEach(HeadphoneAudioMode.allCases) { mode in
                            Text(mode.label).tag(mode)
                        }
                    }
                    .onChange(of: appState.headphoneAudioMode) { _, _ in
                        appState.saveAccessibilitySettings()
                    }

                    Text("Sortie audio active : \(AudioOutputRouteHelper.activeOutputSummary())")
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    Picker("Calibration synchro audio/vidéo", selection: $appState.audioDelayMs) {
                        Text("-200 ms").tag(-200)
                        Text("-150 ms").tag(-150)
                        Text("-100 ms").tag(-100)
                        Text("-50 ms").tag(-50)
                        Text("0 ms (Calibré — recommandé)").tag(0)
                        Text("+50 ms").tag(50)
                        Text("+100 ms").tag(100)
                        Text("+150 ms").tag(150)
                        Text("+200 ms").tag(200)
                    }
                    .onChange(of: appState.audioDelayMs) { _, _ in
                        appState.saveAccessibilitySettings()
                    }
                }

                Section("Accessibilité & Sous-titres vocaux (VoiceOver)") {
                    Toggle("Lire automatiquement les sous-titres FR à voix haute", isOn: $appState.autoReadSubtitles)
                        .onChange(of: appState.autoReadSubtitles) { _, _ in
                            appState.saveAccessibilitySettings()
                        }

                    Picker("Moteur de lecture vocale", selection: $appState.subtitleReadMode) {
                        ForEach(SubtitleReadMode.allCases) { mode in
                            Text(mode.label).tag(mode)
                        }
                    }
                    .onChange(of: appState.subtitleReadMode) { _, _ in
                        appState.saveAccessibilitySettings()
                    }

                    Picker("Vitesse de lecture vocale", selection: $appState.subtitleSpeechRate) {
                        Text("Lente").tag(Float(0.46))
                        Text("Normale").tag(Float(0.54))
                        Text("Rapide").tag(Float(0.60))
                        Text("Très rapide").tag(Float(0.66))
                    }
                    .onChange(of: appState.subtitleSpeechRate) { _, _ in
                        appState.saveAccessibilitySettings()
                    }

                    Picker("Taille des sous-titres adaptés", selection: $appState.subtitleFontScale) {
                        Text("Normal").tag(1.0)
                        Text("Grand").tag(1.15)
                        Text("Très grand").tag(1.35)
                        Text("Géant (malvoyant)").tag(1.6)
                    }
                    .onChange(of: appState.subtitleFontScale) { _, _ in
                        appState.saveAccessibilitySettings()
                    }

                    Button("Tester la voix française") {
                        voiceTester.configure(
                            enabled: true,
                            mode: appState.subtitleReadMode,
                            rate: appState.subtitleSpeechRate
                        )
                        voiceTester.testFrenchVoice()
                    }
                }

                Section("Mises à jour de l'application") {
                    Text(updateService.statusText.isEmpty ? "Version installée : v\(updateService.currentVersion)" : updateService.statusText)
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    Button(updateService.isChecking ? "Vérification..." : "Vérifier les mises à jour") {
                        Task { await updateService.check() }
                    }
                    .disabled(updateService.isChecking)

                    if updateService.isUpdateAvailable, let dlURL = updateService.downloadURL {
                        Button("Télécharger la mise à jour (.ipa)") {
                            openURL(dlURL)
                        }
                    }

                    Button("Rejouer l'intro PINCEFLIX") {
                        appState.showIntroNow = true
                    }
                }
            }
            .onAppear {
                if tmdbKeyInput.isEmpty {
                    tmdbKeyInput = appState.globalTmdbApiKey
                }
                if traktIdInput.isEmpty {
                    traktIdInput = appState.traktClientId
                }
                if traktSecretInput.isEmpty {
                    traktSecretInput = appState.traktClientSecret
                }
                if simklIdInput.isEmpty {
                    simklIdInput = appState.simklClientId
                }
            }
            .task {
                if updateService.statusText.isEmpty {
                    await updateService.check()
                }
            }
    }
}
