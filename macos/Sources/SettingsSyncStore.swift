import Foundation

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
