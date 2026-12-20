import SwiftUI

struct PosterCardView: View {
    let item: MetaPreview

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
                .clipShape(RoundedRectangle(cornerRadius: 8))

                if let rating = item.imdbRating, !rating.isEmpty {
                    Text("IMDb \(rating)")
                        .font(.caption2.bold())
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .background(Color.black.opacity(0.75))
                        .foregroundStyle(.yellow)
                        .clipShape(RoundedRectangle(cornerRadius: 4))
                        .padding(6)
                }
            }

            Text(item.name)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.white)
                .lineLimit(1)
                .frame(width: posterWidth, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityTitle)
    }

    private var accessibilityTitle: String {
        var parts = [item.name]
        if let year = item.releaseInfo, !year.isEmpty { parts.append(year) }
        if let rating = item.imdbRating, !rating.isEmpty { parts.append("Note IMDb \(rating)") }
        return parts.joined(separator: ", ")
    }

    private var posterWidth: CGFloat {
        #if os(tvOS)
        return 220
        #else
        return 125
        #endif
    }

    private var posterHeight: CGFloat {
        #if os(tvOS)
        return 330
        #else
        return 188
        #endif
    }
}

struct HomeView: View {
    @EnvironmentObject var appState: AppState

    var body: some View {
        NavigationStack {
            ZStack {
                Color(red: 0.05, green: 0.05, blue: 0.07).ignoresSafeArea()

                if appState.activeProfile == nil {
                    VStack(spacing: 16) {
                        Text("PINCEFLIX")
                            .font(.largeTitle.bold())
                            .foregroundStyle(Color(red: 0.90, green: 0.04, blue: 0.08))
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
                            HStack {
                                Text("PINCEFLIX")
                                    .font(.title.bold())
                                    .foregroundStyle(Color(red: 0.90, green: 0.04, blue: 0.08))
                                Spacer()
                                if let prof = appState.activeProfile {
                                    Text(prof.name)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .padding(.horizontal)

                            ForEach(appState.homeRows) { row in
                                VStack(alignment: .leading, spacing: 10) {
                                    Text(row.title)
                                        .font(.headline)
                                        .foregroundStyle(.white)
                                        .padding(.horizontal)

                                    ScrollView(.horizontal, showsIndicators: false) {
                                        LazyHStack(spacing: rowSpacing) {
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
                }
            }
            .task {
                if appState.homeRows.isEmpty && appState.activeProfile != nil {
                    await appState.refreshHome()
                }
            }
        }
    }

    private var rowSpacing: CGFloat {
        #if os(tvOS)
        return 32
        #else
        return 14
        #endif
    }
}
