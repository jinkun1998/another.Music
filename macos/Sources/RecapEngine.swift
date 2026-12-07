import Foundation

public struct RecapSongEntry: Identifiable, Equatable, Sendable {
    public var id: String { song.id }
    public let song: SongItem
    public let playCount: Int
    public let lastPlayedAt: Date?

    public init(song: SongItem, playCount: Int, lastPlayedAt: Date? = nil) {
        self.song = song
        self.playCount = playCount
        self.lastPlayedAt = lastPlayedAt
    }
}

public struct RecapArtistEntry: Identifiable, Equatable, Sendable {
    public var id: String { artist.lowercased() }
    public let artist: String
    public let playCount: Int
    public let trackCount: Int
    public let representativeThumbnail: String?

    public init(artist: String, playCount: Int, trackCount: Int, representativeThumbnail: String? = nil) {
        self.artist = artist
        self.playCount = playCount
        self.trackCount = trackCount
        self.representativeThumbnail = representativeThumbnail
    }
}

public struct ListeningPersona: Equatable, Sendable {
    public let title: String
    public let icon: String
    public let subtitle: String

    public init(title: String, icon: String, subtitle: String) {
        self.title = title
        self.icon = icon
        self.subtitle = subtitle
    }
}

public struct RecapSnapshot: Equatable, Sendable {
    public let username: String
    public let userTag: String
    public let totalListeningTimeSec: Int
    public let totalPlays: Int
    public let uniqueTrackCount: Int
    public let uniqueArtistCount: Int
    public let favoritesCount: Int
    public let youtubeHistoryCount: Int
    public let topArtistSharePercent: Int
    public let topSongs: [RecapSongEntry]
    public let topArtists: [RecapArtistEntry]
    public let persona: ListeningPersona

    public init(
        username: String,
        userTag: String,
        totalListeningTimeSec: Int,
        totalPlays: Int,
        uniqueTrackCount: Int,
        uniqueArtistCount: Int,
        favoritesCount: Int,
        youtubeHistoryCount: Int,
        topArtistSharePercent: Int,
        topSongs: [RecapSongEntry],
        topArtists: [RecapArtistEntry],
        persona: ListeningPersona
    ) {
        self.username = username
        self.userTag = userTag
        self.totalListeningTimeSec = totalListeningTimeSec
        self.totalPlays = totalPlays
        self.uniqueTrackCount = uniqueTrackCount
        self.uniqueArtistCount = uniqueArtistCount
        self.favoritesCount = favoritesCount
        self.youtubeHistoryCount = youtubeHistoryCount
        self.topArtistSharePercent = topArtistSharePercent
        self.topSongs = topSongs
        self.topArtists = topArtists
        self.persona = persona
    }
}

public enum RecapEngine {
    public static func build(
        username: String,
        userTag: String,
        totalPlayTimeSec: Int,
        playStats: [String: LibraryStore.PlayStat],
        history: [SongItem],
        likedSongs: [SongItem],
        youtubeHistory: [SongItem],
        blockedArtists: Set<String>,
        blockedSongIds: Set<String>
    ) -> RecapSnapshot {
        let blockedArtistKeys = Set(
            blockedArtists.map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
                .filter { !$0.isEmpty }
        )

        func isAllowed(_ song: SongItem) -> Bool {
            guard song.kind == .song else { return false }
            guard !blockedSongIds.contains(song.id) else { return false }
            let checkName = song.artist.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !LibraryStore.isArtistBlocked(checkName, avoidArtists: blockedArtistKeys) else { return false }
            return true
        }

        // 1. Build unified song counts prioritizing explicit playStats, with graceful fallbacks
        var entriesById: [String: RecapSongEntry] = [:]
        var insertionOrder: [String: Int] = [:]
        var nextOrder = 0

        for (id, stat) in playStats {
            guard isAllowed(stat.song) else { continue }
            entriesById[id] = RecapSongEntry(
                song: stat.song,
                playCount: max(1, stat.playCount),
                lastPlayedAt: stat.lastPlayedAt
            )
            insertionOrder[id] = nextOrder
            nextOrder += 1
        }

        let needsFallbackEntries = entriesById.count < 5
        if needsFallbackEntries {
            for s in history + youtubeHistory + likedSongs where isAllowed(s) {
                if entriesById[s.id] == nil {
                    entriesById[s.id] = RecapSongEntry(song: s, playCount: 1, lastPlayedAt: nil)
                    insertionOrder[s.id] = nextOrder
                    nextOrder += 1
                }
            }
        }

        let sortedSongs = entriesById.values.sorted { lhs, rhs in
            if lhs.playCount != rhs.playCount { return lhs.playCount > rhs.playCount }
            let ld = lhs.lastPlayedAt ?? .distantPast
            let rd = rhs.lastPlayedAt ?? .distantPast
            if ld != rd { return ld > rd }
            return (insertionOrder[lhs.id] ?? Int.max) < (insertionOrder[rhs.id] ?? Int.max)
        }

        let totalPlays = sortedSongs.reduce(0) { $0 + $1.playCount }
        let uniqueTrackCount = sortedSongs.count

        // 2. Rank artists across all unblocked entries
        struct ArtistAccumulator {
            var displayName: String
            var playCount: Int
            var songIds: Set<String>
            var thumbnail: String?
        }

        var artistMap: [String: ArtistAccumulator] = [:]
        var totalArtistCredits = 0

        for entry in sortedSongs {
            let tokens = LibraryStore.extractArtistTokens(from: entry.song.artist)
            for token in tokens {
                let lower = token.lowercased()
                guard lower != "youtube music",
                      lower != "unknown",
                      !blockedArtistKeys.contains(lower) else {
                    continue
                }
                totalArtistCredits += entry.playCount
                if var existing = artistMap[lower] {
                    existing.playCount += entry.playCount
                    existing.songIds.insert(entry.song.id)
                    if existing.thumbnail == nil, let thumb = entry.song.thumbnail, !thumb.isEmpty {
                        existing.thumbnail = thumb
                    }
                    artistMap[lower] = existing
                } else {
                    artistMap[lower] = ArtistAccumulator(
                        displayName: token,
                        playCount: entry.playCount,
                        songIds: [entry.song.id],
                        thumbnail: entry.song.thumbnail
                    )
                }
            }
        }

        let sortedArtists = artistMap.values
            .map {
                RecapArtistEntry(
                    artist: $0.displayName,
                    playCount: $0.playCount,
                    trackCount: $0.songIds.count,
                    representativeThumbnail: $0.thumbnail
                )
            }
            .sorted { lhs, rhs in
                if lhs.playCount != rhs.playCount { return lhs.playCount > rhs.playCount }
                if lhs.trackCount != rhs.trackCount { return lhs.trackCount > rhs.trackCount }
                return lhs.artist.localizedCaseInsensitiveCompare(rhs.artist) == .orderedAscending
            }

        let topArtists = Array(sortedArtists.prefix(5))
        let topArtistSharePercent: Int = {
            guard totalArtistCredits > 0, let top = topArtists.first else { return 0 }
            return Int((Double(top.playCount) / Double(totalArtistCredits) * 100.0).rounded())
        }()

        // 3. Listening time (use actual recorded seconds when > 0, otherwise estimate cleanly from catalog)
        let effectiveTimeSec: Int = {
            if totalPlayTimeSec > 0 { return totalPlayTimeSec }
            return sortedSongs.reduce(0) { sum, entry in
                sum + (entry.playCount * max(entry.song.duration ?? 210, 90))
            }
        }()

        let unblockedFavorites = likedSongs.filter(isAllowed).count
        let unblockedYouTube = youtubeHistory.filter(isAllowed).count

        let persona = pickPersona(
            totalPlays: totalPlays,
            uniqueTrackCount: uniqueTrackCount,
            uniqueArtistCount: sortedArtists.count,
            favoritesCount: unblockedFavorites,
            topArtistSharePercent: topArtistSharePercent
        )

        return RecapSnapshot(
            username: username.isEmpty ? "Listener" : username,
            userTag: userTag.isEmpty ? "8402" : userTag,
            totalListeningTimeSec: effectiveTimeSec,
            totalPlays: totalPlays,
            uniqueTrackCount: uniqueTrackCount,
            uniqueArtistCount: sortedArtists.count,
            favoritesCount: unblockedFavorites,
            youtubeHistoryCount: unblockedYouTube,
            topArtistSharePercent: topArtistSharePercent,
            topSongs: Array(sortedSongs.prefix(5)),
            topArtists: topArtists,
            persona: persona
        )
    }

    public static func formatDuration(_ sec: Int) -> String {
        let mins = max(0, sec) / 60
        if mins < 60 {
            return "\(mins) min"
        }
        let hours = Double(mins) / 60.0
        if hours >= 100 {
            return "\(Int(hours.rounded())) hrs"
        }
        return String(format: "%.1f hrs", hours)
    }

    private static func pickPersona(
        totalPlays: Int,
        uniqueTrackCount: Int,
        uniqueArtistCount: Int,
        favoritesCount: Int,
        topArtistSharePercent: Int
    ) -> ListeningPersona {
        if totalPlays == 0 {
            return ListeningPersona(
                title: "Fresh Listener",
                icon: "sparkles",
                subtitle: "Play your favorite tracks or sync YouTube Music to build your personalized Rewrap."
            )
        }
        if topArtistSharePercent >= 40 && totalPlays >= 4 {
            return ListeningPersona(
                title: "Loyal Devotee",
                icon: "crown.fill",
                subtitle: "One standout artist drives \(topArtistSharePercent)% of your total plays."
            )
        }
        let explorationRatio = Double(uniqueTrackCount) / Double(max(totalPlays, 1))
        if uniqueArtistCount >= 10 && explorationRatio >= 0.72 {
            return ListeningPersona(
                title: "Sound Explorer",
                icon: "safari.fill",
                subtitle: "Always discovering fresh voices across \(uniqueArtistCount) unique artists."
            )
        }
        let replayFactor = Double(totalPlays) / Double(max(uniqueTrackCount, 1))
        if replayFactor >= 2.2 {
            return ListeningPersona(
                title: "Heavy Rotator",
                icon: "repeat.circle.fill",
                subtitle: "You find the songs that hit right and keep coming back to them."
            )
        }
        if favoritesCount >= 10 {
            return ListeningPersona(
                title: "Curated Collector",
                icon: "heart.circle.fill",
                subtitle: "Carefully saving keepers and shaping a cohesive signature library."
            )
        }
        return ListeningPersona(
            title: "Nightly Listener",
            icon: "headphones",
            subtitle: "A balanced mix of comforting staples and new Late-Night discoveries."
        )
    }
}
