package dev.anothermusic.desktop.player

/**
 * The one contract every audio backend has to fill. The macOS app plays through AVPlayer and
 * the desktop app plays through libmpv, so both sides speak this and nothing else.
 */
interface PlayerEngine {
    /** Loads a stream and starts playing it. */
    fun play(url: String, userAgent: String)

    fun pause()
    fun resume()
    fun stop()

    /** 0..1 */
    fun setVolume(volume: Float)

    /** Moves the playhead to a position in seconds. */
    fun seekTo(seconds: Double)

    /** True once the deck is actually rolling, so the blend can wait for it. */
    fun isPlaying(): Boolean

    fun positionSeconds(): Double?
    fun durationSeconds(): Double?

    fun close()
}
