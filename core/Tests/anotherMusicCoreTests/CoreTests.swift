import XCTest
@testable import anotherMusicCore

final class CoreTests: XCTestCase {
    func testSongItemRoundTrips() throws {
        let song = SongItem(id: "abc", title: "Song", artist: "Band")
        let data = try JSONEncoder().encode(song)
        let decoded = try JSONDecoder().decode(SongItem.self, from: data)
        XCTAssertEqual(decoded, song)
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
