import SwiftUI
import AVKit

struct DetailView: View {
    @EnvironmentObject var appState: AppState
    let preview: MetaPreview

    @State private var detail: MetaDetail?
    @State private var streams: [StremioStream] = []
    @State private var isLoading = true
    @State private var selectedSeason: Int = 1
    @State private var selectedEpisodeId: String?
    @State private var activeStreamURL: URL?
    @State private var errorMessage: String?

    var body: some View {
        ZStack {
            Color(red: 0.05, green: 0.05, blue: 0.07).ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    // Header / Backdrop
                    ZStack(alignment: .bottomLeading) {
                        AsyncImage(url: URL(string: detail?.background ?? preview.background ?? preview.poster ?? "")) { phase in
                            switch phase {
                            case .success(let image):
                                image.resizable().aspectRatio(contentMode: .fill)
                            default:
                                Rectangle().fill(Color.white.opacity(0.08))
                            }
                        }
                        .frame(height: backdropHeight)
                        .clipped()
                        .overlay(
                            LinearGradient(
                                colors: [.clear, Color(red: 0.05, green: 0.05, blue: 0.07)],
                                startPoint: .center,
                                endPoint: .bottom
                            )
                        )

                        VStack(alignment: .leading, spacing: 8) {
                            Text(detail?.name ?? preview.name)
                                .font(.largeTitle.bold())
                                .foregroundStyle(.white)

                            HStack(spacing: 12) {
                                if let year = detail?.releaseInfo ?? preview.releaseInfo, !year.isEmpty {
                                    Text(year)
                                }
                                if let genres = detail?.genres ?? preview.genres, !genres.isEmpty {
                                    Text(genres.prefix(3).joined(separator: " • "))
                                }
                                if let rating = detail?.imdbRating ?? preview.imdbRating, !rating.isEmpty {
                                    Text("IMDb \(rating)")
                                        .foregroundStyle(.yellow)
                                }
                            }
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        }
                        .padding()
                    }

                    // Actions
                    HStack(spacing: 12) {
                        if let firstURL = streams.first?.playableURL {
                            Button {
                                activeStreamURL = firstURL
                            } label: {
                                Label("Lecture rapide", systemImage: "play.fill")
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(.red)
                        }

                        Button {
                            appState.toggleFavorite(preview)
                        } label: {
                            Label(appState.isFavorite(preview) ? "Dans Ma liste" : "Ma liste",
                                  systemImage: appState.isFavorite(preview) ? "checkmark" : "plus")
                        }
                        .buttonStyle(.bordered)
                    }
                    .padding(.horizontal)

                    if let desc = detail?.description ?? preview.description, !desc.isEmpty {
                        Text(desc)
                            .font(.body)
                            .foregroundStyle(.white.opacity(0.9))
                            .padding(.horizontal)
                    }

                    // Series episodes selector
                    if let videos = detail?.videos, !videos.isEmpty {
                        let seasons = Array(Set(videos.compactMap(\.season))).sorted()
                        if !seasons.isEmpty {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 10) {
                                    ForEach(seasons, id: \.self) { season in
                                        Button("Saison \(season)") {
                                            selectedSeason = season
                                        }
                                        .buttonStyle(.borderedProminent)
                                        .tint(selectedSeason == season ? .red : .gray.opacity(0.3))
                                    }
                                }
                                .padding(.horizontal)
                            }
                        }

                        let seasonVideos = videos.filter { ($0.season ?? 1) == selectedSeason }
                            .sorted { ($0.episode ?? 0) < ($1.episode ?? 0) }

                        VStack(alignment: .leading, spacing: 10) {
                            Text("Épisodes")
                                .font(.headline)
                                .foregroundStyle(.white)
                                .padding(.horizontal)

                            ForEach(seasonVideos) { ep in
                                Button {
                                    selectedEpisodeId = ep.id
                                    Task { await loadStreams(for: ep.id) }
                                } label: {
                                    HStack {
                                        VStack(alignment: .leading, spacing: 4) {
                                            Text(ep.displayTitle)
                                                .font(.subheadline.bold())
                                                .foregroundStyle(.white)
                                            if let overview = ep.overview, !overview.isEmpty {
                                                Text(overview)
                                                    .font(.caption)
                                                    .foregroundStyle(.secondary)
                                                    .lineLimit(2)
                                            }
                                        }
                                        Spacer()
                                        if selectedEpisodeId == ep.id {
                                            Image(systemName: "play.circle.fill")
                                                .foregroundStyle(.red)
                                        }
                                    }
                                    .padding()
                                    .background(Color.white.opacity(selectedEpisodeId == ep.id ? 0.16 : 0.07))
                                    .clipShape(RoundedRectangle(cornerRadius: 10))
                                }
                                .buttonStyle(.plain)
                                .padding(.horizontal)
                            }
                        }
                    }

                    // Streams section
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Sources disponibles (\(streams.count))")
                            .font(.headline)
                            .foregroundStyle(.white)
                            .padding(.horizontal)

                        if isLoading {
                            ProgressView("Recherche des flux AIOStreams...")
                                .tint(.red)
                                .foregroundStyle(.white)
                                .padding(.horizontal)
                        } else if let errorMessage {
                            Text(errorMessage)
                                .foregroundStyle(.red)
                                .padding(.horizontal)
                        } else if streams.isEmpty {
                            Text("Aucun flux trouvé pour cet identifiant (\(selectedEpisodeId ?? detail?.id ?? preview.id)).")
                                .foregroundStyle(.secondary)
                                .padding(.horizontal)
                        } else {
                            ForEach(streams) { stream in
                                if let url = stream.playableURL {
                                    Button {
                                        activeStreamURL = url
                                    } label: {
                                        VStack(alignment: .leading, spacing: 4) {
                                            Text(stream.displayName)
                                                .font(.subheadline.bold())
                                                .foregroundStyle(.white)
                                            if !stream.displayDetails.isEmpty {
                                                Text(stream.displayDetails)
                                                    .font(.caption)
                                                    .foregroundStyle(.secondary)
                                                    .lineLimit(3)
                                            }
                                        }
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .padding()
                                        .background(Color.white.opacity(0.08))
                                        .clipShape(RoundedRectangle(cornerRadius: 10))
                                    }
                                    .buttonStyle(.plain)
                                    .padding(.horizontal)
                                }
                            }
                        }
                    }
                }
                .padding(.bottom, 40)
            }
        }
        .task {
            await loadAll()
        }
        .fullScreenCover(item: $activeStreamURL) { url in
            PlayerScreen(url: url)
        }
    }

    private var backdropHeight: CGFloat {
        #if os(tvOS)
        return 420
        #else
        return 260
        #endif
    }

    private func loadAll() async {
        guard let base = appState.activeBaseURL else { return }
        isLoading = true
        errorMessage = nil
        do {
            if let fetched = try? await StremioClient.shared.fetchMeta(base: base, type: preview.type, id: preview.id) {
                detail = fetched
                if let firstSeason = fetched.videos?.compactMap(\.season).min() {
                    selectedSeason = firstSeason
                }
                if preview.type == "series", let firstEp = fetched.videos?.first {
                    selectedEpisodeId = firstEp.id
                    await loadStreams(for: firstEp.id)
                    return
                }
            }
            await loadStreams(for: detail?.id ?? preview.id)
        }
    }

    private func loadStreams(for targetId: String) async {
        guard let base = appState.activeBaseURL else { return }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            streams = try await StremioClient.shared.fetchStreams(base: base, type: preview.type, id: targetId)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

extension URL: @retroactive Identifiable {
    public var id: String { absoluteString }
}

struct PlayerScreen: View {
    let url: URL
    @Environment(\.dismiss) private var dismiss
    @State private var player: AVPlayer?

    var body: some View {
        ZStack(alignment: .topLeading) {
            if let player {
                VideoPlayer(player: player)
                    .ignoresSafeArea()
            } else {
                Color.black.ignoresSafeArea()
            }

            #if os(iOS)
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.largeTitle)
                    .foregroundStyle(.white.opacity(0.85))
                    .padding()
            }
            #endif
        }
        .onAppear {
            let p = AVPlayer(url: url)
            player = p
            p.play()
        }
        .onDisappear {
            player?.pause()
            player = nil
        }
    }
}
