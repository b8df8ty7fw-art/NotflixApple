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

    var body: some View {
        NavigationStack {
            Form {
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

                    Toggle("Audio français (VF/VFF) prioritaire dans les MKV", isOn: $appState.preferFrenchAudio)
                        .onChange(of: appState.preferFrenchAudio) { _, _ in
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
            .navigationTitle("Mon Pinceflix")
            .task {
                if updateService.statusText.isEmpty {
                    await updateService.check()
                }
            }
        }
    }
}
