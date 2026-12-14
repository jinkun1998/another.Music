package dev.anothermusic.desktop.player

import com.sun.jna.Pointer
import java.util.Locale

/** One libmpv instance: a single deck in the crossfade. */
class MpvDeck(userAgent: String) : PlayerEngine {
    private val handle: Pointer
    private var closed = false

    init {
        Mpv.useCLocale()
        handle = Mpv.lib.mpv_create() ?: error("mpv_create failed")
        // mpv only accepts options before it is initialized
        Mpv.lib.mpv_set_option_string(handle, "terminal", "no")
        Mpv.lib.mpv_set_option_string(handle, "video", "no")
        Mpv.lib.mpv_set_option_string(handle, "audio-display", "no")
        Mpv.lib.mpv_set_option_string(handle, "idle", "yes")
        // googlevideo rejects requests without a browser user agent
        Mpv.lib.mpv_set_option_string(handle, "user-agent", userAgent)
        Mpv.lib.mpv_set_option_string(handle, "volume", "0")
        Mpv.lib.mpv_set_option_string(handle, "ao", Mpv.audioOutput)
        check(Mpv.lib.mpv_initialize(handle) >= 0) { "mpv_initialize failed" }
    }

    override fun play(url: String, userAgent: String) {
        Mpv.lib.mpv_command_string(handle, "loadfile ${quote(url)} replace")
    }

    override fun pause() {
        Mpv.lib.mpv_command_string(handle, "set pause yes")
    }

    override fun resume() {
        Mpv.lib.mpv_command_string(handle, "set pause no")
    }

    override fun stop() {
        Mpv.lib.mpv_command_string(handle, "stop")
    }

    override fun setVolume(volume: Float) {
        val percent = volume.coerceIn(0f, 1f) * 100f
        Mpv.lib.mpv_set_property_string(handle, "volume", String.format(Locale.ROOT, "%.3f", percent))
    }

    override fun seekTo(seconds: Double) {
        Mpv.lib.mpv_command_string(handle, "seek ${seconds.coerceAtLeast(0.0)} absolute")
    }

    override fun positionSeconds(): Double? = property("time-pos")?.toDoubleOrNull()

    override fun durationSeconds(): Double? = property("duration")?.toDoubleOrNull()

    /** True once the stream actually has audio coming out, not just a loaded file. */
    override fun isPlaying(): Boolean {
        if (property("pause") == "yes") return false
        val position = positionSeconds() ?: return false
        return position > 0.0
    }

    override fun close() {
        if (closed) return
        closed = true
        Mpv.lib.mpv_destroy(handle)
    }

    private fun property(name: String): String? {
        val pointer = Mpv.lib.mpv_get_property_string(handle, name) ?: return null
        val value = pointer.getString(0)
        Mpv.lib.mpv_free(pointer)
        return value
    }

    private fun quote(value: String): String = "\"" + value.replace("\\", "\\\\").replace("\"", "\\\"") + "\""
}
