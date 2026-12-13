import SwiftUI

struct PHCategoriesView: View {
    let onOpenVideo: (PHVideoCard) -> Void

    @ObservedObject private var history = PHHistoryStore.shared
    @ObservedObject private var favorites = PHFavoritesStore.shared

    @State private var categories: [PHCategory] = []
    @State private var selectedCategory: PHCategory?
    @State private var items: [PHVideoCard] = []
    @State private var page = 1
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var activeTask: Task<Void, Never>?
    @State private var pendingFocusID: String?
    @FocusState private var focusedItemID: String?

    private let columns = [
        GridItem(.adaptive(minimum: 340, maximum: 380), spacing: 36)
    ]

    var body: some View {
        ScrollViewReader { proxy in
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                HStack(spacing: 16) {
                    Text(selectedCategory?.name ?? "Categorías y Catálogo")
                        .font(.title2.weight(.bold))

                    Spacer()

                    if !items.isEmpty {
                        Text("\(items.count) videos cargados")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal, 60)

                categoriesChipsBar

                if isLoading && items.isEmpty {
                    VStack(spacing: 16) {
                        ProgressView().scaleEffect(1.4)
                        Text("Cargando videos…")
                            .font(.headline)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 100)
                } else if let errorMessage, items.isEmpty {
                    VStack(spacing: 16) {
                        Text(errorMessage).font(.headline).foregroundStyle(.orange)
                        Button("Reintentar") { triggerLoad() }
                            .buttonStyle(.borderedProminent)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 100)
                } else if items.isEmpty {
                    Text("No se encontraron videos.")
                        .font(.headline)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 60)
                        .padding(.top, 60)
                } else {
                    let rows = stride(from: 0, to: items.count, by: 4).map {
                        Array(items[$0..<min($0 + 4, items.count)])
                    }
                    LazyVStack(alignment: .leading, spacing: 44) {
                        ForEach(Array(rows.enumerated()), id: \.offset) { _, rowItems in
                            HStack(spacing: 36) {
                                ForEach(rowItems) { video in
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
                                    .id(video.vkey)
                                    .focused($focusedItemID, equals: video.vkey)
                                    .contextMenu {
                                        Button {
                                            favorites.toggle(video)
                                        } label: {
                                            Label(isFav ? "Quitar de Favoritos" : "Añadir a Favoritos", systemImage: isFav ? "heart.slash" : "heart.fill")
                                        }
                                    }
                                }
                                Spacer(minLength: 0)
                            }
                        }
                    }
                    .padding(.horizontal, 60)

                    HStack {
                        Spacer()
                        Button {
                            guard !isLoading else { return }
                            Task { await loadMore() }
                        } label: {
                            HStack(spacing: 12) {
                                ZStack {
                                    if isLoading {
                                        ProgressView()
                                    } else {
                                        Image(systemName: "plus.circle")
                                    }
                                }
                                .frame(width: 28, height: 28)
                                Text(isLoading ? "Cargando página \(page + 1)…" : "Cargar más (Pág. \(page + 1))")
                            }
                            .frame(minWidth: 460)
                        }
                        .buttonStyle(.borderedProminent)
                        .id("cat_load_more")
                        .focused($focusedItemID, equals: "cat_load_more")
                        Spacer()
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 16)
                    .focusSection()
                }
            }
            .padding(.top, 52)
            .padding(.bottom, 90)
        }
        .scrollClipDisabled()
        .onChange(of: pendingFocusID) { _, targetID in
            guard let targetID else { return }
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(60))
                proxy.scrollTo(targetID, anchor: .center)
                try? await Task.sleep(for: .milliseconds(150))
                focusedItemID = targetID
                try? await Task.sleep(for: .milliseconds(80))
                if focusedItemID != targetID {
                    proxy.scrollTo(targetID, anchor: .center)
                    focusedItemID = targetID
                }
                pendingFocusID = nil
            }
        }
        }
        .task {
            if categories.isEmpty {
                categories = (try? await PHClient.shared.fetchCategories()) ?? []
                if selectedCategory == nil {
                    selectedCategory = categories.first
                }
            }
            if items.isEmpty {
                await reload()
            }
        }
    }

    @ViewBuilder
    private var categoriesChipsBar: some View {
        if !categories.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(categories) { cat in
                        Button(cat.name) {
                            selectedCategory = cat
                            triggerLoad()
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(selectedCategory?.id == cat.id ? Color.accentColor : Color.white.opacity(0.14))
                    }
                }
                .padding(.horizontal, 60)
                .padding(.vertical, 8)
            }
            .scrollClipDisabled()
            .focusSection()
        }
    }

    private func triggerLoad() {
        activeTask?.cancel()
        activeTask = Task {
            await reload()
        }
    }

    private func reload() async {
        isLoading = true
        errorMessage = nil
        page = 1
        items = []
        do {
            let loaded = try await PHClient.shared.fetchFeed(path: selectedCategory?.path ?? "/video", page: 1)
            guard !Task.isCancelled else { return }
            items = loaded
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled else { return }
            errorMessage = error.localizedDescription
        }
        if !Task.isCancelled {
            isLoading = false
        }
    }

    private func loadMore() async {
        guard !isLoading else { return }
        isLoading = true
        let nextPage = page + 1
        do {
            let loaded = try await PHClient.shared.fetchFeed(path: selectedCategory?.path ?? "/video", page: nextPage)
            let existing = Set(items.map(\.vkey))
            let newItems = loaded.filter { !existing.contains($0.vkey) }
            items.append(contentsOf: newItems)
            page = nextPage
            pendingFocusID = newItems.first?.vkey ?? items.last?.vkey
        } catch {
            errorMessage = error.localizedDescription
        }
        isLoading = false
    }
}

struct PHSearchView: View {
    let onOpenVideo: (PHVideoCard) -> Void
    var resetTrigger: Int = 0

    @ObservedObject private var history = PHHistoryStore.shared
    @ObservedObject private var favorites = PHFavoritesStore.shared
    @AppStorage("ph_recent_searches_v1") private var recentSearchesData = Data()

    @State private var query = ""
    @State private var activeQuery = ""
    @State private var sortOrder: PHSortOrder = .relevance
    @State private var suggestions: [PHVideoCard] = []
    @State private var results: [PHVideoCard] = []
    @State private var page = 1
    @State private var hasMorePages = true
    @State private var isSearching = false
    @State private var isLoadingMore = false
    @State private var didSearch = false
    @State private var errorMessage: String?
    @State private var searchTask: Task<Void, Never>?
    @State private var pendingFocusID: String?
    @FocusState private var focusedItemID: String?

    private let quickTerms = ["Latina", "Amateur", "MILF", "POV", "Anal", "Hentai", "Lesbianas", "4K"]

    private let columns = [
        GridItem(.adaptive(minimum: 340, maximum: 380), spacing: 36)
    ]

    private var normalizedQuery: String {
        PHClient.normalizeSearchQuery(query)
    }

    private var recentQueries: [String] {
        (try? JSONDecoder().decode([String].self, from: recentSearchesData)) ?? []
    }

    var body: some View {
        ScrollViewReader { proxy in
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        ForEach(PHSortOrder.allCases) { order in
                            Button(order.rawValue) {
                                sortOrder = order
                                if !normalizedQuery.isEmpty {
                                    triggerSearch(immediate: true)
                                }
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(sortOrder == order ? Color.accentColor : Color.white.opacity(0.14))
                        }
                    }
                    .padding(.horizontal, 60)
                    .padding(.vertical, 8)
                }
                .scrollClipDisabled()
                .focusSection()

                if isSearching || (!normalizedQuery.isEmpty && activeQuery != normalizedQuery && errorMessage == nil) {
                    VStack(spacing: 16) {
                        ProgressView().scaleEffect(1.4)
                        Text("Buscando «\(normalizedQuery)» en Pornhub…")
                            .font(.headline)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 90)
                } else if let errorMessage, results.isEmpty {
                    VStack(spacing: 16) {
                        Text(errorMessage)
                            .font(.headline)
                            .foregroundStyle(.orange)
                        Button("Reintentar") {
                            triggerSearch(immediate: true)
                        }
                        .buttonStyle(.borderedProminent)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 70)
                } else if normalizedQuery.isEmpty {
                    suggestionsContent
                } else if didSearch && results.isEmpty {
                    VStack(spacing: 18) {
                        Image(systemName: "magnifyingglass.circle")
                            .font(.system(size: 56))
                            .foregroundStyle(.secondary)
                        Text("No se encontraron videos para «\(activeQuery)».")
                            .font(.title3.weight(.semibold))
                        Text("Prueba con otra palabra clave o elige una sugerencia rápida.")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                        Button {
                            clearSearch()
                        } label: {
                            Label("Limpiar búsqueda", systemImage: "xmark.circle")
                        }
                        .buttonStyle(.borderedProminent)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 60)
                } else if !results.isEmpty {
                    HStack(spacing: 12) {
                        Text("Resultados para «\(activeQuery)»")
                            .font(.title3.weight(.bold))
                        Text("\(results.count) videos")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(Color.white.opacity(0.10), in: Capsule())
                    }
                    .padding(.horizontal, 60)

                    let rows = stride(from: 0, to: results.count, by: 4).map {
                        Array(results[$0..<min($0 + 4, results.count)])
                    }
                    LazyVStack(alignment: .leading, spacing: 44) {
                        ForEach(Array(rows.enumerated()), id: \.offset) { _, rowItems in
                            HStack(spacing: 36) {
                                ForEach(rowItems) { video in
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
                                    .id(video.vkey)
                                    .focused($focusedItemID, equals: video.vkey)
                                    .accessibilityIdentifier("search_result_card")
                                    .contextMenu {
                                        Button {
                                            favorites.toggle(video)
                                        } label: {
                                            Label(isFav ? "Quitar de Favoritos" : "Añadir a Favoritos", systemImage: isFav ? "heart.slash" : "heart.fill")
                                        }
                                    }
                                }
                                Spacer(minLength: 0)
                            }
                        }
                    }
                    .padding(.horizontal, 60)

                    if hasMorePages {
                        HStack {
                            Spacer()
                            Button {
                                guard !isLoadingMore else { return }
                                Task { await loadMore() }
                            } label: {
                                HStack(spacing: 12) {
                                    ZStack {
                                        if isLoadingMore {
                                            ProgressView()
                                        } else {
                                            Image(systemName: "plus.circle")
                                        }
                                    }
                                    .frame(width: 28, height: 28)
                                    Text(isLoadingMore ? "Cargando página \(page + 1)…" : "Cargar más (Pág. \(page + 1))")
                                }
                                .frame(minWidth: 460)
                            }
                            .buttonStyle(.borderedProminent)
                            .id("search_load_more")
                            .focused($focusedItemID, equals: "search_load_more")
                            Spacer()
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.top, 16)
                        .focusSection()
                    }
                }
            }
            .padding(.top, 24)
            .padding(.bottom, 90)
        }
        .scrollClipDisabled()
        .onChange(of: pendingFocusID) { _, targetID in
            guard let targetID else { return }
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(60))
                proxy.scrollTo(targetID, anchor: .center)
                try? await Task.sleep(for: .milliseconds(150))
                focusedItemID = targetID
                try? await Task.sleep(for: .milliseconds(80))
                if focusedItemID != targetID {
                    proxy.scrollTo(targetID, anchor: .center)
                    focusedItemID = targetID
                }
                pendingFocusID = nil
            }
        }
        }
        .searchable(text: $query, prompt: "Buscar videos en Pornhub")
        .onSubmit(of: .search) {
            triggerSearch(immediate: true)
        }
        .onChange(of: query) { _, newValue in
            let trimmed = PHClient.normalizeSearchQuery(newValue)
            if trimmed.isEmpty {
                clearSearchStateOnly()
            } else if trimmed.count >= 2 {
                triggerSearch(immediate: false)
            }
        }
        .onChange(of: resetTrigger) { _, _ in
            clearSearch()
        }
        .task {
            if suggestions.isEmpty {
                suggestions = (try? await PHClient.shared.fetchFeed(path: "/video?o=ht", page: 1)) ?? []
            }
        }
    }

    @ViewBuilder
    private var suggestionsContent: some View {
        VStack(alignment: .leading, spacing: 26) {
            if !recentQueries.isEmpty {
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Text("Búsquedas recientes")
                            .font(.title3.weight(.bold))
                        Spacer()
                        Button("Limpiar historial") {
                            recentSearchesData = Data()
                        }
                        .buttonStyle(.bordered)
                    }
                    .padding(.horizontal, 60)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 14) {
                            ForEach(recentQueries, id: \.self) { term in
                                Button {
                                    query = term
                                    triggerSearch(immediate: true)
                                } label: {
                                    Label(term, systemImage: "clock.arrow.circlepath")
                                }
                                .buttonStyle(.borderedProminent)
                                .tint(Color.white.opacity(0.18))
                            }
                        }
                        .padding(.horizontal, 60)
                        .padding(.vertical, 8)
                    }
                    .scrollClipDisabled()
                }
                .focusSection()
            }

            VStack(alignment: .leading, spacing: 14) {
                Text("Búsquedas populares")
                    .font(.title3.weight(.bold))
                    .padding(.horizontal, 60)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 14) {
                        ForEach(quickTerms, id: \.self) { term in
                            Button {
                                query = term
                                triggerSearch(immediate: true)
                            } label: {
                                Label(term, systemImage: "magnifyingglass")
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(Color.white.opacity(0.14))
                            .accessibilityIdentifier("quick_term_\(term)")
                        }
                    }
                    .padding(.horizontal, 60)
                    .padding(.vertical, 8)
                }
                .scrollClipDisabled()
            }
            .focusSection()

            if !suggestions.isEmpty {
                Text("Tendencias recomendadas")
                    .font(.title3.weight(.bold))
                    .padding(.horizontal, 60)

                LazyVGrid(columns: columns, spacing: 44) {
                    ForEach(suggestions) { video in
                        Button {
                            onOpenVideo(video)
                        } label: {
                            PHVideoTile(video: video, watched: history.isWatched(vkey: video.vkey))
                        }
                        .buttonStyle(.card)
                    }
                }
                .padding(.horizontal, 60)
            }
        }
    }

    private func clearSearch() {
        query = ""
        clearSearchStateOnly()
    }

    private func clearSearchStateOnly() {
        searchTask?.cancel()
        activeQuery = ""
        results = []
        didSearch = false
        errorMessage = nil
        isSearching = false
        isLoadingMore = false
    }

    private func saveRecentQuery(_ term: String) {
        var list = recentQueries.filter { $0.caseInsensitiveCompare(term) != .orderedSame }
        list.insert(term, at: 0)
        if list.count > 10 {
            list = Array(list.prefix(10))
        }
        if let encoded = try? JSONEncoder().encode(list) {
            recentSearchesData = encoded
        }
    }

    private func triggerSearch(immediate: Bool) {
        searchTask?.cancel()
        let trimmed = normalizedQuery
        guard !trimmed.isEmpty else { return }
        searchTask = Task {
            if !immediate {
                try? await Task.sleep(nanoseconds: 400_000_000)
                guard !Task.isCancelled else { return }
            }
            await performSearch()
        }
    }

    private func performSearch() async {
        let trimmed = normalizedQuery
        guard !trimmed.isEmpty else { return }
        isSearching = true
        didSearch = true
        activeQuery = trimmed
        errorMessage = nil
        page = 1
        results = []
        do {
            let loaded = try await PHClient.shared.search(query: trimmed, order: sortOrder, page: 1)
            guard !Task.isCancelled else { return }
            results = loaded
            hasMorePages = !loaded.isEmpty
            saveRecentQuery(trimmed)
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled else { return }
            errorMessage = error.localizedDescription
        }
        if !Task.isCancelled {
            isSearching = false
        }
    }

    private func loadMore() async {
        guard !isLoadingMore, hasMorePages, !activeQuery.isEmpty else { return }
        isLoadingMore = true
        let nextPage = page + 1
        do {
            let loaded = try await PHClient.shared.search(query: activeQuery, order: sortOrder, page: nextPage)
            let existing = Set(results.map(\.vkey))
            let newItems = loaded.filter { !existing.contains($0.vkey) }
            results.append(contentsOf: newItems)
            page = nextPage
            hasMorePages = !newItems.isEmpty
            pendingFocusID = newItems.first?.vkey ?? results.last?.vkey
        } catch {
            errorMessage = error.localizedDescription
        }
        isLoadingMore = false
    }
}
