import SwiftUI

enum PHTab: Hashable {
    case home
    case categories
    case favorites
    case history
    case search
}

@main
struct PornhubTVApp: App {
    var body: some Scene {
        WindowGroup {
            PHRootTabContainer()
        }
    }
}

struct PHRootTabContainer: View {
    @State private var selectedTab: PHTab = .home
    @State private var navigationPath: [PHNavTarget] = []
    @State private var activeStream: PHPlayableStream?
    @State private var isResolving = false
    @State private var playbackError: String?

    var body: some View {
        NavigationStack(path: $navigationPath) {
            ZStack {
                PHAmbientBackground()

                TabView(selection: $selectedTab) {
                    PHHomeView(
                        onOpenVideo: openVideo,
                        onPlayVideo: playVideoDirectly
                    )
                    .tag(PHTab.home)
                    .tabItem {
                        Label("Inicio", systemImage: "house.fill")
                    }

                    PHCategoriesView(onOpenVideo: openVideo)
                        .tag(PHTab.categories)
                        .tabItem {
                            Label("Categorías", systemImage: "square.grid.2x2.fill")
                        }

                    PHFavoritesView(
                        onOpenVideo: openVideo,
                        onExploreCategories: { selectedTab = .categories }
                    )
                    .tag(PHTab.favorites)
                    .tabItem {
                        Label("Favoritos", systemImage: "heart.fill")
                    }

                    PHHistoryView(
                        onOpenVideo: openVideo,
                        onGoHome: { selectedTab = .home }
                    )
                    .tag(PHTab.history)
                    .tabItem {
                        Label("Historial", systemImage: "clock.arrow.circlepath")
                    }

                    PHSearchView(onOpenVideo: openVideo)
                        .tag(PHTab.search)
                        .tabItem {
                            Label("Buscar", systemImage: "magnifyingglass")
                        }
                }
            }
            .navigationDestination(for: PHNavTarget.self) { target in
                PHVideoDetailView(
                    vkey: target.vkey,
                    seedCard: target.seedCard,
                    onPlayStream: { stream, card in
                        PHHistoryStore.shared.record(card)
                        activeStream = stream
                    },
                    onOpenRelated: openVideo
                )
            }
        }
        .overlay {
            if isResolving {
                PHBusyOverlay(message: "Conectando video sin anuncios…")
            }
        }
        .fullScreenCover(item: $activeStream) { stream in
            PHFullScreenPlayerView(stream: stream)
        }
        .alert("No se pudo reproducir", isPresented: Binding(
            get: { playbackError != nil },
            set: { if !$0 { playbackError = nil } }
        )) {
            Button("Aceptar", role: .cancel) {}
        } message: {
            Text(playbackError ?? "")
        }
    }

    private func openVideo(_ card: PHVideoCard) {
        navigationPath.append(PHNavTarget(vkey: card.vkey, seedCard: card))
    }

    private func playVideoDirectly(_ card: PHVideoCard) {
        isResolving = true
        Task {
            do {
                let detail = try await PHClient.shared.fetchVideoDetail(vkey: card.vkey)
                let stream = try await PHClient.shared.makePlayableStream(for: detail)
                PHHistoryStore.shared.record(detail.summaryCard)
                isResolving = false
                activeStream = stream
            } catch {
                isResolving = false
                playbackError = error.localizedDescription
            }
        }
    }
}
