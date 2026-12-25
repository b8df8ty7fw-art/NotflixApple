import SwiftUI

struct SearchView: View {
    @EnvironmentObject var appState: AppState
    @State private var query = ""
    @State private var results: [MetaPreview] = []
    @State private var isSearching = false
    @State private var searchError: String?

    private var columns: [GridItem] {
        #if os(tvOS)
        return [GridItem(.adaptive(minimum: appState.posterCardSize.tvWidth), spacing: 26)]
        #else
        return [GridItem(.adaptive(minimum: appState.posterCardSize.iphoneWidth), spacing: 14)]
        #endif
    }

    var body: some View {
        #if os(tvOS)
        searchContent
        #else
        NavigationStack {
            searchContent
                .navigationTitle("Rechercher")
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        TopBarProfileButton(compact: true)
                    }
                }
        }
        #endif
    }

    private var searchContent: some View {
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

                        if !query.isEmpty {
                            Button {
                                query = ""
                                results = []
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundStyle(.secondary)
                            }
                            .accessibilityLabel("Effacer la recherche")
                        }

                        Button {
                            Task { await runSearch() }
                        } label: {
                            Text("Chercher")
                                .font(.headline.bold())
                        }
                        .buttonStyle(PinceflixFocusPillButtonStyle(isSelected: true, horizontalPadding: 22, verticalPadding: 12))
                    }
                    .padding(.horizontal)
                    .padding(.top, 10)

                    if query.isEmpty && !appState.recentSearches.isEmpty && results.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(appState.recentSearches, id: \.self) { term in
                                    Button {
                                        query = term
                                        Task { await runSearch() }
                                    } label: {
                                        Text(term)
                                            .font(.subheadline.bold())
                                    }
                                    .buttonStyle(PinceflixFocusPillButtonStyle(isSelected: false, horizontalPadding: 16, verticalPadding: 9))
                                }
                            }
                            .padding(.horizontal)
                        }
                    }

                    if isSearching {
                        Spacer()
                        ProgressView("Recherche parallèle en cours...")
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
                                    .buttonStyle(PinceflixFocusCardButtonStyle(cornerRadius: 10))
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
    }

    private func runSearch() async {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty, let base = appState.activeBaseURL else { return }
        isSearching = true
        searchError = nil
        appState.addRecentSearch(q)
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

        // Recherche parallèle sur tous les catalogues (beaucoup plus rapide)
        let batches: [[MetaPreview]] = await withTaskGroup(of: [MetaPreview].self) { group in
            for cat in searchableCatalogs {
                group.addTask {
                    (try? await StremioClient.shared.fetchCatalog(base: base, type: cat.type, catalogId: cat.id, search: q)) ?? []
                }
            }
            var all: [[MetaPreview]] = []
            for await batch in group { all.append(batch) }
            return all
        }

        for batch in batches {
            for m in batch {
                if seen.insert(m.uniqueKey).inserted {
                    found.append(m)
                }
            }
        }

        results = found
    }
}
