import Foundation
import Testing
import anotherMusicCore
@testable import anotherMusicCoreService

@Test
func partialSettingsUpdatePreservesOtherPlatformSettings() throws {
    var settings = SyncedSettings()
    settings.defaultPlayerStyle = "Cover"
    settings.transitionMode = "Cross Fade"
    settings.crossfadeDuration = 7
    let existing = try JSONEncoder().encode(settings)

    let data = try mergedSettingsData(
        existing: existing,
        updates: .object(["volume": .double(0.6)])
    )
    let merged = try JSONDecoder().decode(SyncedSettings.self, from: data)

    #expect(merged.defaultPlayerStyle == "Cover")
    #expect(merged.transitionMode == "Cross Fade")
    #expect(merged.crossfadeDuration == 7)
    #expect(merged.volume == 0.6)
}
