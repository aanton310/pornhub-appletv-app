import SwiftUI

struct PHFavoritesView: View {
    let onOpenVideo: (PHVideoCard) -> Void
    let onExploreCategories: () -> Void
    let onGoAccount: () -> Void

    @ObservedObject private var favorites = PHFavoritesStore.shared
    @ObservedObject private var history = PHHistoryStore.shared
    @ObservedObject private var session = PHSessionStore.shared

    private let columns = [
        GridItem(.adaptive(minimum: 340, maximum: 380), spacing: 36)
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                HStack(spacing: 16) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Favoritos (\(favorites.items.count))")
                            .font(.title2.weight(.bold))
                        if let profile = session.profile {
                            Text("Cuenta conectada: \(profile.displayName)")
                                .font(.caption)
                                .foregroundStyle(.green)
                        }
                    }

                    Spacer()

                    if session.isSignedIn {
                        Button {
                            Task { _ = await session.syncRemoteFavorites() }
                        } label: {
                            if session.isSyncing {
                                ProgressView()
                            } else {
                                Label("Sincronizar", systemImage: "arrow.triangle.2.circlepath")
                            }
                        }
                        .buttonStyle(.bordered)
                        .disabled(session.isSyncing)
                    } else {
                        Button {
                            onGoAccount()
                        } label: {
                            Label("Iniciar sesión", systemImage: "person.crop.circle.badge.plus")
                        }
                        .buttonStyle(.borderedProminent)
                    }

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
                        Text("Abre cualquier video y pulsa «Me gusta» (o mantén presionado en cualquier tarjeta), o inicia sesión para traer tus favoritos de Pornhub.")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: 720)

                        HStack(spacing: 18) {
                            if !session.isSignedIn {
                                Button {
                                    onGoAccount()
                                } label: {
                                    Label("Iniciar sesión", systemImage: "person.crop.circle.badge.plus")
                                }
                                .buttonStyle(.borderedProminent)
                            }

                            Button {
                                onExploreCategories()
                            } label: {
                                Label("Explorar catálogo", systemImage: "square.grid.2x2.fill")
                            }
                            .buttonStyle(.borderedProminent)
                        }
                        .padding(.top, 10)
                        .focusSection()
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 80)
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
                                PHVideoTile(
                                    video: card,
                                    watched: history.isWatched(vkey: card.vkey),
                                    isFavorite: true
                                )
                            }
                            .buttonStyle(.card)
                            .contextMenu {
                                Button(role: .destructive) {
                                    favorites.remove(vkey: fav.vkey)
                                } label: {
                                    Label("Quitar de Favoritos", systemImage: "heart.slash")
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 60)
                }
            }
            .padding(.top, 52)
            .padding(.bottom, 90)
        }
        .scrollClipDisabled()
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
                                        PHRemoteImage(url: entry.thumbnailURL) {
                                            Color.white.opacity(0.08)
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
            .padding(.top, 52)
            .padding(.bottom, 90)
        }
        .scrollClipDisabled()
        .alert("¿Limpiar historial?", isPresented: $confirmClear) {
            Button("Cancelar", role: .cancel) {}
            Button("Limpiar", role: .destructive) {
                history.clearAll()
            }
        }
    }
}

struct PHVideoDetailView: View {
    private enum DetailFocus: Hashable {
        case play
        case favorite
    }

    let vkey: String
    let seedCard: PHVideoCard?
    var rootTitle: String? = nil
    var rootSystemImage: String? = nil
    var isPlayerPresented: Bool = false
    var onPopToRoot: (() -> Void)? = nil
    let onPlayStream: (PHPlayableStream, PHVideoCard) -> Void
    let onOpenRelated: (PHVideoCard) -> Void

    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var favorites = PHFavoritesStore.shared

    @State private var detail: PHVideoDetail?
    @State private var isLoading = true
    @State private var errorMessage: String?
    @FocusState private var focusedControl: DetailFocus?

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
                    HStack(spacing: 16) {
                        Button("Volver") { dismiss() }
                            .buttonStyle(.bordered)
                        Button("Reintentar") { Task { await loadDetail() } }
                            .buttonStyle(.borderedProminent)
                    }
                }
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 34) {
                        topNavigationBar
                        headerSection
                        if let related = detail?.related, !related.isEmpty {
                            relatedSection(related)
                        }
                    }
                    .padding(.horizontal, 60)
                    .padding(.top, 36)
                    .padding(.bottom, 72)
                }
                .scrollClipDisabled()
            }
        }
        .task(id: vkey) {
            await loadDetail()
        }
        .onChange(of: isPlayerPresented) { _, presented in
            if !presented {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                    if focusedControl == nil {
                        focusedControl = .play
                    }
                }
            }
        }
    }

    private var topNavigationBar: some View {
        HStack(spacing: 16) {
            Button {
                dismiss()
            } label: {
                Label("Volver", systemImage: "chevron.left")
            }
            .buttonStyle(.bordered)
            .accessibilityIdentifier("detail_back_button")

            if let rootTitle, let onPopToRoot {
                Button {
                    onPopToRoot()
                } label: {
                    Label(rootTitle, systemImage: rootSystemImage ?? "arrow.uturn.left")
                }
                .buttonStyle(.bordered)
                .accessibilityIdentifier("detail_root_button")
            }

            Spacer()
        }
        .focusSection()
    }

    private var headerSection: some View {
        let activeTitle = detail?.title ?? seedCard?.title ?? "Video"
        let activeThumb = detail?.thumbnailURL ?? seedCard?.thumbnailURL
        let activeAuthor = detail?.author ?? seedCard?.author ?? ""
        let activeDuration = detail?.duration ?? seedCard?.duration ?? ""
        let activeCard = detail?.summaryCard ?? seedCard
        let isFav = favorites.contains(vkey: vkey)

        return HStack(alignment: .top, spacing: 44) {
            PHRemoteImage(url: activeThumb) {
                RoundedRectangle(cornerRadius: 18).fill(Color.white.opacity(0.08))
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
                        let formattedRating = rating.contains("%") ? rating : "👍 \(rating)"
                        tagPill(formattedRating, color: .green.opacity(0.8), textColor: .white)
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
                        .focused($focusedControl, equals: .play)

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
                        .tint(isFav ? .pink : .white.opacity(0.16))
                        .focused($focusedControl, equals: .favorite)
                        .accessibilityIdentifier("detail_favorite_button")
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
                            PHVideoTile(
                                video: card,
                                isFavorite: favorites.contains(vkey: card.vkey)
                            )
                        }
                        .buttonStyle(.card)
                        .accessibilityIdentifier("detail_related_card")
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
            focusedControl = .play
        } catch {
            errorMessage = error.localizedDescription
        }
        isLoading = false
    }
}
