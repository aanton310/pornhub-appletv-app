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
        let nowFavorite: Bool
        if items.contains(where: { $0.vkey == card.vkey }) {
            items.removeAll { $0.vkey == card.vkey }
            nowFavorite = false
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
            nowFavorite = true
        }
        save()

        if let cookie = PHSessionStore.shared.cookieHeader, !cookie.isEmpty {
            Task {
                try? await PHClient.shared.setRemoteFavorite(vkey: card.vkey, isFavorite: nowFavorite, cookieHeader: cookie)
            }
        }
    }

    func remove(vkey: String) {
        guard items.contains(where: { $0.vkey == vkey }) else { return }
        items.removeAll { $0.vkey == vkey }
        save()
        if let cookie = PHSessionStore.shared.cookieHeader, !cookie.isEmpty {
            Task {
                try? await PHClient.shared.setRemoteFavorite(vkey: vkey, isFavorite: false, cookieHeader: cookie)
            }
        }
    }

    func mergeRemote(_ remote: [PHVideoCard]) {
        guard !remote.isEmpty else { return }
        var seen = Set<String>()
        var merged: [PHFavoriteEntry] = []
        merged.reserveCapacity(items.count + remote.count)

        for entry in items where seen.insert(entry.vkey).inserted {
            merged.append(entry)
        }
        for card in remote where seen.insert(card.vkey).inserted {
            merged.append(
                PHFavoriteEntry(
                    vkey: card.vkey,
                    title: card.title,
                    duration: card.duration,
                    author: card.author,
                    thumbnailURLString: card.thumbnailURL?.absoluteString ?? "",
                    addedAt: Date()
                )
            )
        }
        items = merged
        save()
    }

    private func load() {
        guard let data = UserDefaults.standard.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode([PHFavoriteEntry].self, from: data) else {
            items = []
            return
        }
        var seen = Set<String>()
        let deduplicated = decoded.filter { seen.insert($0.vkey).inserted }
        items = deduplicated
        if deduplicated.count != decoded.count {
            save()
        }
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
