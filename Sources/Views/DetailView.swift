import SwiftUI
import UIKit

struct PlaybackRequest: Identifiable {
    let id = UUID()
    let preview: MetaPreview
    let streams: [StremioStream]
    let startIndex: Int
    let subtitles: [StremioSubtitle]
    let selectedSubtitle: StremioSubtitle?
    let title: String
    let episodeId: String?
    let episodeTitle: String?
    let allEpisodes: [VideoEpisode]
    let startAtSeconds: Double
}

struct DetailView: View {
    @EnvironmentObject var appState: AppState
    let preview: MetaPreview
    var autoResumeEpisodeId: String? = nil

    @State private var detail: MetaDetail?
    @State private var streams: [StremioStream] = []
    @State private var subtitles: [StremioSubtitle] = []
    @State private var selectedSubtitle: StremioSubtitle?
    @State private var isLoading = true
    @State private var selectedSeason: Int = 1
    @State private var selectedEpisodeId: String?
    @State private var activePlayback: PlaybackRequest?
    @State private var errorMessage: String?

    private var playableStreams: [StremioStream] {
        streams.filter { $0.playableURL != nil }
    }

    private var sortedAllEpisodes: [VideoEpisode] {
        (detail?.videos ?? []).sorted { lhs, rhs in
            let s1 = lhs.season ?? 1
            let s2 = rhs.season ?? 1
            if s1 != s2 { return s1 < s2 }
            return (lhs.episode ?? 0) < (rhs.episode ?? 0)
        }
    }

    private var currentEpisodeObj: VideoEpisode? {
        guard let epId = selectedEpisodeId else { return nil }
        return sortedAllEpisodes.first { $0.id == epId }
    }

    private var savedResumeSeconds: Double {
        appState.savedPosition(for: preview.uniqueKey, episodeId: selectedEpisodeId)
    }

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
                        if !playableStreams.isEmpty {
                            Button {
                                launchPlayer(startIndex: 0, resume: savedResumeSeconds > 15)
                            } label: {
                                Label(
                                    savedResumeSeconds > 15 ? "Reprendre (\(formatShortTime(savedResumeSeconds)))" : "Lecture rapide",
                                    systemImage: "play.fill"
                                )
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(.red)
                            .accessibilityHint("Lance immédiatement la meilleure source avec lecture MKV native, bascule automatique et sous-titres vocaux.")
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

                    // Subtitles selector (for VoiceOver / Spoken French subtitles)
                    if !subtitles.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Image(systemName: "captions.bubble.fill")
                                    .foregroundStyle(.red)
                                Text("Sous-titres adaptés & vocaux (\(subtitles.filter(\.isFrench).count) FR disponibles)")
                                    .font(.headline)
                                    .foregroundStyle(.white)
                            }
                            .padding(.horizontal)

                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 10) {
                                    Button("Désactivés") {
                                        selectedSubtitle = nil
                                    }
                                    .buttonStyle(.borderedProminent)
                                    .tint(selectedSubtitle == nil ? .red : .gray.opacity(0.3))

                                    ForEach(Array(subtitles.prefix(8).enumerated()), id: \.element.id) { idx, sub in
                                        Button("\(sub.displayLabel) #\(idx + 1)") {
                                            selectedSubtitle = sub
                                        }
                                        .buttonStyle(.borderedProminent)
                                        .tint(selectedSubtitle?.id == sub.id ? .red : .gray.opacity(0.3))
                                    }
                                }
                                .padding(.horizontal)
                            }
                        }
                    }

                    // Series episodes selector
                    if !sortedAllEpisodes.isEmpty {
                        let rawSeasons = Array(Set(sortedAllEpisodes.compactMap(\.season))).sorted()
                        let seasons = rawSeasons.filter { $0 > 0 } + rawSeasons.filter { $0 == 0 }
                        if !seasons.isEmpty {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 10) {
                                    ForEach(seasons, id: \.self) { season in
                                        Button(season == 0 ? "Spéciaux" : "Saison \(season)") {
                                            selectedSeason = season
                                        }
                                        .buttonStyle(.borderedProminent)
                                        .tint(selectedSeason == season ? .red : .gray.opacity(0.3))
                                    }
                                }
                                .padding(.horizontal)
                            }
                        }

                        let seasonVideos = sortedAllEpisodes.filter { ($0.season ?? 1) == selectedSeason }

                        VStack(alignment: .leading, spacing: 10) {
                            Text("Épisodes (\(seasonVideos.count))")
                                .font(.headline)
                                .foregroundStyle(.white)
                                .padding(.horizontal)

                            ForEach(seasonVideos) { ep in
                                Button {
                                    selectedEpisodeId = ep.id
                                    Task { await loadStreamsAndSubtitles(for: ep.id, autoPlay: appState.autoPlayFirstStream) }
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
                        Text("Sources disponibles (\(playableStreams.count))")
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
                        } else if playableStreams.isEmpty {
                            Text("Aucun flux trouvé pour cet identifiant (\(selectedEpisodeId ?? detail?.id ?? preview.id)).")
                                .foregroundStyle(.secondary)
                                .padding(.horizontal)
                        } else {
                            ForEach(Array(playableStreams.enumerated()), id: \.element.id) { idx, stream in
                                Button {
                                    launchPlayer(startIndex: idx, resume: savedResumeSeconds > 15)
                                } label: {
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text("#\(idx + 1) • \(stream.displayName)")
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
                                .accessibilityLabel("Source \(idx + 1), \(stream.displayName), \(stream.displayDetails)")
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
        .fullScreenCover(item: $activePlayback) { req in
            PlayerScreen(request: req)
                .environmentObject(appState)
        }
    }

    private var backdropHeight: CGFloat {
        #if os(tvOS)
        return 420
        #else
        return 260
        #endif
    }

    private func formatShortTime(_ secs: Double) -> String {
        let total = max(0, Int(secs))
        let m = total / 60
        let s = total % 60
        return String(format: "%d:%02d", m, s)
    }

    private func launchPlayer(startIndex: Int, resume: Bool) {
        let list = playableStreams
        guard !list.isEmpty else { return }
        let safeIdx = max(0, min(startIndex, list.count - 1))
        let displayTitle: String
        if let ep = currentEpisodeObj {
            displayTitle = "\(detail?.name ?? preview.name) — \(ep.displayTitle)"
        } else {
            displayTitle = detail?.name ?? preview.name
        }
        activePlayback = PlaybackRequest(
            preview: preview,
            streams: list,
            startIndex: safeIdx,
            subtitles: subtitles,
            selectedSubtitle: selectedSubtitle,
            title: displayTitle,
            episodeId: selectedEpisodeId,
            episodeTitle: currentEpisodeObj?.displayTitle,
            allEpisodes: sortedAllEpisodes,
            startAtSeconds: resume ? savedResumeSeconds : 0
        )
    }

    private func loadAll() async {
        guard let base = appState.activeBaseURL else { return }
        isLoading = true
        errorMessage = nil
        var streamLookupId = preview.id

        let baseMeta = (try? await StremioClient.shared.fetchMeta(base: base, type: preview.type, id: preview.id))
            ?? MetaDetail(
                id: preview.id,
                type: preview.type,
                name: preview.name,
                poster: preview.poster,
                background: preview.background,
                description: preview.description,
                releaseInfo: preview.releaseInfo,
                imdbRating: preview.imdbRating,
                genres: preview.genres,
                runtime: nil,
                videos: nil
            )

        let enriched = await StremioClient.shared.enrichFrench(meta: baseMeta, apiKey: appState.activeProfile?.tmdbApiKey)
        detail = enriched.detail
        streamLookupId = enriched.streamId

        if let videos = enriched.detail.videos, !videos.isEmpty {
            let seasons = videos.compactMap(\.season)
            let preferredSeason = seasons.filter { $0 > 0 }.min() ?? seasons.min() ?? 1

            if let resumeEp = autoResumeEpisodeId,
               let match = videos.first(where: { $0.id == resumeEp }) {
                selectedSeason = match.season ?? preferredSeason
                selectedEpisodeId = match.id
                await loadStreamsAndSubtitles(for: match.id, autoPlay: true)
                return
            }

            selectedSeason = preferredSeason
            let firstSeasonEp = videos
                .filter { ($0.season ?? 1) == preferredSeason }
                .sorted { ($0.episode ?? 0) < ($1.episode ?? 0) }
                .first ?? videos.first

            if let ep = firstSeasonEp {
                selectedEpisodeId = ep.id
                await loadStreamsAndSubtitles(for: ep.id, autoPlay: false)
                return
            }
        }
        await loadStreamsAndSubtitles(for: streamLookupId, autoPlay: autoResumeEpisodeId != nil)
    }

    private func loadStreamsAndSubtitles(for targetId: String, autoPlay: Bool = false) async {
        guard let base = appState.activeBaseURL else { return }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        async let fetchedStreams = StremioClient.shared.fetchStreams(base: base, type: preview.type, id: targetId)
        async let fetchedSubs = try? StremioClient.shared.fetchSubtitles(base: base, type: preview.type, id: targetId)

        do {
            streams = try await fetchedStreams
        } catch {
            errorMessage = error.localizedDescription
        }

        let subs = await fetchedSubs ?? []
        subtitles = subs
        selectedSubtitle = subs.first(where: \.isFrench) ?? subs.first

        if autoPlay, !playableStreams.isEmpty {
            launchPlayer(startIndex: 0, resume: savedResumeSeconds > 15)
        }
    }
}

struct PlayerScreen: View {
    @EnvironmentObject var appState: AppState
    let request: PlaybackRequest

    @Environment(\.dismiss) private var dismiss
    @StateObject private var vlc = VLCPlayerController()
    @StateObject private var subtitleController = SubtitleVoiceController()

    @State private var activeStreams: [StremioStream] = []
    @State private var activeSubtitles: [StremioSubtitle] = []
    @State private var activeSelectedSub: StremioSubtitle?
    @State private var activeEpisodeId: String?
    @State private var activeEpisodeTitle: String?
    @State private var activeTitle: String = ""

    @State private var currentIndex: Int = 0
    @State private var triedCount: Int = 0
    @State private var statusMessage: String = ""
    @State private var showSourcesSheet = false
    @State private var showAudioSheet = false
    @State private var showSubtitlesSheet = false
    @State private var showControls = true
    @State private var failoverTask: Task<Void, Never>?
    @State private var hideControlsTask: Task<Void, Never>?
    @State private var lastProgressSavedAt: Date = .distantPast

    private var nextEpisode: VideoEpisode? {
        guard let epId = activeEpisodeId,
              let idx = request.allEpisodes.firstIndex(where: { $0.id == epId }),
              idx + 1 < request.allEpisodes.count else { return nil }
        return request.allEpisodes[idx + 1]
    }

    var body: some View {
        ZStack {
            VLCVideoSurface(controller: vlc)
                .ignoresSafeArea()
                #if os(iOS)
                .onTapGesture {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        showControls.toggle()
                    }
                    if showControls { scheduleAutoHideControls() }
                }
                #endif

            if vlc.isBuffering {
                ProgressView("Chargement du flux MKV/MP4...")
                    .tint(.red)
                    .foregroundStyle(.white)
                    .padding(18)
                    .background(Color.black.opacity(0.78))
                    .clipShape(RoundedRectangle(cornerRadius: 12))
            }

            VStack {
                if showControls {
                    HStack(spacing: 8) {
                        #if os(iOS)
                        Button {
                            persistProgressNow()
                            dismiss()
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.title)
                                .foregroundStyle(.white.opacity(0.92))
                        }
                        .accessibilityLabel("Fermer le lecteur")
                        #endif

                        VStack(alignment: .leading, spacing: 2) {
                            Text(activeTitle)
                                .font(.caption.bold())
                                .foregroundStyle(.white)
                                .lineLimit(1)
                            if !statusMessage.isEmpty {
                                Text(statusMessage)
                                    .font(.caption2.bold())
                                    .foregroundStyle(.yellow)
                                    .lineLimit(1)
                            }
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Color.black.opacity(0.76))
                        .clipShape(RoundedRectangle(cornerRadius: 10))

                        Spacer()

                        if vlc.audioTracks.count > 1 {
                            Button {
                                showAudioSheet = true
                            } label: {
                                Label("Audio", systemImage: "waveform")
                                    .font(.caption.bold())
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 8)
                                    .background(Color.black.opacity(0.78))
                                    .foregroundStyle(.white)
                                    .clipShape(Capsule())
                            }
                            .accessibilityLabel("Choisir la piste audio")
                        }

                        Button {
                            showSubtitlesSheet = true
                        } label: {
                            Label("ST", systemImage: "captions.bubble.fill")
                                .font(.caption.bold())
                                .padding(.horizontal, 10)
                                .padding(.vertical, 8)
                                .background(Color.black.opacity(0.78))
                                .foregroundStyle(.white)
                                .clipShape(Capsule())
                        }
                        .accessibilityLabel("Régler les sous-titres, taille et décalage")

                        if activeStreams.count > 1 {
                            Button {
                                switchToNextSource(manual: true)
                            } label: {
                                Label("Suiv.", systemImage: "forward.end.fill")
                                    .font(.caption.bold())
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 8)
                                    .background(Color.black.opacity(0.78))
                                    .foregroundStyle(.white)
                                    .clipShape(Capsule())
                            }
                            .accessibilityLabel("Passer à la source suivante")

                            Button {
                                showSourcesSheet = true
                            } label: {
                                Label("\(currentIndex + 1)/\(activeStreams.count)", systemImage: "list.bullet")
                                    .font(.caption.bold())
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 8)
                                    .background(Color.black.opacity(0.78))
                                    .foregroundStyle(.white)
                                    .clipShape(Capsule())
                            }
                            .accessibilityLabel("Choisir une autre source")
                        }

                        Button {
                            subtitleController.isReadingEnabled.toggle()
                            if !subtitleController.isReadingEnabled {
                                subtitleController.stopSpeaking()
                            }
                        } label: {
                            Label(
                                subtitleController.isReadingEnabled ? "Voix ON" : "Voix OFF",
                                systemImage: subtitleController.isReadingEnabled ? "speaker.wave.2.fill" : "speaker.slash.fill"
                            )
                            .font(.caption.bold())
                            .padding(.horizontal, 10)
                            .padding(.vertical, 8)
                            .background(subtitleController.isReadingEnabled ? Color.red.opacity(0.92) : Color.black.opacity(0.78))
                            .foregroundStyle(.white)
                            .clipShape(Capsule())
                        }
                        .accessibilityLabel(subtitleController.isReadingEnabled ? "Lecture vocale des sous-titres activée" : "Lecture vocale des sous-titres désactivée")
                    }
                    .padding()
                }

                Spacer()

                // Sous-titres adaptés haute lisibilité (taille configurable pour déficience visuelle)
                if !subtitleController.currentText.isEmpty {
                    Text(subtitleController.currentText)
                        .font(.system(size: baseSubtitlePointSize * appState.subtitleFontScale, weight: .bold))
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 10)
                        .background(Color.black.opacity(0.86))
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                        .shadow(color: .black.opacity(0.8), radius: 6)
                        .padding(.horizontal, 22)
                        .padding(.bottom, showControls ? 8 : subtitleBottomPadding)
                        .accessibilityHidden(true)
                }

                if showControls {
                    VStack(spacing: 10) {
                        #if os(iOS)
                        if vlc.durationSeconds > 1 {
                            HStack(spacing: 10) {
                                Text(formatTime(vlc.currentTimeSeconds))
                                    .font(.caption2.monospacedDigit())
                                    .foregroundStyle(.white)
                                Slider(
                                    value: Binding(
                                        get: { vlc.currentTimeSeconds },
                                        set: { vlc.seek(toSeconds: $0) }
                                    ),
                                    in: 0...max(vlc.durationSeconds, 1)
                                )
                                .tint(.red)
                                Text(formatTime(vlc.durationSeconds))
                                    .font(.caption2.monospacedDigit())
                                    .foregroundStyle(.white)
                            }
                            .padding(.horizontal, 16)
                        }
                        #else
                        if vlc.durationSeconds > 1 {
                            HStack(spacing: 12) {
                                Text(formatTime(vlc.currentTimeSeconds))
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(.white)
                                ProgressView(value: min(vlc.currentTimeSeconds, vlc.durationSeconds), total: max(vlc.durationSeconds, 1))
                                    .tint(.red)
                                Text(formatTime(vlc.durationSeconds))
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(.white)
                            }
                            .padding(.horizontal, 40)
                        }
                        #endif

                        HStack(spacing: 22) {
                            Button {
                                vlc.seek(by: -15)
                                scheduleAutoHideControls()
                            } label: {
                                Image(systemName: "gobackward.15")
                                    .font(.title2)
                                    .foregroundStyle(.white)
                            }
                            .accessibilityLabel("Reculer de 15 secondes")

                            Button {
                                vlc.togglePlayPause()
                                scheduleAutoHideControls()
                            } label: {
                                Image(systemName: vlc.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                                    .font(.system(size: 44))
                                    .foregroundStyle(.white)
                            }
                            .accessibilityLabel(vlc.isPlaying ? "Mettre en pause" : "Lire")

                            Button {
                                vlc.seek(by: 15)
                                scheduleAutoHideControls()
                            } label: {
                                Image(systemName: "goforward.15")
                                    .font(.title2)
                                    .foregroundStyle(.white)
                            }
                            .accessibilityLabel("Avancer de 15 secondes")

                            if let nextEp = nextEpisode {
                                Button {
                                    Task { await loadNextEpisode(nextEp) }
                                } label: {
                                    Label("Ép. suivant", systemImage: "chevron.right.2")
                                        .font(.caption.bold())
                                        .foregroundStyle(.white)
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 8)
                                        .background(Color.red.opacity(0.9))
                                        .clipShape(Capsule())
                                }
                                .accessibilityLabel("Passer à l'épisode suivant : \(nextEp.displayTitle)")
                            }

                            #if os(tvOS)
                            Button {
                                withAnimation { showControls = false }
                            } label: {
                                Label("Masquer", systemImage: "eye.slash")
                                    .font(.caption.bold())
                                    .foregroundStyle(.white)
                            }
                            #endif
                        }
                        .padding(.vertical, 8)
                        .padding(.horizontal, 22)
                        .background(Color.black.opacity(0.76))
                        .clipShape(Capsule())
                    }
                    .padding(.bottom, 16)
                }
            }
        }
        #if os(tvOS)
        .onPlayPauseCommand {
            vlc.togglePlayPause()
            showControls = true
        }
        .onExitCommand {
            if !showControls {
                showControls = true
            } else {
                persistProgressNow()
                dismiss()
            }
        }
        #endif
        .sheet(isPresented: $showSourcesSheet) {
            NavigationStack {
                List {
                    ForEach(Array(activeStreams.enumerated()), id: \.element.id) { idx, stream in
                        Button {
                            showSourcesSheet = false
                            playSource(at: idx, resetAttempts: true, startAt: vlc.currentTimeSeconds)
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("#\(idx + 1) • \(stream.displayName)")
                                        .font(.subheadline.bold())
                                        .foregroundStyle(idx == currentIndex ? .red : .primary)
                                    if !stream.displayDetails.isEmpty {
                                        Text(stream.displayDetails)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                            .lineLimit(2)
                                    }
                                }
                                Spacer()
                                if idx == currentIndex {
                                    Image(systemName: "play.circle.fill")
                                        .foregroundStyle(.red)
                                }
                            }
                        }
                    }
                }
                .navigationTitle("Choisir une source")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Fermer") { showSourcesSheet = false }
                    }
                }
            }
        }
        .sheet(isPresented: $showAudioSheet) {
            NavigationStack {
                List {
                    ForEach(vlc.audioTracks) { track in
                        Button {
                            vlc.selectAudioTrack(track.id)
                            showAudioSheet = false
                        } label: {
                            HStack {
                                Text(track.name)
                                    .foregroundStyle(track.id == vlc.currentAudioTrackId ? .red : .primary)
                                Spacer()
                                if track.id == vlc.currentAudioTrackId {
                                    Image(systemName: "checkmark")
                                        .foregroundStyle(.red)
                                }
                            }
                        }
                    }
                }
                .navigationTitle("Piste audio")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Fermer") { showAudioSheet = false }
                    }
                }
            }
        }
        .sheet(isPresented: $showSubtitlesSheet) {
            NavigationStack {
                Form {
                    Section("Synchronisation (décalage : \(String(format: "%+.1fs", subtitleController.timeOffset)))") {
                        HStack(spacing: 10) {
                            ForEach([-1.0, -0.5, 0.0, 0.5, 1.0], id: \.self) { delta in
                                Button(delta == 0 ? "0s" : String(format: "%+.1fs", delta)) {
                                    if delta == 0 {
                                        subtitleController.timeOffset = 0
                                    } else {
                                        subtitleController.timeOffset += delta
                                    }
                                }
                                .buttonStyle(.borderedProminent)
                                .tint(delta == 0 ? .gray : .red)
                            }
                        }
                    }

                    Section("Taille des sous-titres adaptés") {
                        Picker("Taille", selection: $appState.subtitleFontScale) {
                            Text("Normal").tag(1.0)
                            Text("Grand").tag(1.15)
                            Text("Très grand").tag(1.35)
                            Text("Géant (malvoyant)").tag(1.6)
                        }
                        .onChange(of: appState.subtitleFontScale) { _, _ in
                            appState.saveAccessibilitySettings()
                        }
                    }

                    Section("Sous-titres AIOStreams (avec lecture vocale VoiceOver)") {
                        Button {
                            activeSelectedSub = nil
                            subtitleController.clearSubtitles()
                            showSubtitlesSheet = false
                        } label: {
                            HStack {
                                Text("Désactiver les sous-titres vocaux")
                                Spacer()
                                if activeSelectedSub == nil {
                                    Image(systemName: "checkmark").foregroundStyle(.red)
                                }
                            }
                        }

                        ForEach(Array(activeSubtitles.prefix(12).enumerated()), id: \.element.id) { idx, sub in
                            Button {
                                activeSelectedSub = sub
                                vlc.disableEmbeddedSubtitles()
                                showSubtitlesSheet = false
                                Task { await subtitleController.load(from: sub.url) }
                            } label: {
                                HStack {
                                    Text("\(sub.displayLabel) #\(idx + 1)")
                                        .foregroundStyle(activeSelectedSub?.id == sub.id ? .red : .primary)
                                    Spacer()
                                    if activeSelectedSub?.id == sub.id {
                                        Image(systemName: "checkmark").foregroundStyle(.red)
                                    }
                                }
                            }
                        }
                    }

                    if !vlc.embeddedSubtitleTracks.isEmpty {
                        Section("Sous-titres intégrés au fichier MKV (visuels)") {
                            Button("Désactiver piste MKV") {
                                vlc.disableEmbeddedSubtitles()
                                showSubtitlesSheet = false
                            }
                            ForEach(vlc.embeddedSubtitleTracks) { track in
                                Button {
                                    activeSelectedSub = nil
                                    subtitleController.clearSubtitles()
                                    vlc.selectEmbeddedSubtitle(track.id)
                                    showSubtitlesSheet = false
                                } label: {
                                    HStack {
                                        Text(track.name)
                                            .foregroundStyle(vlc.currentEmbeddedSubId == track.id ? .red : .primary)
                                        Spacer()
                                        if vlc.currentEmbeddedSubId == track.id {
                                            Image(systemName: "checkmark").foregroundStyle(.red)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
                .navigationTitle("Sous-titres & Voix")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Fermer") { showSubtitlesSheet = false }
                    }
                }
            }
        }
        .onAppear {
            activeStreams = request.streams
            activeSubtitles = request.subtitles
            activeSelectedSub = request.selectedSubtitle
            activeEpisodeId = request.episodeId
            activeEpisodeTitle = request.episodeTitle
            activeTitle = request.title

            subtitleController.configure(
                enabled: appState.autoReadSubtitles,
                mode: appState.subtitleReadMode,
                rate: appState.subtitleSpeechRate
            )
            subtitleController.prepareAudioSession()
            vlc.onTimeUpdate = { [weak subtitleController] secs, dur, playing in
                subtitleController?.updateExternalTime(seconds: secs, isPlaying: playing)
                if playing && Date().timeIntervalSince(lastProgressSavedAt) >= 10 {
                    lastProgressSavedAt = Date()
                    appState.saveProgress(
                        item: request.preview,
                        episodeId: activeEpisodeId,
                        episodeTitle: activeEpisodeTitle,
                        position: secs,
                        duration: dur
                    )
                }
            }
            playSource(at: request.startIndex, resetAttempts: true, startAt: request.startAtSeconds)
            scheduleAutoHideControls()
        }
        .task {
            if let subURL = request.selectedSubtitle?.url {
                await subtitleController.load(from: subURL)
            }
        }
        .onDisappear {
            persistProgressNow()
            failoverTask?.cancel()
            hideControlsTask?.cancel()
            vlc.onTimeUpdate = nil
            vlc.stop()
            subtitleController.detach()
        }
    }

    private func persistProgressNow() {
        appState.saveProgress(
            item: request.preview,
            episodeId: activeEpisodeId,
            episodeTitle: activeEpisodeTitle,
            position: vlc.currentTimeSeconds,
            duration: vlc.durationSeconds
        )
    }

    private func scheduleAutoHideControls() {
        #if os(iOS)
        hideControlsTask?.cancel()
        // Accessibilité : ne jamais masquer automatiquement les contrôles si VoiceOver est actif
        guard !UIAccessibility.isVoiceOverRunning else { return }
        hideControlsTask = Task {
            try? await Task.sleep(nanoseconds: 5_000_000_000)
            if !Task.isCancelled {
                await MainActor.run {
                    if vlc.isPlaying && !showSourcesSheet && !showAudioSheet && !showSubtitlesSheet {
                        withAnimation(.easeOut(duration: 0.25)) {
                            showControls = false
                        }
                    }
                }
            }
        }
        #endif
    }

    private func loadNextEpisode(_ ep: VideoEpisode) async {
        guard let base = appState.activeBaseURL else { return }
        persistProgressNow()
        statusMessage = "Chargement de \(ep.displayTitle)..."
        vlc.stop()
        subtitleController.clearSubtitles()

        async let fetchedStreams = try? StremioClient.shared.fetchStreams(base: base, type: request.preview.type, id: ep.id)
        async let fetchedSubs = try? StremioClient.shared.fetchSubtitles(base: base, type: request.preview.type, id: ep.id)

        let newStreams = (await fetchedStreams ?? []).filter { $0.playableURL != nil }
        let newSubs = await fetchedSubs ?? []

        guard !newStreams.isEmpty else {
            statusMessage = "Aucun flux trouvé pour \(ep.displayTitle)."
            return
        }

        activeEpisodeId = ep.id
        activeEpisodeTitle = ep.displayTitle
        activeTitle = "\(request.preview.name) — \(ep.displayTitle)"
        activeStreams = newStreams
        activeSubtitles = newSubs
        activeSelectedSub = newSubs.first(where: \.isFrench) ?? newSubs.first

        if let subURL = activeSelectedSub?.url {
            await subtitleController.load(from: subURL)
        }
        playSource(at: 0, resetAttempts: true, startAt: 0)
    }

    private func playSource(at idx: Int, resetAttempts: Bool, startAt: Double = 0) {
        failoverTask?.cancel()
        guard idx >= 0, idx < activeStreams.count, let url = activeStreams[idx].playableURL else {
            return
        }

        currentIndex = idx
        triedCount = resetAttempts ? 1 : (triedCount + 1)
        let stream = activeStreams[idx]
        statusMessage = "Source \(idx + 1)/\(activeStreams.count) • \(stream.displayName)"

        vlc.play(
            url: url,
            startAtSeconds: startAt,
            preferFrenchAudio: appState.preferFrenchAudio,
            hasExternalSubtitles: activeSelectedSub != nil
        )

        // Bascule automatique : si VLC signale une erreur ou ne démarre pas sous 7 s, essai du flux suivant
        failoverTask = Task {
            for _ in 0..<14 {
                try? await Task.sleep(nanoseconds: 500_000_000)
                if Task.isCancelled { return }
                let outcome = await MainActor.run { () -> String in
                    if vlc.didFail { return "failed" }
                    if vlc.isPlaying && vlc.currentTimeSeconds > 0.3 { return "playing" }
                    return "loading"
                }
                if outcome == "failed" {
                    await MainActor.run { switchToNextSource(manual: false) }
                    return
                }
                if outcome == "playing" {
                    try? await Task.sleep(nanoseconds: 2_000_000_000)
                    if !Task.isCancelled {
                        await MainActor.run { statusMessage = "" }
                    }
                    return
                }
            }

            if !Task.isCancelled {
                await MainActor.run {
                    if !vlc.isPlaying && vlc.currentTimeSeconds < 0.3 {
                        switchToNextSource(manual: false)
                    } else {
                        statusMessage = ""
                    }
                }
            }
        }
    }

    private func switchToNextSource(manual: Bool) {
        guard activeStreams.count > 1 else {
            statusMessage = "Source indisponible."
            return
        }
        let maxAttempts = min(activeStreams.count, 10)
        if !manual && triedCount >= maxAttempts {
            statusMessage = "Aucune source lisible (\(maxAttempts) testées). Ouvrez Sources."
            return
        }
        let nextIdx = (currentIndex + 1) % activeStreams.count
        if !manual {
            statusMessage = "Flux #\(currentIndex + 1) en échec → essai #\(nextIdx + 1)..."
        }
        playSource(at: nextIdx, resetAttempts: manual, startAt: 0)
    }

    private func formatTime(_ secs: Double) -> String {
        let total = max(0, Int(secs))
        let h = total / 3600
        let m = (total % 3600) / 60
        let s = total % 60
        if h > 0 { return String(format: "%d:%02d:%02d", h, m, s) }
        return String(format: "%02d:%02d", m, s)
    }

    private var baseSubtitlePointSize: CGFloat {
        #if os(tvOS)
        return 36
        #else
        return 19
        #endif
    }

    private var subtitleBottomPadding: CGFloat {
        #if os(tvOS)
        return 64
        #else
        return 34
        #endif
    }
}
