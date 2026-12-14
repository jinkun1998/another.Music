package dev.anothermusic.desktop.player

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import java.io.BufferedReader
import java.io.InputStreamReader
import java.net.ServerSocket
import java.net.Socket

/**
 * Drives mpv as a child process over its json ipc socket.
 *
 * The windows build of mpv ships as a program and not as a library, so the library cannot be
 * linked there. The ipc works the same on every system, so this is also the way to play when
 * the library is not installed.
 */
class MpvIpcDeck(
    private val mpvPath: String,
    userAgent: String,
    private val audioOutput: String = "auto"
) : PlayerEngine {
    private val json = Json { ignoreUnknownKeys = true }
    private var process: Process? = null
    private var socket: Socket? = null
    private var writer: java.io.BufferedWriter? = null
    private var reader: BufferedReader? = null
    private var nextId = 1

    override fun play(url: String, userAgent: String) {
        start(userAgent)
        command("loadfile", url, "replace")
    }

    override fun pause() {
        command("set", "pause", "yes")
    }

    override fun resume() {
        command("set", "pause", "no")
    }

    override fun stop() {
        command("stop")
    }

    override fun setVolume(volume: Float) {
        command("set", "volume", (volume.coerceIn(0f, 1f) * 100).toInt().toString())
    }

    override fun seekTo(seconds: Double) {
        command("seek", seconds.coerceAtLeast(0.0).toString(), "absolute")
    }

    override fun isPlaying(): Boolean {
        val pause = property("pause") ?: return false
        return pause == "false" && (positionSeconds() ?: 0.0) > 0.0
    }

    override fun positionSeconds(): Double? = property("time-pos")?.toDoubleOrNull()

    override fun durationSeconds(): Double? = property("duration")?.toDoubleOrNull()

    override fun close() {
        try {
            socket?.close()
        } catch (_: Exception) {
        }
        process?.destroy()
        socket = null
        process = null
        writer = null
        reader = null
    }

    private fun start(userAgent: String) {
        if (process != null && socket?.isConnected == true) return
        close()
        val port = freePort()
        val started = ProcessBuilder(
            mpvPath,
            "--no-config",
            "--idle=yes",
            "--no-terminal",
            "--keep-open=yes",
            "--input-ipc-server=127.0.0.1:$port",
            "--ao=$audioOutput",
            "--user-agent=$userAgent",
            "--volume=0"
        ).redirectErrorStream(false).start()
        process = started

        val connected = waitForSocket(port)
        socket = connected
        writer = connected?.getOutputStream()?.bufferedWriter()
        val stream: java.io.InputStream = connected?.getInputStream() ?: java.io.InputStream.nullInputStream()
        reader = BufferedReader(InputStreamReader(stream))
    }

    private fun waitForSocket(port: Int): Socket? {
        repeat(100) {
            try {
                return Socket("127.0.0.1", port).apply { soTimeout = 2000 }
            } catch (_: Exception) {
                Thread.sleep(100)
            }
        }
        return null
    }

    private fun freePort(): Int = ServerSocket(0).use { it.localPort }

    private fun command(vararg parts: String) {
        val id = nextId++
        val payload = buildJsonObject {
            put("command", kotlinx.serialization.json.JsonArray(parts.map { JsonPrimitive(it) }))
            put("request_id", JsonPrimitive(id))
        }
        write(payload)
    }

    private fun property(name: String): String? {
        val id = nextId++
        val payload = buildJsonObject {
            put("command", kotlinx.serialization.json.JsonArray(listOf(JsonPrimitive("get_property"), JsonPrimitive(name))))
            put("request_id", JsonPrimitive(id))
        }
        write(payload)
        // the answer comes back as an event, so read until the matching one shows up
        repeat(50) {
            val line = readLine() ?: return null
            val parsed = runCatching { json.parseToJsonElement(line).jsonObject }.getOrNull()
            if (parsed != null) {
                val replyId = parsed["request_id"]?.jsonPrimitive?.content
                if (replyId == id.toString()) {
                    return parsed["data"]?.jsonPrimitive?.content
                }
            }
        }
        return null
    }

    private fun write(payload: JsonObject) {
        val out = writer ?: return
        synchronized(out) {
            out.write(json.encodeToString(JsonObject.serializer(), payload))
            out.write("\n")
            out.flush()
        }
    }

    private fun readLine(): String? = reader?.readLine()
}
