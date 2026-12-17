import Foundation

/// Builds the shared pool used by random-play features.
public func buildRandomPlaybackCandidates(
    history: [SongItem],
    liked: [SongItem],
    recommendations: [SongItem],
    avoidSongIds: Set<String> = [],
    avoidArtists: Set<String> = []
) -> [SongItem] {
    var pool: [SongItem] = []
    var seen = Set<String>()

    for song in history + liked + recommendations {
        guard song.kind == .song,
              !(song.thumbnail ?? "").isEmpty,
              !avoidSongIds.contains(song.id),
              !isArtistBlocked(song.artist, avoidArtists: avoidArtists),
              seen.insert(song.id).inserted else { continue }
        pool.append(song)
        if pool.count == 10 { break }
    }

    return pool
}
