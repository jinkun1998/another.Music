import XCTest
@testable import anotherMusic
import anotherMusicCore

/// Checks this app against `shared/feature-spec.json`, the file every app agrees on. If a curve
/// or a setting changes in one app and not in the others, this test says so.
final class FeatureSpecTests: XCTestCase {
    private struct Spec: Decodable {
        struct Identity: Decodable {
            let displayName: String
            let familyName: String
            let tagline: String
            let navigationSections: [String]
            let repeatModes: [String]
            let sleepTimerOptions: [String]
            let searchFilters: [String]
        }
        struct Transition: Decodable {
            struct Blend: Decodable {
                let defaultSeconds: Double
                let minSeconds: Double
                let maxSeconds: Double
                let gainCurve: [Point]
            }
            struct Pause: Decodable {
                let durationSeconds: Double
                let gainCurve: [Point]
            }
            struct Point: Decodable {
                let p: Double
                let outgoing: Double
                let incoming: Double
            }
            let modes: [String]
            let automix: Blend
            let crossfade: Blend
            let pause: Pause
        }
        struct Resolver: Decodable {
            struct Platform: Decodable {
                let id: String
                let label: String
            }
            let endpoint: String
            let path: String
            let platforms: [Platform]
        }
        struct Stream: Decodable {
            let userAgent: String
            let visitorDataUrl: String
        }
        let identity: Identity
        let transitions: Transition
        let linkResolver: Resolver
        let stream: Stream
    }

    private func spec() throws -> Spec {
        // the spec lives next to the packages, so it is found from this file
        var directory = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        for _ in 0..<4 {
            let candidate = directory.appendingPathComponent("shared/feature-spec.json")
            if FileManager.default.fileExists(atPath: candidate.path) {
                return try JSONDecoder().decode(Spec.self, from: try Data(contentsOf: candidate))
            }
            directory = directory.deletingLastPathComponent()
        }
        throw XCTSkip("shared/feature-spec.json was not found")
    }

    func testTransitionModesMatch() throws {
        let spec = try spec()
        XCTAssertEqual(TransitionSpec.modeNames, spec.transitions.modes)
    }

    func testIdentityAndNavigationMatch() throws {
        let spec = try spec()
        XCTAssertEqual(AppIdentity.displayName, spec.identity.displayName)
        XCTAssertEqual(AppIdentity.familyName, spec.identity.familyName)
        XCTAssertEqual(AppIdentity.tagline, spec.identity.tagline)
        XCTAssertEqual(AppIdentity.navigationSections, spec.identity.navigationSections)
        XCTAssertEqual(RepeatMode.allCases.map(\.rawValue), spec.identity.repeatModes)
        XCTAssertEqual(SleepTimerOption.allCases.map(\.rawValue), spec.identity.sleepTimerOptions)
        XCTAssertEqual(SearchFilterType.allCases.map(\.rawValue), spec.identity.searchFilters)
    }

    func testAutoMixCurveMatches() throws {
        let spec = try spec()
        XCTAssertEqual(TransitionSpec.automixDefaultSeconds, spec.transitions.automix.defaultSeconds, accuracy: 0.0001)
        XCTAssertEqual(TransitionSpec.automixMinSeconds, spec.transitions.automix.minSeconds, accuracy: 0.0001)
        XCTAssertEqual(TransitionSpec.automixMaxSeconds, spec.transitions.automix.maxSeconds, accuracy: 0.0001)
        for point in spec.transitions.automix.gainCurve {
            let gains = TransitionSpec.automixGains(progress: point.p)
            XCTAssertEqual(gains.outgoing, point.outgoing, accuracy: 0.0001, "AutoMix outgoing at \(point.p)")
            XCTAssertEqual(gains.incoming, point.incoming, accuracy: 0.0001, "AutoMix incoming at \(point.p)")
        }
    }

    func testCrossfadeCurveMatches() throws {
        let spec = try spec()
        XCTAssertEqual(TransitionSpec.crossfadeDefaultSeconds, spec.transitions.crossfade.defaultSeconds, accuracy: 0.0001)
        XCTAssertEqual(TransitionSpec.crossfadeMinSeconds, spec.transitions.crossfade.minSeconds, accuracy: 0.0001)
        XCTAssertEqual(TransitionSpec.crossfadeMaxSeconds, spec.transitions.crossfade.maxSeconds, accuracy: 0.0001)
        for point in spec.transitions.crossfade.gainCurve {
            let gains = TransitionSpec.crossfadeGains(progress: point.p)
            XCTAssertEqual(gains.outgoing, point.outgoing, accuracy: 0.0001, "Crossfade outgoing at \(point.p)")
            XCTAssertEqual(gains.incoming, point.incoming, accuracy: 0.0001, "Crossfade incoming at \(point.p)")
        }
    }

    func testPauseFadeMatches() throws {
        let spec = try spec()
        XCTAssertEqual(TransitionSpec.pauseFadeSeconds, spec.transitions.pause.durationSeconds, accuracy: 0.0001)
        for point in spec.transitions.pause.gainCurve {
            XCTAssertEqual(
                TransitionSpec.pauseFadeGain(progress: point.p),
                point.outgoing,
                accuracy: 0.0001,
                "Pause fade at \(point.p)"
            )
        }
    }

    func testSearchLibraryMatchesDeduplicatesAndIgnoresDiacritics() {
        let liked = [
            SongItem(id: "1", title: "Déjà Vu", artist: "Beyoncé", kind: .song),
            SongItem(id: "2", title: "Midnight Rain", artist: "Taylor Swift", kind: .song)
        ]
        let history = [
            SongItem(id: "1", title: "Déjà Vu", artist: "Beyoncé", kind: .song),
            SongItem(id: "3", title: "Deja Blue", artist: "Indie Band", kind: .song)
        ]
        let ytHistory = [
            SongItem(id: "4", title: "Other Song", artist: "deja", kind: .song)
        ]
        let matches = SearchScreen.libraryMatches(
            for: "deja",
            liked: liked,
            history: history,
            youtubeHistory: ytHistory
        )
        XCTAssertEqual(matches.map(\.id), ["1", "3", "4"])
    }

    func testLinkResolverMatches() throws {
        let spec = try spec()
        XCTAssertEqual(KurlResolver.publicEndpoint, spec.linkResolver.endpoint)
        for platform in StreamingPlatform.allCases {
            let expected = spec.linkResolver.platforms.first { $0.id == platform.id }
            XCTAssertNotNil(expected, "The spec is missing \(platform.id)")
            XCTAssertEqual(platform.label, expected?.label)
        }
        XCTAssertEqual(spec.linkResolver.platforms.count, StreamingPlatform.allCases.count)
    }

    func testStreamRequestMatches() throws {
        let spec = try spec()
        XCTAssertEqual(playbackUserAgent, spec.stream.userAgent)
    }
}
