import Foundation

public enum MediaItemKind: String, Codable, Sendable {
    case song
    case video
    case album
    case playlist
    case artist
}

public enum SearchFilterType: String, CaseIterable, Identifiable, Sendable {
    case all = "All"
    case songs = "Songs"
    case videos = "Videos"
    case albums = "Albums"
    case artists = "Artists"
    case playlists = "Playlists"

    public var id: String { rawValue }

    public var params: String? {
        switch self {
        case .all: return nil
        case .songs: return "EgWKAQIIAWoKEAkQBRAKEAMQBA%3D%3D"
        case .videos: return "EgWKAQIQAWoKEAkQChAFEAMQBA%3D%3D"
        case .albums: return "EgWKAQIYAWoKEAkQChAFEAMQBA%3D%3D"
        case .artists: return "EgWKAQIgAWoKEAkQChAFEAMQBA%3D%3D"
        case .playlists: return "EgeKAQQoAEABagoQAxAEEAoQCRAF"
        }
    }
}

public struct SongItem: Identifiable, Hashable, Codable, Sendable {
    public let id: String
    public let title: String
    public let artist: String
    public let album: String?
    public let duration: Int?
    public let thumbnail: String?
    public let kind: MediaItemKind
    public let browseId: String?

    public init(
        id: String,
        title: String,
        artist: String,
        album: String? = nil,
        duration: Int? = nil,
        thumbnail: String? = nil,
        kind: MediaItemKind = .song,
        browseId: String? = nil
    ) {
        self.id = id
        self.title = title
        self.artist = artist
        self.album = album
        self.duration = duration
        self.thumbnail = thumbnail
        self.kind = kind
        self.browseId = browseId
    }
}

public struct HomeSection: Identifiable, Sendable {
    public let id: String
    public let title: String
    public let label: String?
    public let items: [SongItem]
    public let isTrackGrid: Bool

    public init(id: String = UUID().uuidString, title: String, label: String? = nil, items: [SongItem], isTrackGrid: Bool = false) {
        self.id = id
        self.title = title
        self.label = label
        self.items = items
        self.isTrackGrid = isTrackGrid
    }
}

public struct LyricLine: Identifiable, Equatable, Sendable {
    public var id: Int64 { timeMs }
    public let timeMs: Int64
    public let text: String

    public init(timeMs: Int64, text: String) {
        self.timeMs = timeMs
        self.text = text
    }
}

// ponytail: four time buckets cover standard day periods with optional personalized user name suffix
public func timeGreeting(hour: Int = Calendar.current.component(.hour, from: Date()), name: String? = nil) -> String {
    let base: String
    switch hour {
    case 5..<12: base = "Good morning"
    case 12..<17: base = "Good afternoon"
    case 17..<22: base = "Good evening"
    default: base = "Good night"
    }
    if let name = name?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty {
        return "\(base), \(name)"
    }
    return base
}
