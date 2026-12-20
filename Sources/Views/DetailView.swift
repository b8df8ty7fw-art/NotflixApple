import SwiftUI
import AVKit

struct PlaybackRequest: Identifiable {
    let id = UUID()
    let streams: [StremioStream]
    let startIndex: Int
    let subtitleURL: String?
    let title: String
}

struct DetailView: View {
    @EnvironmentObject var appState: AppState
    let preview: MetaPreview

    @State private var detail: MetaDetail?
    @State private var streams: [StremioStream] = []
    @State private var subtitles: [StremioSubtitle] = []
    @State private var selectedSubtitle: StremioSubtitle?
    @State private var isLoading = true
    @State private var selectedSeason: Int = 1
    @State private var selectedEpisodeId: String?
    @State private var activePlayback: PlaybackRequest?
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
                        if !playableStreams.isEmpty {
                            Button {
                                launchPlayer(startIndex: 0)
                            } label: {
                                Label("Lecture rapide", systemImage: "play.fill")
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(.red)
                            .accessibilityHint("Lance immédiatement la meilleure source avec bascule automatique et lecture vocale des sous-titres si activée.")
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
                                Text("Sous-titres vocaux (\(subtitles.filter(\.isFrench).count) FR disponibles)")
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
                            ForEach(Array(playableStreams.enumerated()), id: \.element.id) { idx, stream in
                                Button {
                                    launchPlayer(startIndex: idx)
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
                                .accessibilityLabel("\(stream.displayName), \(stream.displayDetails)")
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

    private var playableStreams: [StremioStream] {
        streams.filter { $0.playableURL != nil }
    }

    private func launchPlayer(startIndex: Int) {
        let list = playableStreams
        guard !list.isEmpty else { return }
        let safeIdx = max(0, min(startIndex, list.count - 1))
        activePlayback = PlaybackRequest(
            streams: list,
            startIndex: safeIdx,
            subtitleURL: selectedSubtitle?.url,
            title: detail?.name ?? preview.name
        )
    }

    private func loadAll() async {
        guard let base = appState.activeBaseURL else { return }
        isLoading = true
        errorMessage = nil
        var streamLookupId = preview.id
        if let fetched = try? await StremioClient.shared.fetchMeta(base: base, type: preview.type, id: preview.id) {
            let enriched = await StremioClient.shared.enrichFrench(meta: fetched, apiKey: appState.activeProfile?.tmdbApiKey)
            detail = enriched.detail
            streamLookupId = enriched.streamId
            if let firstSeason = enriched.detail.videos?.compactMap(\.season).min() {
                selectedSeason = firstSeason
            }
            if preview.type == "series", let firstEp = enriched.detail.videos?.first {
                selectedEpisodeId = firstEp.id
                await loadStreamsAndSubtitles(for: firstEp.id, autoPlay: false)
                return
            }
        }
        await loadStreamsAndSubtitles(for: streamLookupId, autoPlay: false)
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
            launchPlayer(startIndex: 0)
        }
    }
}

struct PlayerScreen: View {
    @EnvironmentObject var appState: AppState
    let request: PlaybackRequest

    @Environment(\.dismiss) private var dismiss
    @StateObject private var vlc = VLCPlayerController()
    @StateObject private var subtitleController = SubtitleVoiceController()

    @State private var currentIndex: Int = 0
    @State private var triedCount: Int = 0
    @State private var statusMessage: String = ""
    @State private var showSourcesSheet = false
    @State private var showAudioSheet = false
    @State private var showControls = true
    @State private var failoverTask: Task<Void, Never>?

    var body: some View {
        ZStack {
            VLCVideoSurface(controller: vlc)
                .ignoresSafeArea()
                #if os(iOS)
                .onTapGesture {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        showControls.toggle()
                    }
                }
                #endif

            if vlc.isBuffering {
                ProgressView("Chargement du flux MKV/MP4...")
                    .tint(.red)
                    .foregroundStyle(.white)
                    .padding(18)
                    .background(Color.black.opacity(0.75))
                    .clipShape(RoundedRectangle(cornerRadius: 12))
            }

            VStack {
                if showControls {
                    HStack(spacing: 10) {
                        #if os(iOS)
                        Button {
                            dismiss()
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.largeTitle)
                                .foregroundStyle(.white.opacity(0.92))
                        }
                        .accessibilityLabel("Fermer le lecteur")
                        #endif

                        if !statusMessage.isEmpty {
                            Text(statusMessage)
                                .font(.caption.bold())
                                .foregroundStyle(.white)
                                .lineLimit(1)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(Color.black.opacity(0.78))
                                .clipShape(Capsule())
                        }

                        Spacer()

                        if vlc.audioTracks.count > 1 {
                            Button {
                                showAudioSheet = true
                            } label: {
                                Label("Audio", systemImage: "waveform")
                                    .font(.caption.bold())
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 8)
                                    .background(Color.black.opacity(0.78))
                                    .foregroundStyle(.white)
                                    .clipShape(Capsule())
                            }
                            .accessibilityLabel("Choisir la piste audio")
                        }

                        if request.streams.count > 1 {
                            Button {
                                switchToNextSource(manual: true)
                            } label: {
                                Label("Suivante", systemImage: "forward.end.fill")
                                    .font(.caption.bold())
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 8)
                                    .background(Color.black.opacity(0.78))
                                    .foregroundStyle(.white)
                                    .clipShape(Capsule())
                            }
                            .accessibilityLabel("Passer à la source suivante")

                            Button {
                                showSourcesSheet = true
                            } label: {
                                Label("Sources (\(currentIndex + 1)/\(request.streams.count))", systemImage: "list.bullet")
                                    .font(.caption.bold())
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 8)
                                    .background(Color.black.opacity(0.78))
                                    .foregroundStyle(.white)
                                    .clipShape(Capsule())
                            }
                            .accessibilityLabel("Choisir une autre source")
                        }

                        if request.subtitleURL != nil {
                            Button {
                                subtitleController.isReadingEnabled.toggle()
                                if !subtitleController.isReadingEnabled {
                                    subtitleController.stopSpeaking()
                                }
                            } label: {
                                Label(
                                    subtitleController.isReadingEnabled ? "Voix ST : ON" : "Voix ST : OFF",
                                    systemImage: subtitleController.isReadingEnabled ? "speaker.wave.2.fill" : "speaker.slash.fill"
                                )
                                .font(.caption.bold())
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(subtitleController.isReadingEnabled ? Color.red.opacity(0.9) : Color.black.opacity(0.78))
                                .foregroundStyle(.white)
                                .clipShape(Capsule())
                            }
                            .accessibilityLabel(subtitleController.isReadingEnabled ? "Lecture vocale des sous-titres activée" : "Lecture vocale des sous-titres désactivée")
                        }
                    }
                    .padding()
                }

                Spacer()

                // Sous-titres adaptés haute lisibilité (toujours visibles même quand les contrôles sont masqués)
                if !subtitleController.currentText.isEmpty {
                    Text(subtitleController.currentText)
                        .font(subtitleFont)
                        .fontWeight(.bold)
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 10)
                        .background(Color.black.opacity(0.84))
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                        .padding(.horizontal, 24)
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
                        #endif

                        HStack(spacing: 28) {
                            Button {
                                vlc.seek(by: -15)
                            } label: {
                                Image(systemName: "gobackward.15")
                                    .font(.title2)
                                    .foregroundStyle(.white)
                            }
                            .accessibilityLabel("Reculer de 15 secondes")

                            Button {
                                vlc.togglePlayPause()
                            } label: {
                                Image(systemName: vlc.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                                    .font(.system(size: 44))
                                    .foregroundStyle(.white)
                            }
                            .accessibilityLabel(vlc.isPlaying ? "Mettre en pause" : "Lire")

                            Button {
                                vlc.seek(by: 15)
                            } label: {
                                Image(systemName: "goforward.15")
                                    .font(.title2)
                                    .foregroundStyle(.white)
                            }
                            .accessibilityLabel("Avancer de 15 secondes")
                        }
                        .padding(.vertical, 8)
                        .padding(.horizontal, 22)
                        .background(Color.black.opacity(0.72))
                        .clipShape(Capsule())
                    }
                    .padding(.bottom, 16)
                }
            }
        }
        .sheet(isPresented: $showSourcesSheet) {
            NavigationStack {
                List {
                    ForEach(Array(request.streams.enumerated()), id: \.element.id) { idx, stream in
                        Button {
                            showSourcesSheet = false
                            playSource(at: idx, resetAttempts: true)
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
        .onAppear {
            subtitleController.configure(
                enabled: appState.autoReadSubtitles,
                mode: appState.subtitleReadMode,
                rate: appState.subtitleSpeechRate
            )
            subtitleController.prepareAudioSession()
            vlc.onTimeUpdate = { [weak subtitleController] secs, playing in
                subtitleController?.updateExternalTime(seconds: secs, isPlaying: playing)
            }
            playSource(at: request.startIndex, resetAttempts: true)
        }
        .task {
            if let subURL = request.subtitleURL {
                await subtitleController.load(from: subURL)
            }
        }
        .onDisappear {
            failoverTask?.cancel()
            failoverTask = nil
            vlc.onTimeUpdate = nil
            vlc.stop()
            subtitleController.detach()
        }
    }

    private func playSource(at idx: Int, resetAttempts: Bool) {
        failoverTask?.cancel()
        guard idx >= 0, idx < request.streams.count, let url = request.streams[idx].playableURL else {
            return
        }

        currentIndex = idx
        triedCount = resetAttempts ? 1 : (triedCount + 1)
        let stream = request.streams[idx]
        statusMessage = "Source \(idx + 1)/\(request.streams.count) • \(stream.displayName)"

        vlc.play(url: url)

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
        guard request.streams.count > 1 else {
            statusMessage = "Source indisponible."
            return
        }
        let maxAttempts = min(request.streams.count, 10)
        if !manual && triedCount >= maxAttempts {
            statusMessage = "Aucune source lisible (\(maxAttempts) testées). Ouvrez Sources."
            return
        }
        let nextIdx = (currentIndex + 1) % request.streams.count
        if !manual {
            statusMessage = "Flux #\(currentIndex + 1) en échec → essai #\(nextIdx + 1)..."
        }
        playSource(at: nextIdx, resetAttempts: manual)
    }

    private func formatTime(_ secs: Double) -> String {
        let total = max(0, Int(secs))
        let h = total / 3600
        let m = (total % 3600) / 60
        let s = total % 60
        if h > 0 { return String(format: "%d:%02d:%02d", h, m, s) }
        return String(format: "%02d:%02d", m, s)
    }

    private var subtitleFont: Font {
        #if os(tvOS)
        return .title2
        #else
        return .title3
        #endif
    }

    private var subtitleBottomPadding: CGFloat {
        #if os(tvOS)
        return 70
        #else
        return 36
        #endif
    }
}
