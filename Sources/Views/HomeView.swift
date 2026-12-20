import SwiftUI

struct PosterCardView: View {
    let item: MetaPreview
    var progress: Double? = nil
    var subtitleNote: String? = nil

    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var hSizeClass
    #endif

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ZStack(alignment: .topLeading) {
                AsyncImage(url: item.poster.flatMap(URL.init(string:))) { phase in
                    switch phase {
                    case .success(let image):
                        image.resizable().aspectRatio(contentMode: .fill)
                    default:
                        Rectangle()
                            .fill(Color.white.opacity(0.08))
                            .overlay(
                                Image(systemName: "film")
                                    .font(.title2)
                                    .foregroundStyle(.secondary)
                            )
                    }
                }
                .frame(width: posterWidth, height: posterHeight)
                .clipShape(RoundedRectangle(cornerRadius: 10))

                if let rating = item.imdbRating, !rating.isEmpty {
                    Text("IMDb \(rating)")
                        .font(.caption2.bold())
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .background(Color.black.opacity(0.78))
                        .foregroundStyle(.yellow)
                        .clipShape(RoundedRectangle(cornerRadius: 4))
                        .padding(6)
                }

                if let progress, progress > 0 {
                    VStack {
                        Spacer()
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Rectangle().fill(Color.white.opacity(0.28))
                                Rectangle()
                                    .fill(Color(red: 0.90, green: 0.04, blue: 0.08))
                                    .frame(width: geo.size.width * min(max(progress, 0.05), 1.0))
                            }
                        }
                        .frame(height: 5)
                    }
                    .frame(width: posterWidth, height: posterHeight)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                }
            }

            Text(item.name)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.white)
                .lineLimit(1)
                .frame(width: posterWidth, alignment: .leading)

            if let subtitleNote, !subtitleNote.isEmpty {
                Text(subtitleNote)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .frame(width: posterWidth, alignment: .leading)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityTitle)
    }

    private var accessibilityTitle: String {
        var parts = [item.name]
        if let subtitleNote, !subtitleNote.isEmpty { parts.append(subtitleNote) }
        if let year = item.releaseInfo, !year.isEmpty { parts.append(year) }
        if let rating = item.imdbRating, !rating.isEmpty { parts.append("Note IMDb \(rating)") }
        if let progress, progress > 0 { parts.append("\(Int(progress * 100)) pour cent visionné") }
        return parts.joined(separator: ", ")
    }

    private var posterWidth: CGFloat {
        #if os(tvOS)
        return 220
        #else
        return hSizeClass == .regular ? 156 : 124
        #endif
    }

    private var posterHeight: CGFloat {
        #if os(tvOS)
        return 330
        #else
        return hSizeClass == .regular ? 234 : 186
        #endif
    }
}

struct HomeView: View {
    @EnvironmentObject var appState: AppState
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var hSizeClass
    #endif
    @State private var heroIndex: Int = 0

    var body: some View {
        NavigationStack {
            ZStack {
                Color(red: 0.05, green: 0.05, blue: 0.07).ignoresSafeArea()

                if appState.activeProfile == nil {
                    VStack(spacing: 16) {
                        PinceflixBrandView(height: 36)
                        Text("Ajoutez votre lien manifest.json AIOStreams dans Paramètres pour commencer.")
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 24)
                    }
                } else if appState.isLoadingHome && appState.homeRows.isEmpty {
                    ProgressView("Chargement des catalogues...")
                        .tint(.red)
                        .foregroundStyle(.white)
                } else if let err = appState.errorMessage, appState.homeRows.isEmpty {
                    VStack(spacing: 14) {
                        Text("Erreur de chargement")
                            .font(.headline)
                            .foregroundStyle(.white)
                        Text(err)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Button("Réessayer") {
                            Task { await appState.refreshHome() }
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.red)
                    }
                } else {
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 26) {
                            // En-tête PINCEFLIX + avatar rapide de changement de profil
                            HStack {
                                PinceflixBrandView(height: 28)
                                Spacer()
                                if let prof = appState.activeProfile {
                                    Button {
                                        appState.showProfilePicker = true
                                    } label: {
                                        HStack(spacing: 8) {
                                            Text(prof.name)
                                                .font(.caption.bold())
                                                .foregroundStyle(.secondary)
                                            ProfileAvatarView(
                                                colorHex: prof.colorHex ?? "#B91C1C",
                                                size: avatarHeaderSize,
                                                isEditing: false
                                            )
                                        }
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel("Profil actif : \(prof.name). Changer de profil")
                                }
                            }
                            .padding(.horizontal)

                            // Carrousel Hero évolutif gauche-droite (dernières sorties cinéma & plateformes streaming)
                            if !appState.heroSlides.isEmpty {
                                heroCarouselSection()
                                    .padding(.horizontal)
                            } else if let hero = appState.homeHero {
                                heroBanner(hero, badge: nil)
                                    .padding(.horizontal)
                            }

                            // Ligne « Reprendre la lecture »
                            if !appState.continueWatchingItems.isEmpty {
                                VStack(alignment: .leading, spacing: 10) {
                                    Text("Reprendre la lecture")
                                        .font(.headline)
                                        .foregroundStyle(.white)
                                        .padding(.horizontal)

                                    ScrollView(.horizontal, showsIndicators: false) {
                                        LazyHStack(alignment: .top, spacing: rowSpacing) {
                                            ForEach(appState.continueWatchingItems) { entry in
                                                NavigationLink(destination: DetailView(preview: entry.item, autoResumeEpisodeId: entry.episodeId)) {
                                                    PosterCardView(
                                                        item: entry.item,
                                                        progress: entry.progressFraction,
                                                        subtitleNote: entry.episodeTitle
                                                    )
                                                }
                                                #if os(tvOS)
                                                .buttonStyle(.card)
                                                #else
                                                .buttonStyle(.plain)
                                                #endif
                                            }
                                        }
                                        .padding(.horizontal)
                                    }
                                }
                            }

                            // Catalogues
                            ForEach(appState.homeRows) { row in
                                VStack(alignment: .leading, spacing: 10) {
                                    Text(row.title)
                                        .font(.headline)
                                        .foregroundStyle(.white)
                                        .padding(.horizontal)

                                    ScrollView(.horizontal, showsIndicators: false) {
                                        LazyHStack(alignment: .top, spacing: rowSpacing) {
                                            ForEach(row.items, id: \.uniqueKey) { item in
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
                                        .padding(.horizontal)
                                    }
                                }
                            }
                        }
                        .padding(.vertical)
                    }
                    #if os(iOS)
                    .refreshable {
                        await appState.refreshHome()
                    }
                    #endif
                }
            }
            .task {
                if appState.homeRows.isEmpty && appState.activeProfile != nil {
                    await appState.refreshHome()
                }
            }
            .task(id: appState.heroSlides.count) {
                let count = appState.heroSlides.count
                guard count > 1 else { return }
                while !Task.isCancelled {
                    try? await Task.sleep(nanoseconds: 6_500_000_000)
                    guard !Task.isCancelled, appState.heroSlides.count > 1 else { break }
                    withAnimation(.easeInOut(duration: 0.55)) {
                        heroIndex = (heroIndex + 1) % appState.heroSlides.count
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func heroCarouselSection() -> some View {
        let slides = appState.heroSlides
        let safeIdx = slides.isEmpty ? 0 : (heroIndex % slides.count)

        VStack(spacing: 10) {
            #if os(iOS)
            TabView(selection: $heroIndex) {
                ForEach(Array(slides.enumerated()), id: \.element.id) { idx, slide in
                    heroBanner(slide.item, badge: slide.badge)
                        .tag(idx)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .frame(height: heroHeight)
            #else
            ZStack {
                heroBanner(slides[safeIdx].item, badge: slides[safeIdx].badge)
                    .id(slides[safeIdx].id)
                    .transition(.asymmetric(insertion: .move(edge: .trailing), removal: .move(edge: .leading)))
            }
            .frame(height: heroHeight)
            .clipped()
            #endif

            if slides.count > 1 {
                HStack(spacing: 8) {
                    #if os(tvOS)
                    Button {
                        withAnimation(.easeInOut(duration: 0.45)) {
                            heroIndex = (safeIdx - 1 + slides.count) % slides.count
                        }
                    } label: {
                        Image(systemName: "chevron.left")
                    }
                    .buttonStyle(.bordered)
                    #endif

                    ForEach(0..<slides.count, id: \.self) { idx in
                        Capsule()
                            .fill(idx == safeIdx ? Color(red: 0.90, green: 0.04, blue: 0.08) : Color.white.opacity(0.28))
                            .frame(width: idx == safeIdx ? 22 : 7, height: 7)
                            .animation(.easeInOut(duration: 0.25), value: safeIdx)
                            #if os(iOS)
                            .onTapGesture {
                                withAnimation(.easeInOut(duration: 0.45)) { heroIndex = idx }
                            }
                            #endif
                    }

                    #if os(tvOS)
                    Button {
                        withAnimation(.easeInOut(duration: 0.45)) {
                            heroIndex = (safeIdx + 1) % slides.count
                        }
                    } label: {
                        Image(systemName: "chevron.right")
                    }
                    .buttonStyle(.bordered)
                    #endif
                }
                .frame(maxWidth: .infinity)
            }
        }
    }

    @ViewBuilder
    private func heroBanner(_ item: MetaPreview, badge: String?) -> some View {
        let isCompactPhone: Bool = {
            #if os(tvOS)
            return false
            #else
            return hSizeClass != .regular
            #endif
        }()
        let isTV: Bool = {
            #if os(tvOS)
            return true
            #else
            return false
            #endif
        }()
        let heroImgURL = isCompactPhone ? (item.poster ?? item.background ?? "") : (item.background ?? item.poster ?? "")

        ZStack(alignment: isCompactPhone ? .bottom : .bottomLeading) {
            AsyncImage(url: URL(string: heroImgURL)) { phase in
                switch phase {
                case .success(let image):
                    image.resizable().aspectRatio(contentMode: .fill)
                default:
                    Rectangle().fill(Color.white.opacity(0.08))
                }
            }
            .frame(height: heroHeight)
            .clipped()
            .overlay(
                ZStack {
                    LinearGradient(
                        colors: [.clear, Color.black.opacity(0.28), Color(red: 0.05, green: 0.05, blue: 0.07).opacity(0.98)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    if !isCompactPhone {
                        // Vignette latérale gauche façon Netflix Grand Écran (iPad & Apple TV)
                        LinearGradient(
                            colors: [Color(red: 0.05, green: 0.05, blue: 0.07).opacity(0.88), Color.black.opacity(0.35), .clear],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    }
                }
            )

            VStack(alignment: isCompactPhone ? .center : .leading, spacing: isTV ? 14 : 10) {
                if let badge, !badge.isEmpty {
                    Text(badge.uppercased())
                        .font(isTV ? .caption.bold() : .caption2.bold())
                        .tracking(0.6)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Color(red: 0.90, green: 0.04, blue: 0.08).opacity(0.92))
                        .foregroundStyle(.white)
                        .clipShape(Capsule())
                }

                if !isCompactPhone {
                    HStack(spacing: 10) {
                        if let rating = item.imdbRating, !rating.isEmpty {
                            Text("★ \(rating)")
                                .font(isTV ? .headline.bold() : .caption.bold())
                                .foregroundStyle(.green)
                        }
                        if let year = item.releaseInfo, !year.isEmpty {
                            Text(year)
                                .font(isTV ? .headline : .caption)
                                .foregroundStyle(.white.opacity(0.85))
                        }
                        if let genres = item.genres, !genres.isEmpty {
                            Text(StremioClient.translateGenres(genres)?.prefix(3).joined(separator: " • ") ?? "")
                                .font(isTV ? .headline : .caption)
                                .foregroundStyle(.white.opacity(0.82))
                        }
                    }
                }

                Text(item.name)
                    .font(heroTitleFont)
                    .foregroundStyle(.white)
                    .multilineTextAlignment(isCompactPhone ? .center : .leading)
                    .lineLimit(2)
                    .frame(maxWidth: isTV ? 820 : (isCompactPhone ? .infinity : 540), alignment: isCompactPhone ? .center : .leading)

                if isCompactPhone {
                    if let genres = item.genres, !genres.isEmpty {
                        Text(StremioClient.translateGenres(genres)?.prefix(3).joined(separator: " • ") ?? "")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.white.opacity(0.88))
                    }
                } else if let desc = item.description, !desc.isEmpty {
                    Text(desc)
                        .font(isTV ? .callout : .subheadline)
                        .foregroundStyle(.white.opacity(0.88))
                        .lineLimit(isTV ? 3 : 2)
                        .frame(maxWidth: isTV ? 760 : 520, alignment: .leading)
                }

                HStack(spacing: isTV ? 18 : 12) {
                    NavigationLink(destination: DetailView(preview: item)) {
                        Label(item.type == "movie" ? "Lecture" : "Épisodes", systemImage: "play.fill")
                            .font(isTV ? .headline.bold() : .subheadline.bold())
                            .frame(maxWidth: isCompactPhone ? .infinity : nil)
                            .padding(.horizontal, isTV ? 34 : 22)
                            .padding(.vertical, isTV ? 16 : 12)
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
                        Label("Ma liste", systemImage: appState.isFavorite(item) ? "checkmark" : "plus")
                            .font(isTV ? .headline.bold() : .subheadline.bold())
                            .frame(maxWidth: isCompactPhone ? .infinity : nil)
                            .padding(.horizontal, isTV ? 28 : 20)
                            .padding(.vertical, isTV ? 16 : 12)
                            .background(Color.white.opacity(0.22))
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
            .frame(maxWidth: .infinity, alignment: isCompactPhone ? .center : .leading)
            .padding(isTV ? 42 : (isCompactPhone ? 18 : 28))
        }
        .clipShape(RoundedRectangle(cornerRadius: isTV ? 20 : 16))
        .overlay(
            RoundedRectangle(cornerRadius: isTV ? 20 : 16)
                .stroke(Color.white.opacity(0.10), lineWidth: 1)
        )
    }

    private var heroHeight: CGFloat {
        #if os(tvOS)
        return 540
        #else
        return hSizeClass == .regular ? 440 : 420
        #endif
    }

    private var heroTitleFont: Font {
        #if os(tvOS)
        return .system(size: 52, weight: .black)
        #else
        return hSizeClass == .regular ? .system(size: 36, weight: .black) : .title2.bold()
        #endif
    }

    private var avatarHeaderSize: CGFloat {
        #if os(tvOS)
        return 48
        #else
        return 34
        #endif
    }

    private var rowSpacing: CGFloat {
        #if os(tvOS)
        return 32
        #else
        return 14
        #endif
    }
}
