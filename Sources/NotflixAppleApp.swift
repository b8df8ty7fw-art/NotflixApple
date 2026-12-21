import SwiftUI

#if os(tvOS)
private enum TVMainTab: String, CaseIterable, Identifiable {
    case home = "Accueil"
    case search = "Recherche"
    case random = "Au hasard"
    case settings = "Mon Pinceflix"

    var id: String { rawValue }
    var icon: String {
        switch self {
        case .home: return "house.fill"
        case .search: return "magnifyingglass"
        case .random: return "shuffle"
        case .settings: return "person.crop.circle"
        }
    }
}

/// Coque principale Apple TV avec une seule barre de navigation tout en haut :
/// [PINCEFLIX à gauche] — [Accueil | Recherche | Au hasard | Mon Pinceflix au centre] — [Icône profil à l'extrémité tout en haut à droite]
private struct TVRootShell: View {
    @EnvironmentObject var appState: AppState
    @State private var selectedTab: TVMainTab = .home

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                HStack(spacing: 24) {
                    PinceflixBrandView(height: 30)

                    Spacer(minLength: 20)

                    HStack(spacing: 14) {
                        ForEach(TVMainTab.allCases) { tab in
                            let isSelected = (selectedTab == tab)
                            Button {
                                selectedTab = tab
                            } label: {
                                Label(tab.rawValue, systemImage: tab.icon)
                                    .font(.headline.weight(isSelected ? .bold : .semibold))
                                    .padding(.horizontal, 22)
                                    .padding(.vertical, 12)
                                    .background(isSelected ? Color.white : Color.white.opacity(0.10))
                                    .foregroundStyle(isSelected ? Color.black : Color.white)
                                    .clipShape(Capsule())
                            }
                            .buttonStyle(.card)
                            .accessibilityAddTraits(isSelected ? .isSelected : [])
                        }
                    }

                    Spacer(minLength: 20)

                    // Extrémité tout en haut à droite de l'écran, juste après la ligne des onglets
                    TopBarProfileButton()
                }
                .padding(.horizontal, 48)
                .padding(.top, 26)
                .padding(.bottom, 16)
                .background(Color(red: 0.04, green: 0.04, blue: 0.06))

                Group {
                    switch selectedTab {
                    case .home:
                        HomeView()
                    case .search:
                        SearchView()
                    case .random:
                        RandomPickerView()
                    case .settings:
                        SettingsView()
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .background(Color(red: 0.05, green: 0.05, blue: 0.07).ignoresSafeArea())
        }
        .onChange(of: appState.activeProfileId) { _, _ in
            selectedTab = .home
        }
        .onChange(of: appState.returnToHomeTrigger) { _, _ in
            selectedTab = .home
        }
    }
}
#endif

@main
struct NotflixAppleApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var appState = AppState()
    @State private var didRunInitialNuvioSync = false
    @State private var iosSelectedTab: Int = 0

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

                // Garder l'interface principale montée en arrière-plan lors de l'ouverture de « Qui est-ce ? » :
                // zéro destruction de hiérarchie, zéro écran noir / flash HDR au changement de profil !
                if appState.activeProfile != nil {
                    let pickerVisible = appState.showProfilePicker || appState.showIntroNow
                    Group {
                        #if os(tvOS)
                        TVRootShell()
                        #else
                        TabView(selection: $iosSelectedTab) {
                            HomeView()
                                .tabItem { Label("Accueil", systemImage: "house.fill") }
                                .tag(0)

                            SearchView()
                                .tabItem { Label("Recherche", systemImage: "magnifyingglass") }
                                .tag(1)

                            RandomPickerView()
                                .tabItem { Label("Au hasard", systemImage: "shuffle") }
                                .tag(2)

                            SettingsView()
                                .tabItem { Label("Mon Pinceflix", systemImage: "person.crop.circle") }
                                .tag(3)
                        }
                        .onChange(of: appState.returnToHomeTrigger) { _, _ in
                            iosSelectedTab = 0
                        }
                        #endif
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
                if !appState.showIntroNow {
                    await runInitialSyncIfNeeded()
                }
            }
            .onChange(of: appState.showIntroNow) { _, showingIntro in
                if !showingIntro {
                    Task { await runInitialSyncIfNeeded() }
                }
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active && !appState.showIntroNow {
                    Task { await appState.refreshWatchProgressQuick() }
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
