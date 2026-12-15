import SwiftUI

struct PHHomeView: View {
    let onOpenVideo: (PHVideoCard) -> Void
    let onPlayVideo: (PHVideoCard) -> Void

    @ObservedObject private var history = PHHistoryStore.shared
    @ObservedObject private var favorites = PHFavoritesStore.shared

    @State private var trending: [PHVideoCard] = []
    @State private var recent: [PHVideoCard] = []
    @State private var topRated: [PHVideoCard] = []
    @State private var selectedHeroIndex = 0
    @State private var isLoading = true
    @State private var errorMessage: String?

    private var activeHero: PHVideoCard? {
        guard !trending.isEmpty else { return recent.first }
        let idx = min(max(0, selectedHeroIndex), trending.count - 1)
        return trending[idx]
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 44) {
                if isLoading && trending.isEmpty && recent.isEmpty {
                    VStack(spacing: 22) {
                        Image("PornhubLogo")
                            .resizable()
                            .scaledToFit()
                            .frame(height: 92)
                        ProgressView().scaleEffect(1.4)
                        Text("Cargando Pornhub sin publicidad…")
                            .font(.headline)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 160)
                } else if let errorMessage, trending.isEmpty && recent.isEmpty {
                    VStack(spacing: 18) {
                        Image(systemName: "wifi.exclamationmark")
                            .font(.system(size: 54))
                            .foregroundStyle(Color.accentColor)
                        Text(errorMessage)
                            .font(.headline)
                            .multilineTextAlignment(.center)
                        Button("Reintentar") {
                            Task { await loadHome() }
                        }
                        .buttonStyle(.borderedProminent)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 120)
                } else {
                    if let hero = activeHero {
                        heroSpotlight(hero)
                    }

                    if !favorites.items.isEmpty {
                        favoritesShelf
                    }

                    if !history.entries.isEmpty {
                        continueWatchingShelf
                    }

                    if !trending.isEmpty {
                        videoShelf(title: "Tendencias", systemImage: "flame.fill", items: trending)
                    }

                    if !recent.isEmpty {
                        videoShelf(title: "Más recientes", systemImage: "sparkles", items: recent)
                    }

                    if !topRated.isEmpty {
                        videoShelf(title: "Mejor valorados", systemImage: "star.fill", items: topRated)
                    }
                }
            }
            .padding(.bottom, 90)
        }
        .scrollClipDisabled()
        .task {
            if trending.isEmpty && recent.isEmpty {
                await loadHome()
            }
        }
    }

    private func heroSpotlight(_ hero: PHVideoCard) -> some View {
        let isFav = favorites.contains(vkey: hero.vkey)
        return VStack(alignment: .leading, spacing: 18) {
            ZStack(alignment: .bottomLeading) {
                PHRemoteImage(url: hero.thumbnailURL) {
                    LinearGradient(
                        colors: [Color.accentColor.opacity(0.28), Color.black],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                }
                .frame(maxWidth: .infinity)
                .frame(height: 540)
                .clipped()

                LinearGradient(
                    colors: [.clear, .black.opacity(0.35), Color(red: 0.04, green: 0.04, blue: 0.05)],
                    startPoint: .top,
                    endPoint: .bottom
                )

                LinearGradient(
                    colors: [.black.opacity(0.90), .black.opacity(0.42), .clear],
                    startPoint: .leading,
                    endPoint: .trailing
                )

                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 10) {
                        Label("DESTACADO", systemImage: "flame.fill")
                            .font(.caption.weight(.heavy))
                            .foregroundStyle(.black)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(Color.accentColor, in: Capsule())

                        if !hero.duration.isEmpty {
                            pill(hero.duration)
                        }
                        if !hero.author.isEmpty {
                            pill(hero.author)
                        }
                        if hero.isHD {
                            pill("HD")
                        }
                    }

                    Text(hero.title)
                        .font(.largeTitle.weight(.heavy))
                        .foregroundStyle(.white)
                        .lineLimit(2)
                        .frame(maxWidth: 920, alignment: .leading)

                    HStack(spacing: 18) {
                        Button {
                            onPlayVideo(hero)
                        } label: {
                            Label("Reproducir ahora", systemImage: "play.fill")
                        }
                        .buttonStyle(.borderedProminent)

                        Button {
                            onOpenVideo(hero)
                        } label: {
                            Label("Detalles y relacionados", systemImage: "info.circle")
                        }
                        .buttonStyle(.bordered)

                        Button {
                            favorites.toggle(hero)
                        } label: {
                            Label(isFav ? "En Favoritos" : "Me gusta", systemImage: isFav ? "heart.fill" : "heart")
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(isFav ? .pink : .white.opacity(0.18))
                    }
                    .padding(.top, 4)
                    .focusSection()
                }
                .padding(.horizontal, 60)
                .padding(.bottom, 40)
            }

            if trending.count > 1 {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        ForEach(Array(trending.prefix(6).enumerated()), id: \.element.id) { idx, item in
                            Button {
                                withAnimation(.easeInOut(duration: 0.2)) {
                                    selectedHeroIndex = idx
                                }
                            } label: {
                                Text(item.title)
                                    .font(.caption.weight(.semibold))
                                    .lineLimit(1)
                                    .frame(maxWidth: 210)
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(selectedHeroIndex == idx ? Color.accentColor : Color.white.opacity(0.14))
                        }
                    }
                    .padding(.horizontal, 60)
                    .padding(.vertical, 6)
                }
                .scrollClipDisabled()
                .focusSection()
            }
        }
    }

    private func pill(_ text: String) -> some View {
        Text(text)
            .font(.caption.weight(.bold))
            .foregroundStyle(.white)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(.ultraThinMaterial, in: Capsule())
    }

    private func sectionHeader(_ title: String, systemImage: String, count: Int) -> some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 3, style: .continuous)
                .fill(Color.accentColor)
                .frame(width: 5, height: 26)

            Image(systemName: systemImage)
                .font(.title3.weight(.semibold))
                .foregroundStyle(Color.accentColor)

            Text(title)
                .font(.title3.weight(.bold))

            Text("\(count)")
                .font(.caption.weight(.bold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(Color.white.opacity(0.10), in: Capsule())
        }
        .padding(.horizontal, 60)
    }

    private var favoritesShelf: some View {
        let cards = favorites.items.prefix(12).map {
            PHVideoCard(
                vkey: $0.vkey,
                title: $0.title,
                duration: $0.duration,
                thumbnailURL: $0.thumbnailURL,
                previewVideoURL: nil,
                author: $0.author,
                views: "",
                rating: "",
                isHD: true
            )
        }
        return videoShelf(title: "Tus Favoritos", systemImage: "heart.fill", items: cards)
    }

    private var continueWatchingShelf: some View {
        let cards = history.entries.prefix(12).map {
            PHVideoCard(
                vkey: $0.vkey,
                title: $0.title,
                duration: $0.duration,
                thumbnailURL: $0.thumbnailURL,
                previewVideoURL: nil,
                author: $0.author,
                views: "",
                rating: "",
                isHD: true
            )
        }
        return videoShelf(title: "Continuar viendo", systemImage: "clock.arrow.circlepath", items: cards, allowRemoveFromHistory: true)
    }

    private func videoShelf(title: String, systemImage: String, items: [PHVideoCard], allowRemoveFromHistory: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionHeader(title, systemImage: systemImage, count: items.count)

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 28) {
                    ForEach(items) { video in
                        let isFav = favorites.contains(vkey: video.vkey)
                        Button {
                            onOpenVideo(video)
                        } label: {
                            PHVideoTile(
                                video: video,
                                watched: history.isWatched(vkey: video.vkey),
                                isFavorite: isFav
                            )
                        }
                        .buttonStyle(.card)
                        .contextMenu {
                            Button {
                                onPlayVideo(video)
                            } label: {
                                Label("Reproducir ahora", systemImage: "play.fill")
                            }
                            Button {
                                favorites.toggle(video)
                            } label: {
                                Label(isFav ? "Quitar de Favoritos" : "Añadir a Favoritos", systemImage: isFav ? "heart.slash" : "heart.fill")
                            }
                            if allowRemoveFromHistory, let entry = history.entries.first(where: { $0.vkey == video.vkey }) {
                                Button(role: .destructive) {
                                    history.remove(entry)
                                } label: {
                                    Label("Quitar de Continuar viendo", systemImage: "trash")
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 60)
                .padding(.vertical, 22)
            }
            .scrollClipDisabled()
        }
        .focusSection()
    }

    private func loadHome() async {
        isLoading = true
        errorMessage = nil
        do {
            let feeds = try await PHClient.shared.fetchHomeFeeds()
            trending = feeds.trending
            recent = feeds.recent
            topRated = feeds.topRated
            selectedHeroIndex = 0
        } catch {
            errorMessage = error.localizedDescription
        }
        isLoading = false
    }
}
