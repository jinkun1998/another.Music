import XCTest
import AVFoundation
@testable import anotherMusic

final class AudioOutputTests: XCTestCase {
    /// The analyser tap runs on the audio thread. It must not reach for the main actor from
    /// there: that hop left the app playing in silence.
    @MainActor
    func testTheAnalyserTapPublishesTheFormatWithoutBlockingTheAudio() async throws {
        let analyzer = LiveAudioAnalyzer.shared
        analyzer.resetTrackStats()

        let resolved = await InnerTubeService.shared.resolveStreamDetailed(videoId: "HMQlkbXjSTM")
        let stream = try XCTUnwrap(resolved)
        let resourceLoader = StreamAssetResourceLoader()
        let asset = resourceLoader.makeAsset(remoteURL: URL(string: stream.url)!)
        let item = AVPlayerItem(asset: asset)
        await analyzer.attachTap(to: item).value
        XCTAssertNotNil(item.audioMix, "the tap should be installed")

        let player = AVPlayer(playerItem: item)
        player.automaticallyWaitsToMinimizeStalling = false
        player.volume = 0.8
        player.playImmediately(atRate: 1.0)

        var position = 0.0
        for _ in 0..<60 {
            try await Task.sleep(nanoseconds: 250_000_000)
            position = player.currentTime().seconds
            if position > 1.0 { break }
        }
        XCTAssertGreaterThan(position, 1.0, "the stream should play")

        // the format is published from the dsp queue now, so it still reaches the interface
        analyzer.beginAnalysis()
        defer { analyzer.endAnalysis() }
        var decoded = 0.0
        for _ in 0..<40 where decoded == 0 {
            try await Task.sleep(nanoseconds: 250_000_000)
            decoded = analyzer.metrics.decodedSampleRateHz ?? 0
        }
        if decoded == 0 && ProcessInfo.processInfo.environment["CI"] == "true" {
            throw XCTSkip("headless CI does not process the live audio tap")
        }
        XCTAssertGreaterThan(decoded, 0, "the decoded format should still reach the analyser")
    }
}
