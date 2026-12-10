import Foundation

public struct SkipSignal: Codable, Equatable, Sendable {
    public let songId: String
    public let artist: String
    public let timestamp: Date

    public init(songId: String, artist: String, timestamp: Date = Date()) {
        self.songId = songId
        self.artist = artist
        self.timestamp = timestamp
    }
}

public struct LibrarySnapshot: Codable, Sendable {
    public var schemaVersion: Int?
    public var username: String?
    public var userTag: String?
    public var profilePicPath: String?
    public var avatarFileName: String?
    public var profileUpdatedAt: Date?
    public var totalPlayTimeSec: Int?
    public var likedSongs: [SongItem]
    public var likedTimestamps: [String: Date]?
    public var history: [SongItem]
    public var youtubeHistory: [SongItem]?
    public var playStats: [String: PlayStat]?
    public var recentSkips: [SkipSignal]?
    public var blockedSongIds: [String]?
    public var blockedSongTimestamps: [String: Date]?
    public var blockedSongMeta: [String: String]?
    public var blockedArtists: [String]?
    public var blockedArtistTimestamps: [String: Date]?
    public var unlikedSongTombstones: [String: Date]?
    public var unblockedSongTombstones: [String: Date]?
    public var unblockedArtistTombstones: [String: Date]?
    public var youtubeAccountSummary: YouTubeAccountSummary?
    public var settings: SyncedSettings?

    public init(
        schemaVersion: Int? = 2,
        username: String? = nil,
        userTag: String? = nil,
        profilePicPath: String? = nil,
        avatarFileName: String? = nil,
        profileUpdatedAt: Date? = nil,
        totalPlayTimeSec: Int? = nil,
        likedSongs: [SongItem] = [],
        likedTimestamps: [String: Date]? = nil,
        history: [SongItem] = [],
        youtubeHistory: [SongItem]? = nil,
        playStats: [String: PlayStat]? = nil,
        recentSkips: [SkipSignal]? = nil,
        blockedSongIds: [String]? = nil,
        blockedSongTimestamps: [String: Date]? = nil,
        blockedSongMeta: [String: String]? = nil,
        blockedArtists: [String]? = nil,
        blockedArtistTimestamps: [String: Date]? = nil,
        unlikedSongTombstones: [String: Date]? = nil,
        unblockedSongTombstones: [String: Date]? = nil,
        unblockedArtistTombstones: [String: Date]? = nil,
        youtubeAccountSummary: YouTubeAccountSummary? = nil,
        settings: SyncedSettings? = nil
    ) {
        self.schemaVersion = schemaVersion
        self.username = username
        self.userTag = userTag
        self.profilePicPath = profilePicPath
        self.avatarFileName = avatarFileName
        self.profileUpdatedAt = profileUpdatedAt
        self.totalPlayTimeSec = totalPlayTimeSec
        self.likedSongs = likedSongs
        self.likedTimestamps = likedTimestamps
        self.history = history
        self.youtubeHistory = youtubeHistory
        self.playStats = playStats
        self.recentSkips = recentSkips
        self.blockedSongIds = blockedSongIds
        self.blockedSongTimestamps = blockedSongTimestamps
        self.blockedSongMeta = blockedSongMeta
        self.blockedArtists = blockedArtists
        self.blockedArtistTimestamps = blockedArtistTimestamps
        self.unlikedSongTombstones = unlikedSongTombstones
        self.unblockedSongTombstones = unblockedSongTombstones
        self.unblockedArtistTombstones = unblockedArtistTombstones
        self.youtubeAccountSummary = youtubeAccountSummary
        self.settings = settings
    }
}

public func mergeLibrarySnapshots(local: LibrarySnapshot, remote: LibrarySnapshot) -> LibrarySnapshot {
    let localProfileDate = local.profileUpdatedAt ?? .distantPast
    let remoteProfileDate = remote.profileUpdatedAt ?? .distantPast
    let useRemoteProfile = remoteProfileDate > localProfileDate

    let mergedUsername = useRemoteProfile ? (remote.username ?? local.username) : (local.username ?? remote.username)
    let mergedUserTag = useRemoteProfile ? (remote.userTag ?? local.userTag) : (local.userTag ?? remote.userTag)
    let mergedAvatarFile = useRemoteProfile ? (remote.avatarFileName ?? local.avatarFileName) : (local.avatarFileName ?? remote.avatarFileName)
    let mergedPicPath = useRemoteProfile ? (remote.profilePicPath ?? local.profilePicPath) : (local.profilePicPath ?? remote.profilePicPath)
    let mergedYtSummary = useRemoteProfile ? (remote.youtubeAccountSummary ?? local.youtubeAccountSummary) : (local.youtubeAccountSummary ?? remote.youtubeAccountSummary)

    // Merge settings (newer timestamp wins)
    let mergedSettings: SyncedSettings? = {
        switch (local.settings, remote.settings) {
        case let (l?, r?): return r.updatedAt > l.updatedAt ? r : l
        case let (l?, nil): return l
        case let (nil, r?): return r
        case (nil, nil): return nil
        }
    }()

    // Merge tombstones and active timestamps
    let mergeDates: ([String: Date]?, [String: Date]?) -> [String: Date] = { a, b in
        var out = a ?? [:]
        for (k, v) in b ?? [:] {
            if let cur = out[k] {
                out[k] = max(cur, v)
            } else {
                out[k] = v
            }
        }
        return out
    }

    let mergedLikedDates = mergeDates(local.likedTimestamps, remote.likedTimestamps)
    var mergedUnlikedTombstones = mergeDates(local.unlikedSongTombstones, remote.unlikedSongTombstones)
    for (id, likeDate) in mergedLikedDates {
        if let unlikeDate = mergedUnlikedTombstones[id], likeDate > unlikeDate {
            mergedUnlikedTombstones.removeValue(forKey: id)
        }
    }

    var mergedLikes: [SongItem] = []
    var seenLikeIds = Set<String>()
    for song in local.likedSongs + remote.likedSongs {
        guard seenLikeIds.insert(song.id).inserted else { continue }
        if let unlikeDate = mergedUnlikedTombstones[song.id] {
            let likeDate = mergedLikedDates[song.id] ?? .distantPast
            if unlikeDate >= likeDate { continue }
        }
        mergedLikes.append(song)
    }

    let mergedBlockedSongDates = mergeDates(local.blockedSongTimestamps, remote.blockedSongTimestamps)
    var mergedUnblockedSongTombstones = mergeDates(local.unblockedSongTombstones, remote.unblockedSongTombstones)
    for (id, blockDate) in mergedBlockedSongDates {
        if let unblockDate = mergedUnblockedSongTombstones[id], blockDate > unblockDate {
            mergedUnblockedSongTombstones.removeValue(forKey: id)
        }
    }
    var mergedBlockedSongSet = Set((local.blockedSongIds ?? []) + (remote.blockedSongIds ?? []))
    mergedBlockedSongSet = mergedBlockedSongSet.filter { id in
        guard let unblockDate = mergedUnblockedSongTombstones[id] else { return true }
        let blockDate = mergedBlockedSongDates[id] ?? .distantPast
        return blockDate > unblockDate
    }

    var mergedBlockedSongMeta = local.blockedSongMeta ?? [:]
    for (k, v) in remote.blockedSongMeta ?? [:] where mergedBlockedSongMeta[k] == nil {
        mergedBlockedSongMeta[k] = v
    }
    mergedBlockedSongMeta = mergedBlockedSongMeta.filter { mergedBlockedSongSet.contains($0.key) }

    let mergedBlockedArtistDates = mergeDates(local.blockedArtistTimestamps, remote.blockedArtistTimestamps)
    var mergedUnblockedArtistTombstones = mergeDates(local.unblockedArtistTombstones, remote.unblockedArtistTombstones)
    for (artist, blockDate) in mergedBlockedArtistDates {
        if let unblockDate = mergedUnblockedArtistTombstones[artist], blockDate > unblockDate {
            mergedUnblockedArtistTombstones.removeValue(forKey: artist)
        }
    }
    var mergedBlockedArtists = Set((local.blockedArtists ?? []) + (remote.blockedArtists ?? []))
    mergedBlockedArtists = mergedBlockedArtists.filter { artist in
        guard let unblockDate = mergedUnblockedArtistTombstones[artist] else { return true }
        let blockDate = mergedBlockedArtistDates[artist] ?? .distantPast
        return blockDate > unblockDate
    }

    // Merge playStats (keep max playCount and latest timestamp)
    var mergedStats = local.playStats ?? [:]
    for (id, rStat) in remote.playStats ?? [:] {
        if let lStat = mergedStats[id] {
            let newerSong = rStat.lastPlayedAt > lStat.lastPlayedAt ? rStat.song : lStat.song
            mergedStats[id] = PlayStat(
                playCount: max(lStat.playCount, rStat.playCount),
                lastPlayedAt: max(lStat.lastPlayedAt, rStat.lastPlayedAt),
                song: newerSong
            )
        } else {
            mergedStats[id] = rStat
        }
    }

    let mergeUniqueSongs: ([SongItem], [SongItem], Int) -> [SongItem] = { first, second, cap in
        var seen = Set<String>()
        var out: [SongItem] = []
        for s in first + second where seen.insert(s.id).inserted {
            out.append(s)
            if out.count >= cap { break }
        }
        return out
    }

    let mergedHistory = mergeUniqueSongs(local.history, remote.history, 150)
    let mergedYtHistory = mergeUniqueSongs(local.youtubeHistory ?? [], remote.youtubeHistory ?? [], 150)

    var seenSkips = Set<String>()
    var mergedSkips: [SkipSignal] = []
    for skip in ((local.recentSkips ?? []) + (remote.recentSkips ?? [])).sorted(by: { $0.timestamp > $1.timestamp }) {
        let key = "\(skip.songId)_\(Int(skip.timestamp.timeIntervalSince1970))"
        if seenSkips.insert(key).inserted {
            mergedSkips.append(skip)
            if mergedSkips.count >= 150 { break }
        }
    }

    return LibrarySnapshot(
        schemaVersion: 2,
        username: mergedUsername,
        userTag: mergedUserTag,
        profilePicPath: mergedPicPath,
        avatarFileName: mergedAvatarFile,
        profileUpdatedAt: max(localProfileDate, remoteProfileDate) == .distantPast ? nil : max(localProfileDate, remoteProfileDate),
        totalPlayTimeSec: max(local.totalPlayTimeSec ?? 0, remote.totalPlayTimeSec ?? 0),
        likedSongs: mergedLikes,
        likedTimestamps: mergedLikedDates.isEmpty ? nil : mergedLikedDates,
        history: mergedHistory,
        youtubeHistory: mergedYtHistory.isEmpty ? nil : mergedYtHistory,
        playStats: mergedStats.isEmpty ? nil : mergedStats,
        recentSkips: mergedSkips.isEmpty ? nil : mergedSkips,
        blockedSongIds: Array(mergedBlockedSongSet),
        blockedSongTimestamps: mergedBlockedSongDates.isEmpty ? nil : mergedBlockedSongDates,
        blockedSongMeta: mergedBlockedSongMeta.isEmpty ? nil : mergedBlockedSongMeta,
        blockedArtists: Array(mergedBlockedArtists),
        blockedArtistTimestamps: mergedBlockedArtistDates.isEmpty ? nil : mergedBlockedArtistDates,
        unlikedSongTombstones: mergedUnlikedTombstones.isEmpty ? nil : mergedUnlikedTombstones,
        unblockedSongTombstones: mergedUnblockedSongTombstones.isEmpty ? nil : mergedUnblockedSongTombstones,
        unblockedArtistTombstones: mergedUnblockedArtistTombstones.isEmpty ? nil : mergedUnblockedArtistTombstones,
        youtubeAccountSummary: mergedYtSummary,
        settings: mergedSettings
    )
}
