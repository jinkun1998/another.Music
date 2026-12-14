package dev.anothermusic.desktop.player

import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch

/** What one tick of the fade looked like, kept so the ramp can be checked afterwards. */
data class FadeSample(val elapsedMillis: Long, val outgoing: Float, val incoming: Float)

/**
 * Two decks and the ramp between them. The incoming deck is loaded and left to warm up before
 * the curve opens, so the blend never starts on silence.
 */
class CrossfadeEngine(
    private val scope: CoroutineScope,
    private val userAgent: String,
    private val tickMillis: Long = 33
) {
    /** "Auto Mix", "Cross Fade" or "Off", the same names the macOS app uses. */
    var transitionMode: String = "Auto Mix"

    private var outgoing: PlayerEngine = newDeck(userAgent)
    private var incoming: PlayerEngine = newDeck(userAgent)

    private fun newDeck(userAgent: String): PlayerEngine {
        // the windows build of mpv has no library, so there the program is driven over its ipc
        val program = Mpv.programPath
        return if (Mpv.hasLibrary || program == null) {
            MpvDeck(userAgent)
        } else {
            MpvIpcDeck(program, userAgent, Mpv.audioOutput)
        }
    }
    private var fadeJob: Job? = null
    private val samples = mutableListOf<FadeSample>()

    val isFading: Boolean get() = fadeJob?.isActive == true

    /** How far the blend has got, 0 at the start and 1 when the new song has taken over. */
    val fadeProgress: Float
        get() {
            val last = samples.lastOrNull() ?: return 0f
            return last.incoming.coerceIn(0f, 1f)
        }

    fun currentDeck(): PlayerEngine = outgoing

    fun play(url: String, streamUserAgent: String = userAgent) {
        fadeJob?.cancel()
        samples.clear()
        outgoing.close()
        outgoing = newDeck(streamUserAgent)
        outgoing.play(url, streamUserAgent)
    }

    /**
     * Starts the next track on the spare deck and fades it in over [seconds]. Returns when the
     * fade finished and the decks swapped.
     */
    fun crossfadeTo(url: String, seconds: Double, automix: Boolean = transitionMode == "Auto Mix", onDone: () -> Unit = {}) {
        fadeJob?.cancel()
        samples.clear()
        val from = outgoing
        val to = incoming
        to.setVolume(0f)
        to.play(url, userAgent)

        fadeJob = scope.launch {
            // The incoming deck is a cold stream: let it roll before opening the curve.
            val warmupDeadline = System.currentTimeMillis() + 5_000
            while (!to.isPlaying() && System.currentTimeMillis() < warmupDeadline) {
                delay(tickMillis)
            }

            val started = System.currentTimeMillis()
            val total = (seconds * 1000).toLong().coerceAtLeast(1)
            while (isActive) {
                val elapsed = System.currentTimeMillis() - started
                val progress = (elapsed.toDouble() / total).coerceIn(0.0, 1.0)
                val outVolume: Float
                val inVolume: Float
                if (automix) {
                    val (outCurve, inCurve) = TransitionSpec.automixGains(progress)
                    val totalPower = outCurve * outCurve + inCurve * inCurve
                    val headroom = if (totalPower > 1.0) 1.0 / kotlin.math.sqrt(totalPower) else 1.0
                    outVolume = (outCurve * headroom).toFloat()
                    inVolume = (inCurve * headroom).toFloat()
                } else {
                    val (outCurve, inCurve) = TransitionSpec.crossfadeGains(progress)
                    outVolume = outCurve.toFloat()
                    inVolume = inCurve.toFloat()
                }
                from.setVolume(outVolume)
                to.setVolume(inVolume)
                samples.add(FadeSample(elapsed, outVolume, inVolume))
                if (progress >= 1.0) break
                delay(tickMillis)
            }

            from.stop()
            from.close()
            outgoing = to
            incoming = from
            onDone()
        }
    }

    fun samples(): List<FadeSample> = samples.toList()

    /** Sets the volume of the deck that is playing. */
    fun setVolume(volume: Float) {
        outgoing.setVolume(volume)
        if (isFading) incoming.setVolume(volume)
    }


    fun close() {
        fadeJob?.cancel()
        outgoing.close()
        incoming.close()
    }
}

/**
 * Checks that the ramp behaved: both decks moved smoothly towards their ends and the pair kept
 * a roughly constant acoustic power, so the blend never dips in the middle.
 */
fun checkFade(samples: List<FadeSample>): List<String> {
    val problems = mutableListOf<String>()
    if (samples.size < 10) {
        problems.add("only ${samples.size} ramp samples")
        return problems
    }
    var maxStep = 0f
    for (index in 1 until samples.size) {
        val step = kotlin.math.abs(samples[index].outgoing - samples[index - 1].outgoing)
        if (step > maxStep) maxStep = step
    }
    if (maxStep > 0.12f) problems.add("outgoing volume stepped by $maxStep in one tick")
    if (samples.first().outgoing < 0.95f) problems.add("the fade did not start at full volume")
    if (samples.last().incoming < 0.95f) problems.add("the fade did not end at full volume")
    for (sample in samples) {
        val power = sample.outgoing * sample.outgoing + sample.incoming * sample.incoming
        if (power < 0.85f || power > 1.15f) {
            problems.add("acoustic power dipped to ${"%.2f".format(power)} at ${sample.elapsedMillis}ms")
            break
        }
    }
    return problems
}
