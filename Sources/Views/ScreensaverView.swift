import SwiftUI

/// Affiche le logo officiel (typographie originale TMDB / Metahub) d'un film ou d'une série,
/// avec repli propre sur le texte uniquement si aucun logo officiel n'existe.
struct OfficialTitleLogoView: View {
    @EnvironmentObject var appState: AppState
    let item: MetaPreview
    var maxHeight: CGFloat = 110
    var maxWidth: CGFloat = 460
    var fallbackFont: Font = .largeTitle.weight(.black)
    var alignment: Alignment = .leading

    @State private var resolvedLogoURL: String? = nil
    @State private var logoImage: UIImage? = nil
    @State private var failed: Bool = false

    var body: some View {
        Group {
            if let img = logoImage, !failed {
                Image(uiImage: img)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: maxWidth, maxHeight: maxHeight, alignment: alignment)
                    .shadow(color: .black.opacity(0.92), radius: 14, x: 0, y: 4)
            } else {
                Text(item.name)
                    .font(fallbackFont)
                    .foregroundStyle(.white)
                    .multilineTextAlignment(alignment == .center ? .center : .leading)
                    .lineLimit(2)
                    .shadow(color: .black.opacity(0.85), radius: 10, x: 0, y: 3)
                    .frame(maxWidth: maxWidth, alignment: alignment)
            }
        }
        .task(id: item.uniqueKey) {
            failed = false
            logoImage = nil
            let candidate: String?
            if let direct = item.logo, direct.hasPrefix("http") {
                candidate = direct
            } else {
                candidate = await StremioClient.shared.fetchOfficialLogo(for: item, apiKey: appState.effectiveTmdbApiKey)
            }
            resolvedLogoURL = candidate
            guard let raw = candidate, let url = URL(string: raw) else {
                failed = true
                return
            }
            if let cached = PosterImageCache.shared.image(for: raw) {
                logoImage = cached
                return
            }
            do {
                let (data, resp) = try await URLSession.shared.data(from: url)
                if let http = resp as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                    failed = true
                    return
                }
                if let uiImg = UIImage(data: data), uiImg.size.width > 12, uiImg.size.height > 12 {
                    PosterImageCache.shared.store(uiImg, for: raw)
                    logoImage = uiImg
                } else {
                    failed = true
                }
            } catch {
                failed = true
            }
        }
    }
}

/// Écran de veille cinéma pur style Netflix (Apple TV, iPad, iPhone, Mac) :
/// - Affiche UNIQUEMENT l'affiche HD plein écran et le logo officiel du film/série (zéro gros bouton affiché !)
/// - Se quitte instantanément en appuyant sur n'importe quelle touche de la télécommande ou en touchant l'écran.
struct NetflixScreensaverView: View {
    @EnvironmentObject var appState: AppState
    let onDismiss: () -> Void
    let onOpenItem: (MetaPreview) -> Void

    @State private var slides: [MetaPreview] = []
    @State private var currentIndex: Int = 0
    @State private var kenBurnsZoom: Bool = false
    @State private var tickerTask: Task<Void, Never>?
    #if os(tvOS)
    @FocusState private var dismissButtonFocused: Bool
    #endif

    private var isTV: Bool {
        #if os(tvOS)
        return true
        #else
        return false
        #endif
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if !slides.isEmpty {
                let item = slides[currentIndex % slides.count]
                let bgURL = item.background ?? item.poster ?? ""

                CachedAsyncImage(urlString: bgURL) {
                    Color(red: 0.06, green: 0.06, blue: 0.09)
                }
                .id("bg_\(item.uniqueKey)")
                .aspectRatio(contentMode: .fill)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .scaleEffect(kenBurnsZoom ? 1.07 : 1.0)
                .animation(.linear(duration: 10.0), value: kenBurnsZoom)
                .clipped()
                .ignoresSafeArea()
                .transition(.opacity)

                LinearGradient(
                    colors: [
                        Color.clear,
                        Color.clear,
                        Color.black.opacity(0.45),
                        Color.black.opacity(0.88)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .ignoresSafeArea()

                VStack {
                    Spacer()
                    HStack {
                        OfficialTitleLogoView(
                            item: item,
                            maxHeight: isTV ? 190 : 100,
                            maxWidth: isTV ? 640 : 300,
                            fallbackFont: isTV ? .system(size: 56, weight: .black) : .system(size: 30, weight: .black),
                            alignment: .leading
                        )
                        .id("logo_\(item.uniqueKey)")
                        Spacer()
                    }
                    .padding(.horizontal, isTV ? 68 : 26)
                    .padding(.bottom, isTV ? 58 : 40)
                }
            }

            #if os(tvOS)
            // Bouton invisible plein écran focalisé : appuyer sur OK / Retour / Flèches / Play quitte instantanément la veille sans aucun bouton visible !
            Button(action: onDismiss) {
                Color.clear
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .buttonStyle(.plain)
            .focused($dismissButtonFocused)
            #endif
        }
        .contentShape(Rectangle())
        #if os(iOS)
        .onTapGesture { onDismiss() }
        #endif
        #if os(tvOS)
        .onExitCommand { onDismiss() }
        .onPlayPauseCommand { onDismiss() }
        .onMoveCommand { _ in onDismiss() }
        #endif
        .onAppear {
            buildSlides()
            kenBurnsZoom = false
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                kenBurnsZoom = true
                #if os(tvOS)
                dismissButtonFocused = true
                #endif
            }
            startTicker()
        }
        .onDisappear {
            tickerTask?.cancel()
            tickerTask = nil
        }
    }

    private func buildSlides() {
        var built: [MetaPreview] = []
        var seen = Set<String>()

        func add(_ item: MetaPreview) {
            guard !seen.contains(item.uniqueKey) else { return }
            guard (item.background ?? item.poster)?.hasPrefix("http") == true else { return }
            seen.insert(item.uniqueKey)
            built.append(item)
        }

        let recs = appState.recommendedForYou.shuffled()
        let latest = appState.heroSlides.map(\.item)
        let maxCount = max(recs.count, latest.count)
        for i in 0..<maxCount {
            if i < recs.count { add(recs[i]) }
            if i < latest.count { add(latest[i]) }
            if built.count >= 16 { break }
        }
        if built.count < 8 {
            for item in appState.homeRows.flatMap(\.items).shuffled() {
                add(item)
                if built.count >= 16 { break }
            }
        }
        slides = built
        currentIndex = 0
    }

    private func startTicker() {
        tickerTask?.cancel()
        tickerTask = Task {
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 10_000_000_000)
                guard !Task.isCancelled else { break }
                await MainActor.run {
                    guard slides.count > 1 else { return }
                    withAnimation(.easeInOut(duration: 0.9)) {
                        currentIndex = (currentIndex + 1) % slides.count
                        kenBurnsZoom = false
                    }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                        kenBurnsZoom = true
                    }
                }
            }
        }
    }
}
