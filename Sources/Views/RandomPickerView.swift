import SwiftUI

enum RandomMediaFilter: String, CaseIterable, Identifiable {
    case all = "Tout"
    case movie = "Films"
    case series = "Séries"
    var id: String { rawValue }
}

struct RandomPickerView: View {
    @EnvironmentObject var appState: AppState
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var hSizeClass
    #endif

    @State private var filter: RandomMediaFilter = .all
    @State private var pickedItem: MetaPreview?
    @State private var isRolling = false
    @State private var recentKeys: [String] = []

    private var isTV: Bool {
        #if os(tvOS)
        return true
        #else
        return false
        #endif
    }

    var body: some View {
        #if os(tvOS)
        randomContent
        #else
        NavigationStack {
            randomContent
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        TopBarProfileButton(compact: true)
                    }
                }
        }
        #endif
    }

    private var randomContent: some View {
        ZStack {
            Color(red: 0.05, green: 0.05, blue: 0.07).ignoresSafeArea()

            ScrollView {
                VStack(spacing: isTV ? 28 : 18) {
                    VStack(spacing: 6) {
                            Text("Au hasard")
                                .font(isTV ? .largeTitle.bold() : .title2.bold())
                                .foregroundStyle(.white)
                            Text("Découvrez un film ou une série hors de votre liste et de vos habitudes.")
                                .font(isTV ? .headline : .subheadline)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                        }
                        .padding(.top, 8)

                        // Filtres Tout / Films / Séries
                        HStack(spacing: 10) {
                            ForEach(RandomMediaFilter.allCases) { f in
                                Button(f.rawValue) {
                                    filter = f
                                    Task { await rollRandom() }
                                }
                                .buttonStyle(.borderedProminent)
                                .tint(filter == f ? .white : Color.white.opacity(0.14))
                                .foregroundStyle(filter == f ? .black : .white)
                            }
                        }

                        if isRolling {
                            ProgressView("Tirage aléatoire en cours...")
                                .tint(.red)
                                .foregroundStyle(.white)
                                .padding(.vertical, 60)
                        } else if let item = pickedItem {
                            randomCard(item)
                                .padding(.horizontal)
                        } else {
                            Text("Appuyez sur « Autre tirage » pour lancer une sélection aléatoire.")
                                .foregroundStyle(.secondary)
                                .padding(.vertical, 48)
                        }

                        Button {
                            Task { await rollRandom() }
                        } label: {
                            Label("Autre tirage", systemImage: "shuffle")
                                .font(isTV ? .headline.bold() : .subheadline.bold())
                                .padding(.horizontal, isTV ? 36 : 28)
                                .padding(.vertical, isTV ? 16 : 13)
                                .background(Color(red: 0.90, green: 0.04, blue: 0.08))
                                .foregroundStyle(.white)
                                .clipShape(Capsule())
                        }
                        #if os(tvOS)
                        .buttonStyle(.card)
                        #else
                        .buttonStyle(.plain)
                        #endif
                        .padding(.bottom, 24)
                    }
                }
            }
            .task {
                if pickedItem == nil {
                    await rollRandom()
                }
            }
    }

    @ViewBuilder
    private func randomCard(_ item: MetaPreview) -> some View {
        let visualURL = item.background ?? item.poster ?? ""
        VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .topLeading) {
                CachedAsyncImage(urlString: visualURL) {
                    Rectangle().fill(Color.white.opacity(0.08))
                }
                .frame(height: cardImageHeight)
                .clipped()
                .overlay(
                    LinearGradient(
                        colors: [.clear, Color.black.opacity(0.35), Color(red: 0.10, green: 0.10, blue: 0.13)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )

                Text(item.type == "movie" ? "DÉCOUVERTE • FILM" : "DÉCOUVERTE • SÉRIE")
                    .font(.caption2.bold())
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Color.black.opacity(0.75))
                    .foregroundStyle(.white)
                    .clipShape(Capsule())
                    .padding(14)
            }

            VStack(alignment: .leading, spacing: 10) {
                Text(item.name)
                    .font(isTV ? .title.bold() : .title3.bold())
                    .foregroundStyle(.white)

                HStack(spacing: 10) {
                    if let year = item.releaseInfo, !year.isEmpty {
                        Text(year)
                    }
                    if let rating = item.imdbRating, !rating.isEmpty {
                        Text("★ \(rating)")
                            .foregroundStyle(.green)
                    }
                    if let genres = item.genres, !genres.isEmpty {
                        Text(StremioClient.translateGenres(genres)?.prefix(3).joined(separator: " • ") ?? "")
                    }
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)

                if let desc = item.description, !desc.isEmpty {
                    Text(desc)
                        .font(isTV ? .callout : .subheadline)
                        .foregroundStyle(.white.opacity(0.86))
                        .lineLimit(4)
                }

                HStack(spacing: 12) {
                    NavigationLink(destination: DetailView(preview: item)) {
                        Label("Voir la fiche", systemImage: "play.fill")
                            .font(.subheadline.bold())
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(.white)
                            .foregroundStyle(.black)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                    }
                    #if os(tvOS)
                    .buttonStyle(.card)
                    #else
                    .buttonStyle(.plain)
                    #endif

                    Button {
                        appState.toggleFavorite(item)
                    } label: {
                        Label(
                            appState.isFavorite(item) ? "Ma liste" : "Ma liste",
                            systemImage: appState.isFavorite(item) ? "checkmark" : "plus"
                        )
                        .font(.subheadline.bold())
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(Color.white.opacity(0.16))
                        .foregroundStyle(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                    }
                    #if os(tvOS)
                    .buttonStyle(.card)
                    #else
                    .buttonStyle(.plain)
                    #endif
                }
                .padding(.top, 4)
            }
            .padding(18)
        }
        .frame(maxWidth: isTV ? 840 : 620)
        .background(Color(red: 0.10, green: 0.10, blue: 0.13))
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .overlay(
            RoundedRectangle(cornerRadius: 18)
                .stroke(Color.white.opacity(0.10), lineWidth: 1)
        )
    }

    private var cardImageHeight: CGFloat {
        #if os(tvOS)
        return 400
        #else
        return hSizeClass == .regular ? 310 : 220
        #endif
    }

    private func rollRandom() async {
        isRolling = true
        defer { isRolling = false }

        let targetType: String = {
            switch filter {
            case .all: return Bool.random() ? "movie" : "series"
            case .movie: return "movie"
            case .series: return "series"
            }
        }()

        // Exclure Ma liste, l'historique, les derniers tirages ET les titres de l'accueil pour une vraie découverte !
        var hardExcluded = Set(recentKeys)
        for fav in appState.favorites { hardExcluded.insert(fav.uniqueKey) }
        for hist in appState.watchHistory { hardExcluded.insert(hist.item.uniqueKey) }
        let homeKeys = Set(appState.homeRows.flatMap(\.items).map(\.uniqueKey))

        let discovered = await StremioClient.shared.fetchRandomDiscovery(
            type: targetType,
            apiKey: appState.effectiveTmdbApiKey
        )

        var pool = discovered.filter { !hardExcluded.contains($0.uniqueKey) && !homeKeys.contains($0.uniqueKey) }
        if pool.isEmpty {
            pool = discovered.filter { !hardExcluded.contains($0.uniqueKey) }
        }
        if pool.isEmpty {
            // Secours hors-ligne uniquement
            pool = appState.homeRows.flatMap(\.items).filter { item in
                let isSeries = item.type == "series" || item.type == "anime"
                if targetType == "movie" && isSeries { return false }
                if targetType == "series" && !isSeries { return false }
                return !hardExcluded.contains(item.uniqueKey)
            }
        }

        guard let raw = pool.randomElement() else { return }

        recentKeys.removeAll { $0 == raw.uniqueKey }
        recentKeys.insert(raw.uniqueKey, at: 0)
        if recentKeys.count > 35 { recentKeys = Array(recentKeys.prefix(35)) }

        if let tmdbKey = appState.activeProfile?.tmdbApiKey, !tmdbKey.isEmpty {
            let stub = MetaDetail(
                id: raw.id,
                type: raw.type,
                name: raw.name,
                poster: raw.poster,
                background: raw.background,
                description: raw.description,
                releaseInfo: raw.releaseInfo,
                imdbRating: raw.imdbRating,
                genres: raw.genres,
                runtime: nil,
                videos: nil
            )
            let enriched = await StremioClient.shared.enrichFrench(meta: stub, apiKey: tmdbKey)
            pickedItem = MetaPreview(
                id: raw.id,
                type: raw.type,
                name: enriched.detail.name,
                poster: enriched.detail.poster,
                background: enriched.detail.background,
                description: enriched.detail.description,
                releaseInfo: enriched.detail.releaseInfo,
                imdbRating: enriched.detail.imdbRating,
                genres: enriched.detail.genres
            )
        } else {
            pickedItem = raw
        }
    }
}
