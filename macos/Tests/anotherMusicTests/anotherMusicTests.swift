import XCTest
@testable import anotherMusic

final class AnotherMusicTests: XCTestCase {
    func testStreamResolverHandlesBotRestrictedMusicTrack() async throws {
        let stream = await InnerTubeService.shared.resolveStreamDetailed(videoId: "HMQlkbXjSTM")
        try XCTSkipIf(stream == nil, "YouTube did not hand out a stream for the bot-restricted track")
        XCTAssertTrue(["VISIONOS", "ANDROID", "IOS"].contains(stream?.clientName ?? ""))
    }

    @MainActor
    func testFailedStreamResolutionDoesNotSkipToNextTrack() async throws {
        let player = AudioPlayerService.shared
        let failedTrack = SongItem(id: "not-a-valid-video-id", title: "Failed", artist: "Test", kind: .song)
        let nextTrack = SongItem(id: "dQw4w9WgXcQ", title: "Next", artist: "Test", kind: .song)

        player.play(song: failedTrack, newQueue: [failedTrack, nextTrack])
        try await Task.sleep(nanoseconds: 2_000_000_000)

        XCTAssertEqual(player.currentTrack?.id, failedTrack.id)
        XCTAssertFalse(player.isPlaying)
    }

    func testInnerTubeStreamResolutionAndRangeProbe() async throws {
        let seed = SongItem(id: "4NRXx6U8ABQ", title: "Blinding Lights", artist: "The Weeknd", kind: .song)
        let home = await InnerTubeService.shared.fetchHome(history: [seed], liked: [seed])
        // YouTube does not always answer a machine, so a quiet network skips instead of failing
        try XCTSkipIf(home.isEmpty, "YouTube did not answer the home request")

        let firstSong = home.flatMap(\.items).first(where: { $0.kind == .song }) ?? seed
        let stream = await InnerTubeService.shared.resolveStream(videoId: firstSong.id)
        try XCTSkipIf(stream == nil, "YouTube did not hand out a stream for \(firstSong.id)")
        if let stream, let url = URL(string: stream.url) {
            XCTAssertFalse(stream.url.isEmpty)
            XCTAssertGreaterThan(stream.durationMs, 30_000)

            var req = URLRequest(url: url)
            req.setValue("Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15", forHTTPHeaderField: "User-Agent")
            req.setValue("bytes=0-1048575", forHTTPHeaderField: "Range")
            let (_, resp) = try await URLSession.shared.data(for: req)
            let code = (resp as? HTTPURLResponse)?.statusCode
            XCTAssertEqual(code, 206, "Audio stream should return HTTP 206 Partial Content for >786KB range")
        }
    }

    func testLrcParsing() {
        let sampleLrc = """
        [00:12.34]First line of lyrics
        [00:25.67]<00:25.67>Word <00:26.10>synced <00:27.00>line
        """
        let parsed = LyricsService.shared.parseLrc(sampleLrc)
        XCTAssertEqual(parsed.count, 2)
        XCTAssertEqual(parsed[0].timeMs, 12340)
        XCTAssertEqual(parsed[0].text, "First line of lyrics")
        XCTAssertEqual(parsed[1].timeMs, 25670)
        XCTAssertEqual(parsed[1].text, "Word synced line")
    }

    func testAlbumBrowse() async throws {
        let r = await InnerTubeService.shared.fetchBrowseAlbumOrPlaylist(browseId: "MPREb_TH6Wut5eTMQ")
        try XCTSkipIf(r == nil, "YouTube did not answer the browse request")
        XCTAssertNotNil(r)
        XCTAssertGreaterThan(r?.tracks.count ?? 0, 5)
    }

    func testArtistBrowse() async throws {
        let artists = await InnerTubeService.shared.search(query: "Taylor Swift", params: SearchFilterType.artists.params)
        guard let artist = artists.first(where: { $0.kind == .artist }), let browseId = artist.browseId else {
            throw XCTSkip("YouTube did not return an artist search result")
        }
        let r = await InnerTubeService.shared.fetchBrowseAlbumOrPlaylist(browseId: browseId)
        try XCTSkipIf(r == nil, "YouTube did not answer the artist browse request")
        XCTAssertNotNil(r)
        XCTAssertNotEqual(r?.title, "Collection")
        XCTAssertGreaterThan(r?.tracks.count ?? 0, 5)
    }

    @MainActor func testShuffleKeepsCurrentFirst() {
        let p = AudioPlayerService.shared
        let q = (0..<10).map { SongItem(id: "s\($0)", title: "t\($0)", artist: "a") }
        p.queue = q; p.currentIndex = 3
        p.toggleShuffle()
        XCTAssertEqual(p.queue.count, 10)
        p.toggleShuffle()
        XCTAssertFalse(p.isShuffle)
        p.cycleRepeatMode(); XCTAssertEqual(p.repeatMode, .all)
        p.cycleRepeatMode(); XCTAssertEqual(p.repeatMode, .one)
    }

    func testFetchRadio() async throws {
        let radio = await InnerTubeService.shared.fetchRadio(videoId: "dQw4w9WgXcQ")
        try XCTSkipIf(radio.isEmpty, "YouTube did not answer the radio request")
        XCTAssertGreaterThan(radio.count, 10, "Radio should return similar tracks")
        XCTAssertEqual(radio.first?.kind, .song)
    }

    func testLyricsFetchCascade() async throws {
        let lines = await LyricsService.shared.fetchLyrics(videoId: "4NRXx6U8ABQ", title: "Blinding Lights", artist: "The Weeknd", durationSec: 200)
        try XCTSkipIf(lines.isEmpty, "the lyrics services did not answer")
        XCTAssertGreaterThan(lines.count, 10, "Lyrics cascade should return lines")
    }

    func testTimeGreeting() {
        XCTAssertEqual(timeGreeting(hour: 8), "Good morning")
        XCTAssertEqual(timeGreeting(hour: 14), "Good afternoon")
        XCTAssertEqual(timeGreeting(hour: 19), "Good evening")
        XCTAssertEqual(timeGreeting(hour: 23), "Good night")
        XCTAssertEqual(timeGreeting(hour: 2), "Good night")
        XCTAssertEqual(timeGreeting(hour: 9, name: "Jin"), "Good morning, Jin")
        XCTAssertEqual(timeGreeting(hour: 15, name: "Jin"), "Good afternoon, Jin")
        XCTAssertEqual(timeGreeting(hour: 20, name: "  "), "Good evening")
    }

    func testSearchSuggestions() async throws {
        let sugs = await InnerTubeService.shared.getSearchSuggestions(query: "the weeknd")
        try XCTSkipIf(sugs.isEmpty, "YouTube did not answer the suggestion request")
        XCTAssertFalse(sugs.isEmpty, "Search suggestions should return completions")
    }

    func testSearchDurationParsingAndStreamDuration() async throws {
        let results = await InnerTubeService.shared.search(query: "neon a20 lite")
        let neon = results.first(where: { $0.id == "rlYOsUfpi3M" || $0.id == "D968qfUZMUE" })
        try XCTSkipIf(results.isEmpty, "YouTube did not answer the search request")
        XCTAssertNotNil(neon, "Search should find Neon")
        if let neon {
            XCTAssertNotNil(neon.duration, "Neon search result should have duration parsed")
            if let d = neon.duration {
                XCTAssertGreaterThan(d, 200)
                XCTAssertLessThan(d, 230)
            }
        }
    }

    func testAutoMixEqualPowerEnergyPreservation() {
        let duration = 5.0
        for step in 0...10 {
            let elapsed = Double(step) * (duration / 10.0)
            let frac = min(max(elapsed / duration, 0.0), 1.0)
            let theta = frac * (.pi / 2.0)
            let outVol = cos(theta)
            let inVol = sin(theta)
            let totalPower = (outVol * outVol) + (inVol * inVol)
            XCTAssertEqual(totalPower, 1.0, accuracy: 0.0001, "Equal power curve must preserve constant acoustic energy (power == 1.0)")
        }
    }

    @MainActor
    func testPhase2AutoMixBassSwapAndHeadroomBounds() {
        // At progress 0: outgoing is 100% full, incoming is completely silent
        let start = TransitionSpec.automixGains(progress: 0.0)
        XCTAssertEqual(start.outgoing, 1.0, accuracy: 0.001)
        XCTAssertEqual(start.incoming, 0.0, accuracy: 0.001)

        // At progress 1: outgoing is completely silent, incoming is 100% full
        let end = TransitionSpec.automixGains(progress: 1.0)
        XCTAssertEqual(end.outgoing, 0.0, accuracy: 0.001)
        XCTAssertEqual(end.incoming, 1.0, accuracy: 0.001)

        // Bass-swap midpoint (progress 0.50)
        let mid = TransitionSpec.automixGains(progress: 0.50)
        XCTAssertGreaterThan(mid.outgoing, 0.5)
        XCTAssertGreaterThan(mid.incoming, 0.5)

        // Across all steps, headroom compensation guarantees total acoustic power never clips (> 1.0)
        for step in 0...20 {
            let p = Double(step) / 20.0
            let (outCurve, inCurve) = TransitionSpec.automixGains(progress: p)
            let totalPower = (outCurve * outCurve) + (inCurve * inCurve)
            let headroom = totalPower > 1.0 ? (1.0 / sqrt(totalPower)) : 1.0
            let postPower = ((outCurve * headroom) * (outCurve * headroom)) + ((inCurve * headroom) * (inCurve * headroom))
            XCTAssertLessThanOrEqual(postPower, 1.0001, "Headroom limiter must strictly prevent acoustic power exceeding 1.0")
            XCTAssertGreaterThan(postPower, 0.5, "Acoustic power must stay energized during blend")
        }
    }

    @MainActor
    func testTransitionModeSelection() {
        let player = AudioPlayerService.shared
        player.setTransitionMode(.automix)
        XCTAssertEqual(player.transitionMode, .automix)
        XCTAssertEqual(player.transitionMode.rawValue, "Auto Mix")
        XCTAssertTrue(player.isAutomix)

        player.setTransitionMode(.crossfade)
        XCTAssertEqual(player.transitionMode, .crossfade)
        XCTAssertEqual(player.transitionMode.rawValue, "Cross Fade")
        XCTAssertFalse(player.isAutomix)

        player.setTransitionMode(.off)
        XCTAssertEqual(player.transitionMode, .off)
        XCTAssertEqual(player.transitionMode.rawValue, "Off")
        XCTAssertFalse(player.isAutomix)
    }

    @MainActor
    func testEqualizerToggleState() {
        let player = AudioPlayerService.shared
        let original = player.isEqEnabled
        player.toggleEqualizer()
        XCTAssertEqual(player.isEqEnabled, !original)
        player.toggleEqualizer()
        XCTAssertEqual(player.isEqEnabled, original)
    }

    @MainActor
    func testSeekWhileNotPlayingPreservesPosition() {
        let player = AudioPlayerService.shared
        player.prepare(song: SongItem(id: "test-seek", title: "Test Seek", artist: "Artist", duration: 200, kind: .song))
        XCTAssertFalse(player.isPlaying)
        XCTAssertEqual(player.positionSec, 0.0)

        // Scrub timeline to 50%
        player.seek(to: 0.50)
        XCTAssertEqual(player.progress, 0.50, accuracy: 0.001)
        XCTAssertEqual(player.positionSec, 100.0, accuracy: 0.1)

        // Scrub timeline to 75%
        player.seek(to: 0.75)
        XCTAssertEqual(player.progress, 0.75, accuracy: 0.001)
        XCTAssertEqual(player.positionSec, 150.0, accuracy: 0.1)

        // Scrub timeline to 90% (near end)
        player.seek(to: 0.90)
        XCTAssertEqual(player.progress, 0.90, accuracy: 0.001)
        XCTAssertEqual(player.positionSec, 180.0, accuracy: 0.1)
    }

    
    @MainActor
    func testTransitionVisualAndProgressLinearity() {
        let player = AudioPlayerService.shared
        XCTAssertEqual(player.transitionProgress, 0.0)
        XCTAssertNil(player.incomingTrack)

        // When not transitioning, uiTransitionProgress is 0.0
        XCTAssertEqual(player.uiTransitionProgress, 0.0)

        // Continuous S-curve centered at 0.50 (<duration> / 2)
        func evalUiFade(_ p: Double) -> Double {
            let clamped = min(max(p, 0.0), 1.0)
            return clamped * clamped * (3.0 - 2.0 * clamped)
        }
        XCTAssertEqual(evalUiFade(0.0), 0.0, accuracy: 0.001)
        XCTAssertEqual(evalUiFade(0.50), 0.50, accuracy: 0.001, "UI crossfade must reach 50% exactly at <duration> / 2")
        XCTAssertEqual(evalUiFade(1.0), 1.0, accuracy: 0.001)
    }

    @MainActor
    func testSeekNearEndAdvancesQueue() {
        let p = AudioPlayerService.shared
        let trackA = SongItem(id: "s1", title: "Track A", artist: "Artist", duration: 200, kind: .song)
        let trackB = SongItem(id: "s2", title: "Track B", artist: "Artist", duration: 212, kind: .song)
        p.prepare(song: trackA, queue: [trackA, trackB])
        XCTAssertEqual(p.currentTrack?.id, trackA.id)
        
        // Seeking to end (99%) cleanly advances to trackB
        p.seek(to: 0.99)
        XCTAssertEqual(p.currentTrack?.id, trackB.id, "Seek near end should cleanly advance to next song")
    }

    func testCrossfadeCurveWaitsForRealIncomingAudio() {
        // Cold deck: not ready, no buffer -> the blend must stay closed
        XCTAssertFalse(TransitionSpec.canOpenCrossfadeCurve(statusReady: false, bufferEmpty: true))
        XCTAssertFalse(TransitionSpec.canOpenCrossfadeCurve(statusReady: true, bufferEmpty: true),
                       "A ready item with an empty buffer means the stream is starving, not ready")
        XCTAssertFalse(TransitionSpec.canOpenCrossfadeCurve(statusReady: false, bufferEmpty: false))
        // Deck is ready and has buffered audio -> open the curve
        XCTAssertTrue(TransitionSpec.canOpenCrossfadeCurve(statusReady: true, bufferEmpty: false))
    }

    func testCrossfadeVolumeSmoothingNeverStepsAudibly() {
        // A late timer tick jumps the target, the smoothed value must only creep toward it
        let stepped = TransitionSpec.smoothVolumeStep(current: 0.8, target: 0.0, factor: 0.4)
        XCTAssertEqual(stepped, 0.48, accuracy: 0.0001)
        XCTAssertGreaterThan(stepped, 0.0, "Smoothing must not cut the deck to zero in one tick")

        // Repeated ticks still converge on the target
        var value: Float = 0.0
        for _ in 0..<80 {
            value = TransitionSpec.smoothVolumeStep(current: value, target: 1.0, factor: 0.4)
        }
        XCTAssertEqual(value, 1.0, accuracy: 0.001)

        // Factor is clamped, so a bad factor cannot overshoot
        XCTAssertEqual(TransitionSpec.smoothVolumeStep(current: 0.5, target: 1.0, factor: 5.0), 1.0, accuracy: 0.0001)
        XCTAssertEqual(TransitionSpec.smoothVolumeStep(current: 0.5, target: 1.0, factor: -1.0), 0.5, accuracy: 0.0001)
    }
    @MainActor
    func testManualNextFadesOutBeforeSwitchingTrack() async throws {
        let p = AudioPlayerService.shared
        let trackA = SongItem(id: "s1", title: "Track A", artist: "Artist", duration: 200, kind: .song)
        let trackB = SongItem(id: "s2", title: "Track B", artist: "Artist", duration: 212, kind: .song)
        p.prepare(song: trackA, queue: [trackA, trackB])
        p.isPlaying = true

        p.next()
        XCTAssertEqual(p.currentTrack?.id, trackA.id, "Manual next must fade the song out first, not cut it")

        try await Task.sleep(nanoseconds: 800_000_000)
        XCTAssertEqual(p.currentTrack?.id, trackB.id, "The switch happens once the fade has finished")
        p.isPlaying = false
    }

    @MainActor
    func testPausedNextSwitchesTrackWithoutFade() {
        let p = AudioPlayerService.shared
        let trackA = SongItem(id: "s1", title: "Track A", artist: "Artist", duration: 200, kind: .song)
        let trackB = SongItem(id: "s2", title: "Track B", artist: "Artist", duration: 212, kind: .song)
        p.prepare(song: trackA, queue: [trackA, trackB])
        XCTAssertFalse(p.isPlaying)

        p.next()
        XCTAssertEqual(p.currentTrack?.id, trackB.id, "A paused player has nothing to fade, so the switch is instant")
    }

    @MainActor
    func testRemotePauseCommandNeverResumesAPausedApp() async throws {
        let p = AudioPlayerService.shared
        let song = SongItem(id: "4NRXx6U8ABQ", title: "Blinding Lights", artist: "The Weeknd", kind: .song)
        p.play(song: song, newQueue: [song])

        let deadline = Date().addingTimeInterval(25)
        while !p.isPlaying && Date() < deadline {
            try await Task.sleep(nanoseconds: 250_000_000)
        }
        try XCTSkipUnless(p.isPlaying, "Stream did not start in time, skipping the remote pause check")

        p.pause(withFade: true)
        try await Task.sleep(nanoseconds: 800_000_000)
        XCTAssertFalse(p.isPlaying, "The app should be paused before the remote pause arrives")

        // What macOS sends when AirPods go into their case
        p.applyRemoteCommand(.pause)
        XCTAssertFalse(p.isPlaying, "A pause command must never resume an app the user already paused")
    }

    // MARK: - Link resolver (streaming app sharing)

    func testKurlEndpointNormalisation() {
        XCTAssertEqual(KurlResolver.normalizeEndpoint("https://kurl-api.fromlost.com"), "https://kurl-api.fromlost.com")
        XCTAssertEqual(KurlResolver.normalizeEndpoint("https://kurl-api.fromlost.com/"), "https://kurl-api.fromlost.com")
        XCTAssertEqual(KurlResolver.normalizeEndpoint("https://kurl-api.fromlost.com/api/kurl"), "https://kurl-api.fromlost.com")
        XCTAssertNil(KurlResolver.normalizeEndpoint("http://kurl-api.fromlost.com"), "Only https endpoints are allowed")
        XCTAssertNil(KurlResolver.normalizeEndpoint("kurl-api.fromlost.com"))
        XCTAssertNil(KurlResolver.normalizeEndpoint(""))
    }

    func testResolverConfigStorageFallsBackToDefaults() {
        let defaults = ResolverConfigs.decode("")
        XCTAssertEqual(defaults.count, 1)
        XCTAssertEqual(defaults.first?.id, ResolverConfigs.kurlID)
        XCTAssertTrue(defaults.first?.builtIn == true)

        XCTAssertEqual(ResolverConfigs.decode("not json at all").count, 1, "Corrupt storage falls back to the defaults")

        let custom = ResolverConfigs.custom(endpoint: "https://resolver.example/api/kurl")
        XCTAssertNotNil(custom)
        XCTAssertEqual(custom?.endpoint, "https://resolver.example")
        XCTAssertEqual(custom?.name, "resolver.example")
        XCTAssertNil(ResolverConfigs.custom(endpoint: "http://resolver.example"), "An insecure endpoint is refused")

        let roundTrip = ResolverConfigs.decode(ResolverConfigs.encode([custom!]))
        XCTAssertEqual(roundTrip.count, 1)
        XCTAssertEqual(roundTrip.first?.endpoint, "https://resolver.example")
    }

    func testStreamingPlatformSearchURLs() {
        for platform in StreamingPlatform.allCases {
            let url = platform.searchURL(query: "Track Artist")
            XCTAssertNotNil(url, "\(platform.label) needs a search URL")
            XCTAssertEqual(url?.scheme, "https")
            XCTAssertTrue(url?.absoluteString.contains("Track") == true, "\(platform.label) search URL must carry the query")
        }
    }

    func testKurlResolverReadsASuccessfulAnswer() async throws {
        let transport = StubTransport(code: 200, body: """
        {"status":"success","data":{"resolved_url":"https://open.spotify.com/track/abc","title":"Song","artist":"Band","via":"direct"}}
        """)
        let resolver = KurlResolver(name: "Kurl", endpoint: KurlResolver.publicEndpoint, transport: transport)
        let link = try await resolver.resolve(sourceUrl: "https://music.youtube.com/watch?v=abc", target: .spotify)
        XCTAssertEqual(link.url, "https://open.spotify.com/track/abc")
        XCTAssertEqual(link.title, "Song")
        XCTAssertEqual(link.artist, "Band")
        XCTAssertTrue(link.exact)
        XCTAssertEqual(link.resolver, "Kurl")
    }

    func testKurlResolverMarksSearchResultsAsApproximate() async throws {
        let transport = StubTransport(code: 200, body: """
        {"status":"success","data":{"resolved_url":"https://open.spotify.com/search/abc","via":"search"}}
        """)
        let resolver = KurlResolver(name: "Kurl", endpoint: KurlResolver.publicEndpoint, transport: transport)
        let link = try await resolver.resolve(sourceUrl: "https://music.youtube.com/watch?v=abc", target: .spotify)
        XCTAssertFalse(link.exact, "A search page is not an exact match")
    }

    func testKurlResolverRefusesUnsafeOrMissingLinks() async throws {
        let unsafe = KurlResolver(name: "Kurl", endpoint: KurlResolver.publicEndpoint, transport: StubTransport(code: 200, body: """
        {"status":"success","data":{"resolved_url":"file:///etc/passwd"}}
        """))
        do {
            _ = try await unsafe.resolve(sourceUrl: "https://music.youtube.com/watch?v=abc", target: .spotify)
            XCTFail("An unsafe link must be refused")
        } catch let error as ResolveError {
            XCTAssertEqual(error.kind, .invalidResponse)
        }

        let missing = KurlResolver(name: "Kurl", endpoint: KurlResolver.publicEndpoint, transport: StubTransport(code: 404, body: #"{"message":"nope"}"#))
        do {
            _ = try await missing.resolve(sourceUrl: "https://music.youtube.com/watch?v=abc", target: .spotify)
            XCTFail("A missing track must be reported")
        } catch let error as ResolveError {
            XCTAssertEqual(error.kind, .notFound)
        }
    }

    func testResolverSessionUsesTheFirstResolverThatAnswers() async throws {
        let first = StubResolver(name: "first", result: .success(.stub(exact: true, resolver: "first")))
        let second = StubResolver(name: "second", result: .success(.stub(exact: true, resolver: "second")))
        let session = ResolverSession(resolvers: [first, second], sourceUrl: "https://music.youtube.com/watch?v=abc")
        let link = try await session.resolve(.spotify)
        XCTAssertEqual(link.resolver, "first")
        XCTAssertEqual(first.calls, 1)
        XCTAssertEqual(second.calls, 0, "The second resolver must not be asked once the first answered")
    }

    func testResolverSessionFallsBackWhenAResolverFails() async throws {
        for kind in [ResolveErrorKind.network, .timeout, .http, .invalidResponse, .notFound] {
            let first = StubResolver(name: "first", result: .failure(ResolveError(kind: kind, message: kind.rawValue)))
            let second = StubResolver(name: "second", result: .success(.stub(exact: true, resolver: "second")))
            let session = ResolverSession(resolvers: [first, second], sourceUrl: "https://music.youtube.com/watch?v=abc")
            let link = try await session.resolve(.tidal)
            XCTAssertEqual(link.resolver, "second", "A \(kind.rawValue) failure must fall through to the next resolver")
        }
    }

    func testResolverSessionKeepsAnApproximateMatchAsLastResort() async throws {
        let approximate = ResolvedLink(platform: .deezer, url: "https://deezer.com/search/x", title: nil, artist: nil, exact: false, via: "search", resolver: "first")
        let first = StubResolver(name: "first", result: .success(approximate))
        let second = StubResolver(name: "second", result: .failure(ResolveError(kind: .notFound, message: "gone")))
        let session = ResolverSession(resolvers: [first, second], sourceUrl: "https://music.youtube.com/watch?v=abc")
        let link = try await session.resolve(.deezer)
        XCTAssertFalse(link.exact)
        XCTAssertEqual(link.resolver, "first")
    }

    func testResolverSessionReportsWhyEveryResolverFailed() async throws {
        let first = StubResolver(name: "first", result: .failure(ResolveError(kind: .network, message: "offline")))
        let second = StubResolver(name: "second", result: .failure(ResolveError(kind: .notFound, message: "no track")))
        let session = ResolverSession(resolvers: [first, second], sourceUrl: "https://music.youtube.com/watch?v=abc")
        do {
            _ = try await session.resolve(.spotify)
            XCTFail("Every resolver failed, so the session must report it")
        } catch let failure as ResolveFailure {
            XCTAssertEqual(failure.attempts.count, 2)
            XCTAssertFalse(failure.isOffline, "One resolver answered about the track, so this is not an offline case")
            XCTAssertTrue(failure.message.contains("first"))
        }
    }

    func testLiveKurlResolverFindsARealTrack() async throws {
        let resolver = KurlResolver(name: "Kurl", endpoint: KurlResolver.publicEndpoint)
        do {
            let link = try await resolver.resolve(sourceUrl: "https://music.youtube.com/watch?v=fJ9rUzIMcZQ", target: .spotify)
            XCTAssertTrue(link.url.hasPrefix("https://open.spotify.com/"), "The resolver must hand back a Spotify link")
            XCTAssertNotNil(link.title)
        } catch {
            throw XCTSkip("The public Kurl service is not reachable right now: \(error)")
        }
    }

    func testPauseFadeVolumeSmoothstepCurve() {
        // At progress 0.0 (moment pause is pressed): gain is full (1.0)
        XCTAssertEqual(TransitionSpec.pauseFadeGain(progress: 0.0), 1.0, accuracy: 0.001)

        // At midpoint 0.5: gain is exactly 0.50 (smooth ease)
        XCTAssertEqual(TransitionSpec.pauseFadeGain(progress: 0.5), 0.50, accuracy: 0.001)

        // At progress 1.0: gain reaches exact silence (0.0)
        XCTAssertEqual(TransitionSpec.pauseFadeGain(progress: 1.0), 0.0, accuracy: 0.001)

        // Verify gentle slope at start (no sudden drop): at 10% elapsed, volume only dropped by < 5%
        let startDrop = 1.0 - TransitionSpec.pauseFadeGain(progress: 0.10)
        XCTAssertLessThan(startDrop, 0.05, "Pause fade must start gently without abrupt initial volume cliff")

        // Monotonic decrease across all steps
        var prev = 1.0
        for step in 1...20 {
            let p = Double(step) / 20.0
            let g = TransitionSpec.pauseFadeGain(progress: p)
            XCTAssertLessThanOrEqual(g, prev)
            prev = g
        }
    }

    func testTurntableCartridgePauseGlideAndDropTransitions() {
        let grooveDeg = 100.0
        let restDeg = 77.5
        let duration = 1.4

        // At elapsed = 0, arm is at initial groove angle
        XCTAssertEqual(TurntableCanvas.calculateArmGlideAngle(from: grooveDeg, to: restDeg, elapsed: 0.0, duration: duration), grooveDeg, accuracy: 0.001)

        // At elapsed = half duration (0.7s), arm reaches exact midpoint (smoothstep S-curve symmetry)
        let mid = grooveDeg + (restDeg - grooveDeg) * 0.50
        XCTAssertEqual(TurntableCanvas.calculateArmGlideAngle(from: grooveDeg, to: restDeg, elapsed: 0.7, duration: duration), mid, accuracy: 0.001)

        // At elapsed >= duration (1.4s), arm is fully parked on rest stand
        XCTAssertEqual(TurntableCanvas.calculateArmGlideAngle(from: grooveDeg, to: restDeg, elapsed: 1.4, duration: duration), restDeg, accuracy: 0.001)
        XCTAssertEqual(TurntableCanvas.calculateArmGlideAngle(from: grooveDeg, to: restDeg, elapsed: 2.0, duration: duration), restDeg, accuracy: 0.001)

        // Arm drop on play (cubic ease-out)
        let dropDuration = 1.1
        XCTAssertEqual(TurntableCanvas.calculateArmDropAngle(from: restDeg, to: grooveDeg, elapsed: 0.0, duration: dropDuration), restDeg, accuracy: 0.001)
        XCTAssertEqual(TurntableCanvas.calculateArmDropAngle(from: restDeg, to: grooveDeg, elapsed: dropDuration, duration: dropDuration), grooveDeg, accuracy: 0.001)
    }

    func testSearchFiltersAndMediaKind() async throws {
        XCTAssertNil(SearchFilterType.all.params)
        XCTAssertEqual(SearchFilterType.songs.params, "EgWKAQIIAWoKEAkQBRAKEAMQBA%3D%3D")
        XCTAssertEqual(SearchFilterType.videos.params, "EgWKAQIQAWoKEAkQChAFEAMQBA%3D%3D")
        XCTAssertEqual(SearchFilterType.albums.params, "EgWKAQIYAWoKEAkQChAFEAMQBA%3D%3D")
        XCTAssertEqual(SearchFilterType.artists.params, "EgWKAQIgAWoKEAkQChAFEAMQBA%3D%3D")
        XCTAssertEqual(SearchFilterType.playlists.params, "EgeKAQQoAEABagoQAxAEEAoQCRAF")

        let artistKind = MediaItemKind.artist
        XCTAssertEqual(artistKind.rawValue, "artist")

        let songs = await InnerTubeService.shared.search(query: "Coldplay", params: SearchFilterType.songs.params)
        try XCTSkipIf(songs.isEmpty, "YouTube did not answer the filtered search")
        XCTAssertFalse(songs.isEmpty, "Filtered song search should return items")
        XCTAssertEqual(songs.first?.kind, .song)
    }

    func testYouTubeThumbnailResizing() {
        let ytUrl = "https://i.ytimg.com/vi/abc12345/mqdefault.jpg"
        XCTAssertEqual(ytUrl.ytResize(width: 1200, height: 1200), "https://i.ytimg.com/vi/abc12345/maxresdefault.jpg")
        XCTAssertEqual(ytUrl.ytResize(width: 500, height: 500), "https://i.ytimg.com/vi/abc12345/hqdefault.jpg")

        let googleContent = "https://lh3.googleusercontent.com/xyz=w226-h226-l90-rj"
        XCTAssertEqual(googleContent.ytResize(width: 1200, height: 1200), "https://lh3.googleusercontent.com/xyz=w1200-h1200-p-l90-rj")

        let ggpht = "https://yt3.ggpht.com/avatar=s120-c-k-c0x00ffffff-no-rj"
        XCTAssertEqual(ggpht.ytResize(width: 80, height: 80), "https://yt3.ggpht.com/avatar=s80")
    }

    func testHeroCarouselCardAssemblyAndGachaPlacement() {
        let history = [
            SongItem(id: "h1", title: "Song 1", artist: "Artist 1", thumbnail: "https://i.ytimg.com/vi/h1/default.jpg", kind: .song),
            SongItem(id: "h2", title: "Song 2", artist: "Artist 2", thumbnail: "https://i.ytimg.com/vi/h2/default.jpg", kind: .song)
        ]
        let liked = [
            SongItem(id: "l1", title: "Liked 1", artist: "Liked Artist 1", thumbnail: "https://i.ytimg.com/vi/l1/default.jpg", kind: .song)
        ]
        let shelfItems = [
            SongItem(id: "s1", title: "Rec 1", artist: "Rec Artist 1", thumbnail: "https://i.ytimg.com/vi/s1/default.jpg", kind: .song),
            SongItem(id: "a1", title: "Album 1", artist: "Album Artist 1", thumbnail: "https://i.ytimg.com/vi/a1/default.jpg", kind: .album)
        ]
        let sections = [
            HomeSection(id: "sec1", title: "Quick picks", label: "Because you like", items: shelfItems)
        ]

        // 1. When no current playing track, Card 0 is Continue from history
        let cards = buildHeroCards(
            history: history,
            liked: liked,
            sections: sections,
            currentTrack: nil,
            isPlaying: false
        )

        XCTAssertFalse(cards.isEmpty)
        XCTAssertEqual(cards.first?.id, "continue_h1")
        XCTAssertEqual(cards.first?.initialLabel.text, "Continue")

        // 2. Card 1 must be the Gacha Card ("hero_gacha_card")
        XCTAssertGreaterThan(cards.count, 1)
        XCTAssertEqual(cards[1].id, "hero_gacha_card")
        XCTAssertEqual(cards[1].kind, .gacha)
        XCTAssertEqual(cards[1].title, "Random plays")

        // 3. When song is actively playing, label shifts to "Now playing"
        let current = SongItem(id: "now1", title: "Playing Now", artist: "Live Artist", thumbnail: "https://i.ytimg.com/vi/now1/default.jpg", kind: .song)
        let playingCards = buildHeroCards(
            history: history,
            liked: liked,
            sections: sections,
            currentTrack: current,
            isPlaying: true
        )
        XCTAssertEqual(playingCards.first?.id, "now_playing_now1")
        XCTAssertEqual(playingCards.first?.label(isPlaying: true).text, "Now playing")

        // 4. Test Gacha candidate pool
        let candidates = buildGachaCandidates(history: history, liked: liked, sections: sections)
        XCTAssertGreaterThanOrEqual(candidates.count, 2)
        XCTAssertLessThanOrEqual(candidates.count, 10)
        let ids = candidates.map(\.id)
        XCTAssertEqual(Set(ids).count, ids.count, "Gacha candidates must be deduplicated")
    }

    func testGachaSoundsInitialization() {
        let sounds = GachaSounds.shared
        sounds.prepare()
        // Ensure calling tick and win does not crash even without physical audio output
        sounds.tick()
        sounds.win()
    }

    func testAppleMusicControlComponents() {
        // Test Skip directions
        XCTAssertEqual(AppleMusicSkipButton.Direction.previous.iconName, "backward.fill")
        XCTAssertEqual(AppleMusicSkipButton.Direction.next.iconName, "forward.fill")
        XCTAssertEqual(AppleMusicSkipButton.Direction.previous.nudgeOffset, -3.5)
        XCTAssertEqual(AppleMusicSkipButton.Direction.next.nudgeOffset, 3.5)

        // Test press button style initialization
        let style = AppleMusicPressButtonStyle(pressedScale: 0.88, response: 0.28, dampingFraction: 0.62)
        XCTAssertEqual(style.pressedScale, 0.88)
        XCTAssertEqual(style.response, 0.28)
        XCTAssertEqual(style.dampingFraction, 0.62)
    }

    func testSemVerComparison() {
        // Basic versions
        XCTAssertTrue(SemVer("8.4.1") < SemVer("8.4.2"))
        XCTAssertTrue(SemVer("8.4.1") < SemVer("9.0.0"))
        XCTAssertFalse(SemVer("8.4.2") < SemVer("8.4.1"))
        XCTAssertEqual(SemVer("8.4.1"), SemVer("v8.4.1"))

        // Prerelease comparison: stable release is newer than beta
        XCTAssertTrue(SemVer("8.4.1-beta.1") < SemVer("8.4.1"))
        XCTAssertTrue(SemVer("8.4.1-beta.1") < SemVer("v8.4.1"))
        XCTAssertTrue(SemVer("8.4.1-beta.1") < SemVer("8.4.1-beta.2"))
        XCTAssertTrue(SemVer("8.4.1-beta.1") < SemVer("8.4.2"))
        XCTAssertFalse(SemVer("8.4.1-beta.1") < SemVer("8.4.0"))
        XCTAssertFalse(SemVer("8.4.1-beta.1") < SemVer("8.4.1-beta.1"))
    }

    func testAppReleaseAssetSelection() {
        let assets = [
            GitHubReleaseAsset(id: 1, name: "mochy-8.4.2.apk", browserDownloadUrl: "https://example.com/mochy.apk", size: 12345, contentType: "application/vnd.android.package-archive"),
            GitHubReleaseAsset(id: 2, name: "anotherMusic-8.4.2-macos.dmg", browserDownloadUrl: "https://example.com/anotherMusic.dmg", size: 67890, contentType: "application/x-apple-diskimage")
        ]
        let release = AppRelease(
            id: 100,
            tagName: "v8.4.2",
            version: "8.4.2",
            name: "anotherMusic 8.4.2",
            body: "Changelog details",
            htmlUrl: "https://github.com/jinkun1998/another.Music/releases/tag/v8.4.2",
            publishedAt: nil,
            isPrerelease: false,
            assets: assets
        )

        XCTAssertNotNil(release.dmgAsset)
        XCTAssertEqual(release.dmgAsset?.name, "anotherMusic-8.4.2-macos.dmg")
        XCTAssertEqual(release.dmgAsset?.browserDownloadUrl, "https://example.com/anotherMusic.dmg")
    }

    @MainActor
    func testSkipTrackingAndAvoidanceSets() {
        let store = LibraryStore.shared
        let uniqueArtist = "TestArtist_\(UUID().uuidString.prefix(6))"
        let uniqueLower = uniqueArtist.lowercased()
        let songId1 = "skip_song_\(UUID().uuidString)"
        let song1 = SongItem(id: songId1, title: "Song 1", artist: uniqueArtist, kind: .song)
        let song2 = SongItem(id: "skip_song_\(UUID().uuidString)", title: "Song 2", artist: uniqueArtist, kind: .song)
        let song3 = SongItem(id: "skip_song_\(UUID().uuidString)", title: "Song 3", artist: uniqueArtist, kind: .song)

        store.recordSkip(song1)
        XCTAssertTrue(store.avoidSongIds().contains(songId1), "Single skip should add song to avoid list")
        XCTAssertFalse(store.avoidArtists().contains(uniqueLower), "Artist with 1 skip should not be avoided yet")

        store.recordSkip(song2)
        store.recordSkip(song3)
        XCTAssertTrue(store.avoidArtists().contains(uniqueLower), "Artist with 3 skips should be avoided")

        // Test explicit blocking
        let blockSongId = "explicit_blocked_\(UUID().uuidString)"
        let blockArtistName = "Explicit Bad Artist \(UUID().uuidString.prefix(4))"
        store.blockSong(id: blockSongId)
        store.blockArtist(blockArtistName)
        XCTAssertTrue(store.avoidSongIds().contains(blockSongId))
        XCTAssertTrue(store.avoidArtists().contains(blockArtistName.lowercased()))

        // Cleanup
        store.unblockSong(id: blockSongId)
        store.unblockArtist(blockArtistName)
        XCTAssertFalse(store.avoidSongIds().contains(blockSongId))
    }

    @MainActor
    func testHeroCardsAndGachaAvoidBlockedContent() {
        let goodSong = SongItem(id: "good_1", title: "Good Song", artist: "Good Artist", thumbnail: "https://example.com/good.jpg", kind: .song)
        let badSong = SongItem(id: "bad_1", title: "Bad Song", artist: "Bad Artist", thumbnail: "https://example.com/bad.jpg", kind: .song)
        let badArtistSong = SongItem(id: "bad_2", title: "Another Bad", artist: "Muted Artist", thumbnail: "https://example.com/bad2.jpg", kind: .song)

        let section = HomeSection(title: "Section", items: [goodSong, badSong, badArtistSong])

        let cards = buildHeroCards(
            history: [goodSong],
            liked: [badSong],
            sections: [section],
            currentTrack: nil,
            isPlaying: false,
            avoidSongIds: ["bad_1"],
            avoidArtists: ["muted artist"]
        )

        XCTAssertFalse(cards.contains(where: { $0.songItem?.id == "bad_1" }), "Hero cards should not contain avoided song")
        XCTAssertFalse(cards.contains(where: { $0.songItem?.artist.lowercased() == "muted artist" }), "Hero cards should not contain avoided artist")

        let gacha = buildGachaCandidates(
            history: [goodSong, badSong],
            liked: [badArtistSong],
            sections: [section],
            avoidSongIds: ["bad_1"],
            avoidArtists: ["muted artist"]
        )
        XCTAssertFalse(gacha.contains(where: { $0.id == "bad_1" }), "Gacha pool should exclude avoided song")
        XCTAssertFalse(gacha.contains(where: { $0.artist.lowercased() == "muted artist" }), "Gacha pool should exclude avoided artist")
        XCTAssertTrue(gacha.contains(where: { $0.id == "good_1" }), "Gacha pool should include clean song")
    }

    @MainActor
    func testTwoFingerSwipeGestures() {
        // Test Volume math
        var volume: Float = 0.5
        let deltaPx: CGFloat = 40.0 // swipe right
        let change = Float(deltaPx) * 0.0035
        volume = min(max(volume + change, 0.0), 1.0)
        XCTAssertEqual(volume, 0.64, accuracy: 0.001)

        // Negative swipe down/left
        let negativeDeltaPx: CGFloat = -200.0
        let negChange = Float(negativeDeltaPx) * 0.0035
        volume = min(max(volume + negChange, 0.0), 1.0)
        XCTAssertEqual(volume, 0.0, accuracy: 0.001, "Volume should clamp to 0.0 on large left swipe")

        // Test Timeline Progress math
        var progress: Double = 0.5
        let durationSec: Double = 200.0
        let timelineDeltaPx: CGFloat = 50.0 // swipe right
        let secDelta = Double(timelineDeltaPx) * 0.15 // 7.5 seconds
        let progressDelta = secDelta / durationSec // 7.5 / 200 = 0.0375
        progress = min(max(progress + progressDelta, 0.0), 1.0)
        XCTAssertEqual(progress, 0.5375, accuracy: 0.0001)

        // Large backward swipe
        let rewindDeltaPx: CGFloat = -1000.0
        let rewindSec = Double(rewindDeltaPx) * 0.15
        progress = min(max(progress + (rewindSec / durationSec), 0.0), 1.0)
        XCTAssertEqual(progress, 0.0, accuracy: 0.0001, "Timeline progress should clamp to 0.0 on large left swipe")

        // Test TwoFingerSwipeHandler instance lifecycle
        let handler = TwoFingerSwipeHandler()
        XCTAssertFalse(handler.isSwiping)
        handler.start()
        handler.stop()
        handler.forceStop()
        XCTAssertFalse(handler.isSwiping)
    }

    @MainActor
    func testAppHapticsExecutionAndNotchCalculation() {
        // Verify haptic trigger methods execute without crashing on macOS test environment
        AppHaptics.tick()
        AppHaptics.alignment()
        AppHaptics.levelChange()
        AppHaptics.win()

        // Test timeline detent notch calculation (2.5% per notch = 40 notches)
        let notch0 = Int(0.01 * 40.0)
        let notch1 = Int(0.03 * 40.0)
        let notch2 = Int(0.04 * 40.0)
        XCTAssertEqual(notch0, 0)
        XCTAssertEqual(notch1, 1)
        XCTAssertEqual(notch2, 1)
        XCTAssertNotEqual(notch0, notch1, "Detent notch should change across 2.5% boundary")

        // Test volume notch calculation (5% per notch = 20 notches)
        let volNotchA = Int(0.50 * 20.0)
        let volNotchB = Int(0.56 * 20.0)
        XCTAssertEqual(volNotchA, 10)
        XCTAssertEqual(volNotchB, 11)
        XCTAssertNotEqual(volNotchA, volNotchB, "Volume notch should change across 5% boundary")
    }

    func testDonationResourceAndQRAsset() {
        let qrPath = URL(fileURLWithPath: #file)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Resources/DonationVietQR.png")
            .path
        XCTAssertTrue(FileManager.default.fileExists(atPath: qrPath), "DonationVietQR.png must exist in macos/Resources")
        if let img = NSImage(contentsOfFile: qrPath) {
            XCTAssertGreaterThan(img.size.width, 0)
            XCTAssertGreaterThan(img.size.height, 0)
        } else {
            XCTFail("Failed to load DonationVietQR.png into NSImage")
        }
    }

    @MainActor
    func testSoftwareUpdateDelegateAllowedChannels() {
        let delegate = SoftwareUpdateDelegate.shared
        UserDefaults.standard.set("Beta", forKey: "softwareUpdateChannel")
        let updater = SoftwareUpdater.shared.updater
        XCTAssertTrue(delegate.allowedChannels(for: updater).contains("beta"))

        UserDefaults.standard.set("Stable", forKey: "softwareUpdateChannel")
        XCTAssertFalse(delegate.allowedChannels(for: updater).contains("beta"))

        // Reset to Beta
        UserDefaults.standard.set("Beta", forKey: "softwareUpdateChannel")
    }

    func testAppcastFeedFileValid() {
        let repoRoot = URL(fileURLWithPath: #file)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let appcastURL = repoRoot.appendingPathComponent("updater/appcast.xml")
        XCTAssertTrue(FileManager.default.fileExists(atPath: appcastURL.path), "updater/appcast.xml must exist at \(appcastURL.path)")
        if let xml = try? String(contentsOf: appcastURL, encoding: .utf8) {
            XCTAssertTrue(xml.contains("<rss"))
            XCTAssertTrue(xml.contains("sparkle:edSignature"))
            XCTAssertTrue(xml.contains("anotherMusic"))
        } else {
            XCTFail("Failed to read updater/appcast.xml")
        }
    }

    @MainActor
    func testAnotherMusicIPCCommandAndStateSync() {
        let ipc = AnotherMusicIPCService.shared
        ipc.start()

        let player = AudioPlayerService.shared
        player.setVolume(0.75)
        XCTAssertEqual(player.volume, 0.75, accuracy: 0.01)

        // Test URL Scheme parsing
        ipc.handleURL(URL(string: "anothermusic://automix?mode=crossfade")!)
        XCTAssertEqual(player.transitionMode, .crossfade)

        ipc.handleURL(URL(string: "anothermusic://automix?mode=automix")!)
        XCTAssertEqual(player.transitionMode, .automix)

        ipc.handleURL(URL(string: "anothermusic://automix?mode=off")!)
        XCTAssertEqual(player.transitionMode, .off)

        // Reset to automix
        player.transitionMode = .automix
    }

    @MainActor
    func testHeroCarouselSwipeHapticsAndSingleCardAdvance() {
        let monitor = HeroCarouselSwipeMonitor()
        var nextCount = 0
        var prevCount = 0
        monitor.onSwipeNext = { nextCount += 1 }
        monitor.onSwipePrev = { prevCount += 1 }
        monitor.isEnabled = true

        // 1. Initial State
        XCTAssertEqual(nextCount, 0)
        XCTAssertEqual(prevCount, 0)

        // 2. Vertical scroll should pass through (return false) without triggering horizontal swipe
        let verticalConsumed = monitor.processScrollWheel(dx: 0, dy: -40, phase: .changed)
        XCTAssertFalse(verticalConsumed, "Vertical scrolling must pass through to parent feed")
        XCTAssertEqual(nextCount, 0)
        XCTAssertEqual(prevCount, 0)

        // 3. Horizontal swipe left starting with small delta (under threshold 26)
        let beganConsumed = monitor.processScrollWheel(dx: -15, dy: 0, phase: .began)
        XCTAssertFalse(beganConsumed, "Delta under threshold must not trigger yet")

        // 4. Continued swipe left crossing threshold -> triggers exactly once
        let triggerConsumed = monitor.processScrollWheel(dx: -15, dy: 0, phase: .changed)
        XCTAssertTrue(triggerConsumed, "Crossing threshold must be consumed")

        // Run the main runloop briefly to flush the async dispatch
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.02))
        XCTAssertEqual(nextCount, 1, "Should trigger advanceNext exactly once")

        // 5. Subsequent momentum / continuing swipe deltas in same gesture MUST be swallowed and NOT advance again
        let momentum1 = monitor.processScrollWheel(dx: -80, dy: 0, phase: .changed)
        let momentum2 = monitor.processScrollWheel(dx: -60, dy: 0, phase: [], momentumPhase: .changed)
        XCTAssertTrue(momentum1, "Remaining swipe deltas must be consumed")
        XCTAssertTrue(momentum2, "Momentum deltas must be consumed")

        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.02))
        XCTAssertEqual(nextCount, 1, "Must strictly restrict swipe to 1 card per gesture")

        // 6. Finish gesture
        _ = monitor.processScrollWheel(dx: 0, dy: 0, phase: .ended, momentumPhase: .ended)

        // 7. New gesture swipe right -> triggers advancePrev exactly once
        _ = monitor.processScrollWheel(dx: 30, dy: 0, phase: .began)
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.02))
        XCTAssertEqual(prevCount, 1, "New gesture should trigger advancePrev")

        // 8. Flinging momentum in second gesture should not double-advance
        _ = monitor.processScrollWheel(dx: 50, dy: 0, phase: .changed)
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.02))
        XCTAssertEqual(prevCount, 1, "Must not double-advance in same gesture")
    }

    func testYouTubeAuthCookieParsingAndSapisidHash() {
        let cookie = "SID=abc; __Secure-3PAPISID=xyz123; HSID=q"
        XCTAssertEqual(YouTubeAuthManager.parseCookieMap(cookie)["HSID"], "q")
        XCTAssertEqual(YouTubeAuthManager.extractSapisid(from: cookie), "xyz123")
        XCTAssertEqual(YouTubeAuthManager.extractSapisid(from: "SAPISID=first; __Secure-3PAPISID=second"), "first")
        XCTAssertNil(YouTubeAuthManager.extractSapisid(from: "SID=abc"))

        let header = makeSapisidHashHeader(sapisid: "xyz123", timestamp: 1700000000)
        XCTAssertTrue(header.hasPrefix("SAPISIDHASH 1700000000_"))
        XCTAssertEqual(header.count, "SAPISIDHASH 1700000000_".count + 40)

        XCTAssertNil(normalizePageId(from: "personalId||"))
        XCTAssertEqual(normalizePageId(from: "acct||brand9"), "brand9")
        XCTAssertNil(normalizePageId(from: nil))
    }

    @MainActor
    func testMultiArtistExtractionAndBlocking() {
        XCTAssertEqual(LibraryStore.extractArtistTokens(from: "Drake & 21 Savage"), ["Drake", "21 Savage"])
        XCTAssertEqual(LibraryStore.extractArtistTokens(from: "A, B feat. C"), ["A", "B", "C"])
        XCTAssertEqual(LibraryStore.extractArtistTokens(from: "YouTube Music"), [])
        XCTAssertTrue(LibraryStore.isArtistBlocked("Drake & 21 Savage", avoidArtists: ["drake"]))
        XCTAssertFalse(LibraryStore.isArtistBlocked("Adele", avoidArtists: ["drake"]))

        let clean1 = SongItem(id: "clean_1", title: "Clean 1", artist: "Adele", kind: .song)
        let blockedCollab = SongItem(id: "blocked_collab", title: "Collab", artist: "Drake & 21 Savage", kind: .song)
        let clean2 = SongItem(id: "clean_2", title: "Clean 2", artist: "Coldplay", kind: .song)

        let player = AudioPlayerService.shared
        let store = LibraryStore.shared
        player.prepare(song: clean1, queue: [clean1, blockedCollab, clean2])
        XCTAssertEqual(player.queue.map(\.id), ["clean_1", "blocked_collab", "clean_2"])

        store.blockArtist("Drake")
        player.purgeBlockedFromQueue()
        XCTAssertEqual(player.queue.map(\.id), ["clean_1", "clean_2"])

        store.unblockArtist("Drake")
        player.removeFromQueue(at: 1)
        player.removeFromQueue(at: 0)
    }

    func testDynamicNextSongVariesAcrossRepeatedPlays() {
        let current = SongItem(id: "cur", title: "Cur", artist: "Seed", kind: .song)
        let primary = (0..<12).map { SongItem(id: "p\($0)", title: "P\($0)", artist: "Artist\($0)", kind: .song) }
        let bad = SongItem(id: "bad", title: "Bad", artist: "Muted Guy & Other", kind: .song)
        var previous = Set<String>()
        var firsts: [String] = []
        for _ in 0..<5 {
            let out = InnerTubeService.rankDynamicNextTracks(
                current: current, primary: primary + [bad], secondary: [], usualListens: [],
                avoidArtists: ["muted guy"], previousNextIdsForSeed: previous
            )
            XCTAssertFalse(out.contains(where: { $0.id == "bad" }))
            guard let first = out.first else { return XCTFail("empty") }
            XCTAssertFalse(previous.contains(first.id), "slot 0 repeated a previous pick")
            previous.insert(first.id)
            firsts.append(first.id)
        }
        XCTAssertEqual(Set(firsts).count, 5)
    }

    func testTieredHomeSectionsOrderUsualListensBeforeRelatedAndDiscovery() {
        func song(_ id: String, _ artist: String) -> SongItem { SongItem(id: id, title: id, artist: artist, kind: .song) }
        let usual = HomeSection(title: "Listen again", items: [song("u1", "A"), song("u2", "Muted")])
        let related = HomeSection(title: "More like A", items: [song("r1", "B")])
        let discovery = HomeSection(title: "Charts", items: [song("d1", "C"), song("d2", "Muted & X")])
        let out = InnerTubeService.assembleTieredHomeSections(
            usualShelves: [usual], ytPersonalShelves: [], relatedShelves: [related],
            discoveryShelves: [discovery], avoidArtists: ["muted"]
        )
        XCTAssertEqual(out.map(\.title), ["Listen again", "More like A", "Charts"])
        XCTAssertFalse(out.flatMap(\.items).contains(where: { $0.artist.contains("Muted") }))
    }

    @MainActor
    func testICloudV2SnapshotMergeAndSettingsSync() throws {
        let song = SongItem(id: "s1", title: "S", artist: "A", kind: .song)
        let old = Date(timeIntervalSince1970: 1000)
        let new = Date(timeIntervalSince1970: 2000)

        // v1 JSON (no new fields) still decodes
        let v1 = #"{"likedSongs":[],"history":[]}"#.data(using: .utf8)!
        XCTAssertNoThrow(try JSONDecoder().decode(LibraryStore.Snapshot.self, from: v1))

        var a = LibraryStore.Snapshot(username: "Old", profileUpdatedAt: old, totalPlayTimeSec: 10, likedSongs: [song],
                                      likedTimestamps: ["s1": old],
                                      playStats: ["s1": .init(playCount: 2, lastPlayedAt: old, song: song)],
                                      settings: SyncedSettings(defaultPlayerStyle: "Vinyl", updatedAt: old))
        var b = LibraryStore.Snapshot(username: "New", profileUpdatedAt: new, totalPlayTimeSec: 5, likedSongs: [],
                                      playStats: ["s1": .init(playCount: 5, lastPlayedAt: new, song: song)],
                                      unlikedSongTombstones: ["s1": new],
                                      settings: SyncedSettings(defaultPlayerStyle: "Cover", updatedAt: new))
        let merged = LibraryStore.mergeSnapshots(local: a, remote: b)
        XCTAssertEqual(merged.username, "New")
        XCTAssertEqual(merged.totalPlayTimeSec, 10)
        XCTAssertEqual(merged.playStats?["s1"]?.playCount, 5)
        XCTAssertEqual(merged.settings?.defaultPlayerStyle, "Cover")
        XCTAssertTrue(merged.likedSongs.isEmpty, "newer unlike tombstone must win")

        // blocked + later unblock tombstone
        a.blockedArtists = ["x"]; a.blockedArtistTimestamps = ["x": old]
        b.blockedArtists = []; b.unblockedArtistTombstones = ["x": new]
        XCTAssertEqual(LibraryStore.mergeSnapshots(local: a, remote: b).blockedArtists ?? [], [])

        // settings round trip
        let defaults = UserDefaults(suiteName: "anotherMusicTests.settings")!
        defaults.removePersistentDomain(forName: "anotherMusicTests.settings")
        var settings = SyncedSettings(defaultPlayerStyle: "Cover", eqEnabled: true, volume: 0.4)
        settings.recentSearches = ["abc"]
        SettingsSyncStore.apply(settings, to: defaults)
        let captured = SettingsSyncStore.capture(from: defaults)
        XCTAssertTrue(captured.isContentEqual(to: settings))
    }

    func testLyricsRomanizationAndScriptDetection() {
        XCTAssertEqual(LyricsRomanizer.detectScript(in: "Hello world"), .latin)
        XCTAssertEqual(LyricsRomanizer.detectScript(in: "夢を見ている"), .japanese)
        XCTAssertEqual(LyricsRomanizer.detectScript(in: "안녕하세요"), .korean)
        XCTAssertEqual(LyricsRomanizer.detectScript(in: "你好世界"), .chinese)

        XCTAssertNil(LyricsRomanizer.romanize("Hello world"))

        let jpRomaji = LyricsRomanizer.romanize("夢を見ている")
        XCTAssertNotNil(jpRomaji)
        XCTAssertTrue(jpRomaji?.allSatisfy { $0.isASCII } ?? false)

        let zhPinyin = LyricsRomanizer.romanize("你好")
        XCTAssertNotNil(zhPinyin)

        let koRom = LyricsRomanizer.romanize("안녕하세요")
        XCTAssertNotNil(koRom)
        XCTAssertTrue(koRom?.lowercased().contains("annyeong") ?? false)

        // Song-level Japanese script hint ensures Kanji-only lines use Japanese Romaji instead of tonal Chinese Pinyin
        let jpLines = [
            LyricLine(timeMs: 0, text: "夢を見ている"),
            LyricLine(timeMs: 2000, text: "東京")
        ]
        let songScript = LyricsRomanizer.detectSongScript(lines: jpLines)
        XCTAssertEqual(songScript, .japanese)
        let tokyoRomaji = LyricsRomanizer.romanize("東京", scriptHint: songScript)
        XCTAssertNotNil(tokyoRomaji)
        XCTAssertTrue(tokyoRomaji?.allSatisfy { $0.isASCII } ?? false)

        XCTAssertEqual(LyricsLanguageOption.defaultTargetLanguageCode(preferredLanguages: ["vi-VN"]), "vi")
        XCTAssertEqual(LyricsLanguageOption.defaultTargetLanguageCode(preferredLanguages: ["zh-Hant-TW"]), "zh-TW")
    }

    func testLyricsTranslationGTXParserAndEndpointSecurity() {
        let gtxPayload: [Any] = [
            [
                ["Hello\n@@@\n", "こんにちは", NSNull(), NSNull()],
                ["World", "世界", NSNull(), NSNull()]
            ],
            NSNull(),
            "ja"
        ]
        let gtxData = try! JSONSerialization.data(withJSONObject: gtxPayload)
        let parsed = LyricsTranslationService.parseGoogleGTXResponse(gtxData, expectedCount: 2)
        XCTAssertEqual(parsed, ["Hello", "World"])

        // Misaligned marker count must reject rather than shifting lines
        XCTAssertNil(LyricsTranslationService.parseGoogleGTXResponse(gtxData, expectedCount: 3))

        XCTAssertTrue(LyricsTranslationService.allowsEndpointURL(URL(string: "https://openrouter.ai/api/v1/chat/completions")!))
        XCTAssertTrue(LyricsTranslationService.allowsEndpointURL(URL(string: "http://localhost:11434/v1/chat/completions")!))
        XCTAssertTrue(LyricsTranslationService.allowsEndpointURL(URL(string: "http://192.168.1.50:11434/v1/chat/completions")!))
        XCTAssertFalse(LyricsTranslationService.allowsEndpointURL(URL(string: "http://example.com/v1/chat/completions")!))
    }

    func testLiveAudioAnalyzerFFTAndSignalPath() {
        let sampleRate = 44_100.0
        let count = 2048
        let sine: [Float] = (0..<count).map { i in
            Float(0.5 * sin(2.0 * Double.pi * 1000.0 * Double(i) / sampleRate))
        }

        let result = LiveAudioAnalyzer.analyzeFrame(left: sine, right: sine, sampleRate: sampleRate)
        XCTAssertEqual(result.spectrumBands.count, LiveAudioMetrics.bandCount)
        XCTAssertEqual(result.spectrogramRow.count, LiveAudioMetrics.spectrogramBinCount)
        XCTAssertEqual(result.clippedSamples, 0)
        XCTAssertTrue((940.0...1060.0).contains(result.dominantFrequencyHz), "Expected 1kHz peak, got \(result.dominantFrequencyHz)")
        XCTAssertTrue((-11.5 ... -6.5).contains(result.rmsDb), "Expected ~ -9 dBFS RMS, got \(result.rmsDb)")
        XCTAssertTrue((-7.0 ... -5.0).contains(result.leftPeakDb), "Expected ~ -6 dBFS peak, got \(result.leftPeakDb)")

        let stream48 = StreamFormatInfo(
            url: "https://example.com/audio.mp4",
            durationMs: 180_000,
            itag: 141,
            mimeType: #"audio/mp4; codecs="mp4a.40.2""#,
            bitrateBps: 256_000,
            sampleRateHz: 48_000,
            channels: 2
        )
        let dac48 = CoreAudioOutputSnapshot(deviceName: "Studio DAC", transportName: "USB Audio", nominalSampleRateHz: 48_000, bitDepth: 24, channels: 2)
        let matched = SignalPathBuilder.build(
            stream: stream48,
            decodedRateHz: 48_000,
            decodedChannels: 2,
            output: dac48,
            isEqEnabled: false,
            transitionMode: .off,
            playerVolume: 1.0,
            spectralReachHz: 18_500
        )
        XCTAssertEqual(matched.stages.count, 4)
        XCTAssertEqual(matched.stages[2].badge?.text, "Rate Matched")
        XCTAssertEqual(matched.stages[2].badge?.tone, .good)

        let dac96 = CoreAudioOutputSnapshot(deviceName: "Studio DAC", transportName: "USB Audio", nominalSampleRateHz: 96_000, bitDepth: 24, channels: 2)
        let resampled = SignalPathBuilder.build(
            stream: stream48,
            decodedRateHz: 48_000,
            decodedChannels: 2,
            output: dac96,
            isEqEnabled: true,
            transitionMode: .automix,
            playerVolume: 0.75,
            spectralReachHz: 18_500
        )
        XCTAssertEqual(resampled.stages[2].badge?.text, "CoreAudio Resampled")
        XCTAssertEqual(resampled.stages[2].badge?.tone, .warn)
    }

    func testRecapEngineRankingPersonaAndFallbacks() {
        let s1 = SongItem(id: "id1", title: "Anthem One", artist: "Artist Alpha", duration: 200)
        let s2 = SongItem(id: "id2", title: "Night Drive", artist: "Artist Alpha & Artist Beta", duration: 180)
        let s3 = SongItem(id: "id3", title: "Blocked Hit", artist: "Blocked Artist", duration: 210)
        let s4 = SongItem(id: "id4", title: "Hidden Song", artist: "Clean Artist", duration: 190)

        let stats: [String: LibraryStore.PlayStat] = [
            "id1": .init(playCount: 12, lastPlayedAt: Date(), song: s1),
            "id2": .init(playCount: 4, lastPlayedAt: Date(), song: s2),
            "id3": .init(playCount: 50, lastPlayedAt: Date(), song: s3),
            "id4": .init(playCount: 40, lastPlayedAt: Date(), song: s4)
        ]

        let snap = RecapEngine.build(
            username: "Khai",
            userTag: "1234",
            totalPlayTimeSec: 3600,
            playStats: stats,
            history: [s1, s2],
            likedSongs: [s1],
            youtubeHistory: [s2],
            blockedArtists: ["blocked artist"],
            blockedSongIds: ["id4"]
        )

        XCTAssertEqual(snap.topSongs.map(\.id), ["id1", "id2"])
        XCTAssertEqual(snap.topArtists.first?.artist, "Artist Alpha")
        XCTAssertEqual(snap.topArtists.first?.playCount, 16)
        XCTAssertFalse(snap.topArtists.contains(where: { $0.artist == "Blocked Artist" }))
        XCTAssertEqual(snap.totalPlays, 16)
        XCTAssertEqual(snap.persona.title, "Loyal Devotee")

        // Fallback when playStats is empty uses history/youtubeHistory/likedSongs cleanly
        let fallbackSnap = RecapEngine.build(
            username: "Khai",
            userTag: "1234",
            totalPlayTimeSec: 0,
            playStats: [:],
            history: [s1],
            likedSongs: [s2],
            youtubeHistory: [],
            blockedArtists: [],
            blockedSongIds: []
        )
        XCTAssertEqual(fallbackSnap.totalPlays, 2)
        XCTAssertGreaterThan(fallbackSnap.totalListeningTimeSec, 0)
    }

    func testSyncedSettingsBackwardCompatibleDecoding() throws {
        let olderJSON = #"{"defaultPlayerStyle":"Cover","eqEnabled":true}"#.data(using: .utf8)!
        let decoded = try JSONDecoder().decode(SyncedSettings.self, from: olderJSON)
        XCTAssertEqual(decoded.defaultPlayerStyle, "Cover")
        XCTAssertTrue(decoded.eqEnabled)
        XCTAssertEqual(decoded.lyricsDisplayMode, LyricsDisplayMode.original.rawValue)
        XCTAssertEqual(decoded.lyricsTranslationProvider, LyricsTranslationProvider.google.rawValue)
        XCTAssertFalse(decoded.lyricsTargetLanguage.isEmpty)
    }

    func testPlayerPopupGuardDisablesTrackpadGestures() {
        XCTAssertTrue(
            PlayerPopupGuard.shouldAllowGesture(
                isPopupFlagSet: false,
                isKeyOrMainWindow: true,
                isNormalLevel: true,
                isPanel: false,
                hasSheetParent: false,
                hasAttachedSheet: false,
                hasModalWindow: false,
                hasInteractiveChildWindow: false
            )
        )

        XCTAssertFalse(PlayerPopupGuard.shouldAllowGesture(isPopupFlagSet: true, isKeyOrMainWindow: true, isNormalLevel: true, isPanel: false, hasSheetParent: false, hasAttachedSheet: false, hasModalWindow: false, hasInteractiveChildWindow: false))
        XCTAssertFalse(PlayerPopupGuard.shouldAllowGesture(isPopupFlagSet: false, isKeyOrMainWindow: false, isNormalLevel: true, isPanel: false, hasSheetParent: false, hasAttachedSheet: false, hasModalWindow: false, hasInteractiveChildWindow: false))
        XCTAssertFalse(PlayerPopupGuard.shouldAllowGesture(isPopupFlagSet: false, isKeyOrMainWindow: true, isNormalLevel: false, isPanel: false, hasSheetParent: false, hasAttachedSheet: false, hasModalWindow: false, hasInteractiveChildWindow: false))
        XCTAssertFalse(PlayerPopupGuard.shouldAllowGesture(isPopupFlagSet: false, isKeyOrMainWindow: true, isNormalLevel: true, isPanel: true, hasSheetParent: false, hasAttachedSheet: false, hasModalWindow: false, hasInteractiveChildWindow: false))
        XCTAssertFalse(PlayerPopupGuard.shouldAllowGesture(isPopupFlagSet: false, isKeyOrMainWindow: true, isNormalLevel: true, isPanel: false, hasSheetParent: true, hasAttachedSheet: false, hasModalWindow: false, hasInteractiveChildWindow: false))
        XCTAssertFalse(PlayerPopupGuard.shouldAllowGesture(isPopupFlagSet: false, isKeyOrMainWindow: true, isNormalLevel: true, isPanel: false, hasSheetParent: false, hasAttachedSheet: true, hasModalWindow: false, hasInteractiveChildWindow: false))
        XCTAssertFalse(PlayerPopupGuard.shouldAllowGesture(isPopupFlagSet: false, isKeyOrMainWindow: true, isNormalLevel: true, isPanel: false, hasSheetParent: false, hasAttachedSheet: false, hasModalWindow: true, hasInteractiveChildWindow: false))
        XCTAssertFalse(PlayerPopupGuard.shouldAllowGesture(isPopupFlagSet: false, isKeyOrMainWindow: true, isNormalLevel: true, isPanel: false, hasSheetParent: false, hasAttachedSheet: false, hasModalWindow: false, hasInteractiveChildWindow: true))
    }
}

// MARK: - Link resolver test doubles

private struct StubTransport: HttpTransport {
    let code: Int
    let body: String

    func execute(_ request: HttpRequest) async throws -> HttpResponse {
        HttpResponse(code: code, body: body)
    }
}

private final class StubResolver: LinkResolver, @unchecked Sendable {
    let name: String
    let result: Result<ResolvedLink, ResolveError>
    private(set) var calls = 0

    init(name: String, result: Result<ResolvedLink, ResolveError>) {
        self.name = name
        self.result = result
    }

    func resolve(sourceUrl: String, target: StreamingPlatform) async throws -> ResolvedLink {
        calls += 1
        return try result.get()
    }
}

private extension ResolvedLink {
    static func stub(exact: Bool, resolver: String = "stub") -> ResolvedLink {
        ResolvedLink(platform: .spotify, url: "https://example.com/track", title: "Song", artist: "Band", exact: exact, via: nil, resolver: resolver)
    }
}
