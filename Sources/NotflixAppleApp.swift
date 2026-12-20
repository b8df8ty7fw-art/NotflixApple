import SwiftUI

@main
struct NotflixAppleApp: App {
    @StateObject private var appState = AppState()

    var body: some Scene {
        WindowGroup {
            ZStack {
                Group {
                    if appState.showProfilePicker || appState.activeProfile == nil {
                        ProfilePickerView()
                    } else {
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
                    }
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
            .tint(Color(red: 0.90, green: 0.04, blue: 0.08))
            .preferredColorScheme(.dark)
            .environment(\.locale, Locale(identifier: "fr_FR"))
            .environmentObject(appState)
            .task {
                if appState.nuvioEmail != nil {
                    await appState.syncWithNuvio(pullProfiles: true)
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
}
