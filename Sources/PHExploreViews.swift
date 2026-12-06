import SwiftUI

struct PHCategoriesView: View {
    let onOpenVideo: (PHVideoCard) -> Void

    @ObservedObject private var history = PHHistoryStore.shared

    @State private var categories: [PHCategory] = []
    @State private var selectedCategory: PHCategory?
    @State private var searchQuery = ""
    @State private var sortOrder: PHSortOrder = .relevance
    @State private var items: [PHVideoCard] = []
    @State private var page = 1
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var activeTask: Task<Void, Never>?

    private let columns = [
        GridItem(.adaptive(minimum: 340, maximum: 380), spacing: 36)
    ]

    var body: some View {
        ZStack {
            PHAmbientBackground()

            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    HStack(spacing: 18) {
                        Text("Categorías y Catálogo")
                            .font(.title2.weight(.bold))

                        Spacer()

                        TextField("Buscar en Pornhub…", text: $searchQuery)
                            .autocorrectionDisabled(true)
                            .submitLabel(.search)
                            .frame(maxWidth: 460)
                            .onSubmit {
                                triggerLoad(immediate: true)
                            }
                            .onChange(of: searchQuery) { _, newValue in
                                let trimmed = newValue.trimmingCharacters(in: .whitespacesAndNewlines)
                                if trimmed.isEmpty || trimmed.count >= 2 {
                                    triggerLoad(immediate: false)
                                }
                            }

                        Button {
                            triggerLoad(immediate: true)
                        } label: {
                            Label("Buscar", systemImage: "magnifyingglass")
                        }
                        .buttonStyle(.borderedProminent)
                    }
                    .padding(.horizontal, 60)
                    .focusSection()

                    if !categories.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 12) {
                                ForEach(categories) { cat in
                                    Button(cat.name) {
                                        searchQuery = ""
                                        selectedCategory = cat
                                        triggerLoad(immediate: true)
                                    }
                                    .buttonStyle(.borderedProminent)
                                    .tint(selectedCategory?.id == cat.id && searchQuery.isEmpty ? Color.accentColor : Color.white.opacity(0.14))
                                }
                            }
                            .padding(.horizontal, 60)
                            .padding(.vertical, 8)
                        }
                        .scrollClipDisabled()
                        .focusSection()
                    }

                    if !searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 12) {
                                ForEach(PHSortOrder.allCases) { order in
                                    Button(order.rawValue) {
                                        sortOrder = order
                                        triggerLoad(immediate: true)
                                    }
                                    .buttonStyle(.borderedProminent)
                                    .tint(sortOrder == order ? Color.accentColor : Color.white.opacity(0.14))
                                }
                            }
                            .padding(.horizontal, 60)
                            .padding(.vertical, 4)
                        }
                        .scrollClipDisabled()
                        .focusSection()
                    }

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
                            Button("Reintentar") { triggerLoad(immediate: true) }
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
                        LazyVGrid(columns: columns, spacing: 44) {
                            ForEach(items) { video in
                                Button {
                                    onOpenVideo(video)
                                } label: {
                                    PHVideoTile(video: video, watched: history.isWatched(vkey: video.vkey))
                                }
                                .buttonStyle(.card)
                            }
                        }
                        .padding(.horizontal, 60)

                        HStack {
                            Spacer()
                            Button {
                                Task { await loadMore() }
                            } label: {
                                if isLoading {
                                    ProgressView()
                                } else {
                                    Label("Cargar más (Pág. \(page + 1))", systemImage: "plus.circle")
                                }
                            }
                            .buttonStyle(.borderedProminent)
                            .disabled(isLoading)
                            Spacer()
                        }
                        .padding(.top, 16)
                    }
                }
                .padding(.top, 56)
                .padding(.bottom, 90)
            }
            .scrollClipDisabled()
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

    private func triggerLoad(immediate: Bool) {
        activeTask?.cancel()
        activeTask = Task {
            if !immediate {
                try? await Task.sleep(nanoseconds: 400_000_000)
                guard !Task.isCancelled else { return }
            }
            await reload()
        }
    }

    private func reload() async {
        isLoading = true
        errorMessage = nil
        page = 1
        items = []
        let trimmed = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            let loaded: [PHVideoCard]
            if trimmed.isEmpty {
                loaded = try await PHClient.shared.fetchFeed(path: selectedCategory?.path ?? "/video", page: 1)
            } else {
                loaded = try await PHClient.shared.search(query: trimmed, order: sortOrder, page: 1)
            }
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
        let trimmed = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            let loaded: [PHVideoCard]
            if trimmed.isEmpty {
                loaded = try await PHClient.shared.fetchFeed(path: selectedCategory?.path ?? "/video", page: nextPage)
            } else {
                loaded = try await PHClient.shared.search(query: trimmed, order: sortOrder, page: nextPage)
            }
            let existing = Set(items.map(\.vkey))
            items.append(contentsOf: loaded.filter { !existing.contains($0.vkey) })
            page = nextPage
        } catch {
            errorMessage = error.localizedDescription
        }
        isLoading = false
    }
}

struct PHSearchView: View {
    let onOpenVideo: (PHVideoCard) -> Void

    @ObservedObject private var history = PHHistoryStore.shared

    @State private var query = ""
    @State private var sortOrder: PHSortOrder = .relevance
    @State private var suggestions: [PHVideoCard] = []
    @State private var results: [PHVideoCard] = []
    @State private var page = 1
    @State private var isSearching = false
    @State private var didSearch = false
    @State private var errorMessage: String?
    @State private var searchTask: Task<Void, Never>?

    private let columns = [
        GridItem(.adaptive(minimum: 340, maximum: 380), spacing: 36)
    ]

    var body: some View {
        NavigationStack {
            ZStack {
                PHAmbientBackground()

                ScrollView {
                    VStack(alignment: .leading, spacing: 22) {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 12) {
                                ForEach(PHSortOrder.allCases) { order in
                                    Button(order.rawValue) {
                                        sortOrder = order
                                        if !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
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

                        if isSearching && results.isEmpty {
                            VStack(spacing: 16) {
                                ProgressView().scaleEffect(1.4)
                                Text("Buscando en Pornhub…")
                                    .font(.headline)
                                    .foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.top, 90)
                        } else if let errorMessage, results.isEmpty {
                            Text(errorMessage)
                                .font(.headline)
                                .foregroundStyle(.orange)
                                .padding(.horizontal, 60)
                        } else if didSearch && results.isEmpty {
                            Text("No se encontraron videos para «\(query)».")
                                .font(.headline)
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 60)
                                .padding(.top, 50)
                        } else if !didSearch && !suggestions.isEmpty {
                            Text("Sugerencias populares")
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
                        } else if !results.isEmpty {
                            LazyVGrid(columns: columns, spacing: 44) {
                                ForEach(results) { video in
                                    Button {
                                        onOpenVideo(video)
                                    } label: {
                                        PHVideoTile(video: video, watched: history.isWatched(vkey: video.vkey))
                                    }
                                    .buttonStyle(.card)
                                }
                            }
                            .padding(.horizontal, 60)

                            HStack {
                                Spacer()
                                Button {
                                    Task { await loadMore() }
                                } label: {
                                    if isSearching {
                                        ProgressView()
                                    } else {
                                        Label("Cargar más (Pág. \(page + 1))", systemImage: "plus.circle")
                                    }
                                }
                                .buttonStyle(.borderedProminent)
                                .disabled(isSearching)
                                Spacer()
                            }
                            .padding(.top, 16)
                        }
                    }
                    .padding(.top, 24)
                    .padding(.bottom, 90)
                }
                .scrollClipDisabled()
            }
            .searchable(text: $query, prompt: "Buscar videos en Pornhub…")
            .onSubmit(of: .search) {
                triggerSearch(immediate: true)
            }
            .onChange(of: query) { _, newValue in
                let trimmed = newValue.trimmingCharacters(in: .whitespacesAndNewlines)
                if trimmed.isEmpty {
                    searchTask?.cancel()
                    results = []
                    didSearch = false
                    errorMessage = nil
                    isSearching = false
                } else if trimmed.count >= 2 {
                    triggerSearch(immediate: false)
                }
            }
        }
        .task {
            if suggestions.isEmpty {
                suggestions = (try? await PHClient.shared.fetchFeed(path: "/video?o=ht", page: 1)) ?? []
            }
        }
    }

    private func triggerSearch(immediate: Bool) {
        searchTask?.cancel()
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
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
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        isSearching = true
        didSearch = true
        errorMessage = nil
        page = 1
        results = []
        do {
            let loaded = try await PHClient.shared.search(query: trimmed, order: sortOrder, page: 1)
            guard !Task.isCancelled else { return }
            results = loaded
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
        guard !isSearching else { return }
        isSearching = true
        let nextPage = page + 1
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            let loaded = try await PHClient.shared.search(query: trimmed, order: sortOrder, page: nextPage)
            let existing = Set(results.map(\.vkey))
            results.append(contentsOf: loaded.filter { !existing.contains($0.vkey) })
            page = nextPage
        } catch {
            errorMessage = error.localizedDescription
        }
        isSearching = false
    }
}
