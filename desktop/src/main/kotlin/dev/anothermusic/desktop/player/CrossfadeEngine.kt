package dev.anothermusic.desktop.player

import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.ensureActive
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

    private var outgoing: PlayerEngine? = null
    private var incoming: PlayerEngine? = null
    private var outputVolume = 1f

    private fun newDeck(userAgent: String): PlayerEngine {
        // the windows build of mpv has no library, so there the program is driven over its ipc
        val program = Mpv.programPath
        val linux = System.getProperty("os.name").orEmpty().contains("Linux")
        return if (linux && program != null) {
            MpvIpcDeck(program, userAgent, Mpv.audioOutput)
        } else if (Mpv.hasLibrary || program == null) {
            MpvDeck(userAgent)
        } else {
            MpvIpcDeck(program, userAgent, Mpv.audioOutput)
        }
    }
    private var fadeJob: Job? = null
    private var pauseJob: Job? = null
    private val samples = mutableListOf<FadeSample>()

    val isFading: Boolean get() = fadeJob?.isActive == true

    /** How far the blend has got, 0 at the start and 1 when the new song has taken over. */
    val fadeProgress: Float
        get() {
            if (!isFading) return 0f
            val last = samples.lastOrNull() ?: return 0f
            return last.incoming.coerceIn(0f, 1f)
        }

    fun currentDeck(): PlayerEngine? = outgoing

    fun play(url: String, streamUserAgent: String = userAgent) {
        fadeJob?.cancel()
        pauseJob?.cancel()
        samples.clear()
        outgoing?.close()
        incoming?.close()
        outgoing = null
        incoming = null
        newDeck(streamUserAgent).also { deck ->
            outgoing = deck
            deck.setVolume(outputVolume)
            deck.play(url, streamUserAgent)
        }
    }

    /**
     * Starts the next track on the spare deck and fades it in over [seconds]. Returns when the
     * fade finished and the decks swapped.
     */
    fun crossfadeTo(
        url: String,
        seconds: Double,
        automix: Boolean = transitionMode == "Auto Mix",
        streamUserAgent: String = userAgent,
        onDone: () -> Unit = {}
    ) {
        fadeJob?.cancel()
        samples.clear()
        val from = outgoing ?: newDeck(userAgent).also { outgoing = it }
        val to = incoming ?: newDeck(streamUserAgent).also { incoming = it }
        to.setVolume(0f)
        to.play(url, streamUserAgent)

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
                    outVolume = (outCurve * headroom * outputVolume).toFloat()
                    inVolume = (inCurve * headroom * outputVolume).toFloat()
                } else {
                    val (outCurve, inCurve) = TransitionSpec.crossfadeGains(progress)
                    outVolume = (outCurve * outputVolume).toFloat()
                    inVolume = (inCurve * outputVolume).toFloat()
                }
                from.setVolume(outVolume)
                to.setVolume(inVolume)
                samples.add(FadeSample(elapsed, outVolume, inVolume))
                if (progress >= 1.0) break
                delay(tickMillis)
            }

            ensureActive()
            outgoing = to
            incoming = null
            from.stop()
            from.close()
            to.setVolume(outputVolume)
            onDone()
        }
    }

    fun samples(): List<FadeSample> = samples.toList()

    /** Sets the volume of the deck that is playing. */
    fun setVolume(volume: Float) {
        outputVolume = volume.coerceIn(0f, 1f)
        if (!isFading && pauseJob?.isActive != true) outgoing?.setVolume(outputVolume)
    }

    fun pause(seconds: Double = TransitionSpec.PAUSE_FADE_SECONDS) {
        pauseJob?.cancel()
        fadeJob?.cancel()
        samples.clear()
        incoming?.pause()
        val deck = outgoing ?: return
        pauseJob = scope.launch {
            val started = System.currentTimeMillis()
            val total = (seconds * 1000).toLong().coerceAtLeast(1)
            while (isActive) {
                val progress = ((System.currentTimeMillis() - started).toDouble() / total).coerceIn(0.0, 1.0)
                deck.setVolume((outputVolume * TransitionSpec.pauseFadeGain(progress)).toFloat())
                if (progress >= 1.0) break
                delay(tickMillis)
            }
            ensureActive()
            deck.pause()
            deck.setVolume(outputVolume)
        }
    }

    fun resume() {
        pauseJob?.cancel()
        outgoing?.setVolume(outputVolume)
        outgoing?.resume()
    }

    fun stop() {
        pauseJob?.cancel()
        fadeJob?.cancel()
        samples.clear()
        outgoing?.stop()
        incoming?.stop()
    }

    fun close() {
        pauseJob?.cancel()
        fadeJob?.cancel()
        outgoing?.close()
        incoming?.close()
        outgoing = null
        incoming = null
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
