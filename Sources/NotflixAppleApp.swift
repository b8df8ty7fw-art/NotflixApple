import SwiftUI

@main
struct NotflixAppleApp: App {
    @StateObject private var appState = AppState()
    @State private var didRunInitialNuvioSync = false

    init() {
        // Cache HTTP généreux (100 Mo RAM / 300 Mo disque) pour un chargement instantané des affiches 4K
        URLCache.shared = URLCache(
            memoryCapacity: 100 * 1024 * 1024,
            diskCapacity: 300 * 1024 * 1024
        )
    }

    var body: some Scene {
        WindowGroup {
            ZStack {
                Color(red: 0.04, green: 0.04, blue: 0.06).ignoresSafeArea()

                // Garder la TabView montée en arrière-plan lors de l'ouverture de « Qui est-ce ? » :
                // zéro destruction de hiérarchie, zéro écran noir / flash HDR au changement de profil !
                if appState.activeProfile != nil {
                    let pickerVisible = appState.showProfilePicker || appState.showIntroNow
                    TabView {
                        HomeView()
                            .tabItem { Label("Accueil", systemImage: "house.fill") }

                        SearchView()
                            .tabItem { Label("Recherche", systemImage: "magnifyingglass") }

                        RandomPickerView()
                            .tabItem { Label("Au hasard", systemImage: "shuffle") }

                        SettingsView()
                            .tabItem { Label("Mon Pinceflix", systemImage: "person.crop.circle") }
                    }
                    .opacity(pickerVisible ? 0.0 : 1.0)
                    .allowsHitTesting(!pickerVisible)
                    .disabled(pickerVisible)
                    .accessibilityHidden(pickerVisible)
                }

                if !appState.showIntroNow && (appState.showProfilePicker || appState.activeProfile == nil) {
                    ProfilePickerView()
                        .transition(.opacity)
                        .zIndex(5)
                }

                if appState.showIntroNow {
                    IntroView {
                        withAnimation(.easeOut(duration: 0.25)) {
                            appState.showIntroNow = false
                        }
                    }
                    .transition(.opacity)
                    .zIndex(10)
                }
            }
            .animation(.easeInOut(duration: 0.2), value: appState.showProfilePicker)
            .tint(Color(red: 0.90, green: 0.04, blue: 0.08))
            .preferredColorScheme(.dark)
            .environment(\.locale, Locale(identifier: "fr_FR"))
            .environmentObject(appState)
            .task {
                // Attendre la fin de l'intro pour ne jamais provoquer de micro-saccade pendant l'animation
                if !appState.showIntroNow {
                    await runInitialSyncIfNeeded()
                }
            }
            .onChange(of: appState.showIntroNow) { _, showingIntro in
                if !showingIntro {
                    Task { await runInitialSyncIfNeeded() }
                }
            }
            .onOpenURL { url in
                appState.handleDeepLink(url)
            }
            .fullScreenCover(item: $appState.pendingDeepLink) { target in
                NavigationStack {
                    DetailView(preview: target.preview, autoResumeEpisodeId: target.episodeId, autoPlayOnOpen: target.autoPlay)
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button("Fermer") {
                                    appState.pendingDeepLink = nil
                                }
                            }
                        }
                }
                .environment(\.locale, Locale(identifier: "fr_FR"))
                .environmentObject(appState)
            }
        }
    }

    @MainActor
    private func runInitialSyncIfNeeded() async {
        guard !didRunInitialNuvioSync else { return }
        didRunInitialNuvioSync = true
        if appState.nuvioEmail != nil {
            await appState.syncWithNuvio(pullProfiles: true)
        } else {
            await appState.repairWatchHistoryMetadata(force: false)
        }
    }
}
