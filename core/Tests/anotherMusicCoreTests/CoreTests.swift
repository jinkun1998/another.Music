import XCTest
@testable import anotherMusicCore

final class CoreTests: XCTestCase {
    private func responsiveItem(videoType: String?, kindLabel: String) -> [String: Any] {
        var watchEndpoint: [String: Any] = ["videoId": "video-id"]
        if let videoType {
            watchEndpoint["watchEndpointMusicSupportedConfigs"] = [
                "watchEndpointMusicConfig": ["musicVideoType": videoType]
            ]
        }
        return [
            "flexColumns": [
                [
                    "musicResponsiveListItemFlexColumnRenderer": [
                        "text": [
                            "runs": [
                                [
                                    "text": "Track title",
                                    "navigationEndpoint": ["watchEndpoint": watchEndpoint]
                                ]
                            ]
                        ]
                    ]
                ],
                [
                    "musicResponsiveListItemFlexColumnRenderer": [
                        "text": ["runs": [["text": kindLabel]]]
                    ]
                ]
            ]
        ]
    }

    func testSongItemRoundTrips() throws {
        let song = SongItem(id: "abc", title: "Song", artist: "Band")
        let data = try JSONEncoder().encode(song)
        let decoded = try JSONDecoder().decode(SongItem.self, from: data)
        XCTAssertEqual(decoded, song)
    }

    func testStreamFormatInfoCarriesMatchingUserAgent() {
        let defaultStream = StreamFormatInfo(url: "https://example.com/audio", durationMs: 1_000)
        XCTAssertEqual(defaultStream.userAgent, playbackUserAgent)

        let androidStream = StreamFormatInfo(
            url: "https://example.com/audio",
            durationMs: 1_000,
            clientName: "ANDROID",
            userAgent: "com.google.android.youtube/19.29.37"
        )
        XCTAssertEqual(androidStream.userAgent, "com.google.android.youtube/19.29.37")
    }

    func testRandomPlaybackCandidatesAreSharedAndLimited() {
        let history = SongItem(id: "history", title: "History", artist: "Artist", thumbnail: "cover")
        let liked = SongItem(id: "liked", title: "Liked", artist: "Artist", thumbnail: "cover")
        let album = SongItem(id: "album", title: "Album", artist: "Artist", thumbnail: "cover", kind: .album)
        let blocked = SongItem(id: "blocked", title: "Blocked", artist: "Blocked Artist", thumbnail: "cover")
        let candidates = buildRandomPlaybackCandidates(
            history: [history],
            liked: [liked],
            recommendations: [album, blocked],
            avoidArtists: ["blocked artist"]
        )
        XCTAssertEqual(candidates.map { $0.id }, ["history", "liked"])
    }

    func testSha1MatchesKnownVectors() {
        XCTAssertEqual(sha1Hex(""), "da39a3ee5e6b4b0d3255bfef95601890afd80709")
        XCTAssertEqual(sha1Hex("abc"), "a9993e364706816aba3e25717850c26c9cd0d89d")
        XCTAssertEqual(sha1Hex("abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq"),
                       "84983e441c3bd26ebaae4aa1f95129e5e54670f1")
        XCTAssertEqual(sha1Hex("The quick brown fox jumps over the lazy dog"),
                       "2fd4e1c67a2d28fced849ee1bb76e7391b93eb12")
    }

    func testSapisidHashHeaderShape() {
        let header = makeSapisidHashHeader(sapisid: "xyz123", timestamp: 1_700_000_000)
        XCTAssertTrue(header.hasPrefix("SAPISIDHASH 1700000000_"))
        XCTAssertEqual(header.count, "SAPISIDHASH 1700000000_".count + 40)
    }

    func testPageIdNormalization() {
        XCTAssertNil(normalizePageId(from: "personalId||"))
        XCTAssertEqual(normalizePageId(from: "acct||brand9"), "brand9")
        XCTAssertNil(normalizePageId(from: nil))
    }

    func testArtistTokensAndBlocking() {
        XCTAssertEqual(extractArtistTokens(from: "A feat. B"), ["A", "B"])
        XCTAssertEqual(extractArtistTokens(from: "A & B"), ["A", "B"])
        XCTAssertEqual(extractArtistTokens(from: "A, B • C"), ["A", "B", "C"])
        XCTAssertEqual(extractArtistTokens(from: "Various Artists"), [])

        XCTAssertTrue(isArtistBlocked("A feat. B", avoidArtists: ["b"]))
        XCTAssertFalse(isArtistBlocked("A feat. B", avoidArtists: ["c"]))
    }

    func testAppFamilyMetadataIsShared() {
        XCTAssertEqual(AppMetadata.anotherApps.map(\.id), [
            "another.notch",
            "another.music",
            "another.messenger",
            "another.mqtt"
        ])
        XCTAssertTrue(AppMetadata.anotherApps.allSatisfy { $0.downloadURL.hasPrefix("https://") })
        XCTAssertTrue(AppMetadata.mochyURL.contains("realidkroo/mochy-music"))
    }

    func testResponsiveSongIsAccepted() {
        let item = responsiveItem(videoType: "MUSIC_VIDEO_TYPE_ATV", kindLabel: "Song")
        let parsed = InnerTubeService.shared.parseResponsiveItem(item)
        XCTAssertEqual(parsed?.kind, .song)
        XCTAssertEqual(parsed?.id, "video-id")
    }

    func testResponsiveVideoIsTypedAndEpisodeIsRejected() {
        let video = responsiveItem(videoType: "MUSIC_VIDEO_TYPE_UGC", kindLabel: "Video")
        let episode = responsiveItem(videoType: nil, kindLabel: "Episode")
        XCTAssertEqual(InnerTubeService.shared.parseResponsiveItem(video)?.kind, .video)
        XCTAssertNil(InnerTubeService.shared.parseResponsiveItem(episode))
    }

    func testCollectionTrackAcceptsPlaylistVideoType() {
        let item = responsiveItem(videoType: "MUSIC_VIDEO_TYPE_OMV", kindLabel: "Video")
        let parsed = InnerTubeService.shared.parseResponsiveItem(item, allowAnyVideo: true)
        XCTAssertEqual(parsed?.kind, .song)
        XCTAssertEqual(parsed?.id, "video-id")
    }

    func testHomeSectionsPreserveCollectionNavigation() {
        let song = SongItem(id: "song", title: "Song", artist: "Artist", kind: .song)
        let album = SongItem(id: "album", title: "Album", artist: "Artist", kind: .album)
        let sections = InnerTubeService.assembleTieredHomeSections(
            usualShelves: [],
            ytPersonalShelves: [],
            relatedShelves: [],
            discoveryShelves: [HomeSection(title: "Albums", items: [album, song])]
        )
        XCTAssertEqual(sections.flatMap(\.items).map(\.id), ["album", "song"])
    }

    func testUsualListensRankingPutsFrequentSongsFirst() {
        let now = Date()
        let songA = SongItem(id: "a", title: "A", artist: "X", kind: .song)
        let songB = SongItem(id: "b", title: "B", artist: "Y", kind: .song)
        let stats = [
            "a": PlayStat(playCount: 10, lastPlayedAt: now, song: songA),
            "b": PlayStat(playCount: 1, lastPlayedAt: now, song: songB)
        ]
        let ranked = rankUsualListens(playStats: stats, history: [], youtubeHistory: [], liked: [], now: now)
        XCTAssertEqual(ranked.map(\.id), ["a", "b"])
    }

    func testUsualListensSkipsBlockedSongs() {
        let now = Date()
        let song = SongItem(id: "a", title: "A", artist: "Blocked Artist", kind: .song)
        let stats = ["a": PlayStat(playCount: 10, lastPlayedAt: now, song: song)]
        let ranked = rankUsualListens(
            playStats: stats,
            history: [],
            youtubeHistory: [],
            liked: [],
            avoidArtists: ["blocked artist"],
            now: now
        )
        XCTAssertTrue(ranked.isEmpty)
    }
}

final class LibraryMergeTests: XCTestCase {
    private func snapshot(
        liked: [SongItem] = [],
        likedDates: [String: Date] = [:],
        unlikedTombstones: [String: Date] = [:],
        username: String? = nil,
        profileUpdatedAt: Date? = nil,
        settings: SyncedSettings? = nil
    ) -> LibrarySnapshot {
        LibrarySnapshot(
            username: username,
            profileUpdatedAt: profileUpdatedAt,
            likedSongs: liked,
            likedTimestamps: likedDates,
            unlikedSongTombstones: unlikedTombstones,
            settings: settings
        )
    }

    func testNewerUnlikeRemovesTheLike() {
        let now = Date()
        let song = SongItem(id: "a", title: "A", artist: "X", kind: .song)
        let merged = mergeLibrarySnapshots(
            local: snapshot(liked: [song], likedDates: ["a": now.addingTimeInterval(-100)]),
            remote: snapshot(unlikedTombstones: ["a": now])
        )
        XCTAssertTrue(merged.likedSongs.isEmpty, "A newer unlike must win over the older like")
    }

    func testNewerLikeSurvivesAnOlderUnlike() {
        let now = Date()
        let song = SongItem(id: "a", title: "A", artist: "X", kind: .song)
        let merged = mergeLibrarySnapshots(
            local: snapshot(unlikedTombstones: ["a": now.addingTimeInterval(-100)]),
            remote: snapshot(liked: [song], likedDates: ["a": now])
        )
        XCTAssertEqual(merged.likedSongs.map(\.id), ["a"], "A newer like must survive an older unlike")
    }

    func testTheNewerProfileWins() {
        let now = Date()
        let merged = mergeLibrarySnapshots(
            local: snapshot(username: "Old", profileUpdatedAt: now.addingTimeInterval(-100)),
            remote: snapshot(username: "New", profileUpdatedAt: now)
        )
        XCTAssertEqual(merged.username, "New")
    }

    func testTheNewerSettingsWin() {
        let now = Date()
        let older = SyncedSettings(volume: 0.3, updatedAt: now.addingTimeInterval(-100))
        let newer = SyncedSettings(volume: 0.9, updatedAt: now)
        let merged = mergeLibrarySnapshots(
            local: snapshot(settings: older),
            remote: snapshot(settings: newer)
        )
        XCTAssertEqual(merged.settings?.volume, 0.9)
    }

    func testLikesFromBothSidesAreKept() {
        let songA = SongItem(id: "a", title: "A", artist: "X", kind: .song)
        let songB = SongItem(id: "b", title: "B", artist: "Y", kind: .song)
        let merged = mergeLibrarySnapshots(
            local: snapshot(liked: [songA]),
            remote: snapshot(liked: [songB, songA])
        )
        XCTAssertEqual(Set(merged.likedSongs.map(\.id)), ["a", "b"])
        XCTAssertEqual(merged.likedSongs.count, 2, "The same song must not be listed twice")
    }
}

final class LyricsTests: XCTestCase {
    func testScriptDetection() {
        XCTAssertEqual(LyricsRomanizer.detectScript(in: "Hello world"), .latin)
        XCTAssertEqual(LyricsRomanizer.detectScript(in: "夢を見ている"), .japanese)
        XCTAssertEqual(LyricsRomanizer.detectScript(in: "안녕하세요"), .korean)
        XCTAssertEqual(LyricsRomanizer.detectScript(in: "你好世界"), .chinese)
    }

    func testCleanTitleHandlesAnyDashAndPreservesScripts() {
        let svc = LyricsService.shared
        for dash in ["-", "\u{2013}", "\u{2014}"] {
            XCTAssertEqual(svc.cleanTitle("Paper Lanterns \(dash) Remastered 2011"), "Paper Lanterns")
        }
        XCTAssertEqual(svc.cleanTitle("사랑했나봐 (Official Video)"), "사랑했나봐")
        XCTAssertEqual(svc.cleanTitle("ガラス"), "ガラス")
        XCTAssertEqual(svc.cleanTitle("तुम ही हो"), "तुम ही हो")
        XCTAssertEqual(svc.cleanTitle("Déjà Vu"), "Déjà Vu")
    }

    func testTranslationEndpointsAreRestrictedToSafeHosts() {
        XCTAssertTrue(LyricsTranslationService.allowsEndpointURL(URL(string: "https://api.openai.com/v1")!))
        XCTAssertTrue(LyricsTranslationService.allowsEndpointURL(URL(string: "http://localhost:11434/v1")!))
        XCTAssertTrue(LyricsTranslationService.allowsEndpointURL(URL(string: "http://192.168.1.10:8080/v1")!))
        XCTAssertFalse(LyricsTranslationService.allowsEndpointURL(URL(string: "http://example.com/v1")!))
        XCTAssertFalse(LyricsTranslationService.allowsEndpointURL(URL(string: "file:///etc/passwd")!))
        XCTAssertFalse(LyricsTranslationService.allowsEndpointURL(URL(string: "https://")!))
    }

    func testGoogleTranslationResponseParsing() throws {
        let payload: [Any] = [
            [
                ["Hello\n@@@\n", "Bonjour", NSNull(), NSNull()],
                ["World", "Monde", NSNull(), NSNull()]
            ],
            NSNull(),
            "fr"
        ]
        let data = try JSONSerialization.data(withJSONObject: payload)
        let parsed = LyricsTranslationService.parseGoogleGTXResponse(data, expectedCount: 2)
        XCTAssertEqual(parsed, ["Hello", "World"])
        // A misaligned marker count must be rejected rather than shifting the lines
        XCTAssertNil(LyricsTranslationService.parseGoogleGTXResponse(data, expectedCount: 3))
    }
}
