import SwiftUI

/// Tuile de chaîne TV type Freebox (numéro, badge DIRECT, logo centré, favori, bulle blanche au focus sur Apple TV)
private struct TvFreeboxChannelButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        BodyView(configuration: configuration)
    }

    private struct BodyView: View {
        @Environment(\.isFocused) private var isFocused
        let configuration: Configuration

        var body: some View {
            let active = isFocused || configuration.isPressed
            configuration.label
                .foregroundStyle(active ? .black : .white)
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(active ? Color.white : Color(red: 0.10, green: 0.11, blue: 0.15))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(active ? Color.white : Color.white.opacity(0.13), lineWidth: active ? 4 : 1)
                )
                .shadow(color: active ? Color.white.opacity(0.65) : .clear, radius: active ? 18 : 0)
                .scaleEffect(configuration.isPressed ? 0.97 : (isFocused ? 1.06 : 1.0))
                .zIndex(isFocused ? 12 : 0)
                .animation(.easeOut(duration: 0.12), value: isFocused)
        }
    }
}

struct TvFreeboxChannelCard: View {
    let channel: TvChannelItem
    let displayNumber: Int
    let isFavorite: Bool
    let onTap: () -> Void
    let onToggleFavorite: () -> Void

    private var monogram: String {
        let parts = channel.name
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
        let joined = parts.prefix(2).map { String($0.prefix(3)) }.joined(separator: " ").uppercased()
        return joined.isEmpty ? "TV" : joined
    }

    var body: some View {
        Button(action: onTap) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("\(displayNumber)")
                        .font(.caption.weight(.black))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 3)
                        .background(Color.gray.opacity(0.28))
                        .clipShape(RoundedRectangle(cornerRadius: 7))

                    Spacer()

                    Text("DIRECT")
                        .font(.system(size: 10, weight: .black))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(Color(red: 0.90, green: 0.04, blue: 0.08))
                        .clipShape(RoundedRectangle(cornerRadius: 6))

                    Image(systemName: isFavorite ? "star.fill" : "star")
                        .font(.caption.bold())
                        .foregroundStyle(isFavorite ? .yellow : .secondary)
                }

                ZStack {
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(Color.black.opacity(0.45))

                    if let logo = channel.logo, !logo.isEmpty {
                        CachedAsyncImage(urlString: logo, contentMode: .fit) {
                            Text(monogram)
                                .font(.title3.weight(.black))
                                .foregroundStyle(.white)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                    } else {
                        Text(monogram)
                            .font(.title3.weight(.black))
                            .foregroundStyle(.white)
                    }
                }
                .frame(maxWidth: .infinity)
                .frame(height: logoBoxHeight)
                .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))

                VStack(alignment: .leading, spacing: 2) {
                    Text(channel.name)
                        .font(.subheadline.weight(.heavy))
                        .lineLimit(1)
                    Text(channel.category.isEmpty ? "Chaîne en direct" : channel.category)
                        .font(.caption2)
                        .opacity(0.72)
                        .lineLimit(1)
                }
            }
            .padding(12)
        }
        .buttonStyle(TvFreeboxChannelButtonStyle())
        .contextMenu {
            Button {
                onTap()
            } label: {
                Label("Regarder en direct", systemImage: "play.tv.fill")
            }
            Button {
                onToggleFavorite()
            } label: {
                Label(
                    isFavorite ? "Retirer des Favoris TV" : "Ajouter aux Favoris TV",
                    systemImage: isFavorite ? "star.slash" : "star.fill"
                )
            }
        }
        .accessibilityLabel("Chaîne \(displayNumber), \(channel.name), \(channel.category)")
    }

    private var logoBoxHeight: CGFloat {
        #if os(tvOS)
        return 84
        #else
        return 66
        #endif
    }
}

struct TvFreeboxHomeView: View {
    @EnvironmentObject var appState: AppState
    @Environment(\.openURL) private var openURL
    @State private var showTvUpdateInfo = false

    private var columns: [GridItem] {
        #if os(tvOS)
        return [GridItem(.adaptive(minimum: 270), spacing: 22)]
        #else
        return [GridItem(.adaptive(minimum: 162), spacing: 14)]
        #endif
    }

    private var visibleChannels: [TvChannelItem] {
        switch appState.tvSelectedCategory {
        case "__favs__":
            return appState.tvFavorites
        case "__all__":
            return appState.tvChannels
        default:
            return appState.tvChannels.filter {
                $0.category == appState.tvSelectedCategory || $0.genres.contains(appState.tvSelectedCategory)
            }
        }
    }

    var body: some View {
        ZStack {
            Color(red: 0.05, green: 0.05, blue: 0.07).ignoresSafeArea()

            VStack(spacing: 0) {
                #if os(iOS)
                HStack {
                    HStack(spacing: 8) {
                        PinceflixBrandView(height: 26)
                        Text("TV")
                            .font(.caption.weight(.black))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(Color(red: 0.90, green: 0.04, blue: 0.08))
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                    }
                    Spacer()
                    TopBarProfileButton()
                }
                .padding(.horizontal)
                .padding(.top, 8)
                .padding(.bottom, 6)
                #endif

                if appState.isLoadingTvHome && appState.tvChannels.isEmpty {
                    Spacer()
                    ProgressView("Chargement des chaînes TV en direct...")
                        .tint(.red)
                        .foregroundStyle(.white)
                    Spacer()
                } else {
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 20) {
                            if let newVer = appState.availableUpdateVersion, !appState.updateDismissedForSession {
                                updateBanner(version: newVer)
                            }

                            freeboxHeaderCard

                            categoryBar

                            if visibleChannels.isEmpty {
                                Text(
                                    appState.tvSelectedCategory == "__favs__"
                                        ? "Aucune chaîne favorite. Maintenez OK (ou appui long) sur une chaîne pour l'épingler ici."
                                        : "Aucune chaîne TV trouvée sur les addons de ce profil."
                                )
                                .foregroundStyle(.secondary)
                                .padding(.vertical, 24)
                            } else {
                                LazyVGrid(columns: columns, spacing: 18) {
                                    ForEach(Array(visibleChannels.enumerated()), id: \.element.uniqueKey) { idx, ch in
                                        TvFreeboxChannelCard(
                                            channel: ch,
                                            displayNumber: ch.channelNumber > 0 ? ch.channelNumber : (idx + 1),
                                            isFavorite: appState.isTvFavorite(ch),
                                            onTap: { appState.openTvChannel(ch) },
                                            onToggleFavorite: { appState.toggleTvFavorite(ch) }
                                        )
                                    }
                                }
                            }
                        }
                        .padding(.horizontal, horizontalPadding)
                        .padding(.vertical, 16)
                    }
                }
            }
        }
        .task {
            if appState.tvChannels.isEmpty && !appState.isLoadingTvHome {
                await appState.refreshHome()
            }
        }
        .alert("Mise à jour Pinceflix v\(appState.availableUpdateVersion ?? "")", isPresented: $showTvUpdateInfo) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("La nouvelle version v\(appState.availableUpdateVersion ?? "") est disponible.\n\n\(appState.availableUpdateNotes)\n\nInstallez-la depuis SideStore / AltStore ou GitHub Releases.")
        }
    }

    private var horizontalPadding: CGFloat {
        #if os(tvOS)
        return 42
        #else
        return 16
        #endif
    }

    private var freeboxHeaderCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(Color(red: 1.0, green: 0.17, blue: 0.22))
                        .frame(width: 8, height: 8)
                    Text("EN DIRECT")
                        .font(.caption2.weight(.black))
                        .foregroundStyle(.white)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Color(red: 0.90, green: 0.04, blue: 0.08).opacity(0.28))
                .overlay(Capsule().stroke(Color(red: 0.90, green: 0.04, blue: 0.08), lineWidth: 1))
                .clipShape(Capsule())

                TimelineView(.periodic(from: .now, by: 30)) { ctx in
                    Text(ctx.date, format: .dateTime.hour().minute())
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Color.white.opacity(0.10))
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                }

                Text("\(appState.tvChannels.count) chaînes")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.85))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Color.white.opacity(0.10))
                    .clipShape(RoundedRectangle(cornerRadius: 8))

                Spacer()
            }

            Text("Pinceflix TV — \(appState.activeProfile?.name ?? "Chaînes TV")")
                .font(.title2.weight(.black))
                .foregroundStyle(.white)

            Text("Guide TV en direct sans films ni séries • Appui long sur une chaîne pour l'épingler en Favori TV")
                .font(.caption)
                .foregroundStyle(.white.opacity(0.72))

            HStack(spacing: 12) {
                if let last = appState.lastTvChannel {
                    Button {
                        appState.openTvChannel(last)
                    } label: {
                        Label("Reprendre : \(last.name)", systemImage: "play.fill")
                            .font(.subheadline.bold())
                    }
                    #if os(tvOS)
                    .buttonStyle(PinceflixFocusPillButtonStyle(isSelected: true))
                    #else
                    .buttonStyle(.borderedProminent)
                    .tint(Color(red: 0.90, green: 0.04, blue: 0.08))
                    #endif
                }

                Button {
                    Task { await appState.refreshHome() }
                } label: {
                    Label("Actualiser", systemImage: "arrow.clockwise")
                        .font(.subheadline.weight(.semibold))
                }
                #if os(tvOS)
                .buttonStyle(PinceflixFocusPillButtonStyle())
                #else
                .buttonStyle(.bordered)
                .tint(.white.opacity(0.85))
                #endif
            }

            if !appState.tvStatusMessage.isEmpty {
                Text(appState.tvStatusMessage)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.orange)
            }
        }
        .padding(18)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color(red: 0.10, green: 0.10, blue: 0.15), Color(red: 0.22, green: 0.06, blue: 0.09)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .stroke(Color.white.opacity(0.12), lineWidth: 1)
                )
        )
    }

    private var categoryBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                categoryButton(id: "__all__", label: "Toutes (\(appState.tvChannels.count))", icon: "tv")
                if !appState.tvFavorites.isEmpty {
                    categoryButton(id: "__favs__", label: "Favoris (\(appState.tvFavorites.count))", icon: "star.fill")
                }
                ForEach(appState.tvCategories, id: \.self) { cat in
                    categoryButton(id: cat, label: cat, icon: nil)
                }
            }
            .padding(.vertical, 4)
        }
    }

    @ViewBuilder
    private func categoryButton(id: String, label: String, icon: String?) -> some View {
        let isSel = (appState.tvSelectedCategory == id)
        Button {
            appState.tvSelectedCategory = id
        } label: {
            if let icon {
                Label(label, systemImage: icon).font(.callout.bold())
            } else {
                Text(label).font(.callout.bold())
            }
        }
        .buttonStyle(PinceflixFocusPillButtonStyle(isSelected: isSel, horizontalPadding: 16, verticalPadding: 9))
    }

    @ViewBuilder
    private func updateBanner(version: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Mise à jour Pinceflix v\(version) disponible")
                .font(.headline.bold())
                .foregroundStyle(.white)
            HStack(spacing: 12) {
                Button {
                    #if os(tvOS)
                    showTvUpdateInfo = true
                    #else
                    if let url = appState.availableUpdateURL ?? URL(string: "https://github.com/b8df8ty7fw-art/Pinceflix/releases/latest") {
                        openURL(url)
                    }
                    #endif
                } label: {
                    Label("Mettre à jour maintenant", systemImage: "arrow.down.circle.fill")
                        .font(.subheadline.bold())
                }
                #if os(tvOS)
                .buttonStyle(PinceflixFocusPillButtonStyle(isSelected: true))
                #else
                .buttonStyle(.borderedProminent)
                .tint(Color(red: 0.90, green: 0.04, blue: 0.08))
                #endif

                Button("Plus tard") {
                    appState.updateDismissedForSession = true
                }
                #if os(tvOS)
                .buttonStyle(PinceflixFocusPillButtonStyle())
                #else
                .buttonStyle(.bordered)
                #endif
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color(red: 0.16, green: 0.06, blue: 0.08))
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color(red: 0.90, green: 0.04, blue: 0.08).opacity(0.75), lineWidth: 1.5))
        )
    }
}

struct TvFavoritesView: View {
    @EnvironmentObject var appState: AppState

    private var columns: [GridItem] {
        #if os(tvOS)
        return [GridItem(.adaptive(minimum: 270), spacing: 22)]
        #else
        return [GridItem(.adaptive(minimum: 162), spacing: 14)]
        #endif
    }

    var body: some View {
        ZStack {
            Color(red: 0.05, green: 0.05, blue: 0.07).ignoresSafeArea()
            if appState.tvFavorites.isEmpty {
                Text("Aucune chaîne favorite. Appui long sur une chaîne dans « TV en direct » pour l'épingler ici.")
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(32)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        Text("Favoris TV (\(appState.tvFavorites.count))")
                            .font(.title2.weight(.black))
                            .foregroundStyle(.white)
                        LazyVGrid(columns: columns, spacing: 18) {
                            ForEach(Array(appState.tvFavorites.enumerated()), id: \.element.uniqueKey) { idx, ch in
                                TvFreeboxChannelCard(
                                    channel: ch,
                                    displayNumber: ch.channelNumber > 0 ? ch.channelNumber : (idx + 1),
                                    isFavorite: true,
                                    onTap: { appState.openTvChannel(ch) },
                                    onToggleFavorite: { appState.toggleTvFavorite(ch) }
                                )
                            }
                        }
                    }
                    .padding(24)
                }
            }
        }
    }
}

struct TvSearchView: View {
    @EnvironmentObject var appState: AppState
    @State private var query: String = ""
    @State private var remoteResults: [TvChannelItem] = []
    @State private var isSearching = false

    private var columns: [GridItem] {
        #if os(tvOS)
        return [GridItem(.adaptive(minimum: 270), spacing: 22)]
        #else
        return [GridItem(.adaptive(minimum: 162), spacing: 14)]
        #endif
    }

    private var combinedResults: [TvChannelItem] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let local = q.isEmpty
            ? Array(appState.tvChannels.prefix(40))
            : appState.tvChannels.filter { ch in
                "\(ch.channelNumber) \(ch.name) \(ch.category) \(ch.genres.joined(separator: " "))"
                    .lowercased()
                    .contains(q)
            }
        var seen = Set<String>()
        var out: [TvChannelItem] = []
        for ch in (local + remoteResults) {
            if seen.insert(ch.uniqueKey).inserted { out.append(ch) }
        }
        return out
    }

    var body: some View {
        ZStack {
            Color(red: 0.05, green: 0.05, blue: 0.07).ignoresSafeArea()
            VStack(alignment: .leading, spacing: 16) {
                Text("Rechercher une chaîne TV")
                    .font(.title2.weight(.black))
                    .foregroundStyle(.white)

                HStack(spacing: 12) {
                    TextField("Ex. TF1, Canal+, beIN, M6, Sport...", text: $query)
                        .textFieldStyle(.plain)
                        .padding(12)
                        .background(Color.white.opacity(0.09))
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                        .onSubmit { runRemoteSearch() }

                    Button("Chercher") { runRemoteSearch() }
                        #if os(tvOS)
                        .buttonStyle(PinceflixFocusPillButtonStyle(isSelected: true))
                        #else
                        .buttonStyle(.borderedProminent)
                        .tint(Color(red: 0.90, green: 0.04, blue: 0.08))
                        #endif
                }

                if isSearching {
                    ProgressView("Recherche de chaînes...")
                        .tint(.red)
                }

                Text("\(combinedResults.count) chaîne(s)")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                ScrollView {
                    LazyVGrid(columns: columns, spacing: 18) {
                        ForEach(Array(combinedResults.enumerated()), id: \.element.uniqueKey) { idx, ch in
                            TvFreeboxChannelCard(
                                channel: ch,
                                displayNumber: ch.channelNumber > 0 ? ch.channelNumber : (idx + 1),
                                isFavorite: appState.isTvFavorite(ch),
                                onTap: { appState.openTvChannel(ch) },
                                onToggleFavorite: { appState.toggleTvFavorite(ch) }
                            )
                        }
                    }
                    .padding(.vertical, 6)
                }
            }
            .padding(24)
        }
    }

    private func runRemoteSearch() {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { remoteResults = []; return }
        isSearching = true
        Task {
            let res = await appState.searchTvChannels(query: q)
            await MainActor.run {
                remoteResults = res
                isSearching = false
            }
        }
    }
}
