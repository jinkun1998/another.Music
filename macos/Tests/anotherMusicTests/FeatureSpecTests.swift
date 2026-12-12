import XCTest
@testable import anotherMusic

/// Checks this app against `shared/feature-spec.json`, the file every app agrees on. If a curve
/// or a setting changes in one app and not in the others, this test says so.
final class FeatureSpecTests: XCTestCase {
    private struct Spec: Decodable {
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
