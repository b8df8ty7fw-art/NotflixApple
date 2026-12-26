import SwiftUI

struct CollectionView: View {
    @EnvironmentObject var appState: AppState
    let row: HomeRow

    @State private var items: [MetaPreview] = []
    @State private var nextPage: Int = 3
    @State private var isLoadingMore: Bool = false
    @State private var reachedEnd: Bool = false

    private var isTV: Bool {
        #if os(tvOS)
        return true
        #else
        return false
        #endif
    }

    private var columns: [GridItem] {
        #if os(tvOS)
        return Array(repeating: GridItem(.flexible(), spacing: 24), count: 6)
        #else
        return [GridItem(.adaptive(minimum: 120), spacing: 14)]
        #endif
    }

    var body: some View {
        ZStack {
            Color(red: 0.05, green: 0.05, blue: 0.07).ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(row.title)
                            .font(isTV ? .title2.weight(.black) : .title3.weight(.black))
                            .foregroundStyle(.white)
                        Text("\(items.count) titres chargés\(reachedEnd ? " • Collection complète" : " • Défilement infini")")
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.68))
                    }
                    .padding(.horizontal, isTV ? 42 : 16)
                    .padding(.top, isTV ? 16 : 8)

                    LazyVGrid(columns: columns, spacing: isTV ? 28 : 16) {
                        ForEach(items, id: \.uniqueKey) { item in
                            NavigationLink(destination: DetailView(preview: item)) {
                                PosterCardView(item: item)
                            }
                            #if os(tvOS)
                            .buttonStyle(PinceflixFocusCardButtonStyle(cornerRadius: 10))
                            #else
                            .buttonStyle(.plain)
                            #endif
                            .onAppear {
                                if item.uniqueKey == items.last?.uniqueKey && !isLoadingMore && !reachedEnd {
                                    Task { await loadMore() }
                                }
                            }
                        }
                    }
                    .padding(.horizontal, isTV ? 42 : 16)

                    HStack {
                        Spacer()
                        if isLoadingMore {
                            HStack(spacing: 10) {
                                ProgressView().tint(.red)
                                Text("Chargement de titres supplémentaires...")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        } else if !reachedEnd {
                            Button {
                                Task { await loadMore() }
                            } label: {
                                Label("Charger plus de titres", systemImage: "plus.circle.fill")
                                    .font(.subheadline.bold())
                            }
                            #if os(tvOS)
                            .buttonStyle(PinceflixFocusPillButtonStyle(isSelected: true, horizontalPadding: 20, verticalPadding: 12))
                            #else
                            .buttonStyle(.borderedProminent)
                            .tint(Color(red: 0.90, green: 0.04, blue: 0.08))
                            #endif
                        } else {
                            Text("Fin de la collection (\(items.count) titres)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                    }
                    .padding(.vertical, 24)
                }
            }
        }
        .navigationTitle(row.title)
        .onAppear {
            if items.isEmpty {
                let kids = appState.activeProfileIsKidsMode
                items = row.items.filter { !appState.isDisliked($0) && (!kids || StremioClient.isAllowedInKidsMode($0)) }
            }
        }
    }

    private func loadMore() async {
        guard !isLoadingMore && !reachedEnd && nextPage <= 30 else { return }
        isLoadingMore = true
        defer { isLoadingMore = false }
        let p = nextPage
        nextPage += 2
        let kids = appState.activeProfileIsKidsMode
        async let a = StremioClient.shared.fetchCollectionPage(rowId: row.id, type: row.type, page: p, apiKey: appState.effectiveTmdbApiKey, addonBaseUrl: appState.activeBaseURL, kidsMode: kids)
        async let b = StremioClient.shared.fetchCollectionPage(rowId: row.id, type: row.type, page: p + 1, apiKey: appState.effectiveTmdbApiKey, addonBaseUrl: appState.activeBaseURL, kidsMode: kids)
        let (batchA, batchB) = await (a, b)
        let batch = batchA + batchB
        var existing = Set(items.map(\.uniqueKey))
        let fresh = batch.filter { ($0.poster != nil || $0.background != nil) && !appState.isDisliked($0) && existing.insert($0.uniqueKey).inserted }
        if fresh.isEmpty {
            reachedEnd = true
        } else {
            items.append(contentsOf: fresh)
        }
    }
}
