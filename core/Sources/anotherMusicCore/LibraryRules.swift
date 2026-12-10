import Foundation

/// How often a song was played and when it was last heard.
public struct PlayStat: Codable, Equatable, Sendable {
    public var playCount: Int
    public var lastPlayedAt: Date
    public var song: SongItem

    public init(playCount: Int, lastPlayedAt: Date = Date(), song: SongItem) {
        self.playCount = playCount
        self.lastPlayedAt = lastPlayedAt
        self.song = song
    }
}

/// Splits an artist credit into its parts, so "A feat. B" and "A, B" are both two artists.
public func extractArtistTokens(from artist: String) -> [String] {
    let trimmed = artist.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { return [] }

    let pattern = #"(?:\s*,\s*|\s*&\s*|\s*•\s*|\s+(?:feat\.?|ft\.?|featuring|vs\.?|x)\s+)"#
    let normalized: String
    if let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) {
        let range = NSRange(trimmed.startIndex..., in: trimmed)
        normalized = regex.stringByReplacingMatches(in: trimmed, range: range, withTemplate: "\u{1F}")
    } else {
        normalized = trimmed
    }

    let ignored: Set<String> = ["youtube music", "unknown", "various artists"]
    var result: [String] = []
    var seen = Set<String>()

    for raw in normalized.components(separatedBy: "\u{1F}") {
        let token = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let key = token.lowercased()
        guard !token.isEmpty, !ignored.contains(key), seen.insert(key).inserted else { continue }
        result.append(token)
    }

    return result
}

/// True when the artist, or any artist credited on the song, is on the block list.
public func isArtistBlocked(_ artist: String, avoidArtists: Set<String>) -> Bool {
    guard !avoidArtists.isEmpty else { return false }
    let wholeKey = artist.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    if !wholeKey.isEmpty && avoidArtists.contains(wholeKey) {
        return true
    }
    for token in extractArtistTokens(from: artist) {
        if avoidArtists.contains(token.lowercased()) {
            return true
        }
    }
    return false
}

/// Ranks the songs the listener hears most, with recent plays counting for more.
public func rankUsualListens(
    playStats: [String: PlayStat],
    history: [SongItem],
    youtubeHistory: [SongItem],
    liked: [SongItem],
    avoidSongIds: Set<String> = [],
    avoidArtists: Set<String> = [],
    limit: Int = 20,
    now: Date = Date()
) -> [SongItem] {
    var scores: [String: Double] = [:]
    var songs: [String: SongItem] = [:]

    for (id, stat) in playStats where stat.song.kind == .song {
        guard !avoidSongIds.contains(id), !isArtistBlocked(stat.song.artist, avoidArtists: avoidArtists) else { continue }
        let daysSince = max(0.0, now.timeIntervalSince(stat.lastPlayedAt) / 86400.0)
        let weight = Double(max(stat.playCount, 1)) * exp(-daysSince / 21.0) * 2.5
        scores[id, default: 0.0] += weight
        songs[id] = stat.song
    }

    for (idx, song) in history.prefix(80).enumerated() where song.kind == .song {
        guard !avoidSongIds.contains(song.id), !isArtistBlocked(song.artist, avoidArtists: avoidArtists) else { continue }
        scores[song.id, default: 0.0] += exp(-Double(idx) / 14.0)
        if songs[song.id] == nil { songs[song.id] = song }
    }

    for (idx, song) in youtubeHistory.prefix(80).enumerated() where song.kind == .song {
        guard !avoidSongIds.contains(song.id), !isArtistBlocked(song.artist, avoidArtists: avoidArtists) else { continue }
        scores[song.id, default: 0.0] += 1.4 * exp(-Double(idx) / 20.0)
        if songs[song.id] == nil { songs[song.id] = song }
    }

    for song in liked.suffix(80) where song.kind == .song {
        guard !avoidSongIds.contains(song.id), !isArtistBlocked(song.artist, avoidArtists: avoidArtists) else { continue }
        scores[song.id, default: 0.0] += 2.0
        if songs[song.id] == nil { songs[song.id] = song }
    }

    let sorted = scores.sorted { $0.value > $1.value }.compactMap { songs[$0.key] }
    return Array(sorted.prefix(limit))
}
