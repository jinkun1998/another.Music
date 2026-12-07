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

public enum SettingsSyncStore {
    public static func capture(from defaults: UserDefaults = .standard, updatedAt: Date = Date()) -> SyncedSettings {
        let boolWithDefault: (String, Bool) -> Bool = { key, fallback in
            defaults.object(forKey: key) as? Bool ?? fallback
        }
        let doubleWithDefault: (String, Double) -> Double = { key, fallback in
            defaults.object(forKey: key) as? Double ?? fallback
        }

        let transitionRaw: String = {
            if let raw = defaults.string(forKey: "transitionMode"), !raw.isEmpty {
                return raw
            }
            let auto = boolWithDefault("automixEnabled", true)
            let cross = defaults.bool(forKey: "crossfadeEnabled")
            if auto { return "Auto Mix" }
            if cross { return "Cross Fade" }
            return "Off"
        }()

        let volumeVal: Float = {
            if let num = defaults.object(forKey: "playerVolume") as? NSNumber {
                return min(max(num.floatValue, 0.0), 1.0)
            }
            return 0.8
        }()

        return SyncedSettings(
            defaultPlayerStyle: defaults.string(forKey: "defaultPlayerStyle") ?? "Vinyl",
            discRotatingAnimation: boolWithDefault("discRotatingAnimation", true),
            backgroundGlow: boolWithDefault("backgroundGlow", true),
            tonearmInteractive: boolWithDefault("tonearmInteractive", true),
            lyricsFontSize: defaults.string(forKey: "lyricsFontSize") ?? "Regular",
            lyricsDisplayMode: defaults.string(forKey: "lyricsDisplayMode") ?? LyricsDisplayMode.original.rawValue,
            lyricsTargetLanguage: defaults.string(forKey: "lyricsTargetLanguage") ?? LyricsLanguageOption.defaultCode,
            lyricsTranslationProvider: defaults.string(forKey: "lyricsTranslationProvider") ?? LyricsTranslationProvider.google.rawValue,
            isAutoplay: boolWithDefault("autoplayEnabled", true),
            restoreLastState: boolWithDefault("restoreLastState", true),
            pauseSearchHistory: defaults.bool(forKey: "pauseSearchHistory"),
            dynamicUpNextEnabled: boolWithDefault("dynamicUpNextEnabled", true),
            transitionMode: transitionRaw,
            crossfadeDuration: doubleWithDefault("crossfadeDuration", 5.0),
            eqEnabled: defaults.bool(forKey: "eqEnabled"),
            eqPreset: defaults.string(forKey: "eqPreset") ?? "Flat",
            eqBand60: defaults.double(forKey: "eqBand60"),
            eqBand230: defaults.double(forKey: "eqBand230"),
            eqBand910: defaults.double(forKey: "eqBand910"),
            eqBand3600: defaults.double(forKey: "eqBand3600"),
            eqBand14000: defaults.double(forKey: "eqBand14000"),
            audioQuality: defaults.string(forKey: "audioQuality") ?? "High",
            volume: volumeVal,
            softwareUpdateChannel: defaults.string(forKey: "softwareUpdateChannel") ?? "Beta",
            recentSearches: defaults.stringArray(forKey: "recent_searches") ?? [],
            updatedAt: updatedAt
        )
    }

    public static func apply(_ settings: SyncedSettings, to defaults: UserDefaults = .standard) {
        defaults.set(settings.defaultPlayerStyle, forKey: "defaultPlayerStyle")
        defaults.set(settings.discRotatingAnimation, forKey: "discRotatingAnimation")
        defaults.set(settings.backgroundGlow, forKey: "backgroundGlow")
        defaults.set(settings.tonearmInteractive, forKey: "tonearmInteractive")
        defaults.set(settings.lyricsFontSize, forKey: "lyricsFontSize")
        defaults.set(settings.lyricsDisplayMode, forKey: "lyricsDisplayMode")
        defaults.set(settings.lyricsTargetLanguage, forKey: "lyricsTargetLanguage")
        defaults.set(settings.lyricsTranslationProvider, forKey: "lyricsTranslationProvider")

        defaults.set(settings.isAutoplay, forKey: "autoplayEnabled")
        defaults.set(settings.restoreLastState, forKey: "restoreLastState")
        defaults.set(settings.pauseSearchHistory, forKey: "pauseSearchHistory")
        defaults.set(settings.dynamicUpNextEnabled, forKey: "dynamicUpNextEnabled")

        let isAutomix = settings.transitionMode == "Auto Mix" || settings.transitionMode == "AutoMix"
        let isCrossfade = settings.transitionMode == "Cross Fade" || settings.transitionMode == "Crossfade"
        defaults.set(settings.transitionMode, forKey: "transitionMode")
        defaults.set(isAutomix, forKey: "automixEnabled")
        defaults.set(isCrossfade, forKey: "crossfadeEnabled")

        defaults.set(settings.crossfadeDuration, forKey: "crossfadeDuration")
        defaults.set(settings.eqEnabled, forKey: "eqEnabled")
        defaults.set(settings.eqPreset, forKey: "eqPreset")
        defaults.set(settings.eqBand60, forKey: "eqBand60")
        defaults.set(settings.eqBand230, forKey: "eqBand230")
        defaults.set(settings.eqBand910, forKey: "eqBand910")
        defaults.set(settings.eqBand3600, forKey: "eqBand3600")
        defaults.set(settings.eqBand14000, forKey: "eqBand14000")
        defaults.set(settings.audioQuality, forKey: "audioQuality")
        defaults.set(settings.volume, forKey: "playerVolume")

        defaults.set(settings.softwareUpdateChannel, forKey: "softwareUpdateChannel")
        defaults.set(settings.recentSearches, forKey: "recent_searches")
    }

    @MainActor
    public static func applyToLiveServices(_ settings: SyncedSettings) {
        let player = AudioPlayerService.shared

        let mode: TransitionMode = {
            if settings.transitionMode == "Auto Mix" || settings.transitionMode == "AutoMix" {
                return .automix
            } else if settings.transitionMode == "Cross Fade" || settings.transitionMode == "Crossfade" {
                return .crossfade
            } else {
                return .off
            }
        }()
        if player.transitionMode != mode {
            player.setTransitionMode(mode)
        }
        if player.isEqEnabled != settings.eqEnabled {
            player.isEqEnabled = settings.eqEnabled
        }
        if player.isAutoplay != settings.isAutoplay {
            player.isAutoplay = settings.isAutoplay
        }
        if player.dynamicUpNextEnabled != settings.dynamicUpNextEnabled {
            player.dynamicUpNextEnabled = settings.dynamicUpNextEnabled
        }
        if abs(player.volume - settings.volume) > 0.01 {
            player.setVolume(settings.volume)
        }
    }
}
