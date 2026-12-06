import SwiftUI

struct PHFavoritesView: View {
    let onOpenVideo: (PHVideoCard) -> Void
    let onExploreCategories: () -> Void

    @ObservedObject private var favorites = PHFavoritesStore.shared
    @ObservedObject private var history = PHHistoryStore.shared

    private let columns = [
        GridItem(.adaptive(minimum: 340, maximum: 380), spacing: 36)
    ]

    var body: some View {
        ZStack {
            PHAmbientBackground()

            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    HStack(spacing: 16) {
                        Text("Favoritos (\(favorites.items.count))")
                            .font(.title2.weight(.bold))
                        Spacer()
                        Button {
                            onExploreCategories()
                        } label: {
                            Label("Explorar categorías", systemImage: "square.grid.2x2")
                        }
                        .buttonStyle(.bordered)
                    }
                    .padding(.horizontal, 60)
                    .focusSection()

                    if favorites.items.isEmpty {
                        VStack(spacing: 18) {
                            Image(systemName: "heart.slash")
                                .font(.system(size: 60))
                                .foregroundStyle(.secondary)
                            Text("Aún no tienes favoritos guardados")
                                .font(.title3.weight(.semibold))
                            Text("Abre cualquier video y presiona «Me gusta» para guardarlo aquí.")
                                .font(.callout)
                                .foregroundStyle(.secondary)

                            Button {
                                onExploreCategories()
                            } label: {
                                Label("Explorar catálogo", systemImage: "square.grid.2x2.fill")
                            }
                            .buttonStyle(.borderedProminent)
                            .padding(.top, 10)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.top, 90)
                    } else {
                        LazyVGrid(columns: columns, spacing: 44) {
                            ForEach(favorites.items) { fav in
                                let card = PHVideoCard(
                                    vkey: fav.vkey,
                                    title: fav.title,
                                    duration: fav.duration,
                                    thumbnailURL: fav.thumbnailURL,
                                    previewVideoURL: nil,
                                    author: fav.author,
                                    views: "",
                                    rating: "",
                                    isHD: true
                                )
                                Button {
                                    onOpenVideo(card)
                                } label: {
                                    PHVideoTile(video: card, watched: history.isWatched(vkey: card.vkey))
                                }
                                .buttonStyle(.card)
                            }
                        }
                        .padding(.horizontal, 60)
                    }
                }
                .padding(.top, 56)
                .padding(.bottom, 90)
            }
            .scrollClipDisabled()
        }
    }
}

struct PHHistoryView: View {
    let onOpenVideo: (PHVideoCard) -> Void
    let onGoHome: () -> Void

    @ObservedObject private var history = PHHistoryStore.shared
    @State private var confirmClear = false

    private let formatter: RelativeDateTimeFormatter = {
        let df = RelativeDateTimeFormatter()
        df.locale = Locale(identifier: "es")
        df.unitsStyle = .short
        return df
    }()

    var body: some View {
        ZStack {
            PHAmbientBackground()

            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    HStack(spacing: 16) {
                        Text("Historial (\(history.entries.count))")
                            .font(.title2.weight(.bold))
                        Spacer()
                        if !history.entries.isEmpty {
                            Button(role: .destructive) {
                                confirmClear = true
                            } label: {
                                Label("Limpiar todo", systemImage: "trash")
                            }
                            .buttonStyle(.bordered)
                        } else {
                            Button {
                                onGoHome()
                            } label: {
                                Label("Volver a Inicio", systemImage: "house.fill")
                            }
                            .buttonStyle(.bordered)
                        }
                    }
                    .padding(.horizontal, 60)
                    .focusSection()

                    if history.entries.isEmpty {
                        VStack(spacing: 18) {
                            Image(systemName: "clock.arrow.circlepath")
                                .font(.system(size: 60))
                                .foregroundStyle(.secondary)
                            Text("Tu historial está vacío")
                                .font(.title3.weight(.semibold))
                            Text("Los videos que reproduzcas aparecerán aquí.")
                                .font(.callout)
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.top, 90)
                    } else {
                        LazyVStack(spacing: 16) {
                            ForEach(history.entries) { entry in
                                let card = PHVideoCard(
                                    vkey: entry.vkey,
                                    title: entry.title,
                                    duration: entry.duration,
                                    thumbnailURL: entry.thumbnailURL,
                                    previewVideoURL: nil,
                                    author: entry.author,
                                    views: "",
                                    rating: "",
                                    isHD: true
                                )
                                HStack(spacing: 16) {
                                    Button {
                                        onOpenVideo(card)
                                    } label: {
                                        HStack(spacing: 20) {
                                            AsyncImage(url: entry.thumbnailURL) { phase in
                                                if case .success(let img) = phase {
                                                    img.resizable().scaledToFill()
                                                } else {
                                                    Color.white.opacity(0.08)
                                                }
                                            }
                                            .frame(width: 200, height: 112)
                                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

                                            VStack(alignment: .leading, spacing: 6) {
                                                Text(entry.title)
                                                    .font(.headline)
                                                    .lineLimit(2)
                                                if !entry.author.isEmpty {
                                                    Text(entry.author)
                                                        .font(.callout)
                                                        .foregroundStyle(Color.accentColor)
                                                }
                                                Text("Visto \(formatter.localizedString(for: entry.watchedAt, relativeTo: Date()))")
                                                    .font(.caption)
                                                    .foregroundStyle(.secondary)
                                            }
                                            Spacer()
                                            Image(systemName: "play.circle.fill")
                                                .font(.title2)
                                                .foregroundStyle(Color.accentColor)
                                        }
                                        .padding(14)
                                    }
                                    .buttonStyle(.card)

                                    Button(role: .destructive) {
                                        history.remove(entry)
                                    } label: {
                                        Image(systemName: "trash")
                                    }
                                    .buttonStyle(.bordered)
                                }
                            }
                        }
                        .padding(.horizontal, 60)
                    }
                }
                .padding(.top, 56)
                .padding(.bottom, 90)
            }
            .scrollClipDisabled()
        }
        .alert("¿Limpiar historial?", isPresented: $confirmClear) {
            Button("Cancelar", role: .cancel) {}
            Button("Limpiar", role: .destructive) {
                history.clearAll()
            }
        }
    }
}

struct PHVideoDetailView: View {
    let vkey: String
    let seedCard: PHVideoCard?
    let onPlayStream: (PHPlayableStream, PHVideoCard) -> Void
    let onOpenRelated: (PHVideoCard) -> Void

    @ObservedObject private var favorites = PHFavoritesStore.shared

    @State private var detail: PHVideoDetail?
    @State private var isLoading = true
    @State private var errorMessage: String?

    var body: some View {
        ZStack {
            PHAmbientBackground(backdropURL: detail?.thumbnailURL ?? seedCard?.thumbnailURL)

            if isLoading && detail == nil && seedCard == nil {
                VStack(spacing: 18) {
                    ProgressView().scaleEffect(1.4)
                    Text("Cargando video…")
                        .font(.headline)
                        .foregroundStyle(.secondary)
                }
            } else if let errorMessage, detail == nil && seedCard == nil {
                VStack(spacing: 18) {
                    Text(errorMessage).font(.headline).foregroundStyle(.orange)
                    Button("Reintentar") { Task { await loadDetail() } }
                        .buttonStyle(.borderedProminent)
                }
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 36) {
                        headerSection
                        if let related = detail?.related, !related.isEmpty {
                            relatedSection(related)
                        }
                    }
                    .padding(.horizontal, 60)
                    .padding(.vertical, 52)
                }
                .scrollClipDisabled()
            }
        }
        .task(id: vkey) {
            await loadDetail()
        }
    }

    private var headerSection: some View {
        let activeTitle = detail?.title ?? seedCard?.title ?? "Video"
        let activeThumb = detail?.thumbnailURL ?? seedCard?.thumbnailURL
        let activeAuthor = detail?.author ?? seedCard?.author ?? ""
        let activeDuration = detail?.duration ?? seedCard?.duration ?? ""
        let activeCard = detail?.summaryCard ?? seedCard
        let isFav = favorites.contains(vkey: vkey)

        return HStack(alignment: .top, spacing: 44) {
            AsyncImage(url: activeThumb) { phase in
                if case .success(let img) = phase {
                    img.resizable().scaledToFill()
                } else {
                    RoundedRectangle(cornerRadius: 18).fill(Color.white.opacity(0.08))
                }
            }
            .frame(width: 480, height: 270)
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.16), lineWidth: 1)
            }

            VStack(alignment: .leading, spacing: 16) {
                Text(activeTitle)
                    .font(.title2.weight(.bold))
                    .lineLimit(3)

                HStack(spacing: 12) {
                    if !activeAuthor.isEmpty {
                        tagPill(activeAuthor, color: Color.accentColor, textColor: .black)
                    }
                    if !activeDuration.isEmpty {
                        tagPill(activeDuration, color: .white.opacity(0.16), textColor: .white)
                    }
                    if let views = detail?.views, !views.isEmpty {
                        tagPill("\(views) vistas", color: .white.opacity(0.16), textColor: .white)
                    }
                    if let rating = detail?.rating, !rating.isEmpty {
                        tagPill(rating, color: .green.opacity(0.8), textColor: .white)
                    }
                }

                if let tags = detail?.tags, !tags.isEmpty {
                    Text(tags.joined(separator: " · "))
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }

                HStack(spacing: 16) {
                    if let detail, !detail.streams.isEmpty {
                        Button {
                            if let stream = try? PHClient.shared.makePlayableStream(for: detail) {
                                onPlayStream(stream, detail.summaryCard)
                            }
                        } label: {
                            Label("Reproducir (\(detail.streams.first?.quality ?? "HD")p)", systemImage: "play.fill")
                        }
                        .buttonStyle(.borderedProminent)

                        ForEach(detail.streams.dropFirst().prefix(2)) { opt in
                            Button("\(opt.quality)p") {
                                if let stream = try? PHClient.shared.makePlayableStream(for: detail, preferred: opt) {
                                    onPlayStream(stream, detail.summaryCard)
                                }
                            }
                            .buttonStyle(.bordered)
                        }
                    } else if isLoading {
                        ProgressView()
                    } else if let errorMessage {
                        Text(errorMessage)
                            .font(.callout)
                            .foregroundStyle(.orange)
                    }

                    if let activeCard {
                        Button {
                            favorites.toggle(activeCard)
                        } label: {
                            Label(isFav ? "En Favoritos" : "Me gusta", systemImage: isFav ? "heart.fill" : "heart")
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(isFav ? Color.accentColor : .white.opacity(0.16))
                    }
                }
                .padding(.top, 8)
                .focusSection()
            }

            Spacer(minLength: 0)
        }
    }

    private func relatedSection(_ related: [PHVideoCard]) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Videos relacionados")
                .font(.title3.weight(.bold))

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 28) {
                    ForEach(related) { card in
                        Button {
                            onOpenRelated(card)
                        } label: {
                            PHVideoTile(video: card)
                        }
                        .buttonStyle(.card)
                    }
                }
                .padding(.vertical, 22)
            }
            .scrollClipDisabled()
        }
        .focusSection()
    }

    private func tagPill(_ text: String, color: Color, textColor: Color) -> some View {
        Text(text)
            .font(.caption.weight(.bold))
            .foregroundStyle(textColor)
            .padding(.horizontal, 12)
            .padding(.vertical, 5)
            .background(color, in: Capsule())
    }

    private func loadDetail() async {
        if detail?.vkey != vkey {
            detail = nil
        }
        isLoading = true
        errorMessage = nil
        do {
            detail = try await PHClient.shared.fetchVideoDetail(vkey: vkey)
        } catch {
            errorMessage = error.localizedDescription
        }
        isLoading = false
    }
}
