import SwiftUI

struct SearchView: View {
    @EnvironmentObject var appState: AppState
    @State private var query = ""
    @State private var results: [MetaPreview] = []
    @State private var isSearching = false
    @State private var searchError: String?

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

                VStack(spacing: 14) {
                    HStack(spacing: 10) {
                        TextField("Rechercher un film, une série ou un ID tt...", text: $query)
                            #if os(iOS)
                            .textFieldStyle(.roundedBorder)
                            #endif
                            .onSubmit {
                                Task { await runSearch() }
                            }

                        Button("Chercher") {
                            Task { await runSearch() }
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.red)
                    }
                    .padding(.horizontal)
                    .padding(.top, 10)

                    if isSearching {
                        Spacer()
                        ProgressView("Recherche en cours...")
                            .tint(.red)
                            .foregroundStyle(.white)
                        Spacer()
                    } else if let searchError {
                        Spacer()
                        Text(searchError)
                            .foregroundStyle(.secondary)
                        Spacer()
                    } else if results.isEmpty {
                        Spacer()
                        Text(query.isEmpty ? "Tapez un titre ou un identifiant IMDb (ex. tt0101420)." : "Aucun résultat trouvé.")
                            .foregroundStyle(.secondary)
                        Spacer()
                    } else {
                        ScrollView {
                            LazyVGrid(columns: columns, spacing: 20) {
                                ForEach(results, id: \.uniqueKey) { item in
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
            }
            .navigationTitle("Rechercher")
        }
    }

    private func runSearch() async {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty, let base = appState.activeBaseURL else { return }
        isSearching = true
        searchError = nil
        defer { isSearching = false }

        var found: [MetaPreview] = []
        var seen = Set<String>()

        // Support direct IMDb ID lookup (tt...)
        let lower = q.lowercased()
        if lower.hasPrefix("tt"), lower.dropFirst(2).allSatisfy(\.isNumber) {
            for type in ["movie", "series"] {
                if let meta = try? await StremioClient.shared.fetchMeta(base: base, type: type, id: lower) {
                    let preview = MetaPreview(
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
                    if seen.insert(preview.uniqueKey).inserted {
                        found.append(preview)
                    }
                }
            }
        }

        let searchableCatalogs = (appState.manifest?.catalogs ?? [])
            .filter { $0.isSearchable && ($0.type == "movie" || $0.type == "series" || $0.type == "anime") }

        for cat in searchableCatalogs {
            if let metas = try? await StremioClient.shared.fetchCatalog(base: base, type: cat.type, catalogId: cat.id, search: q) {
                for m in metas {
                    if seen.insert(m.uniqueKey).inserted {
                        found.append(m)
                    }
                }
            }
        }

        results = found
    }
}
