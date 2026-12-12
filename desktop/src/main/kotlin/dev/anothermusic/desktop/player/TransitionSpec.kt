package dev.anothermusic.desktop.player

import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.sin

/**
 * The numbers every app agrees on. `shared/feature-spec.json` holds the same values and each
 * app has a test that checks its own code against that file, so a change in one place cannot
 * quietly drift away from the others.
 */
object TransitionSpec {
    val modeNames = listOf("Auto Mix", "Cross Fade", "Off")

    const val AUTOMIX_DEFAULT_SECONDS = 8.0
    const val AUTOMIX_MIN_SECONDS = 4.0
    const val AUTOMIX_MAX_SECONDS = 12.0

    const val CROSSFADE_DEFAULT_SECONDS = 5.0
    const val CROSSFADE_MIN_SECONDS = 2.0
    const val CROSSFADE_MAX_SECONDS = 12.0

    const val PAUSE_FADE_SECONDS = 0.5

    private fun smoothstep(x: Double): Double {
        val c = x.coerceIn(0.0, 1.0)
        return c * c * (3.0 - 2.0 * c)
    }

    /**
     * The AutoMix curve: the outgoing track keeps its low end, the incoming one fades in with
     * the air on top, then the low end swaps over.
     */
    fun automixGains(progress: Double): Pair<Double, Double> {
        val p = progress.coerceIn(0.0, 1.0)
        return when {
            p < 0.35 -> 1.0 to (0.50 * smoothstep(p / 0.35))
            p <= 0.65 -> {
                val swap = smoothstep((p - 0.35) / 0.30)
                (1.0 - 0.60 * swap) to (0.50 + 0.50 * swap)
            }
            else -> {
                val outro = smoothstep((p - 0.65) / 0.35)
                (0.40 * (1.0 - outro)) to 1.0
            }
        }
    }

    /** The plain crossfade: both decks at the same power the whole way. */
    fun crossfadeGains(progress: Double): Pair<Double, Double> {
        val p = progress.coerceIn(0.0, 1.0)
        val theta = p * (PI / 2.0)
        return cos(theta) to sin(theta)
    }

    /** The pause fade: a smooth step down to silence. */
    fun pauseFadeGain(progress: Double): Double {
        val p = progress.coerceIn(0.0, 1.0)
        return 1.0 - smoothstep(p)
    }
}
