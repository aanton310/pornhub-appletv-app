import Foundation

struct PHVideoCard: Identifiable, Hashable, Codable {
    var id: String { vkey }
    let vkey: String
    let title: String
    let duration: String
    let thumbnailURL: URL?
    let previewVideoURL: URL?
    let author: String
    let views: String
    let rating: String
    let isHD: Bool
}

struct PHStreamOption: Identifiable, Hashable {
    let id = UUID()
    let quality: String
    let format: String
    let streamURL: URL

    var qualityRank: Int {
        Int(quality.replacingOccurrences(of: "[^0-9]", with: "", options: .regularExpression)) ?? 0
    }
}

struct PHVideoDetail: Identifiable {
    var id: String { vkey }
    let vkey: String
    let title: String
    let author: String
    let duration: String
    let views: String
    let rating: String
    let thumbnailURL: URL?
    let tags: [String]
    let streams: [PHStreamOption]
    let related: [PHVideoCard]

    var summaryCard: PHVideoCard {
        PHVideoCard(
            vkey: vkey,
            title: title,
            duration: duration,
            thumbnailURL: thumbnailURL,
            previewVideoURL: nil,
            author: author,
            views: views,
            rating: rating,
            isHD: streams.contains { $0.qualityRank >= 720 }
        )
    }
}

struct PHPlayableStream: Identifiable {
    let id = UUID()
    let streamURL: URL
    let headers: [String: String]
    let title: String
    let subtitle: String
}

struct PHCategory: Identifiable, Hashable {
    var id: String { path }
    let name: String
    let path: String
}

enum PHSortOrder: String, CaseIterable, Identifiable {
    case relevance = "Relevancia"
    case mostViewed = "Más vistos"
    case topRated = "Mejor valorados"
    case newest = "Más recientes"
    case longest = "Más largos"

    var id: String { rawValue }

    var queryValue: String? {
        switch self {
        case .relevance: return nil
        case .mostViewed: return "mv"
        case .topRated: return "tr"
        case .newest: return "mr"
        case .longest: return "lg"
        }
    }
}

struct PHNavTarget: Hashable {
    let vkey: String
    let seedCard: PHVideoCard?

    func hash(into hasher: inout Hasher) {
        hasher.combine(vkey)
    }

    static func == (lhs: PHNavTarget, rhs: PHNavTarget) -> Bool {
        lhs.vkey == rhs.vkey
    }
}

struct PHFavoriteEntry: Identifiable, Codable, Hashable {
    var id: String { vkey }
    let vkey: String
    let title: String
    let duration: String
    let author: String
    let thumbnailURLString: String
    let addedAt: Date

    var thumbnailURL: URL? { URL(string: thumbnailURLString) }
}

struct PHHistoryEntry: Identifiable, Codable, Hashable {
    var id: String { vkey }
    let vkey: String
    let title: String
    let duration: String
    let author: String
    let thumbnailURLString: String
    let watchedAt: Date

    var thumbnailURL: URL? { URL(string: thumbnailURLString) }
}

struct PHUserProfile: Codable, Equatable {
    let username: String
    let displayName: String
    let profileURLString: String
    let avatarURLString: String

    var avatarURL: URL? { URL(string: avatarURLString) }
}
