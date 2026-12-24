import SwiftUI

/// Écran de veille cinéma style Netflix (Apple TV, iPad, iPhone, Mac) :
/// Défile automatiquement toutes les 10 s entre vos recommandations personnalisées (J'aime)
/// et les dernières sorties, avec fond HD plein écran et vrai logo officiel du titre.
struct NetflixScreensaverView: View {
    @EnvironmentObject var appState: AppState
    let onDismiss: () -> Void
    let onOpenItem: (MetaPreview) -> Void

    struct Slide: Identifiable {
        let id: String
        let item: MetaPreview
        let badge: String
        let logoURL: String?
    }

    @State private var slides: [Slide] = []
    @State private var currentIndex: Int = 0
    @State private var kenBurnsZoom: Bool = false
    @State private var tickerTask: Task<Void, Never>?
    #if os(tvOS)
    @FocusState private var openFocused: Bool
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
                let slide = slides[currentIndex % slides.count]
                let bgURL = slide.item.background ?? slide.item.poster ?? ""

                // Fond HD plein écran avec zoom lent cinéma (Ken Burns)
                CachedAsyncImage(urlString: bgURL) {
                    Color(red: 0.06, green: 0.06, blue: 0.09)
                }
                .id("bg_\(slide.id)")
                .aspectRatio(contentMode: .fill)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .scaleEffect(kenBurnsZoom ? 1.07 : 1.0)
                .animation(.linear(duration: 10.0), value: kenBurnsZoom)
                .clipped()
                .ignoresSafeArea()
                .transition(.opacity)

                // Dégradés cinéma style Netflix
                LinearGradient(
                    colors: [
                        Color.black.opacity(0.45),
                        Color.black.opacity(0.10),
                        Color.black.opacity(0.55),
                        Color.black.opacity(0.92)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .ignoresSafeArea()

                LinearGradient(
                    colors: [Color.black.opacity(0.75), Color.clear],
                    startPoint: .leading,
                    endPoint: .center
                )
                .ignoresSafeArea()

                VStack(alignment: .leading, spacing: isTV ? 20 : 12) {
                    // En-tête discret : PINCEFLIX + Heure actuelle
                    HStack {
                        PinceflixBrandView(height: isTV ? 30 : 22)
                        Spacer()
                        Text(Date.now, format: .dateTime.hour().minute())
                            .font(isTV ? .title2.weight(.semibold).monospacedDigit() : .headline.monospacedDigit())
                            .foregroundStyle(.white.opacity(0.85))
                    }
                    .padding(.top, isTV ? 42 : 24)

                    Spacer()

                    // Badge découverte / Pour vous
                    Text(slide.badge.uppercased())
                        .font(.caption.weight(.black))
                        .tracking(1.6)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 6)
                        .background(Color(red: 0.90, green: 0.04, blue: 0.08))
                        .foregroundStyle(.white)
                        .clipShape(Capsule())

                    // Vrai logo officiel (Metahub) avec repli titre cinéma gras
                    ScreensaverLogoView(logoURL: slide.logoURL, title: slide.item.name, isTV: isTV)
                        .id("logo_\(slide.id)")

                    // Métadonnées (année, IMDb, genres FR)
                    HStack(spacing: 12) {
                        if let year = slide.item.releaseInfo, !year.isEmpty {
                            Text(year)
                        }
                        if let rating = slide.item.imdbRating, !rating.isEmpty {
                            Text("★ \(rating)")
                                .foregroundStyle(.green)
                        }
                        if let genres = slide.item.genres, !genres.isEmpty {
                            Text(StremioClient.translateGenres(genres)?.prefix(3).joined(separator: " • ") ?? "")
                                .lineLimit(1)
                        }
                    }
                    .font(isTV ? .headline.weight(.semibold) : .subheadline.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.85))

                    if let desc = slide.item.description, !desc.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Text(desc)
                            .font(isTV ? .callout : .footnote)
                            .foregroundStyle(.white.opacity(0.82))
                            .lineLimit(3)
                            .frame(maxWidth: isTV ? 860 : 520, alignment: .leading)
                    }

                    // Actions directes + indicateurs
                    HStack(spacing: 16) {
                        Button {
                            onOpenItem(slide.item)
                        } label: {
                            Label("Voir la fiche", systemImage: "play.fill")
                                .font(isTV ? .headline.bold() : .subheadline.bold())
                        }
                        #if os(tvOS)
                        .buttonStyle(PinceflixFocusPillButtonStyle(isSelected: true, horizontalPadding: 28, verticalPadding: 14))
                        .focused($openFocused)
                        #else
                        .buttonStyle(.borderedProminent)
                        .tint(.white)
                        .foregroundStyle(.black)
                        #endif

                        Button {
                            onDismiss()
                        } label: {
                            Label("Revenir à Pinceflix", systemImage: "xmark")
                                .font(isTV ? .headline.bold() : .subheadline.bold())
                        }
                        #if os(tvOS)
                        .buttonStyle(PinceflixFocusPillButtonStyle(isSelected: false, horizontalPadding: 24, verticalPadding: 14))
                        #else
                        .buttonStyle(.borderedProminent)
                        .tint(Color.white.opacity(0.2))
                        #endif

                        Spacer()

                        Text("\(currentIndex + 1) / \(slides.count)")
                            .font(.caption.monospacedDigit().bold())
                            .foregroundStyle(.white.opacity(0.6))
                    }
                    .padding(.top, 6)
                    .padding(.bottom, isTV ? 48 : 30)
                }
                .padding(.horizontal, isTV ? 64 : 24)
            } else {
                VStack(spacing: 20) {
                    PinceflixBrandView(height: isTV ? 56 : 36)
                    Text("Appuyez sur une touche pour reprendre")
                        .font(.callout)
                        .foregroundStyle(.white.opacity(0.65))
                }
            }
        }
        .contentShape(Rectangle())
        #if os(iOS)
        .onTapGesture { onDismiss() }
        #endif
        #if os(tvOS)
        .onExitCommand { onDismiss() }
        .onPlayPauseCommand {
            if !slides.isEmpty {
                onOpenItem(slides[currentIndex % slides.count].item)
            } else {
                onDismiss()
            }
        }
        #endif
        .onAppear {
            buildSlides()
            kenBurnsZoom = false
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                kenBurnsZoom = true
                #if os(tvOS)
                openFocused = true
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
        var built: [Slide] = []
        var seen = Set<String>()

        func add(_ item: MetaPreview, badge: String) {
            guard !seen.contains(item.uniqueKey) else { return }
            guard (item.background ?? item.poster)?.hasPrefix("http") == true else { return }
            seen.insert(item.uniqueKey)
            let logo = item.id.hasPrefix("tt") ? "https://images.metahub.space/logo/medium/\(item.id)/img" : nil
            built.append(Slide(id: item.uniqueKey, item: item, badge: badge, logoURL: logo))
        }

        // Alterner 1 contenu « Pour vous » (basé sur vos J'aime) + 1 « Dernière sortie »
        let recs = appState.recommendedForYou.shuffled()
        let latest = appState.heroSlides.map { ($0.item, $0.badge) }
        let maxCount = max(recs.count, latest.count)
        for i in 0..<maxCount {
            if i < recs.count {
                add(recs[i], badge: "Sélectionné pour vous")
            }
            if i < latest.count {
                add(latest[i].0, badge: latest[i].1)
            }
            if built.count >= 16 { break }
        }
        if built.count < 8 {
            for item in appState.homeRows.flatMap(\.items).shuffled() {
                add(item, badge: item.type == "movie" ? "Film tendance" : "Série tendance")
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

/// Charge le vrai logo officiel Metahub (PNG transparent) et retombe proprement sur le titre cinéma en cas d'absence.
private struct ScreensaverLogoView: View {
    let logoURL: String?
    let title: String
    let isTV: Bool
    @State private var loadedImage: UIImage?
    @State private var didFinish: Bool = false

    var body: some View {
        Group {
            if let img = loadedImage {
                Image(uiImage: img)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(maxWidth: isTV ? 580 : 300, maxHeight: isTV ? 170 : 95, alignment: .leading)
                    .shadow(color: .black.opacity(0.85), radius: 12, x: 0, y: 4)
            } else {
                Text(title)
                    .font(.system(size: isTV ? 62 : 34, weight: .black))
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.9), radius: 12, x: 0, y: 4)
                    .lineLimit(2)
            }
        }
        .task(id: logoURL) {
            loadedImage = nil
            didFinish = false
            guard let urlStr = logoURL, let url = URL(string: urlStr) else {
                didFinish = true
                return
            }
            var req = URLRequest(url: url)
            req.timeoutInterval = 4.0
            if let (data, resp) = try? await URLSession.shared.data(for: req),
               let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode),
               let ui = UIImage(data: data), ui.size.width > 40 {
                loadedImage = ui
            }
            didFinish = true
        }
    }
}
