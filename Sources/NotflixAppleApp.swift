import SwiftUI

@main
struct NotflixAppleApp: App {
    @StateObject private var appState = AppState()

    var body: some Scene {
        WindowGroup {
            Group {
                if appState.showProfilePicker || appState.activeProfile == nil {
                    ProfilePickerView()
                } else {
                    TabView {
                        HomeView()
                            .tabItem { Label("Accueil", systemImage: "house.fill") }

                        SearchView()
                            .tabItem { Label("Rechercher", systemImage: "magnifyingglass") }

                        FavoritesView()
                            .tabItem { Label("Ma liste", systemImage: "bookmark.fill") }

                        SettingsView()
                            .tabItem { Label("Paramètres", systemImage: "gearshape.fill") }
                    }
                }
            }
            .tint(Color(red: 0.90, green: 0.04, blue: 0.08))
            .preferredColorScheme(.dark)
            .environmentObject(appState)
        }
    }
}
