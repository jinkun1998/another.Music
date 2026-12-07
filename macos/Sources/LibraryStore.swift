import Foundation
import Combine
import AppKit

@MainActor
public final class LibraryStore: ObservableObject {
    public static let shared = LibraryStore()

    @Published public private(set) var likedSongs: [SongItem] = []
    @Published public private(set) var history: [SongItem] = []
    @Published public private(set) var youtubeHistory: [SongItem] = []
    @Published public private(set) var playStats: [String: PlayStat] = [:]
    @Published public private(set) var recentSkips: [SkipSignal] = []
    @Published public private(set) var blockedSongIds: Set<String> = []
    @Published public private(set) var blockedArtists: Set<String> = []
    @Published public private(set) var blockedSongMeta: [String: String] = [:]
    @Published public var username: String = "User"
    @Published public var userTag: String = "8402"
    @Published public var profilePicPath: String? = nil
    @Published public private(set) var totalPlayTimeSec: Int = 0
    @Published public private(set) var youtubeAccountSummary: YouTubeAccountSummary? = nil
    @Published public var isSyncEnabled: Bool {
        didSet {
            UserDefaults.standard.set(isSyncEnabled, forKey: "iCloudSyncEnabled")
            updateICloudStatus()
            if isSyncEnabled {
                syncNow()
            }
        }
    }
    @Published public private(set) var isICloudSyncing: Bool = false
    @Published public private(set) var lastSyncDate: Date? = nil
    @Published public private(set) var iCloudStatusText: String = "Local Storage"

    private let localURL: URL
    private let iCloudURL: URL?
    private var dirWatcher: DispatchSourceFileSystemObject?
    private var defaultsObserver: NSObjectProtocol?
    private var dirReloadDebounceTask: Task<Void, Never>?
    private var settingsSyncDebounceTask: Task<Void, Never>?

    private var avatarFileName: String? = nil
    private var profileUpdatedAt: Date = .distantPast
    private var settingsUpdatedAt: Date = .distantPast
    private var lastSyncedSettings: SyncedSettings = SettingsSyncStore.capture()

    private var likedTimestamps: [String: Date] = [:]
    private var blockedSongTimestamps: [String: Date] = [:]
    private var blockedArtistTimestamps: [String: Date] = [:]
    private var unlikedSongTombstones: [String: Date] = [:]
    private var unblockedSongTombstones: [String: Date] = [:]
    private var unblockedArtistTombstones: [String: Date] = [:]

    private var isInitializing: Bool = true
    private var isApplyingRemoteSync: Bool = false
    private var lastSelfWriteDate: Date = .distantPast

    private static var isRunningUnitTests: Bool {
        NSClassFromString("XCTestCase") != nil ||
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
    }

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

    public struct Snapshot: Codable, Sendable {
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

    private init() {
        if Self.isRunningUnitTests {
            let testDir = FileManager.default.temporaryDirectory
                .appendingPathComponent("anotherMusicTests_\(ProcessInfo.processInfo.processIdentifier)", isDirectory: true)
            try? FileManager.default.createDirectory(at: testDir, withIntermediateDirectories: true)
            self.localURL = testDir.appendingPathComponent("library.json")
            self.iCloudURL = nil
            self.isICloudSyncing = false
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? FileManager.default.homeDirectoryForCurrentUser
            let localDir = appSupport.appendingPathComponent("anotherMusic", isDirectory: true)
            try? FileManager.default.createDirectory(at: localDir, withIntermediateDirectories: true)
            self.localURL = localDir.appendingPathComponent("library.json")

            // iCloud Drive container folder: ~/Library/Mobile Documents/com~apple~CloudDocs/anotherMusic
            let cloudDocs = FileManager.default.homeDirectoryForCurrentUser
                .appendingPathComponent("Library/Mobile Documents/com~apple~CloudDocs", isDirectory: true)
            if FileManager.default.fileExists(atPath: cloudDocs.path) {
                let cloudDir = cloudDocs.appendingPathComponent("anotherMusic", isDirectory: true)
                try? FileManager.default.createDirectory(at: cloudDir, withIntermediateDirectories: true)
                self.iCloudURL = cloudDir.appendingPathComponent("library.json")
                self.isICloudSyncing = true
            } else {
                self.iCloudURL = nil
                self.isICloudSyncing = false
            }
        }

        self.isSyncEnabled = UserDefaults.standard.object(forKey: "iCloudSyncEnabled") as? Bool ?? true

        let defaultName = NSFullUserName().isEmpty ? NSUserName() : NSFullUserName()
        self.username = defaultName.isEmpty ? "User" : defaultName
        self.userTag = String(format: "%04d", abs(self.username.hashValue % 9000) + 1000)

        load()
        updateICloudStatus()
        self.lastCapturedSettingsInit()
        setupWatcher()
        setupDefaultsObserver()
        self.isInitializing = false
    }

    private func lastCapturedSettingsInit() {
        self.lastSyncedSettings = SettingsSyncStore.capture()
        if self.settingsUpdatedAt == .distantPast {
            self.settingsUpdatedAt = Date()
        }
    }

    // MARK: - Multi-Artist Extraction & Blocking Helpers

    nonisolated public static func extractArtistTokens(from artist: String) -> [String] {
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

    nonisolated public static func isArtistBlocked(_ artist: String, avoidArtists: Set<String>) -> Bool {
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

    public func isBlocked(_ song: SongItem, avoidSongIds: Set<String>? = nil, avoidArtists: Set<String>? = nil) -> Bool {
        let songSet = avoidSongIds ?? self.avoidSongIds()
        let artistSet = avoidArtists ?? self.avoidArtists()
        if songSet.contains(song.id) { return true }
        let artistToCheck = song.kind == .artist ? song.title : song.artist
        return Self.isArtistBlocked(artistToCheck, avoidArtists: artistSet)
    }

    // MARK: - Likes, History, Stats, & Blocking

    public func isLiked(_ song: SongItem) -> Bool {
        likedSongs.contains(where: { $0.id == song.id })
    }

    public func toggleLike(_ song: SongItem) {
        let now = Date()
        let nowLiked: Bool
        if let idx = likedSongs.firstIndex(where: { $0.id == song.id }) {
            likedSongs.remove(at: idx)
            likedTimestamps.removeValue(forKey: song.id)
            unlikedSongTombstones[song.id] = now
            nowLiked = false
        } else {
            likedSongs.insert(song, at: 0)
            likedTimestamps[song.id] = now
            unlikedSongTombstones.removeValue(forKey: song.id)
            nowLiked = true
        }
        save()
        AnotherMusicIPCService.shared.broadcastState()

        if song.kind == .song && YouTubeAuthManager.shared.isSignedIn {
            let vid = song.id
            Task {
                _ = await InnerTubeService.shared.setYouTubeLike(videoId: vid, liked: nowLiked)
            }
        }
    }

    public func clearHistory() {
        history.removeAll()
        youtubeHistory.removeAll()
        playStats.removeAll()
        totalPlayTimeSec = 0
        save()
    }

    public func recordPlay(_ song: SongItem) {
        guard song.kind == .song else { return }
        let now = Date()
        history.removeAll(where: { $0.id == song.id })
        history.insert(song, at: 0)
        if history.count > 150 {
            history.removeLast(history.count - 150)
        }
        recentSkips.removeAll(where: { $0.songId == song.id })

        var existing = playStats[song.id] ?? PlayStat(playCount: 0, lastPlayedAt: now, song: song)
        existing.playCount += 1
        existing.lastPlayedAt = now
        existing.song = song
        playStats[song.id] = existing

        totalPlayTimeSec += song.duration ?? 180
        save()
    }

    public func recordSkip(_ song: SongItem) {
        guard song.kind == .song else { return }
        let signal = SkipSignal(songId: song.id, artist: song.artist, timestamp: Date())
        recentSkips.append(signal)
        if recentSkips.count > 150 {
            recentSkips.removeFirst(recentSkips.count - 150)
        }
        save()
    }

    public func blockSong(id: String, title: String? = nil, artist: String? = nil) {
        let now = Date()
        blockedSongIds.insert(id)
        blockedSongTimestamps[id] = now
        unblockedSongTombstones.removeValue(forKey: id)
        if let title, !title.isEmpty {
            let label = (artist?.isEmpty == false) ? "\(title) — \(artist!)" : title
            blockedSongMeta[id] = label
        } else if blockedSongMeta[id] == nil {
            if let existing = (history + likedSongs + youtubeHistory).first(where: { $0.id == id }) {
                blockedSongMeta[id] = existing.artist.isEmpty ? existing.title : "\(existing.title) — \(existing.artist)"
            }
        }
        save()
        if !isInitializing && !Self.isRunningUnitTests {
            AudioPlayerService.shared.purgeBlockedFromQueue()
        }
    }

    public func unblockSong(id: String) {
        blockedSongIds.remove(id)
        blockedSongTimestamps.removeValue(forKey: id)
        blockedSongMeta.removeValue(forKey: id)
        unblockedSongTombstones[id] = Date()
        save()
    }

    public func blockArtist(_ artist: String) {
        let key = artist.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !key.isEmpty else { return }
        blockedArtists.insert(key)
        blockedArtistTimestamps[key] = Date()
        unblockedArtistTombstones.removeValue(forKey: key)
        save()
        if !isInitializing && !Self.isRunningUnitTests {
            AudioPlayerService.shared.purgeBlockedFromQueue()
        }
    }

    public func unblockArtist(_ artist: String) {
        let key = artist.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !key.isEmpty else { return }
        blockedArtists.remove(key)
        blockedArtistTimestamps.removeValue(forKey: key)
        unblockedArtistTombstones[key] = Date()
        save()
    }

    public func avoidSongIds(withinDays days: Int = 14) -> Set<String> {
        let cutoff = Date().addingTimeInterval(-Double(days * 86400))
        var set = blockedSongIds
        for skip in recentSkips where skip.timestamp >= cutoff {
            set.insert(skip.songId)
        }
        return set
    }

    public func avoidArtists(withinDays days: Int = 14, threshold: Int = 3) -> Set<String> {
        let cutoff = Date().addingTimeInterval(-Double(days * 86400))
        var set = blockedArtists
        var counts: [String: Int] = [:]
        for skip in recentSkips where skip.timestamp >= cutoff {
            for token in Self.extractArtistTokens(from: skip.artist) {
                let key = token.lowercased()
                counts[key, default: 0] += 1
            }
        }
        for (artist, count) in counts where count >= threshold {
            set.insert(artist)
        }
        return set
    }

    public func mergeYouTubeSync(history ytHist: [SongItem], liked ytLiked: [SongItem]) {
        if !ytHist.isEmpty {
            var merged: [SongItem] = []
            var seen = Set<String>()
            for item in ytHist where item.kind == .song && seen.insert(item.id).inserted {
                merged.append(item)
            }
            for item in self.youtubeHistory where item.kind == .song && seen.insert(item.id).inserted {
                merged.append(item)
            }
            self.youtubeHistory = Array(merged.prefix(150))
        }

        if !ytLiked.isEmpty {
            var existingIds = Set(self.likedSongs.map(\.id))
            var additions: [SongItem] = []
            for item in ytLiked where item.kind == .song && !existingIds.contains(item.id) {
                // Respect explicit local unlikes
                if unlikedSongTombstones[item.id] != nil { continue }
                existingIds.insert(item.id)
                additions.append(item)
            }
            if !additions.isEmpty {
                self.likedSongs.append(contentsOf: additions)
            }
        }
        save()
    }

    public func usualListens(limit: Int = 20) -> [SongItem] {
        Self.rankUsualListens(
            playStats: playStats,
            history: history,
            youtubeHistory: youtubeHistory,
            liked: likedSongs,
            avoidSongIds: avoidSongIds(),
            avoidArtists: avoidArtists(),
            limit: limit
        )
    }

    nonisolated public static func rankUsualListens(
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
            let w = Double(max(stat.playCount, 1)) * exp(-daysSince / 21.0) * 2.5
            scores[id, default: 0.0] += w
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

    public func updateProfile(name: String, photoData: Data?) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            self.username = trimmed
            self.userTag = String(format: "%04d", abs(self.username.hashValue % 9000) + 1000)
        }

        if let photoData {
            let fileName = "profile_avatar.jpg"
            self.avatarFileName = fileName

            let localAvatar = localURL.deletingLastPathComponent().appendingPathComponent(fileName)
            try? photoData.write(to: localAvatar, options: .atomic)
            var resolvedPath = localAvatar.path

            if isSyncEnabled, let cloudDir = iCloudURL?.deletingLastPathComponent() {
                let cloudAvatar = cloudDir.appendingPathComponent(fileName)
                coordinatedWrite(data: photoData, to: cloudAvatar)
                resolvedPath = cloudAvatar.path
            }
            self.profilePicPath = resolvedPath
        }

        self.profileUpdatedAt = Date()
        save()
    }

    public func updateYouTubeAccountSummary(_ summary: YouTubeAccountSummary?) {
        self.youtubeAccountSummary = summary
        self.profileUpdatedAt = Date()
        save()
    }

    public var topArtists: [(artist: String, count: Int)] {
        let avoid = avoidArtists()
        var counts: [String: (display: String, count: Int)] = [:]

        for stat in playStats.values where stat.song.kind == .song {
            for token in Self.extractArtistTokens(from: stat.song.artist) {
                let key = token.lowercased()
                guard !avoid.contains(key) else { continue }
                var cur = counts[key] ?? (token, 0)
                cur.count += max(stat.playCount, 1)
                counts[key] = cur
            }
        }
        for item in (history + youtubeHistory) where item.kind == .song {
            if playStats[item.id] != nil { continue }
            for token in Self.extractArtistTokens(from: item.artist) {
                let key = token.lowercased()
                guard !avoid.contains(key) else { continue }
                var cur = counts[key] ?? (token, 0)
                cur.count += 1
                counts[key] = cur
            }
        }
        for item in likedSongs {
            for token in Self.extractArtistTokens(from: item.artist) {
                let key = token.lowercased()
                guard !avoid.contains(key) else { continue }
                var cur = counts[key] ?? (token, 0)
                cur.count += 2
                counts[key] = cur
            }
        }

        return counts.values.sorted { $0.count > $1.count }.prefix(10).map { (artist: $0.display, count: $0.count) }
    }

    public func revealInFinder() {
        let url = (isICloudSyncing && iCloudURL != nil) ? iCloudURL! : localURL
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    // MARK: - iCloud & Local Persistence + Conflict-Safe Merging

    public func syncNow() {
        guard isSyncEnabled else { return }
        load()
        save()
    }

    private func buildCurrentSnapshot() -> Snapshot {
        Snapshot(
            schemaVersion: 2,
            username: username,
            userTag: userTag,
            profilePicPath: profilePicPath,
            avatarFileName: avatarFileName,
            profileUpdatedAt: profileUpdatedAt,
            totalPlayTimeSec: totalPlayTimeSec,
            likedSongs: likedSongs,
            likedTimestamps: likedTimestamps.isEmpty ? nil : likedTimestamps,
            history: history,
            youtubeHistory: youtubeHistory.isEmpty ? nil : youtubeHistory,
            playStats: playStats.isEmpty ? nil : playStats,
            recentSkips: recentSkips.isEmpty ? nil : recentSkips,
            blockedSongIds: Array(blockedSongIds),
            blockedSongTimestamps: blockedSongTimestamps.isEmpty ? nil : blockedSongTimestamps,
            blockedSongMeta: blockedSongMeta.isEmpty ? nil : blockedSongMeta,
            blockedArtists: Array(blockedArtists),
            blockedArtistTimestamps: blockedArtistTimestamps.isEmpty ? nil : blockedArtistTimestamps,
            unlikedSongTombstones: unlikedSongTombstones.isEmpty ? nil : unlikedSongTombstones,
            unblockedSongTombstones: unblockedSongTombstones.isEmpty ? nil : unblockedSongTombstones,
            unblockedArtistTombstones: unblockedArtistTombstones.isEmpty ? nil : unblockedArtistTombstones,
            youtubeAccountSummary: youtubeAccountSummary,
            settings: SettingsSyncStore.capture(updatedAt: settingsUpdatedAt)
        )
    }

    private func applySnapshot(_ snap: Snapshot) {
        if let u = snap.username, !u.isEmpty { self.username = u }
        if let t = snap.userTag, !t.isEmpty { self.userTag = t }
        if let pAt = snap.profileUpdatedAt { self.profileUpdatedAt = max(self.profileUpdatedAt, pAt) }
        self.youtubeAccountSummary = snap.youtubeAccountSummary

        self.avatarFileName = snap.avatarFileName ?? (snap.profilePicPath != nil ? URL(fileURLWithPath: snap.profilePicPath!).lastPathComponent : nil)
        self.profilePicPath = resolveAvatarPath(legacyPath: snap.profilePicPath, fileName: self.avatarFileName)

        if let sec = snap.totalPlayTimeSec { self.totalPlayTimeSec = max(self.totalPlayTimeSec, sec) }
        self.likedSongs = snap.likedSongs
        self.likedTimestamps = snap.likedTimestamps ?? [:]
        self.history = snap.history
        self.youtubeHistory = snap.youtubeHistory ?? []
        self.playStats = snap.playStats ?? [:]
        self.recentSkips = snap.recentSkips ?? []
        self.blockedSongIds = Set(snap.blockedSongIds ?? [])
        self.blockedSongTimestamps = snap.blockedSongTimestamps ?? [:]
        self.blockedSongMeta = snap.blockedSongMeta ?? [:]
        self.blockedArtists = Set(snap.blockedArtists ?? [])
        self.blockedArtistTimestamps = snap.blockedArtistTimestamps ?? [:]
        self.unlikedSongTombstones = snap.unlikedSongTombstones ?? [:]
        self.unblockedSongTombstones = snap.unblockedSongTombstones ?? [:]
        self.unblockedArtistTombstones = snap.unblockedArtistTombstones ?? [:]

        if let syncedSettings = snap.settings, syncedSettings.updatedAt >= self.settingsUpdatedAt {
            self.isApplyingRemoteSync = true
            self.settingsUpdatedAt = syncedSettings.updatedAt
            self.lastSyncedSettings = syncedSettings
            if !Self.isRunningUnitTests {
                SettingsSyncStore.apply(syncedSettings)
                if !isInitializing {
                    SettingsSyncStore.applyToLiveServices(syncedSettings)
                }
            }
            self.isApplyingRemoteSync = false
        }
    }

    private func resolveAvatarPath(legacyPath: String?, fileName: String?) -> String? {
        if let fileName, !fileName.isEmpty {
            if isSyncEnabled, let cloudURL = iCloudURL?.deletingLastPathComponent().appendingPathComponent(fileName) {
                try? FileManager.default.startDownloadingUbiquitousItem(at: cloudURL)
                if FileManager.default.fileExists(atPath: cloudURL.path) {
                    // Cache locally too
                    let localCopy = localURL.deletingLastPathComponent().appendingPathComponent(fileName)
                    if !FileManager.default.fileExists(atPath: localCopy.path), let data = coordinatedRead(from: cloudURL) {
                        try? data.write(to: localCopy, options: .atomic)
                    }
                    return cloudURL.path
                }
            }
            let localAvatar = localURL.deletingLastPathComponent().appendingPathComponent(fileName)
            if FileManager.default.fileExists(atPath: localAvatar.path) {
                return localAvatar.path
            }
        }
        if let legacyPath, FileManager.default.fileExists(atPath: legacyPath) {
            return legacyPath
        }
        return nil
    }

    private func load() {
        let localSnap: Snapshot? = {
            guard FileManager.default.fileExists(atPath: localURL.path),
                  let data = try? Data(contentsOf: localURL) else { return nil }
            return try? JSONDecoder().decode(Snapshot.self, from: data)
        }()

        let cloudSnap: Snapshot? = {
            guard isSyncEnabled, let iCloudURL else { return nil }
            try? FileManager.default.startDownloadingUbiquitousItem(at: iCloudURL)
            guard FileManager.default.fileExists(atPath: iCloudURL.path),
                  let data = coordinatedRead(from: iCloudURL) else { return nil }
            return try? JSONDecoder().decode(Snapshot.self, from: data)
        }()

        let resolved: Snapshot?
        if let localSnap, let cloudSnap {
            resolved = Self.mergeSnapshots(local: localSnap, remote: cloudSnap)
        } else {
            resolved = cloudSnap ?? localSnap
        }

        guard let resolved else { return }

        if !isInitializing {
            let liveMerged = Self.mergeSnapshots(local: buildCurrentSnapshot(), remote: resolved)
            applySnapshot(liveMerged)
            AudioPlayerService.shared.purgeBlockedFromQueue()
        } else {
            applySnapshot(resolved)
        }
        self.lastSyncDate = Date()
        updateICloudStatus()
    }

    private func save() {
        let snap = buildCurrentSnapshot()
        guard let data = try? JSONEncoder().encode(snap) else { return }

        // Write local backup
        try? data.write(to: localURL, options: .atomic)

        // Write iCloud Drive sync copy
        if isSyncEnabled, let iCloudURL {
            self.lastSelfWriteDate = Date()
            coordinatedWrite(data: data, to: iCloudURL)
            self.lastSyncDate = Date()
        }
        updateICloudStatus()
    }

    private func coordinatedRead(from url: URL) -> Data? {
        var result: Data? = nil
        var error: NSError?
        let coordinator = NSFileCoordinator(filePresenter: nil)
        coordinator.coordinate(readingItemAt: url, options: [], error: &error) { actualURL in
            result = try? Data(contentsOf: actualURL)
        }
        return result ?? (try? Data(contentsOf: url))
    }

    private func coordinatedWrite(data: Data, to url: URL) {
        var error: NSError?
        let coordinator = NSFileCoordinator(filePresenter: nil)
        coordinator.coordinate(writingItemAt: url, options: .forReplacing, error: &error) { actualURL in
            try? data.write(to: actualURL, options: .atomic)
        }
        if error != nil {
            try? data.write(to: url, options: .atomic)
        }
    }

    private func updateICloudStatus() {
        if !isSyncEnabled {
            iCloudStatusText = "Local Only (iCloud Sync Off)"
        } else if iCloudURL != nil {
            isICloudSyncing = true
            iCloudStatusText = "iCloud Drive Active"
        } else {
            isICloudSyncing = false
            iCloudStatusText = "Local Storage (iCloud Drive Unavailable)"
        }
    }

    private func setupWatcher() {
        guard let targetDir = iCloudURL?.deletingLastPathComponent() else { return }
        let fd = open(targetDir.path, O_EVTONLY)
        guard fd >= 0 else { return }
        let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: [.write, .rename, .extend], queue: .main)
        source.setEventHandler { [weak self] in
            guard let self else { return }
            if Date().timeIntervalSince(self.lastSelfWriteDate) < 1.0 { return }
            self.dirReloadDebounceTask?.cancel()
            self.dirReloadDebounceTask = Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: 350_000_000)
                guard let self, !Task.isCancelled else { return }
                self.load()
            }
        }
        source.setCancelHandler {
            close(fd)
        }
        source.resume()
        self.dirWatcher = source
    }

    private func setupDefaultsObserver() {
        guard !Self.isRunningUnitTests else { return }
        defaultsObserver = NotificationCenter.default.addObserver(
            forName: UserDefaults.didChangeNotification,
            object: UserDefaults.standard,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, !self.isInitializing, !self.isApplyingRemoteSync else { return }
                let captured = SettingsSyncStore.capture()
                if captured.isContentEqual(to: self.lastSyncedSettings) {
                    return
                }
                self.settingsSyncDebounceTask?.cancel()
                self.settingsSyncDebounceTask = Task { @MainActor [weak self] in
                    try? await Task.sleep(nanoseconds: 450_000_000)
                    guard let self, !Task.isCancelled else { return }
                    let latest = SettingsSyncStore.capture()
                    guard !latest.isContentEqual(to: self.lastSyncedSettings) else { return }
                    self.settingsUpdatedAt = Date()
                    self.lastSyncedSettings = latest
                    self.save()
                }
            }
        }
    }

    // MARK: - Conflict-Safe Snapshot Merge

    nonisolated public static func mergeSnapshots(local: Snapshot, remote: Snapshot) -> Snapshot {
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

        return Snapshot(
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
}
