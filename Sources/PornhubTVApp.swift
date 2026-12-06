import SwiftUI

enum PHTab: Hashable {
    case home
    case categories
    case favorites
    case history
    case search
    case account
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
    @ObservedObject private var session = PHSessionStore.shared

    @State private var selectedTab: PHTab = .home
    @State private var homePath: [PHNavTarget] = []
    @State private var categoriesPath: [PHNavTarget] = []
    @State private var favoritesPath: [PHNavTarget] = []
    @State private var historyPath: [PHNavTarget] = []
    @State private var searchPath: [PHNavTarget] = []

    @State private var activeStream: PHPlayableStream?
    @State private var isResolving = false
    @State private var playbackError: String?

    var body: some View {
        ZStack {
            PHAmbientBackground()

            TabView(selection: $selectedTab) {
                NavigationStack(path: $homePath) {
                    PHHomeView(
                        onOpenVideo: { openVideo($0, in: .home) },
                        onPlayVideo: playVideoDirectly
                    )
                    .navigationDestination(for: PHNavTarget.self) { target in
                        detailView(for: target, tab: .home)
                    }
                }
                .tag(PHTab.home)
                .tabItem {
                    Label("Inicio", systemImage: "house.fill")
                }

                NavigationStack(path: $categoriesPath) {
                    PHCategoriesView(onOpenVideo: { openVideo($0, in: .categories) })
                        .navigationDestination(for: PHNavTarget.self) { target in
                            detailView(for: target, tab: .categories)
                        }
                }
                .tag(PHTab.categories)
                .tabItem {
                    Label("Categorías", systemImage: "square.grid.2x2.fill")
                }

                NavigationStack(path: $favoritesPath) {
                    PHFavoritesView(
                        onOpenVideo: { openVideo($0, in: .favorites) },
                        onExploreCategories: { selectedTab = .categories },
                        onGoAccount: { selectedTab = .account }
                    )
                    .navigationDestination(for: PHNavTarget.self) { target in
                        detailView(for: target, tab: .favorites)
                    }
                }
                .tag(PHTab.favorites)
                .tabItem {
                    Label("Favoritos", systemImage: "heart.fill")
                }

                NavigationStack(path: $historyPath) {
                    PHHistoryView(
                        onOpenVideo: { openVideo($0, in: .history) },
                        onGoHome: { selectedTab = .home }
                    )
                    .navigationDestination(for: PHNavTarget.self) { target in
                        detailView(for: target, tab: .history)
                    }
                }
                .tag(PHTab.history)
                .tabItem {
                    Label("Historial", systemImage: "clock.arrow.circlepath")
                }

                NavigationStack(path: $searchPath) {
                    PHSearchView(onOpenVideo: { openVideo($0, in: .search) })
                        .navigationDestination(for: PHNavTarget.self) { target in
                            detailView(for: target, tab: .search)
                        }
                }
                .tag(PHTab.search)
                .tabItem {
                    Label("Buscar", systemImage: "magnifyingglass")
                }

                PHAccountView()
                    .tag(PHTab.account)
                    .tabItem {
                        Label(
                            session.profile?.displayName ?? "Iniciar sesión",
                            systemImage: session.isSignedIn ? "person.crop.circle.fill" : "person.crop.circle.badge.plus"
                        )
                    }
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
        .task {
            await session.refreshSessionAndSync()
        }
    }

    @ViewBuilder
    private func detailView(for target: PHNavTarget, tab: PHTab) -> some View {
        PHVideoDetailView(
            vkey: target.vkey,
            seedCard: target.seedCard,
            onPlayStream: { stream, card in
                PHHistoryStore.shared.record(card)
                activeStream = stream
            },
            onOpenRelated: { openVideo($0, in: tab) },
            onSelectTab: { newTab in
                selectedTab = newTab
            }
        )
    }

    private func openVideo(_ card: PHVideoCard, in tab: PHTab) {
        let target = PHNavTarget(vkey: card.vkey, seedCard: card)
        switch tab {
        case .home:
            homePath.append(target)
        case .categories:
            categoriesPath.append(target)
        case .favorites:
            favoritesPath.append(target)
        case .history:
            historyPath.append(target)
        case .search:
            searchPath.append(target)
        case .account:
            break
        }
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
