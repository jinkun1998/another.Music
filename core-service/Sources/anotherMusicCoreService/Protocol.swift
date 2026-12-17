import Foundation
import anotherMusicCore

/// Any JSON value, so the service can pass things through without losing shape.
enum JSONValue: Codable, Sendable {
    case null
    case bool(Bool)
    case int(Int)
    case long(Int64)
    case double(Double)
    case string(String)
    case array([JSONValue])
    case object([String: JSONValue])

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .null
        } else if let value = try? container.decode(Bool.self) {
            self = .bool(value)
        } else if let value = try? container.decode(Int64.self) {
            self = .long(value)
        } else if let value = try? container.decode(Int.self) {
            self = .int(value)
        } else if let value = try? container.decode(Double.self) {
            self = .double(value)
        } else if let value = try? container.decode(String.self) {
            self = .string(value)
        } else if let value = try? container.decode([JSONValue].self) {
            self = .array(value)
        } else {
            self = .object(try container.decode([String: JSONValue].self))
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .null: try container.encodeNil()
        case .bool(let value): try container.encode(value)
        case .int(let value): try container.encode(value)
        case .long(let value): try container.encode(value)
        case .double(let value): try container.encode(value)
        case .string(let value): try container.encode(value)
        case .array(let value): try container.encode(value)
        case .object(let value): try container.encode(value)
        }
    }

    static func song(_ song: SongItem) -> JSONValue {
        .object([
            "id": .string(song.id),
            "title": .string(song.title),
            "artist": .string(song.artist),
            "album": song.album.map { JSONValue.string($0) } ?? .null,
            "duration": song.duration.map { JSONValue.int($0) } ?? .null,
            "thumbnail": song.thumbnail.map { JSONValue.string($0) } ?? .null,
            "kind": .string(song.kind.rawValue),
            "browseId": song.browseId.map { JSONValue.string($0) } ?? .null
        ])
    }
}

struct AuthPayload: Decodable {
    let cookie: String
    let sapisid: String
    let visitorData: String?
    let dataSyncId: String?
}

struct SearchPayload: Decodable {
    let query: String
    let params: String?
}

struct SearchParamsPayload: Decodable {
    let filter: String
}

struct HomePayload: Decodable {
    let history: [SongItem]?
    let liked: [SongItem]?
    let playStats: [String: PlayStat]?
    let youtubeHistory: [SongItem]?
    let avoidSongIds: [String]?
    let avoidArtists: [String]?
}

struct RandomCandidatesPayload: Decodable {
    let history: [SongItem]
    let liked: [SongItem]
    let recommendations: [SongItem]
}

struct BrowsePayload: Decodable {
    let browseId: String
}

struct VideoPayload: Decodable {
    let videoId: String
}

struct PagesPayload: Decodable {
    let maxPages: Int?
}

struct LyricsPayload: Decodable {
    let videoId: String?
    let title: String
    let artist: String
    let durationSec: Int?
}

struct LyricLinePayload: Decodable {
    let timeMs: Int64
    let text: String
}

struct TranslatePayload: Decodable {
    let trackId: String
    let lines: [LyricLinePayload]
    let targetLanguage: String
    let provider: LyricsTranslationProvider
    let customEndpoint: String?
    let customModel: String?
}

struct PathPayload: Decodable {
    let path: String
}

struct LibraryWritePayload: Decodable {
    let path: String
    let snapshot: JSONValue
}

struct SettingsWritePayload: Decodable {
    let path: String
    let settings: JSONValue
}

struct LinkPayload: Decodable {
    let videoId: String
    let platform: StreamingPlatform
}
