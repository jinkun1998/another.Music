public enum SleepTimerOption: String, CaseIterable, Sendable {
    case off = "Off"
    case min15 = "15 min"
    case min30 = "30 min"
    case min45 = "45 min"
    case min60 = "60 min"
    case endOfTrack = "End of track"
}

import Foundation
import AVFoundation
import MediaPlayer
import Combine
import AppKit

public enum TransitionMode: String, CaseIterable, Sendable {
    case automix = "Auto Mix"
    case crossfade = "Cross Fade"
    case off = "Off"
}

public enum RepeatMode: String, CaseIterable, Sendable {
    case off
    case all
    case one
}

/// What macOS asks the app to do from the Control Center, AirPods or keyboard.
/// AirPods going into their case sends `.pause`, so a pause must never be treated as
/// a toggle, otherwise a paused app starts playing again on its own.
public enum RemoteCommandIntent: Sendable {
    case play
    case pause
    case toggle
}

/// Dedicated lightweight progress tracker to decouple high-frequency scrub and automix updates
/// from AudioPlayerService, preventing whole-app view invalidations.
@MainActor
public final class PlaybackProgressTracker: ObservableObject {
    public static let shared = PlaybackProgressTracker()

    @Published public var positionSec: Double = 0.0
    @Published public var progress: Double = 0.0
    @Published public var transitionProgress: Double = 0.0

    /// Apple Music-style UI crossfade centered at <auto mix seconds> / 2
    public var uiTransitionProgress: Double {
        let p = min(max(transitionProgress, 0.0), 1.0)
        return p * p * (3.0 - 2.0 * p)
    }

    public func update(positionSec: Double, progress: Double) {
        if abs(self.positionSec - positionSec) > 0.02 || abs(self.progress - progress) > 0.0005 {
            self.positionSec = positionSec
            self.progress = progress
        }
    }

    public func updateTransition(_ frac: Double) {
        if abs(self.transitionProgress - frac) > 0.005 {
            self.transitionProgress = frac
        }
    }

    public func resetTransition() {
        if self.transitionProgress != 0.0 {
            self.transitionProgress = 0.0
        }
    }
}

@MainActor
public final class AudioPlayerService: NSObject, ObservableObject {
    public static let shared = AudioPlayerService()

    public func syncProgressImmediately() {
        PlaybackProgressTracker.shared.update(positionSec: self.positionSec, progress: self.progress)
    }

    private var player: AVPlayer?
    private var timeObserverToken: Any?
    private var endObserverToken: Any?
    private var failObserverToken: Any?
    private var statusObservation: NSKeyValueObservation?
    private var advancedForItem: ObjectIdentifier?
    private var isSeekingInProgress: Bool = false
    private var resolveTask: Task<Void, Never>?
    private var originalQueue: [SongItem] = []

    @Published public var currentTrack: SongItem?
    @Published public private(set) var currentStreamInfo: StreamFormatInfo? = nil
    @Published public var isPlaying: Bool = false
    public private(set) var progress: Double = 0.0
    public private(set) var positionSec: Double = 0.0
    @Published public var durationSec: Double = 0.0
    @Published public var volume: Float = 0.8
    @Published public var queue: [SongItem] = []
    @Published public var currentIndex: Int = -1
    @Published public var isShuffle: Bool = false
    @Published public var repeatMode: RepeatMode = .off
    @Published public var isAutoplay: Bool = true {
        didSet { UserDefaults.standard.set(isAutoplay, forKey: "autoplayEnabled") }
    }
    @Published public var dynamicUpNextEnabled: Bool = true {
        didSet { UserDefaults.standard.set(dynamicUpNextEnabled, forKey: "dynamicUpNextEnabled") }
    }
    private var recentNextBySeed: [String: [String]] = [:]
    private var sessionSuggestedIds: [String] = []
    @Published public var sleepTimerOption: SleepTimerOption = .off
    @Published public var sleepTimerRemainingSec: Int = 0
    private var sleepTimer: Timer?

    @Published public var transitionMode: TransitionMode {
        didSet {
            UserDefaults.standard.set(transitionMode.rawValue, forKey: "transitionMode")
            UserDefaults.standard.set(transitionMode == .automix, forKey: "automixEnabled")
            UserDefaults.standard.set(transitionMode == .crossfade, forKey: "crossfadeEnabled")
            if transitionMode == .off && isTransitioning {
                cancelCrossmix()
            }
            AnotherMusicIPCService.shared.broadcastState()
        }
    }

    public var isAutomix: Bool {
        get { transitionMode == .automix }
        set { transitionMode = newValue ? .automix : .off }
    }
    @Published public var isEqEnabled: Bool {
        didSet {
            UserDefaults.standard.set(isEqEnabled, forKey: "eqEnabled")
        }
    }
    @Published public private(set) var isTransitioning: Bool = false
    public private(set) var transitionProgress: Double = 0.0
    @Published public private(set) var incomingTrack: SongItem? = nil
    private var transitionStartDate: Date?

    /// Apple Music-style UI crossfade centered at <auto mix seconds> / 2
    public var uiTransitionProgress: Double {
        guard isTransitioning else { return 0.0 }
        return PlaybackProgressTracker.shared.uiTransitionProgress
    }

    // Dual-Deck Crossmix Engine (Phase 2 AutoMix)
    private var secondaryPlayer: AVPlayer?
    private var preloadedTrack: (song: SongItem, item: AVPlayerItem, durSec: Double, streamInfo: StreamFormatInfo)?
    private var preloadTask: Task<Void, Never>?
    private var crossmixTimer: Timer?
    private var crossmixDurationTarget: Double = 0
    private var crossmixPreloaded: (song: SongItem, item: AVPlayerItem, durSec: Double, streamInfo: StreamFormatInfo)?
    private var crossmixWaitDeadline: Date?
    private var crossmixTriggerDate: Date?
    private var smoothedOutVolume: Float = 0
    private var smoothedInVolume: Float = 0

    // Play & Skip tracking (Listening Signals)
    private var activeListenedSec: Double = 0.0
    private var hasLoggedPlayForCurrentTrack: Bool = false
    private var lastPlaybackTickDate: Date? = nil

    private func handleTrackDeparture() {
        guard let leaving = currentTrack else { return }
        let listened = activeListenedSec
        let dur = durationSec
        let recorded = hasLoggedPlayForCurrentTrack

        activeListenedSec = 0.0
        hasLoggedPlayForCurrentTrack = false
        lastPlaybackTickDate = nil

        if recorded { return }

        // Ignore quick skips under 1.5 seconds (e.g. rapid queue scrubbing)
        guard listened >= 1.5 else { return }

        // Ignore ultra short tracks (< 40s) from skip penalty
        if dur > 0 && dur < 40.0 { return }

        // If listened less than 30s and less than 50% of duration: record as a skip
        if listened < 30.0 && (dur <= 0 || listened < dur * 0.5) {
            LibraryStore.shared.recordSkip(leaving)
        }
    }

    private var pauseFadeTimer: Timer?
    private var pauseFadeStartDate: Date?
    private var pauseFadeAnchorSec: Double?
    private var pendingTrackSwitch: (() -> Void)?
    private let pauseFadeDuration: Double = 0.50
    private var radioTask: Task<Void, Never>?
    private var artwork: MPMediaItemArtwork?
    private var artworkId: String?
    private var artworkTask: Task<Void, Never>?

    private override init() {
        if let raw = UserDefaults.standard.string(forKey: "transitionMode") {
            if raw == "AutoMix" || raw == "Auto Mix" {
                self.transitionMode = .automix
            } else if raw == "Crossfade" || raw == "Cross Fade" {
                self.transitionMode = .crossfade
            } else {
                self.transitionMode = .off
            }
        } else {
            let auto = UserDefaults.standard.object(forKey: "automixEnabled") as? Bool ?? true
            let cross = UserDefaults.standard.bool(forKey: "crossfadeEnabled")
            if auto {
                self.transitionMode = .automix
            } else if cross {
                self.transitionMode = .crossfade
            } else {
                self.transitionMode = .off
            }
        }
        self.isEqEnabled = UserDefaults.standard.bool(forKey: "eqEnabled")
        super.init()
        self.isAutoplay = UserDefaults.standard.object(forKey: "autoplayEnabled") as? Bool ?? true
        self.dynamicUpNextEnabled = UserDefaults.standard.object(forKey: "dynamicUpNextEnabled") as? Bool ?? true
        if let v = UserDefaults.standard.object(forKey: "playerVolume") as? NSNumber {
            self.volume = min(max(v.floatValue, 0), 1)
        }
        setupRemoteCommands()
        restoreLastTrack()
    }

    public func setTransitionMode(_ mode: TransitionMode) {
        self.transitionMode = mode
    }

    public func toggleEqualizer() {
        isEqEnabled.toggle()
    }

    public func toggleAutomix() {
        if transitionMode == .automix {
            setTransitionMode(.off)
        } else {
            setTransitionMode(.automix)
        }
    }

    public func cycleTransitionMode() {
        switch transitionMode {
        case .automix: setTransitionMode(.crossfade)
        case .crossfade: setTransitionMode(.off)
        case .off: setTransitionMode(.automix)
        }
    }

    public func restoreLastTrack() {
        guard currentTrack == nil, let last = LibraryStore.shared.history.first else { return }
        prepare(song: last, queue: LibraryStore.shared.history)
    }

    public func prepare(song: SongItem, queue: [SongItem] = []) {
        guard song.kind == .song else { return }
        if self.currentTrack?.id != song.id {
            handleTrackDeparture()
        }
        let songs = queue.filter { $0.kind == .song }
        let cleanQueue = songs.isEmpty ? [song] : songs
        self.originalQueue = cleanQueue
        self.queue = cleanQueue
        self.currentIndex = cleanQueue.firstIndex(where: { $0.id == song.id }) ?? 0
        let isSameSong = self.currentTrack?.id == song.id
        let initialSec = (isSameSong && self.positionSec > 0) ? self.positionSec : 0.0
        self.currentTrack = song
        self.positionSec = initialSec
        self.durationSec = Double(song.duration ?? 0)
        self.progress = self.durationSec > 0 ? (initialSec / self.durationSec) : 0
        syncProgressImmediately()
        self.isPlaying = false
        self.activeListenedSec = 0.0
        self.hasLoggedPlayForCurrentTrack = false
        self.lastPlaybackTickDate = nil
        updateNowPlaying()
    }

    public func play(song: SongItem, newQueue: [SongItem] = [], resumeAt: Double? = nil, isCollectionContext: Bool = false) {
        guard song.kind == .song else { return }
        var newQueue = newQueue
        if !newQueue.isEmpty && !isCollectionContext && dynamicUpNextEnabled && isAutoplay {
            newQueue = [song]
        }
        if self.currentTrack?.id != song.id {
            handleTrackDeparture()
        }
        cancelCrossmix()
        cancelPauseFade()
        if let p = player {
            p.pause()
            if let token = timeObserverToken { p.removeTimeObserver(token); timeObserverToken = nil }
            if let token = endObserverToken { NotificationCenter.default.removeObserver(token); endObserverToken = nil }
            if let token = failObserverToken { NotificationCenter.default.removeObserver(token); failObserverToken = nil }
        }
        statusObservation = nil
        player = nil
        isSeekingInProgress = false

        if !newQueue.isEmpty {
            let songs = newQueue.filter { $0.kind == .song }
            let cleanQueue = songs.isEmpty ? [song] : songs
            self.originalQueue = cleanQueue
            if isShuffle {
                let rest = cleanQueue.filter { $0.id != song.id }.shuffled()
                self.queue = [song] + rest
                self.currentIndex = 0
            } else {
                self.queue = cleanQueue
                self.currentIndex = cleanQueue.firstIndex(where: { $0.id == song.id }) ?? 0
            }
        } else if let idx = queue.firstIndex(where: { $0.id == song.id }) {
            self.currentIndex = idx
        } else {
            queue.append(song)
            originalQueue.append(song)
            currentIndex = queue.count - 1
        }

        let startSec: Double
        if let resumeAt, resumeAt > 0 {
            startSec = resumeAt
        } else if let cur = currentTrack, cur.id == song.id, positionSec > 0, durationSec > 0, positionSec < durationSec - 2.0 {
            startSec = positionSec
        } else {
            startSec = 0.0
        }

        self.currentTrack = song
        self.positionSec = startSec
        self.durationSec = Double(song.duration ?? 0)
        self.progress = self.durationSec > 0 ? min(startSec / self.durationSec, 1.0) : 0
        syncProgressImmediately()
        self.activeListenedSec = 0.0
        self.hasLoggedPlayForCurrentTrack = false
        self.lastPlaybackTickDate = Date()
        if let thumb = song.thumbnail { ImageCache.shared.preload(urlString: thumb) }
        if isAutoplay && (queue.count <= 6 || currentIndex >= queue.count - 2) {
            loadRadio(seed: song)
        }

        resolveTask?.cancel()
        resolveTask = Task {
            let resolved = await InnerTubeService.shared.resolveStreamDetailed(videoId: song.id)
            guard !Task.isCancelled else { return }
            guard let stream = resolved else {
                // ponytail: skip unplayable track; stops when queue ends
                self.currentStreamInfo = nil
                self.isPlaying = false
                if self.currentIndex + 1 < self.queue.count { self.next(autoAdvance: true) }
                return
            }

            if stream.durationMs > 0 {
                self.durationSec = Double(stream.durationMs) / 1000.0
            }

            guard let url = URL(string: stream.url) else { return }
            self.startPlayback(url: url, streamInfo: stream)
        }
    }

    public func toggleShuffle() {
        isShuffle.toggle()
        guard !queue.isEmpty else { return }

        if isShuffle {
            if originalQueue.isEmpty {
                originalQueue = queue
            }
            if let current = currentTrack, queue.contains(where: { $0.id == current.id }) {
                let rest = queue.filter { $0.id != current.id }.shuffled()
                queue = [current] + rest
                currentIndex = 0
            } else {
                queue.shuffle()
            }
        } else {
            if !originalQueue.isEmpty {
                queue = originalQueue
            }
            if let current = currentTrack {
                currentIndex = queue.firstIndex(where: { $0.id == current.id }) ?? 0
            }
        }
    }

    public func setSleepTimer(_ option: SleepTimerOption) {
        sleepTimer?.invalidate()
        sleepTimer = nil
        sleepTimerOption = option

        switch option {
        case .off:
            sleepTimerRemainingSec = 0
        case .min15:
            startSleepCountdown(seconds: 15 * 60)
        case .min30:
            startSleepCountdown(seconds: 30 * 60)
        case .min45:
            startSleepCountdown(seconds: 45 * 60)
        case .min60:
            startSleepCountdown(seconds: 60 * 60)
        case .endOfTrack:
            sleepTimerRemainingSec = 0
        }
    }

    private func startSleepCountdown(seconds: Int) {
        sleepTimerRemainingSec = seconds
        sleepTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] timer in
            Task { @MainActor [weak self] in
                guard let self else { timer.invalidate(); return }
                if self.sleepTimerRemainingSec > 1 {
                    self.sleepTimerRemainingSec -= 1
                } else {
                    timer.invalidate()
                    self.sleepTimer = nil
                    self.sleepTimerOption = .off
                    self.sleepTimerRemainingSec = 0
                    self.player?.pause()
                    self.isPlaying = false
                }
            }
        }
    }

    public func toggleAutoplay() {
        isAutoplay.toggle()
        if isAutoplay, let cur = currentTrack, (queue.count <= 2 || currentIndex >= queue.count - 2) {
            loadRadio(seed: cur)
        }
    }

    private func loadRadio(seed: SongItem) {
        radioTask?.cancel()
        radioTask = Task {
            let recommended = await self.fetchRecommendations(seed: seed)
            guard !Task.isCancelled else { return }
            let newTracks = recommended.filter { r in !self.queue.contains(where: { $0.id == r.id }) }
            guard !newTracks.isEmpty else { return }
            self.recordSuggestions(newTracks, seed: seed)
            self.queue.append(contentsOf: newTracks)
            self.originalQueue.append(contentsOf: newTracks)
        }
    }

    private func fetchRecommendations(seed: SongItem) async -> [SongItem] {
        let store = LibraryStore.shared
        return await InnerTubeService.shared.fetchSmartQueueRecommendations(
            current: seed,
            history: store.history,
            liked: store.likedSongs,
            playStats: store.playStats,
            youtubeHistory: store.youtubeHistory,
            existingQueueIds: Set(self.queue.map(\.id)),
            avoidSongIds: store.avoidSongIds(),
            avoidArtists: store.avoidArtists(),
            recentlySuggestedIds: Set(sessionSuggestedIds),
            previousNextIdsForSeed: Set(recentNextBySeed[seed.id] ?? [])
        )
    }

    private func recordSuggestions(_ tracks: [SongItem], seed: SongItem) {
        if let first = tracks.first {
            var list = recentNextBySeed[seed.id] ?? []
            list.append(first.id)
            if list.count > 6 { list.removeFirst(list.count - 6) }
            recentNextBySeed[seed.id] = list
        }
        sessionSuggestedIds.append(contentsOf: tracks.prefix(5).map(\.id))
        if sessionSuggestedIds.count > 60 { sessionSuggestedIds.removeFirst(sessionSuggestedIds.count - 60) }
    }

    public func playNext(_ song: SongItem) {
        guard song.kind == .song else { return }
        guard !queue.isEmpty, currentTrack != nil else {
            play(song: song, newQueue: [song], isCollectionContext: true)
            return
        }
        queue.removeAll(where: { $0.id == song.id && $0.id != currentTrack?.id })
        originalQueue.removeAll(where: { $0.id == song.id && $0.id != currentTrack?.id })
        let curIdx = queue.firstIndex(where: { $0.id == currentTrack?.id }) ?? currentIndex
        currentIndex = curIdx
        queue.insert(song, at: min(curIdx + 1, queue.count))
        originalQueue.append(song)
    }

    public func appendToQueue(_ song: SongItem) {
        guard song.kind == .song else { return }
        guard !queue.isEmpty, currentTrack != nil else {
            play(song: song, newQueue: [song], isCollectionContext: true)
            return
        }
        if !queue.contains(where: { $0.id == song.id }) {
            queue.append(song)
            originalQueue.append(song)
        }
    }

    public func purgeBlockedFromQueue() {
        let store = LibraryStore.shared
        let songIds = store.avoidSongIds()
        let artists = store.avoidArtists()
        let blocked: (SongItem) -> Bool = { store.isBlocked($0, avoidSongIds: songIds, avoidArtists: artists) }
        let currentBlocked = currentTrack.map(blocked) ?? false
        let curId = currentTrack?.id

        queue.removeAll(where: { blocked($0) && $0.id != curId })
        originalQueue.removeAll(where: { blocked($0) && $0.id != curId })

        guard currentBlocked, let cur = currentTrack else {
            if let curId { currentIndex = queue.firstIndex(where: { $0.id == curId }) ?? currentIndex }
            return
        }
        let oldIdx = queue.firstIndex(where: { $0.id == cur.id }) ?? currentIndex
        queue.removeAll(where: { $0.id == cur.id })
        originalQueue.removeAll(where: { $0.id == cur.id })
        cancelCrossmix()
        cancelPauseFade()

        if !queue.isEmpty {
            let idx = min(max(oldIdx, 0), queue.count - 1)
            currentIndex = idx
            play(song: queue[idx])
        } else if isAutoplay, let seed = store.usualListens(limit: 5).first(where: { $0.id != cur.id }) {
            play(song: seed, newQueue: [seed], isCollectionContext: false)
        } else {
            player?.pause()
            player = nil
            currentTrack = nil
            currentIndex = -1
            isPlaying = false
            updateNowPlaying()
        }
    }

    public func cycleRepeatMode() {
        switch repeatMode {
        case .off: repeatMode = .all
        case .all: repeatMode = .one
        case .one: repeatMode = .off
        }
    }

    public func playAt(index: Int) {
        guard queue.indices.contains(index) else { return }
        currentIndex = index
        play(song: queue[index])
    }

    public func removeFromQueue(at index: Int) {
        cancelCrossmix()
        guard queue.indices.contains(index) else { return }
        let removed = queue.remove(at: index)
        originalQueue.removeAll(where: { $0.id == removed.id })

        if queue.isEmpty {
            handleTrackDeparture()
            player?.pause()
            player = nil
            currentTrack = nil
            currentIndex = -1
            isPlaying = false
            positionSec = 0
            durationSec = 0
            progress = 0
            syncProgressImmediately()
            updateNowPlaying()
            return
        }

        if index < currentIndex {
            currentIndex -= 1
        } else if index == currentIndex {
            let nextIdx = min(index, queue.count - 1)
            currentIndex = nextIdx
            play(song: queue[nextIdx])
        }
    }

    private func startPlayback(url: URL, streamInfo: StreamFormatInfo) {
        if let token = timeObserverToken {
            player?.removeTimeObserver(token)
            timeObserverToken = nil
        }
        if let token = endObserverToken {
            NotificationCenter.default.removeObserver(token)
            endObserverToken = nil
        }
        if let token = failObserverToken {
            NotificationCenter.default.removeObserver(token)
            failObserverToken = nil
        }
        statusObservation = nil

        let headers = ["User-Agent": "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15"]
        let asset = AVURLAsset(url: url, options: ["AVURLAssetHTTPHeaderFieldsKey": headers])
        let item = AVPlayerItem(asset: asset)
        item.audioTimePitchAlgorithm = .timeDomain

        self.currentStreamInfo = streamInfo
        LiveAudioAnalyzer.shared.resetTrackStats()
        LiveAudioAnalyzer.shared.attachTap(to: item)

        let newPlayer = AVPlayer(playerItem: item)
        newPlayer.automaticallyWaitsToMinimizeStalling = false
        newPlayer.volume = self.volume

        self.player = newPlayer
        attachObservers(to: newPlayer, item: item)

        if self.positionSec > 0 {
            let tol = CMTime(seconds: 0.5, preferredTimescale: 600)
            let cmTime = CMTime(seconds: self.positionSec, preferredTimescale: 600)
            newPlayer.seek(to: cmTime, toleranceBefore: tol, toleranceAfter: tol) { _ in
                newPlayer.playImmediately(atRate: 1.0)
            }
        } else {
            newPlayer.playImmediately(atRate: 1.0)
        }
        self.isPlaying = true
        updateNowPlaying()
        maybePreloadNextTrack()
    }

    private func attachObservers(to newPlayer: AVPlayer, item: AVPlayerItem) {
        let interval = CMTime(seconds: 0.25, preferredTimescale: CMTimeScale(NSEC_PER_SEC))
        let itemId = ObjectIdentifier(item)
        timeObserverToken = newPlayer.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] time in
            Task { @MainActor [weak self] in
                guard let self, !self.isSeekingInProgress else { return }
                let current = time.seconds
                if current.isFinite && current >= 0 {
                    if self.pauseFadeTimer != nil { return }

                    let now = Date()
                    if let lastTick = self.lastPlaybackTickDate {
                        let delta = min(max(now.timeIntervalSince(lastTick), 0.0), 1.0)
                        if self.isPlaying {
                            self.activeListenedSec += delta
                        }
                    }
                    self.lastPlaybackTickDate = now

                    if self.durationSec > 0 {
                        let pos = min(current, self.durationSec)
                        let prog = min(max(current / self.durationSec, 0.0), 1.0)
                        self.positionSec = pos
                        self.progress = prog
                        if AppDelegate.shared?.isWindowVisible != false {
                            PlaybackProgressTracker.shared.update(positionSec: pos, progress: prog)
                        }

                        // Evaluate listening signals: completed play threshold
                        if !self.hasLoggedPlayForCurrentTrack, let cur = self.currentTrack {
                            let dur = self.durationSec
                            let isLongEnough = self.activeListenedSec >= 30.0
                            let isHalfPlayed = dur > 0 && dur < 40.0 && self.activeListenedSec >= (dur * 0.5)
                            let isNearEnd = current >= dur - 1.0
                            if isLongEnough || isHalfPlayed || isNearEnd {
                                self.hasLoggedPlayForCurrentTrack = true
                                LibraryStore.shared.recordPlay(cur)
                            }
                        }

                        // Natural track end guard without forwardPlaybackEndTime stall
                        if current >= self.durationSec - 0.25 {
                            self.advanceOnce(itemId)
                            return
                        }

                        // 1. Always ensure upcoming song is preloaded ahead of time
                        if current >= self.durationSec - 14.0 || self.preloadedTrack == nil {
                            self.maybePreloadNextTrack()
                        }

                        // 2. Dual-Deck Equal-Power AutoMix Trigger
                        if self.shouldCrossfade, !self.isTransitioning, current >= (self.durationSec - self.crossmixDuration) {
                            if let pre = self.crossmixPreloaded ?? self.preloadedTrack {
                                let remaining = max(1.5, self.durationSec - current)
                                let effective = min(self.crossmixDuration, remaining)
                                self.startCrossmix(to: pre, duration: effective)
                            } else if current >= self.durationSec - 0.50 {
                                self.advanceOnce(itemId)
                            }
                        } else if current >= self.durationSec - 0.50 && !self.isTransitioning {
                            self.advanceOnce(itemId)
                        }
                    } else {
                        self.positionSec = current
                        let dur = self.player?.currentItem?.duration.seconds ?? 0
                        if dur > 0 && dur.isFinite {
                            self.durationSec = dur
                            let prog = min(max(current / dur, 0.0), 1.0)
                            self.progress = prog
                            if AppDelegate.shared?.isWindowVisible != false {
                                PlaybackProgressTracker.shared.update(positionSec: current, progress: prog)
                            }
                        }
                    }
                }
            }
        }

        endObserverToken = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: item,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                if self.isTransitioning, let pre = self.crossmixPreloaded ?? self.preloadedTrack {
                    self.crossmixTimer?.invalidate()
                    self.crossmixTimer = nil
                    let dur = self.crossmixDurationTarget > 0 ? self.crossmixDurationTarget : self.crossmixDuration
                    self.finishCrossmix(to: pre, overlapSec: dur)
                } else {
                    self.advanceOnce(itemId)
                }
            }
        }

        failObserverToken = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemFailedToPlayToEndTime,
            object: item,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in self?.advanceOnce(itemId) }
        }
        statusObservation = item.observe(\.status, options: [.new]) { [weak self] it, _ in
            guard it.status == .failed else { return }
            Task { @MainActor [weak self] in self?.advanceOnce(itemId) }
        }
        advancedForItem = nil
    }

    // MARK: - AutoMix / Dual-Deck Engine
    private var shouldCrossfade: Bool {
        guard repeatMode != .one, nextIndex != nil else { return false }
        return transitionMode != .off
    }

    private var crossmixDuration: Double {
        let baseDur: Double
        if transitionMode == .automix {
            let dur = UserDefaults.standard.double(forKey: "crossfadeDuration")
            baseDur = dur > 0 ? min(max(dur, 4.0), 12.0) : 8.0
        } else {
            let dur = UserDefaults.standard.double(forKey: "crossfadeDuration")
            baseDur = dur > 0 ? min(max(dur, 2.0), 12.0) : 5.0
        }
        return durationSec > 0 ? min(baseDur, max(2.0, durationSec * 0.35)) : baseDur
    }

    private var nextIndex: Int? {
        guard !queue.isEmpty else { return nil }
        let next = currentIndex + 1
        if next < queue.count { return next }
        if repeatMode == .all { return 0 }
        return nil
    }

    private func maybePreloadNextTrack() {
        guard let nextIdx = nextIndex, queue.indices.contains(nextIdx),
              preloadedTrack == nil, preloadTask == nil else { return }
        let nextSong = queue[nextIdx]
        if let thumb = nextSong.thumbnail { ImageCache.shared.preload(urlString: thumb) }
        preloadTask = Task {
            let res = await InnerTubeService.shared.resolveStreamDetailed(videoId: nextSong.id)
            guard !Task.isCancelled, let stream = res, let url = URL(string: stream.url) else {
                self.preloadTask = nil
                return
            }
            let headers = ["User-Agent": "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15"]
            let asset = AVURLAsset(url: url, options: ["AVURLAssetHTTPHeaderFieldsKey": headers])
            let item = AVPlayerItem(asset: asset)
            item.audioTimePitchAlgorithm = .timeDomain
            let dur = stream.durationMs > 0 ? (Double(stream.durationMs) / 1000.0) : Double(nextSong.duration ?? 0)
            let sec = AVPlayer(playerItem: item)
            sec.automaticallyWaitsToMinimizeStalling = false
            sec.volume = 0
            // Tap the deck while it is still idle: attaching audioMix to a playing item
            // rebuilds its audio pipeline and clicks exactly when the blend hands over.
            await LiveAudioAnalyzer.shared.attachTap(to: item).value
            guard !Task.isCancelled else {
                self.preloadTask = nil
                return
            }
            // sec.preroll removed
            let pre = (song: nextSong, item: item, durSec: dur, streamInfo: stream)
            self.secondaryPlayer = sec
            self.preloadedTrack = pre
            self.preloadTask = nil

            // Auto-engage if already inside transition window when stream finishes resolving
            if self.shouldCrossfade, !self.isTransitioning, self.durationSec > 0, self.positionSec >= (self.durationSec - self.crossmixDuration) {
                let remaining = max(1.5, self.durationSec - self.positionSec)
                let effective = min(self.crossmixDuration, remaining)
                self.startCrossmix(to: pre, duration: effective)
            }
        }
    }

    private func cancelCrossmix() {
        crossmixTimer?.invalidate()
        crossmixTimer = nil
        crossmixPreloaded = nil
        transitionStartDate = nil
        crossmixWaitDeadline = nil
        crossmixTriggerDate = nil
        smoothedOutVolume = self.volume
        smoothedInVolume = 0
        preloadTask?.cancel()
        preloadTask = nil
        secondaryPlayer?.pause()
        secondaryPlayer?.rate = 1.0
        secondaryPlayer = nil
        preloadedTrack = nil
        isTransitioning = false
        transitionProgress = 0.0
        PlaybackProgressTracker.shared.resetTransition()
        incomingTrack = nil
        player?.rate = 1.0
        player?.volume = self.volume
    }

    /// Android Mochy TransportTransitions smoothstep pause-fade curve
    nonisolated public static func calculatePauseFadeGain(progress: Double) -> Double {
        let p = min(max(progress, 0.0), 1.0)
        let smooth = p * p * (3.0 - 2.0 * p)
        return 1.0 - smooth
    }

    /// Phase 2 Intelligent Bass-Swap Gain Curves
    nonisolated public static func calculateAutomixGains(progress: Double) -> (outGain: Double, inGain: Double) {
        let p = min(max(progress, 0.0), 1.0)
        func smoothstep(_ x: Double) -> Double {
            let c = min(max(x, 0.0), 1.0)
            return c * c * (3.0 - 2.0 * c)
        }

        if p < 0.35 {
            // Phase A: Entrance (outgoing maintains 100% full low-end driver; incoming fades in airy highs/mids)
            let inFrac = smoothstep(p / 0.35)
            let outGain = 1.0
            let inGain = 0.50 * inFrac
            return (outGain, inGain)
        } else if p <= 0.65 {
            // Phase B: Bass Swap crossover window (outgoing drops bass; incoming kicks into full low-end driver)
            let swapFrac = smoothstep((p - 0.35) / 0.30)
            let outGain = 1.0 - 0.60 * swapFrac
            let inGain = 0.50 + 0.50 * swapFrac
            return (outGain, inGain)
        } else {
            // Phase C: Outro handoff (incoming owns the track; outgoing tails dissipate to zero)
            let outroFrac = smoothstep((p - 0.65) / 0.35)
            let outGain = 0.40 * (1.0 - outroFrac)
            let inGain = 1.0
            return (outGain, inGain)
        }
    }

    /// The incoming deck must have audio buffered before the fade curve opens, otherwise
    /// the blend starts on silence and dips while the stream spins up.
    nonisolated public static func canOpenCrossfadeCurve(statusReady: Bool, bufferEmpty: Bool) -> Bool {
        return statusReady && !bufferEmpty
    }

    /// One-pole smoothing keeps a late timer tick from stepping a deck volume audibly.
    nonisolated public static func smoothVolumeStep(current: Float, target: Float, factor: Float) -> Float {
        let f = min(max(factor, 0.0), 1.0)
        return current + (target - current) * f
    }

    private func startCrossmix(to pre: (song: SongItem, item: AVPlayerItem, durSec: Double, streamInfo: StreamFormatInfo), duration: Double) {
        guard !isTransitioning, secondaryPlayer != nil else { return }
        isTransitioning = true
        transitionProgress = 0.0
        PlaybackProgressTracker.shared.resetTransition()
        incomingTrack = pre.song

        crossmixTimer?.invalidate()
        crossmixDurationTarget = duration
        crossmixPreloaded = pre
        // The incoming deck is a cold network stream. Keep it paused until its audio is
        // buffered, otherwise the blend opens on silence and dips while the stream
        // spins up. Waiting costs no song content because the deck stays paused.
        transitionStartDate = nil
        crossmixTriggerDate = Date()
        crossmixWaitDeadline = Date().addingTimeInterval(min(1.5, duration * 0.25))
        smoothedOutVolume = self.volume
        smoothedInVolume = 0
        // ponytail: selector-driven runloop timer executes directly on MainActor without closure isolation hops
        // 30 Hz timer (0.033s) provides fluid volume fading and UI transitions while reducing timer fires by 25%
        let timer = Timer(timeInterval: 0.033, target: self, selector: #selector(onCrossmixTick), userInfo: nil, repeats: true)
        RunLoop.main.add(timer, forMode: .common)
        self.crossmixTimer = timer
    }

    @objc private func onCrossmixTick() {
        guard isTransitioning, let pre = crossmixPreloaded, pauseFadeTimer == nil, isPlaying else {
            if !isTransitioning || crossmixPreloaded == nil {
                crossmixTimer?.invalidate()
                crossmixTimer = nil
            }
            return
        }

        if transitionStartDate == nil {
            let item = secondaryPlayer?.currentItem
            let statusReady = item?.status == .readyToPlay
            let bufferEmpty = item?.isPlaybackBufferEmpty ?? true
            let deckReady = AudioPlayerService.canOpenCrossfadeCurve(statusReady: statusReady, bufferEmpty: bufferEmpty)
            let deadlinePassed = crossmixWaitDeadline.map { Date() >= $0 } ?? true
            guard deckReady || deadlinePassed else {
                // Outgoing keeps full level until the incoming deck has audio to hand over.
                player?.volume = self.volume
                secondaryPlayer?.volume = 0
                return
            }
            secondaryPlayer?.volume = 0
            secondaryPlayer?.playImmediately(atRate: 1.0)
            transitionStartDate = Date()
            // Keep the blend ending when the outgoing track ends, even after a wait.
            let waited = Date().timeIntervalSince(crossmixTriggerDate ?? Date())
            crossmixDurationTarget = max(0.5, crossmixDurationTarget - waited)
        }

        guard let start = transitionStartDate else { return }
        let elapsed = Date().timeIntervalSince(start)
        let frac = min(max(elapsed / crossmixDurationTarget, 0.0), 1.0)
        self.transitionProgress = frac

        // Only emit UI progress updates when the app window is visible, keeping CPU at ~0% in background
        if AppDelegate.shared.isWindowVisible {
            PlaybackProgressTracker.shared.updateTransition(frac)
        }

        let outVol: Float
        let inVol: Float

        if self.transitionMode == .automix {
            let (outCurve, inCurve) = AudioPlayerService.calculateAutomixGains(progress: frac)
            let totalPower = (outCurve * outCurve) + (inCurve * inCurve)
            let headroom = totalPower > 1.0 ? (1.0 / sqrt(totalPower)) : 1.0
            outVol = Float(outCurve * headroom) * self.volume
            inVol = Float(inCurve * headroom) * self.volume
        } else {
            let theta = frac * (.pi / 2.0)
            outVol = Float(cos(theta)) * self.volume
            inVol = Float(sin(theta)) * self.volume
        }

        // Smooth the step so a late timer tick can never move a deck audibly.
        smoothedOutVolume = AudioPlayerService.smoothVolumeStep(current: smoothedOutVolume, target: outVol, factor: 0.4)
        smoothedInVolume = AudioPlayerService.smoothVolumeStep(current: smoothedInVolume, target: inVol, factor: 0.4)
        self.player?.volume = smoothedOutVolume
        self.secondaryPlayer?.volume = smoothedInVolume

        if frac >= 1.0 {
            crossmixTimer?.invalidate()
            crossmixTimer = nil
            crossmixPreloaded = nil
            finishCrossmix(to: pre, overlapSec: crossmixDurationTarget)
        }
    }

    private func finishCrossmix(to pre: (song: SongItem, item: AVPlayerItem, durSec: Double, streamInfo: StreamFormatInfo), overlapSec: Double) {
        let old = player
        old?.pause()
        old?.rate = 1.0

        guard let newPlayer = secondaryPlayer else {
            isTransitioning = false
            return
        }
        newPlayer.rate = 1.0
        newPlayer.volume = self.volume
        self.player = newPlayer
        self.secondaryPlayer = nil
        self.isTransitioning = false
        self.transitionProgress = 0.0
        PlaybackProgressTracker.shared.resetTransition()
        self.incomingTrack = nil
        self.preloadedTrack = nil

        if let token = timeObserverToken {
            old?.removeTimeObserver(token)
            timeObserverToken = nil
        }
        if let token = endObserverToken {
            NotificationCenter.default.removeObserver(token)
            endObserverToken = nil
        }
        if let token = failObserverToken {
            NotificationCenter.default.removeObserver(token)
            failObserverToken = nil
        }
        statusObservation = nil

        let newItem = pre.item
        self.currentStreamInfo = pre.streamInfo
        LiveAudioAnalyzer.shared.resetTrackStats()
        attachObservers(to: newPlayer, item: newItem)

        if self.currentTrack?.id != pre.song.id {
            handleTrackDeparture()
        }

        self.currentTrack = pre.song
        self.currentIndex = queue.firstIndex(where: { $0.id == pre.song.id }) ?? (currentIndex + 1)
        self.durationSec = pre.durSec
        let activePos = newPlayer.currentTime().seconds
        let effectivePos = (activePos.isFinite && activePos >= 0) ? activePos : overlapSec
        self.positionSec = effectivePos
        self.progress = min(effectivePos / max(pre.durSec, 1.0), 1.0)
        syncProgressImmediately()
        self.isPlaying = true
        self.activeListenedSec = effectivePos
        self.hasLoggedPlayForCurrentTrack = false
        self.lastPlaybackTickDate = Date()

        if isAutoplay && (queue.count <= 6 || currentIndex >= queue.count - 2) {
            loadRadio(seed: pre.song)
        }
        updateNowPlaying()
        maybePreloadNextTrack()
    }

    private func advanceOnce(_ id: ObjectIdentifier) {
        guard !isTransitioning else { return }
        guard advancedForItem != id, let cur = player?.currentItem, ObjectIdentifier(cur) == id else { return }
        advancedForItem = id
        handleTrackEnded()
    }

    private func handleTrackEnded() {
        if !hasLoggedPlayForCurrentTrack, let cur = currentTrack {
            hasLoggedPlayForCurrentTrack = true
            LibraryStore.shared.recordPlay(cur)
        }

        if sleepTimerOption == .endOfTrack {
            sleepTimerOption = .off
            player?.pause()
            isPlaying = false
            updateNowPlaying()
            return
        }

        if repeatMode == .one {
            seek(to: 0.0)
            player?.play()
            isPlaying = true
            updateNowPlaying()
        } else {
            next(autoAdvance: true)
        }
    }

    public func pause(withFade: Bool = true) {
        guard player != nil else {
            isPlaying = false
            updateNowPlaying()
            return
        }

        if pauseFadeTimer != nil {
            // Second press during pause fade: pause immediately (Android: second press means now)
            finishPauseNow()
            return
        }

        guard isPlaying else { return }
        isPlaying = false
        updateNowPlaying()

        if !withFade {
            finishPauseNow()
            return
        }

        // ponytail: 500ms smoothstep audio fade to silence matching Android TransportTransitions; rewinds to anchor position on settle
        pauseFadeAnchorSec = positionSec
        pauseFadeStartDate = Date()
        let timer = Timer(timeInterval: 0.016, target: self, selector: #selector(onPauseFadeTick), userInfo: nil, repeats: true)
        RunLoop.main.add(timer, forMode: .common)
        self.pauseFadeTimer = timer
    }

    public func resume() {
        guard let p = player else {
            if let track = currentTrack {
                let resumeSec = positionSec
                play(song: track, newQueue: queue, resumeAt: resumeSec > 0 ? resumeSec : nil)
            }
            return
        }

        cancelPauseFade()
        if durationSec > 0 && positionSec >= durationSec - 1.0 {
            next(autoAdvance: true)
            return
        }
        let cur = p.currentTime().seconds
        if positionSec > 0 && cur.isFinite && abs(cur - positionSec) > 1.0 {
            let tol = CMTime(seconds: 0.5, preferredTimescale: 600)
            let cm = CMTime(seconds: positionSec, preferredTimescale: 600)
            p.seek(to: cm, toleranceBefore: tol, toleranceAfter: tol)
        }
        p.play()
        if isTransitioning {
            secondaryPlayer?.play()
        }
        isPlaying = true
        updateNowPlaying()
    }

    public func togglePlayPause() {
        if isPlaying {
            pause(withFade: true)
        } else {
            resume()
        }
    }

    private func finishPauseNow() {
        pauseFadeTimer?.invalidate()
        pauseFadeTimer = nil
        pauseFadeStartDate = nil
        player?.pause()
        secondaryPlayer?.pause()
        if let anchor = pauseFadeAnchorSec, anchor >= 0 {
            let cm = CMTime(seconds: anchor, preferredTimescale: 600)
            player?.seek(to: cm, toleranceBefore: .zero, toleranceAfter: .zero)
            self.positionSec = anchor
            self.progress = self.durationSec > 0 ? (anchor / self.durationSec) : 0
            syncProgressImmediately()
        }
        pauseFadeAnchorSec = nil
        restoreDeckVolumes()
        isPlaying = false
        updateNowPlaying()
        if let action = pendingTrackSwitch {
            pendingTrackSwitch = nil
            action()
        }
    }

    private func cancelPauseFade() {
        pauseFadeTimer?.invalidate()
        pauseFadeTimer = nil
        pauseFadeStartDate = nil
        pauseFadeAnchorSec = nil
        pendingTrackSwitch = nil
        restoreDeckVolumes()
    }

    /// Keeps the blend gains intact when a pause fade lands mid-transition, otherwise
    /// the incoming deck jumps to full volume for the rest of the mix.
    private func restoreDeckVolumes() {
        if isTransitioning {
            player?.volume = smoothedOutVolume
            secondaryPlayer?.volume = smoothedInVolume
        } else {
            player?.volume = self.volume
            secondaryPlayer?.volume = self.volume
        }
    }

    @objc private func onPauseFadeTick() {
        guard let start = pauseFadeStartDate else {
            cancelPauseFade()
            return
        }
        let elapsed = Date().timeIntervalSince(start)
        let frac = min(max(elapsed / pauseFadeDuration, 0.0), 1.0)
        let gain = AudioPlayerService.calculatePauseFadeGain(progress: frac)
        let level = Float(gain) * self.volume

        if isTransitioning {
            player?.volume = max(smoothedOutVolume * Float(gain), 0.0)
            secondaryPlayer?.volume = max(smoothedInVolume * Float(gain), 0.0)
        } else {
            player?.volume = max(level, 0.0)
            secondaryPlayer?.volume = max(level, 0.0)
        }

        if frac >= 1.0 {
            finishPauseNow()
        }
    }

    public func seek(to fraction: Double) {
        cancelCrossmix()
        cancelPauseFade()
        advancedForItem = nil
        let clamped = min(max(fraction, 0.0), 1.0)

        // Scrubbed to end of track (within 2.5s or >= 0.985): cleanly advance to next song
        if durationSec > 0 && ((1.0 - clamped) * durationSec <= 2.5 || clamped >= 0.985) {
            self.positionSec = durationSec
            self.progress = 1.0
            next(autoAdvance: true)
            return
        }

        let targetSec = durationSec > 0 ? min(clamped * durationSec, max(0, durationSec - 2.0)) : 0
        self.positionSec = targetSec
        self.progress = clamped
        syncProgressImmediately()

        guard let p = player else {
            // Player not yet loaded (e.g. prepared track before play); positionSec & progress remain set
            updateNowPlaying()
            return
        }

        isSeekingInProgress = true
        let tol = CMTime(seconds: 0.5, preferredTimescale: 600)
        let cmTime = CMTime(seconds: targetSec, preferredTimescale: 600)
        p.seek(to: cmTime, toleranceBefore: tol, toleranceAfter: tol) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.isSeekingInProgress = false
                if self.isPlaying { self.player?.play() }
                self.updateNowPlaying()
                self.maybePreloadNextTrack()
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.30) { [weak self] in
            guard let self, self.isSeekingInProgress else { return }
            self.isSeekingInProgress = false
            if self.isPlaying { self.player?.play() }
            self.updateNowPlaying()
            self.maybePreloadNextTrack()
        }
        updateNowPlaying()
    }

    public func seekBy(seconds delta: Double) {
        guard durationSec > 0 else { return }
        let nextSec = min(max(positionSec + delta, 0), durationSec)
        seek(to: nextSec / durationSec)
    }

    public func setVolume(_ vol: Float) {
        let clamped = min(max(vol, 0.0), 1.0)
        self.volume = clamped
        UserDefaults.standard.set(clamped, forKey: "playerVolume")
        if pauseFadeTimer == nil {
            self.player?.volume = clamped
            self.secondaryPlayer?.volume = clamped
        }
        AnotherMusicIPCService.shared.broadcastState()
    }

    public func next(autoAdvance: Bool = false) {
        // Auto advance happens when the song already ended, so it must not fade.
        if autoAdvance {
            performNext()
            return
        }
        runTrackSwitchWithFade { [weak self] in self?.performNext() }
    }

    private func performNext() {
        cancelCrossmix()
        cancelPauseFade()
        guard !queue.isEmpty else { return }
        let nextIdx = currentIndex + 1
        if nextIdx < queue.count {
            currentIndex = nextIdx
            play(song: queue[nextIdx])
        } else if repeatMode == .all {
            currentIndex = 0
            play(song: queue[0])
        } else if isAutoplay, let current = currentTrack {
            Task {
                let recommended = await self.fetchRecommendations(seed: current)
                let newTracks = recommended.filter { r in !self.queue.contains(where: { $0.id == r.id }) }
                if !newTracks.isEmpty {
                    self.recordSuggestions(newTracks, seed: current)
                    self.queue.append(contentsOf: newTracks)
                    self.originalQueue.append(contentsOf: newTracks)
                    // Continuation of this switch: the fade already happened.
                    self.next(autoAdvance: true)
                } else {
                    self.player?.pause()
                    self.isPlaying = false
                    self.seek(to: 0.0)
                }
            }
        } else {
            player?.pause()
            isPlaying = false
            seek(to: 0.0)
        }
    }

    public func previous() {
        if positionSec > 3.0 {
            seek(to: 0.0)
            return
        }
        runTrackSwitchWithFade { [weak self] in self?.performPrevious() }
    }

    private func performPrevious() {
        cancelCrossmix()
        cancelPauseFade()
        guard !queue.isEmpty else { return }
        let prevIdx = currentIndex - 1
        if prevIdx >= 0 {
            currentIndex = prevIdx
            play(song: queue[prevIdx])
        } else if repeatMode == .all {
            currentIndex = queue.count - 1
            play(song: queue[currentIndex])
        } else {
            seek(to: 0.0)
        }
    }

    /// Fades the current song out before a manual track switch, so prev/next do not cut
    /// the music abruptly. Reuses the pause fade curve so both feel the same.
    private func runTrackSwitchWithFade(_ action: @escaping () -> Void) {
        let shouldFade = isPlaying && !isTransitioning && pauseFadeTimer == nil
        guard shouldFade else {
            action()
            return
        }
        pendingTrackSwitch = action
        pauseFadeAnchorSec = nil
        pauseFadeStartDate = Date()
        let timer = Timer(timeInterval: 0.016, target: self, selector: #selector(onPauseFadeTick), userInfo: nil, repeats: true)
        RunLoop.main.add(timer, forMode: .common)
        pauseFadeTimer = timer
    }

    private func setupRemoteCommands() {
        let center = MPRemoteCommandCenter.shared()

        center.playCommand.isEnabled = true
        center.playCommand.addTarget { [weak self] _ in
            self?.applyRemoteCommand(.play)
            return .success
        }

        center.pauseCommand.isEnabled = true
        center.pauseCommand.addTarget { [weak self] _ in
            self?.applyRemoteCommand(.pause)
            return .success
        }

        center.togglePlayPauseCommand.isEnabled = true
        center.togglePlayPauseCommand.addTarget { [weak self] _ in
            self?.applyRemoteCommand(.toggle)
            return .success
        }

        center.nextTrackCommand.isEnabled = true
        center.nextTrackCommand.addTarget { [weak self] _ in
            self?.next()
            return .success
        }

        center.previousTrackCommand.isEnabled = true
        center.previousTrackCommand.addTarget { [weak self] _ in
            self?.previous()
            return .success
        }

        center.changePlaybackPositionCommand.isEnabled = true
        center.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let self, let posEvent = event as? MPChangePlaybackPositionCommandEvent else {
                return .commandFailed
            }
            if self.durationSec > 0 {
                self.seek(to: posEvent.positionTime / self.durationSec)
            }
            return .success
        }
    }

    @MainActor
    func applyRemoteCommand(_ intent: RemoteCommandIntent) {
        switch intent {
        case .play:
            resume()
        case .pause:
            // Never a toggle: macOS sends this when AirPods go into their case, and a
            // toggle would resume an app the user already paused.
            pause(withFade: true)
        case .toggle:
            togglePlayPause()
        }
    }

    private func updateNowPlaying() {
        guard let track = currentTrack else {
            MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
            return
        }

        var info: [String: Any] = [
            MPMediaItemPropertyTitle: track.title,
            MPMediaItemPropertyArtist: track.artist,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: positionSec,
            MPMediaItemPropertyPlaybackDuration: durationSec,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0
        ]

        if let album = track.album {
            info[MPMediaItemPropertyAlbumTitle] = album
        }
        if artworkId == track.id, let artwork {
            info[MPMediaItemPropertyArtwork] = artwork
        } else {
            loadArtwork(for: track)
        }

        let center = MPNowPlayingInfoCenter.default()
        center.nowPlayingInfo = info
        center.playbackState = isPlaying ? .playing : .paused
    }

    // Uses the artwork cache so the cover still shows while offline. Exposes it to the system Now Playing (notch apps, Control Center)
    private func loadArtwork(for track: SongItem) {
        guard artworkId != track.id, let thumb = track.thumbnail, let url = URL(string: thumb) else { return }
        artworkId = track.id
        artwork = nil
        artworkTask?.cancel()
        artworkTask = Task {
            if let diskCopy = await ImageCache.shared.cachedImage(for: thumb), !Task.isCancelled {
                let art = MPMediaItemArtwork(boundsSize: diskCopy.size) { _ in diskCopy }
                self.artwork = art
                guard self.currentTrack?.id == track.id else { return }
                var info = MPNowPlayingInfoCenter.default().nowPlayingInfo ?? [:]
                info[MPMediaItemPropertyArtwork] = art
                MPNowPlayingInfoCenter.default().nowPlayingInfo = info
            }
            await ImageCache.shared.fetch(urlString: thumb, url: url)
            guard !Task.isCancelled, let img = ImageCache.shared.image(for: thumb) else { return }
            let art = MPMediaItemArtwork(boundsSize: img.size) { _ in img }
            self.artwork = art
            guard self.currentTrack?.id == track.id else { return }
            var info = MPNowPlayingInfoCenter.default().nowPlayingInfo ?? [:]
            info[MPMediaItemPropertyArtwork] = art
            MPNowPlayingInfoCenter.default().nowPlayingInfo = info
        }
    }
}
