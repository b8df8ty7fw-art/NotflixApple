import SwiftUI

struct FavoritesView: View {
    @EnvironmentObject var appState: AppState

    private var columns: [GridItem] {
        #if os(tvOS)
        return [GridItem(.adaptive(minimum: 220), spacing: 30)]
        #else
        return [GridItem(.adaptive(minimum: 120), spacing: 14)]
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
    @State private var newName = ""
    @State private var newURL = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("Ajouter un profil AIOStreams") {
                    TextField("Nom du profil (ex. Yanis, Alex & Justine...)", text: $newName)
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
                    }
                }
            }
            .navigationTitle("Paramètres")
        }
    }
}
