import Foundation

public struct SyncedSettings: Codable, Equatable, Sendable {
    public var defaultPlayerStyle: String
    public var discRotatingAnimation: Bool
    public var backgroundGlow: Bool
    public var tonearmInteractive: Bool
    public var lyricsFontSize: String
    public var lyricsDisplayMode: String
    public var lyricsTargetLanguage: String
    public var lyricsTranslationProvider: String

    public var isAutoplay: Bool
    public var restoreLastState: Bool
    public var pauseSearchHistory: Bool
    public var dynamicUpNextEnabled: Bool

    public var transitionMode: String
    public var crossfadeDuration: Double
    public var eqEnabled: Bool
    public var eqPreset: String
    public var eqBand60: Double
    public var eqBand230: Double
    public var eqBand910: Double
    public var eqBand3600: Double
    public var eqBand14000: Double
    public var audioQuality: String
    public var volume: Float

    public var softwareUpdateChannel: String
    public var recentSearches: [String]
    public var updatedAt: Date

    public init(
        defaultPlayerStyle: String = "Vinyl",
        discRotatingAnimation: Bool = true,
        backgroundGlow: Bool = true,
        tonearmInteractive: Bool = true,
        lyricsFontSize: String = "Regular",
        lyricsDisplayMode: String = LyricsDisplayMode.original.rawValue,
        lyricsTargetLanguage: String = LyricsLanguageOption.defaultCode,
        lyricsTranslationProvider: String = LyricsTranslationProvider.google.rawValue,
        isAutoplay: Bool = true,
        restoreLastState: Bool = true,
        pauseSearchHistory: Bool = false,
        dynamicUpNextEnabled: Bool = true,
        transitionMode: String = "Auto Mix",
        crossfadeDuration: Double = 5.0,
        eqEnabled: Bool = false,
        eqPreset: String = "Flat",
        eqBand60: Double = 0.0,
        eqBand230: Double = 0.0,
        eqBand910: Double = 0.0,
        eqBand3600: Double = 0.0,
        eqBand14000: Double = 0.0,
        audioQuality: String = "High",
        volume: Float = 0.8,
        softwareUpdateChannel: String = "Beta",
        recentSearches: [String] = [],
        updatedAt: Date = Date()
    ) {
        self.defaultPlayerStyle = defaultPlayerStyle
        self.discRotatingAnimation = discRotatingAnimation
        self.backgroundGlow = backgroundGlow
        self.tonearmInteractive = tonearmInteractive
        self.lyricsFontSize = lyricsFontSize
        self.lyricsDisplayMode = lyricsDisplayMode
        self.lyricsTargetLanguage = lyricsTargetLanguage
        self.lyricsTranslationProvider = lyricsTranslationProvider
        self.isAutoplay = isAutoplay
        self.restoreLastState = restoreLastState
        self.pauseSearchHistory = pauseSearchHistory
        self.dynamicUpNextEnabled = dynamicUpNextEnabled
        self.transitionMode = transitionMode
        self.crossfadeDuration = crossfadeDuration
        self.eqEnabled = eqEnabled
        self.eqPreset = eqPreset
        self.eqBand60 = eqBand60
        self.eqBand230 = eqBand230
        self.eqBand910 = eqBand910
        self.eqBand3600 = eqBand3600
        self.eqBand14000 = eqBand14000
        self.audioQuality = audioQuality
        self.volume = volume
        self.softwareUpdateChannel = softwareUpdateChannel
        self.recentSearches = recentSearches
        self.updatedAt = updatedAt
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.defaultPlayerStyle = try c.decodeIfPresent(String.self, forKey: .defaultPlayerStyle) ?? "Vinyl"
        self.discRotatingAnimation = try c.decodeIfPresent(Bool.self, forKey: .discRotatingAnimation) ?? true
        self.backgroundGlow = try c.decodeIfPresent(Bool.self, forKey: .backgroundGlow) ?? true
        self.tonearmInteractive = try c.decodeIfPresent(Bool.self, forKey: .tonearmInteractive) ?? true
        self.lyricsFontSize = try c.decodeIfPresent(String.self, forKey: .lyricsFontSize) ?? "Regular"
        self.lyricsDisplayMode = try c.decodeIfPresent(String.self, forKey: .lyricsDisplayMode) ?? LyricsDisplayMode.original.rawValue
        self.lyricsTargetLanguage = try c.decodeIfPresent(String.self, forKey: .lyricsTargetLanguage) ?? LyricsLanguageOption.defaultCode
        self.lyricsTranslationProvider = try c.decodeIfPresent(String.self, forKey: .lyricsTranslationProvider) ?? LyricsTranslationProvider.google.rawValue
        self.isAutoplay = try c.decodeIfPresent(Bool.self, forKey: .isAutoplay) ?? true
        self.restoreLastState = try c.decodeIfPresent(Bool.self, forKey: .restoreLastState) ?? true
        self.pauseSearchHistory = try c.decodeIfPresent(Bool.self, forKey: .pauseSearchHistory) ?? false
        self.dynamicUpNextEnabled = try c.decodeIfPresent(Bool.self, forKey: .dynamicUpNextEnabled) ?? true
        self.transitionMode = try c.decodeIfPresent(String.self, forKey: .transitionMode) ?? "Auto Mix"
        self.crossfadeDuration = try c.decodeIfPresent(Double.self, forKey: .crossfadeDuration) ?? 5.0
        self.eqEnabled = try c.decodeIfPresent(Bool.self, forKey: .eqEnabled) ?? false
        self.eqPreset = try c.decodeIfPresent(String.self, forKey: .eqPreset) ?? "Flat"
        self.eqBand60 = try c.decodeIfPresent(Double.self, forKey: .eqBand60) ?? 0.0
        self.eqBand230 = try c.decodeIfPresent(Double.self, forKey: .eqBand230) ?? 0.0
        self.eqBand910 = try c.decodeIfPresent(Double.self, forKey: .eqBand910) ?? 0.0
        self.eqBand3600 = try c.decodeIfPresent(Double.self, forKey: .eqBand3600) ?? 0.0
        self.eqBand14000 = try c.decodeIfPresent(Double.self, forKey: .eqBand14000) ?? 0.0
        self.audioQuality = try c.decodeIfPresent(String.self, forKey: .audioQuality) ?? "High"
        self.volume = try c.decodeIfPresent(Float.self, forKey: .volume) ?? 0.8
        self.softwareUpdateChannel = try c.decodeIfPresent(String.self, forKey: .softwareUpdateChannel) ?? "Beta"
        self.recentSearches = try c.decodeIfPresent([String].self, forKey: .recentSearches) ?? []
        self.updatedAt = try c.decodeIfPresent(Date.self, forKey: .updatedAt) ?? .distantPast
    }

    public func isContentEqual(to other: SyncedSettings) -> Bool {
        var lhs = self
        var rhs = other
        lhs.updatedAt = .distantPast
        rhs.updatedAt = .distantPast
        return lhs == rhs
    }
}
