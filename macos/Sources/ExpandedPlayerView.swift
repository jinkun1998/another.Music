import SwiftUI
import AppKit

@MainActor public struct ExpandedPlayerView: View {
    let track: SongItem
    @ObservedObject var player: AudioPlayerService
    @ObservedObject private var progressTracker = PlaybackProgressTracker.shared
    let onClose: () -> Void

    @ObservedObject private var library = LibraryStore.shared
    @AppStorage("defaultPlayerStyle") private var defaultPlayerStyle: String = "Vinyl"
    @AppStorage("lyricsDisplayMode") private var lyricsDisplayModeRaw: String = LyricsDisplayMode.original.rawValue
    @AppStorage("lyricsTargetLanguage") private var lyricsTargetLanguage: String = LyricsLanguageOption.defaultCode
    @AppStorage("lyricsTranslationProvider") private var lyricsTranslationProviderRaw: String = LyricsTranslationProvider.google.rawValue
    @AppStorage("lyricsTranslationCustomUrl") private var lyricsTranslationCustomUrl: String = ""
    @AppStorage("lyricsTranslationCustomModel") private var lyricsTranslationCustomModel: String = ""

    @State private var lyrics: [LyricLine] = []
    @State private var isLoadingLyrics: Bool = false
    @State private var romanizedLyrics: [String?] = []
    @State private var translatedLyrics: [String?] = []
    @State private var isTranslatingLyrics: Bool = false
    @State private var lyricsRefreshToken: Int = 0
    @State private var showingStreamInfo: Bool = false
    @State private var shareCardPayload: SongSharePayload? = nil

    private var useVinyl: Bool { defaultPlayerStyle == "Vinyl" }
    private var lyricsDisplayMode: LyricsDisplayMode {
        LyricsDisplayMode(rawValue: lyricsDisplayModeRaw) ?? .original
    }
    private var translationProvider: LyricsTranslationProvider {
        LyricsTranslationProvider(rawValue: lyricsTranslationProviderRaw) ?? .google
    }
    @State private var swipeMonitor = SwipeDismissMonitor()
    @State private var isSeeking: Bool = false
    @State private var seekProgress: Double = 0.0
    @State private var showQueue: Bool = false
    @State private var dragOffset: CGFloat = 0.0
    @State private var coverAccent: Color = .white

    private var hasActivePopup: Bool {
        showingStreamInfo || shareCardPayload != nil
    }

    private var activeTrack: SongItem {
        player.currentTrack ?? track
    }

    public var body: some View {
        ZStack {
            // Solid hit-testable base: blocks clicks reaching screens underneath
            Color.black.ignoresSafeArea()

            // Android Turntable dim room backdrop with persistent image stack (never flashes black)
            CrossfadingBackdrop(
                currentThumbnail: activeTrack.thumbnail,
                incomingThumbnail: player.isTransitioning ? player.incomingTrack?.thumbnail : nil,
                transitionProgress: progressTracker.uiTransitionProgress
            )

            VStack(spacing: 0) {
                // Top header bar (inset from left traffic lights so macOS window buttons never overlap)
                HStack(spacing: 12) {
                    HStack(spacing: 6) {
                        Image(systemName: "chevron.down")
                            .font(.system(size: 13, weight: .bold))
                        Text("Hide")
                            .font(.system(size: 12, weight: .semibold))
                    }
                    .foregroundColor(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(Color.white.opacity(0.12))
                    .clipShape(Capsule())
                    .overlay(Capsule().stroke(Color.white.opacity(0.16), lineWidth: 1))
                    .contentShape(Capsule())
                    .onTapGesture { onClose() }
                    .keyboardShortcut(.escape, modifiers: [])

                    Spacer()

                    // Queue drawer toggle
                    HStack(spacing: 6) {
                        Image(systemName: "list.bullet")
                            .font(.system(size: 13, weight: .semibold))
                        Text("Queue")
                            .font(.system(size: 12, weight: .semibold))
                    }
                    .foregroundColor(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .background(showQueue ? coverAccent.opacity(0.28) : Color.white.opacity(0.10))
                    .clipShape(Capsule())
                    .overlay(Capsule().stroke(showQueue ? coverAccent.opacity(0.45) : Color.white.opacity(0.15), lineWidth: 1))
                    .contentShape(Capsule())
                    .onTapGesture {
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.82)) {
                            showQueue.toggle()
                        }
                    }

                    // Sleep Timer
                    HStack(spacing: 6) {
                        Image(systemName: player.sleepTimerOption != .off ? "moon.stars.fill" : "moon.stars")
                            .font(.system(size: 13, weight: .semibold))
                        Text(player.sleepTimerOption == .off ? "Timer" : player.sleepTimerOption.rawValue)
                            .font(.system(size: 12, weight: .semibold))
                    }
                    .foregroundColor(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .background(player.sleepTimerOption != .off ? coverAccent.opacity(0.28) : Color.white.opacity(0.10))
                    .clipShape(Capsule())
                    .overlay(Capsule().stroke(player.sleepTimerOption != .off ? coverAccent.opacity(0.45) : Color.white.opacity(0.15), lineWidth: 1))
                    .contentShape(Capsule())
                    .onTapGesture {
                        let all = SleepTimerOption.allCases
                        let idx = all.firstIndex(of: player.sleepTimerOption) ?? 0
                        let next = all[(idx + 1) % all.count]
                        player.setSleepTimer(next)
                    }

                    // Stream Info & Live Audio Analysis
                    HStack(spacing: 6) {
                        Image(systemName: "waveform.path.ecg")
                            .font(.system(size: 13, weight: .semibold))
                        Text("Stream")
                            .font(.system(size: 12, weight: .semibold))
                    }
                    .foregroundColor(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .background(showingStreamInfo ? coverAccent.opacity(0.28) : Color.white.opacity(0.10))
                    .clipShape(Capsule())
                    .overlay(Capsule().stroke(showingStreamInfo ? coverAccent.opacity(0.45) : Color.white.opacity(0.15), lineWidth: 1))
                    .contentShape(Capsule())
                    .onTapGesture {
                        AppHaptics.alignment()
                        showingStreamInfo = true
                    }

                    // Share Song Card
                    HStack(spacing: 6) {
                        Image(systemName: "square.and.arrow.up")
                            .font(.system(size: 13, weight: .semibold))
                        Text("Share")
                            .font(.system(size: 12, weight: .semibold))
                    }
                    .foregroundColor(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .background(Color.white.opacity(0.10))
                    .clipShape(Capsule())
                    .overlay(Capsule().stroke(Color.white.opacity(0.15), lineWidth: 1))
                    .contentShape(Capsule())
                    .onTapGesture {
                        AppHaptics.alignment()
                        let curMs = Int64(progressTracker.positionSec * 1000)
                        let quote = lyrics.last(where: { $0.timeMs <= curMs })?.text
                        shareCardPayload = SongSharePayload(song: activeTrack, lyricQuote: quote)
                    }
                }
                .padding(.horizontal, 24)
                .padding(.top, 24)
                .contentShape(Rectangle())
                .gesture(dismissDragGesture)

                // Main two-column content
                HStack(spacing: 24) {
                    // Left Column: Integrated Vinyl/Cover Player Deck
                    GeometryReader { geo in
                    let deckW = min(geo.size.width, max(320, geo.size.height - 250), 520)
                    VStack(spacing: 14) {
                        Spacer(minLength: 0)

                        // Artwork / Vinyl Deck
                        ZStack {
                            if useVinyl {
                                TurntableCanvas(
                                    thumbnail: activeTrack.thumbnail,
                                    title: activeTrack.title,
                                    isPlaying: player.isPlaying,
                                    progress: progressTracker.progress,
                                    incomingThumbnail: player.isTransitioning ? player.incomingTrack?.thumbnail : nil,
                                    incomingTitle: player.isTransitioning ? player.incomingTrack?.title : nil,
                                    transitionProgress: progressTracker.uiTransitionProgress,
                                    onSeek: { player.seek(to: $0) }
                                )
                                .frame(width: deckW, height: deckW)
                                .transition(.asymmetric(
                                    insertion: .scale(scale: 0.88).combined(with: .opacity),
                                    removal: .scale(scale: 0.88).combined(with: .opacity)
                                ))
                            } else {
                                ZStack {
                                    if let thumb = activeTrack.thumbnail {
                                        CachedAsyncImage(urlString: thumb) { img in
                                            img.resizable().aspectRatio(contentMode: .fill)
                                        } placeholder: {
                                            Color.gray.opacity(0.3)
                                        }
                                        .frame(width: deckW * 0.94, height: deckW * 0.94)
                                        .clipShape(RoundedRectangle(cornerRadius: 24))
                                        .overlay(RoundedRectangle(cornerRadius: 24).stroke(Color.white.opacity(0.15), lineWidth: 1))
                                        .shadow(color: .black.opacity(0.4), radius: 25, y: 12)
                                    }

                                    if player.isTransitioning, let incoming = player.incomingTrack, let thumb = incoming.thumbnail {
                                        CachedAsyncImage(urlString: thumb) { img in
                                            img.resizable().aspectRatio(contentMode: .fill)
                                        } placeholder: {
                                            Color.clear
                                        }
                                        .frame(width: deckW * 0.94, height: deckW * 0.94)
                                        .clipShape(RoundedRectangle(cornerRadius: 24))
                                        .overlay(RoundedRectangle(cornerRadius: 24).stroke(Color.white.opacity(0.15), lineWidth: 1))
                                        .shadow(color: .black.opacity(0.4), radius: 25, y: 12)
                                        .opacity(progressTracker.uiTransitionProgress)
                                    }
                                }
                                .scaleEffect(player.isPlaying ? 1.0 : 0.94)
                                .animation(.easeInOut(duration: 0.4), value: player.isPlaying)
                                .transition(.asymmetric(
                                    insertion: .scale(scale: 0.88).combined(with: .opacity),
                                    removal: .scale(scale: 0.88).combined(with: .opacity)
                                ))
                            }
                        }

                        // Track Title, Artist & Like Button
                        HStack(spacing: 14) {
                            ZStack(alignment: .leading) {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(activeTrack.title)
                                        .font(.system(size: 22, weight: .bold))
                                        .foregroundColor(.white)
                                        .lineLimit(1)
                                    Text(activeTrack.artist)
                                        .font(.system(size: 15, weight: .medium))
                                        .foregroundColor(.white.opacity(0.7))
                                        .lineLimit(1)
                                }
                                .opacity(player.isTransitioning ? (1.0 - progressTracker.uiTransitionProgress) : 1.0)
                                .songContextMenu(for: activeTrack)

                                if let incoming = player.incomingTrack {
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(incoming.title)
                                            .font(.system(size: 22, weight: .bold))
                                            .foregroundColor(.white)
                                            .lineLimit(1)
                                        Text(incoming.artist)
                                            .font(.system(size: 15, weight: .medium))
                                            .foregroundColor(.white.opacity(0.7))
                                            .lineLimit(1)
                                    }
                                    .opacity(progressTracker.uiTransitionProgress)
                                }
                            }

                            Spacer()

                            HStack(spacing: 8) {
                                Button(action: {
                                    AppHaptics.alignment()
                                    withAnimation(.spring(response: 0.35, dampingFraction: 0.82)) {
                                        player.cycleTransitionMode()
                                    }
                                }) {
                                    ZStack {
                                        if player.isTransitioning {
                                            Circle()
                                                .fill(Color.white.opacity(0.24))
                                                .frame(width: 38, height: 38)
                                                .blur(radius: 8)
                                        }

                                        AnimatedTransitionIcon(mode: player.transitionMode, isTransitioning: player.isTransitioning)
                                            .foregroundColor(player.transitionMode != .off ? .white : .white.opacity(0.42))
                                    }
                                    .frame(width: 36, height: 36)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(AppleMusicPressButtonStyle(pressedScale: 0.88))
                                .help("Transition: \(player.transitionMode.rawValue)")

                                let targetTrack = (player.isTransitioning && progressTracker.uiTransitionProgress >= 0.5) ? (player.incomingTrack ?? activeTrack) : activeTrack
                                Image(systemName: library.isLiked(targetTrack) ? "heart.fill" : "heart")
                                    .font(.system(size: 20))
                                    .foregroundColor(library.isLiked(targetTrack) ? .white : .white.opacity(0.7))
                                    .frame(width: 36, height: 36)
                                    .contentShape(Rectangle())
                                    .onTapGesture {
                                        AppHaptics.alignment()
                                        library.toggleLike(targetTrack)
                                    }
                            }
                        }
                        .frame(width: deckW)
                        .padding(.top, 4)

                        // Scrubber Slider
                        AppleMusicScrubber(
                            progress: isSeeking ? seekProgress : progressTracker.progress,
                            positionSec: isSeeking ? (seekProgress * player.durationSec) : progressTracker.positionSec,
                            durationSec: player.durationSec,
                            isSeeking: isSeeking,
                            onSeekStart: { ratio in
                                isSeeking = true
                                seekProgress = ratio
                            },
                            onSeekChange: { ratio in
                                seekProgress = ratio
                            },
                            onSeekEnd: { ratio in
                                isSeeking = false
                                player.seek(to: ratio)
                            }
                        )
                        .frame(width: deckW)
                        .onChange(of: progressTracker.positionSec) { _, _ in
                            if isSeeking { isSeeking = false }
                        }

                        // Transport Controls directly below Turntable
                        HStack(spacing: 20) {
                            AppleMusicTogglePillButton(
                                iconName: "shuffle",
                                isActive: player.isShuffle,
                                accentColor: coverAccent,
                                onToggle: { player.toggleShuffle() }
                            )

                            AppleMusicSkipButton(
                                direction: .previous,
                                onAction: { player.previous() }
                            )

                            AppleMusicPlayPauseButton(
                                isPlaying: player.isPlaying,
                                size: 56,
                                iconSize: 24,
                                onToggle: { player.togglePlayPause() }
                            )

                            AppleMusicSkipButton(
                                direction: .next,
                                onAction: { player.next() }
                            )

                            AppleMusicTogglePillButton(
                                iconName: player.repeatMode == .one ? "repeat.1" : "repeat",
                                isActive: player.repeatMode != .off,
                                accentColor: coverAccent,
                                onToggle: { player.cycleRepeatMode() }
                            )
                        }
                        .frame(width: deckW)

                        // Volume Slider
                        AppleMusicVolumeControl(
                            volume: player.volume,
                            accentColor: coverAccent,
                            onVolumeChange: { newVol in
                                player.setVolume(newVol)
                            }
                        )
                        .padding(.top, 4)
                        .task(id: activeTrack.thumbnail) {
                            guard let thumb = activeTrack.thumbnail, !thumb.isEmpty else {
                                withAnimation(.easeInOut(duration: 0.45)) { coverAccent = .white }
                                return
                            }
                            if let cachedColor = CoverAccentExtractor.cachedAccent(for: thumb) {
                                withAnimation(.easeInOut(duration: 0.45)) { coverAccent = cachedColor }
                                return
                            }
                            var image: NSImage? = ImageCache.shared.image(for: thumb)
                            if image == nil {
                                image = await ImageCache.shared.cachedImage(for: thumb)
                            }
                            if image == nil, let u = URL(string: thumb) {
                                await ImageCache.shared.fetch(urlString: thumb, url: u)
                                image = ImageCache.shared.image(for: thumb)
                            }
                            guard !Task.isCancelled else { return }
                            let extracted = image.map(CoverAccentExtractor.extractAccent(from:)) ?? .white
                            CoverAccentExtractor.storeAccent(extracted, for: thumb)
                            withAnimation(.easeInOut(duration: 0.45)) {
                                coverAccent = extracted
                            }
                        }

                        Spacer(minLength: 0)
                    }
                    .frame(width: geo.size.width, height: geo.size.height)
                    }
                    .frame(maxWidth: .infinity)

                    // Right Column: Synced Lyrics panel OR Queue Drawer
                    ZStack {
                        if showQueue {
                            QueueDrawerView(player: player)
                                .transition(.asymmetric(
                                    insertion: .opacity.combined(with: .move(edge: .trailing)),
                                    removal: .opacity.combined(with: .move(edge: .trailing))
                                ))
                        } else {
                            SyncedLyricsView(
                                lyrics: lyrics,
                                isLoading: isLoadingLyrics,
                                currentTimeMs: Int64(progressTracker.positionSec * 1000),
                                durationMs: Int64(player.durationSec * 1000),
                                onSeek: { player.seek(to: $0) },
                                trackId: activeTrack.id,
                                romanizedLines: romanizedLyrics,
                                translatedLines: translatedLyrics,
                                displayMode: lyricsDisplayMode,
                                targetLanguage: lyricsTargetLanguage,
                                isTranslating: isTranslatingLyrics,
                                onChangeDisplayMode: { mode in
                                    lyricsDisplayModeRaw = mode.rawValue
                                },
                                onChangeTargetLanguage: { code in
                                    lyricsTargetLanguage = code
                                },
                                onRetryFetch: {
                                    LyricsService.shared.clearNoMatchCache(for: activeTrack.id)
                                    lyricsRefreshToken += 1
                                }
                            )
                            .opacity(player.isTransitioning ? max(0.18, 1.0 - progressTracker.uiTransitionProgress) : 1.0)
                            .background(Color.white.opacity(0.04))
                            .clipShape(RoundedRectangle(cornerRadius: 24))
                            .overlay(RoundedRectangle(cornerRadius: 24).stroke(Color.white.opacity(0.08), lineWidth: 1))
                            .transition(.asymmetric(
                                insertion: .opacity,
                                removal: .opacity
                            ))
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .padding(.horizontal, 24)
                .padding(.top, 16)
                .padding(.bottom, 24)
            }
        }
        .offset(y: dragOffset)
        .onAppear {
            PlayerPopupGuard.isPlayerPopupPresented = hasActivePopup
            swipeMonitor.setSuspended(hasActivePopup)
            swipeMonitor.start(onDismiss: onClose)
        }
        .onDisappear {
            PlayerPopupGuard.isPlayerPopupPresented = false
            swipeMonitor.stop()
        }
        .onChange(of: hasActivePopup) { _, active in
            PlayerPopupGuard.isPlayerPopupPresented = active
            swipeMonitor.setSuspended(active)
            if active {
                dragOffset = 0
            }
        }
        .sheet(isPresented: $showingStreamInfo) {
            StreamInfoSheet(player: player)
        }
        .sheet(item: $shareCardPayload) { payload in
            SongShareCardSheet(payload: payload)
        }
        .task(id: "\(activeTrack.id)|\(lyricsRefreshToken)") {
            self.lyrics = []
            self.romanizedLyrics = []
            self.translatedLyrics = []
            self.isLoadingLyrics = true
            let fetched = await LyricsService.shared.fetchLyrics(
                videoId: activeTrack.id,
                title: activeTrack.title,
                artist: activeTrack.artist,
                durationSec: Int(player.durationSec)
            )
            if !Task.isCancelled {
                self.lyrics = fetched
                self.isLoadingLyrics = false
                updateRomanizedLyrics(for: fetched, mode: lyricsDisplayMode)
            }
        }
        .onChange(of: lyricsDisplayModeRaw) { _, _ in
            updateRomanizedLyrics(for: lyrics, mode: lyricsDisplayMode)
        }
        .task(id: "\(activeTrack.id)|\(lyrics.count)|\(lyricsDisplayModeRaw)|\(lyricsTargetLanguage)|\(lyricsTranslationProviderRaw)|\(lyricsTranslationCustomUrl)|\(lyricsTranslationCustomModel)") {
            guard !lyrics.isEmpty, lyricsDisplayMode == .translated || lyricsDisplayMode == .both else {
                isTranslatingLyrics = false
                return
            }
            isTranslatingLyrics = true
            let result = await LyricsTranslationService.shared.translate(
                trackId: activeTrack.id,
                lines: lyrics,
                targetLanguage: lyricsTargetLanguage,
                provider: translationProvider,
                customEndpoint: lyricsTranslationCustomUrl,
                customModel: lyricsTranslationCustomModel
            )
            if !Task.isCancelled {
                self.translatedLyrics = (result ?? []).map { $0.isEmpty ? nil : $0 }
                self.isTranslatingLyrics = false
            }
        }
    }

    private func updateRomanizedLyrics(for lines: [LyricLine], mode: LyricsDisplayMode) {
        guard !lines.isEmpty, mode == .romanized || mode == .both else {
            return
        }
        let hint = LyricsRomanizer.detectSongScript(lines: lines)
        romanizedLyrics = lines.map { LyricsRomanizer.romanize($0.text, scriptHint: hint) }
    }

    private var dismissDragGesture: some Gesture {
        DragGesture(minimumDistance: 12)
            .onChanged { value in
                guard !hasActivePopup else {
                    dragOffset = 0
                    return
                }
                if value.translation.height > 0 && abs(value.translation.height) > abs(value.translation.width) {
                    dragOffset = value.translation.height * 0.75
                }
            }
            .onEnded { value in
                guard !hasActivePopup else {
                    dragOffset = 0
                    return
                }
                if value.translation.height > 55 || value.predictedEndTranslation.height > 120 {
                    dragOffset = 0
                    onClose()
                } else {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.82)) {
                        dragOffset = 0
                    }
                }
            }
    }

    private func formatTime(_ sec: Double) -> String {
        guard sec.isFinite && sec >= 0 else { return "0:00" }
        let total = Int(sec)
        let m = total / 60
        let s = total % 60
        return String(format: "%d:%02d", m, s)
    }
}

/// ponytail: plain NSEvent monitor; NSViewRepresentable background crashed SwiftUI hit-testing during track swaps.
@MainActor
private final class SwipeDismissMonitor {
    private var monitor: Any?
    private var accumulatedDeltaY: CGFloat = 0
    private var isSuspended: Bool = false

    func setSuspended(_ suspended: Bool) {
        isSuspended = suspended
        if suspended {
            accumulatedDeltaY = 0
        }
    }

    func start(onDismiss: @escaping () -> Void) {
        stop()
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.scrollWheel, .keyDown]) { [weak self] event in
            guard let self else { return event }
            guard !self.isSuspended,
                  PlayerPopupGuard.shouldAllowPlayerGesture(for: event.window, requireMainWindow: true) else {
                self.accumulatedDeltaY = 0
                return event
            }
            if event.type == .keyDown && event.keyCode == 53 {
                DispatchQueue.main.async { onDismiss() }
                return nil
            }
            guard event.type == .scrollWheel, let window = event.window else { return event }
            let loc = event.locationInWindow
            guard loc.y > (window.frame.height - 95) || loc.x < (window.frame.width * 0.50) else { return event }
            if event.phase == .began { self.accumulatedDeltaY = 0 }
            let dy = event.hasPreciseScrollingDeltas ? event.scrollingDeltaY : event.deltaY * 10
            if abs(dy) > abs(event.scrollingDeltaX) {
                self.accumulatedDeltaY += abs(dy)
                if self.accumulatedDeltaY > 95 {
                    self.accumulatedDeltaY = 0
                    DispatchQueue.main.async { onDismiss() }
                }
            }
            return event
        }
    }

    func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }
}


@MainActor
private struct CrossfadingBackdrop: View {
    let currentThumbnail: String?
    let incomingThumbnail: String?
    let transitionProgress: Double

    @State private var currentImage: NSImage?
    @State private var incomingImage: NSImage?

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Color.black

                if let img = currentImage {
                    Image(nsImage: img)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(width: geo.size.width, height: geo.size.height)
                        .clipped()
                        .saturation(0.7)
                        .blur(radius: 80)
                        .overlay(Color.black.opacity(0.50))
                }

                if let inImg = incomingImage {
                    Image(nsImage: inImg)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(width: geo.size.width, height: geo.size.height)
                        .clipped()
                        .saturation(0.7)
                        .blur(radius: 80)
                        .overlay(Color.black.opacity(0.50))
                        .opacity(transitionProgress)
                }
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .onAppear {
            loadCurrent(url: currentThumbnail)
            loadIncoming(url: incomingThumbnail)
        }
        .onChange(of: currentThumbnail) { _, newUrl in
            loadCurrent(url: newUrl)
        }
        .onChange(of: incomingThumbnail) { _, newUrl in
            loadIncoming(url: newUrl)
        }
    }

    private func loadCurrent(url: String?) {
        guard let url, !url.isEmpty else { return }
        if let cached = ImageCache.shared.image(for: url) {
            currentImage = cached
            return
        }
        guard let u = URL(string: url) else { return }
        Task {
            if let diskCopy = await ImageCache.shared.cachedImage(for: url), currentThumbnail == url {
                currentImage = diskCopy
            }
            await ImageCache.shared.fetch(urlString: url, url: u)
            if let img = ImageCache.shared.image(for: url), currentThumbnail == url {
                currentImage = img
            }
        }
    }

    private func loadIncoming(url: String?) {
        guard let url, !url.isEmpty else {
            incomingImage = nil
            return
        }
        if let cached = ImageCache.shared.image(for: url) {
            incomingImage = cached
            return
        }
        guard let u = URL(string: url) else { return }
        Task {
            if let diskCopy = await ImageCache.shared.cachedImage(for: url), incomingThumbnail == url {
                incomingImage = diskCopy
            }
            await ImageCache.shared.fetch(urlString: url, url: u)
            if let img = ImageCache.shared.image(for: url), incomingThumbnail == url {
                incomingImage = img
            }
        }
    }
}


private struct AnimatedTransitionIcon: View {
    let mode: TransitionMode
    let isTransitioning: Bool

    @State private var pulse = false

    var body: some View {
        Image(systemName: mode == .automix ? "wand.and.stars" : (mode == .crossfade ? "waveform.badge.magnifyingglass" : "circle.slash"))
            .font(.system(size: 18, weight: .semibold))
            .contentTransition(.symbolEffect(.replace))
            .symbolEffect(.variableColor.iterative, isActive: isTransitioning)
            .symbolEffect(.pulse, isActive: isTransitioning)
            .scaleEffect(isTransitioning ? (pulse ? 1.18 : 0.95) : 1.0)
            .rotationEffect(.degrees(isTransitioning ? (pulse ? -8 : 6) : 0))
            .animation(
                isTransitioning
                    ? .easeInOut(duration: 0.65).repeatForever(autoreverses: true)
                    : .spring(response: 0.35, dampingFraction: 0.8),
                value: pulse
            )
            .onAppear {
                if isTransitioning { pulse = true }
            }
            .onChange(of: isTransitioning) { _, mixing in
                pulse = mixing
            }
    }
}
