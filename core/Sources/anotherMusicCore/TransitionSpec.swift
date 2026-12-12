import Foundation

/// The numbers every app agrees on. `shared/feature-spec.json` holds the same values and each
/// app has a test that checks its own code against that file, so a change in one place cannot
/// quietly drift away from the others.
public enum TransitionSpec {
    /// The names the shared settings file uses.
    public static let modeNames = ["Auto Mix", "Cross Fade", "Off"]

    public static let automixDefaultSeconds: Double = 8.0
    public static let automixMinSeconds: Double = 4.0
    public static let automixMaxSeconds: Double = 12.0

    public static let crossfadeDefaultSeconds: Double = 5.0
    public static let crossfadeMinSeconds: Double = 2.0
    public static let crossfadeMaxSeconds: Double = 12.0

    public static let pauseFadeSeconds: Double = 0.5

    /// The AutoMix curve: the outgoing track keeps its low end, the incoming one fades in with
    /// the air on top, then the low end swaps over.
    public static func automixGains(progress: Double) -> (outgoing: Double, incoming: Double) {
        let p = min(max(progress, 0.0), 1.0)
        func smoothstep(_ x: Double) -> Double {
            let c = min(max(x, 0.0), 1.0)
            return c * c * (3.0 - 2.0 * c)
        }

        if p < 0.35 {
            // Phase A: entrance (outgoing maintains 100% full low-end driver; incoming fades in airy highs/mids)
            let inFrac = smoothstep(p / 0.35)
            return (1.0, 0.50 * inFrac)
        } else if p <= 0.65 {
            // Phase B: bass swap crossover window (outgoing drops bass; incoming kicks into full low-end driver)
            let swapFrac = smoothstep((p - 0.35) / 0.30)
            return (1.0 - 0.60 * swapFrac, 0.50 + 0.50 * swapFrac)
        } else {
            // Phase C: outro handoff (incoming owns the track; outgoing tails dissipate to zero)
            let outroFrac = smoothstep((p - 0.65) / 0.35)
            return (0.40 * (1.0 - outroFrac), 1.0)
        }
    }

    /// The plain crossfade: both decks at the same power the whole way.
    public static func crossfadeGains(progress: Double) -> (outgoing: Double, incoming: Double) {
        let p = min(max(progress, 0.0), 1.0)
        let theta = p * (Double.pi / 2.0)
        return (cos(theta), sin(theta))
    }

    /// The pause fade: a smooth step down to silence.
    public static func pauseFadeGain(progress: Double) -> Double {
        let p = min(max(progress, 0.0), 1.0)
        let smooth = p * p * (3.0 - 2.0 * p)
        return 1.0 - smooth
    }
}

public extension TransitionSpec {
    /// The incoming deck must have audio buffered before the fade curve opens, otherwise the
    /// blend starts on silence and dips while the stream spins up.
    static func canOpenCrossfadeCurve(statusReady: Bool, bufferEmpty: Bool) -> Bool {
        statusReady && !bufferEmpty
    }

    /// One-pole smoothing keeps a late timer tick from stepping a deck volume audibly.
    static func smoothVolumeStep(current: Float, target: Float, factor: Float) -> Float {
        let f = min(max(factor, 0.0), 1.0)
        return current + (target - current) * f
    }
}
