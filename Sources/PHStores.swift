import Combine
import Foundation

@MainActor
final class PHFavoritesStore: ObservableObject {
    static let shared = PHFavoritesStore()

    @Published private(set) var items: [PHFavoriteEntry] = []
    private let storageKey = "pornhub_tv_favorites_v1"

    private init() {
        load()
    }

    func contains(vkey: String) -> Bool {
        items.contains { $0.vkey == vkey }
    }

    func toggle(_ card: PHVideoCard) {
        if items.contains(where: { $0.vkey == card.vkey }) {
            items.removeAll { $0.vkey == card.vkey }
        } else {
            items.removeAll { $0.vkey == card.vkey }
            let entry = PHFavoriteEntry(
                vkey: card.vkey,
                title: card.title,
                duration: card.duration,
                author: card.author,
                thumbnailURLString: card.thumbnailURL?.absoluteString ?? "",
                addedAt: Date()
            )
            items.insert(entry, at: 0)
        }
        save()
    }

    private func load() {
        guard let data = UserDefaults.standard.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode([PHFavoriteEntry].self, from: data) else {
            items = []
            return
        }
        var seen = Set<String>()
        items = decoded.filter { seen.insert($0.vkey).inserted }
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(items) else { return }
        UserDefaults.standard.set(data, forKey: storageKey)
    }
}

@MainActor
final class PHHistoryStore: ObservableObject {
    static let shared = PHHistoryStore()

    @Published private(set) var entries: [PHHistoryEntry] = []
    private let storageKey = "pornhub_tv_history_v1"
    private let maxEntries = 100

    private init() {
        load()
    }

    func isWatched(vkey: String) -> Bool {
        entries.contains { $0.vkey == vkey }
    }

    func record(_ card: PHVideoCard) {
        entries.removeAll { $0.vkey == card.vkey }
        let entry = PHHistoryEntry(
            vkey: card.vkey,
            title: card.title,
            duration: card.duration,
            author: card.author,
            thumbnailURLString: card.thumbnailURL?.absoluteString ?? "",
            watchedAt: Date()
        )
        entries.insert(entry, at: 0)
        if entries.count > maxEntries {
            entries = Array(entries.prefix(maxEntries))
        }
        save()
    }

    func remove(_ entry: PHHistoryEntry) {
        entries.removeAll { $0.vkey == entry.vkey }
        save()
    }

    func clearAll() {
        entries.removeAll()
        save()
    }

    private func load() {
        guard let data = UserDefaults.standard.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode([PHHistoryEntry].self, from: data) else {
            entries = []
            return
        }
        var seen = Set<String>()
        entries = Array(
            decoded
                .sorted { $0.watchedAt > $1.watchedAt }
                .filter { seen.insert($0.vkey).inserted }
                .prefix(maxEntries)
        )
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(entries) else { return }
        UserDefaults.standard.set(data, forKey: storageKey)
    }
}
