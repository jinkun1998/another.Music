package dev.anothermusic.desktop.player

import com.sun.jna.Library
import com.sun.jna.Native
import com.sun.jna.Pointer
import com.sun.jna.WString
import com.sun.jna.ptr.IntByReference
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import java.io.BufferedReader
import java.io.BufferedInputStream
import java.io.BufferedWriter
import java.io.IOException
import java.io.InputStream
import java.io.InputStreamReader
import java.io.OutputStream
import java.io.OutputStreamWriter
import java.net.StandardProtocolFamily
import java.net.UnixDomainSocketAddress
import java.nio.channels.Channels
import java.nio.channels.SocketChannel
import java.nio.file.Files
import java.nio.file.Path
import java.util.UUID
import java.util.Locale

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
    private val ipcLock = Any()
    private var process: Process? = null
    private var channel: SocketChannel? = null
    private var windowsPipe: WindowsPipe? = null
    private var input: InputStream? = null
    private var output: OutputStream? = null
    private var writer: BufferedWriter? = null
    private var reader: BufferedReader? = null
    private var endpointPath: String? = null
    private var nextId = 1
    @Volatile private var requestedVolume = 0f
    @Volatile private var processExitCode: Int? = null
    @Volatile private var processError = ""

    override fun play(url: String, userAgent: String) {
        start(userAgent)
        command("set", "user-agent", userAgent)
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
        val percent = volume.coerceIn(0f, 1f) * 100f
        requestedVolume = volume.coerceIn(0f, 1f)
        if (process != null) {
            command("set", "volume", String.format(Locale.ROOT, "%.3f", percent))
        }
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
        processExitCode = processExitCode ?: process?.let { runCatching { it.exitValue() }.getOrNull() }
        try {
            writer?.close()
            reader?.close()
            channel?.close()
            windowsPipe?.close()
        } catch (_: Exception) {
        }
        process?.destroy()
        channel = null
        windowsPipe = null
        input = null
        output = null
        process = null
        writer = null
        reader = null
        endpointPath?.let { path ->
            if (!path.startsWith("\\\\.\\pipe\\")) {
                runCatching { Files.deleteIfExists(Path.of(path)) }
            }
        }
        endpointPath = null
    }

    private fun start(userAgent: String) {
        if (process != null && (channel?.isConnected == true || windowsPipe != null)) return
        close()
        val endpoint = ipcEndpoint()
        endpointPath = endpoint.argument
        val started = try {
            ProcessBuilder(
                mpvPath,
                "--no-config",
                "--idle=yes",
                "--terminal=no",
                "--video=no",
                "--audio-display=no",
                "--ytdl=no",
                "--demuxer=lavf",
                "--keep-open=yes",
                "--input-ipc-server=${endpoint.argument}",
                "--ao=$audioOutput",
                "--user-agent=$userAgent",
                "--volume=${String.format(Locale.ROOT, "%.3f", requestedVolume * 100f)}"
            ).redirectError(ProcessBuilder.Redirect.PIPE).start()
        } catch (error: Exception) {
            throw error
        }
        process = started
        started.onExit().thenAccept { finished -> processExitCode = finished.exitValue() }
        Thread {
            runCatching {
                started.errorStream.bufferedReader(Charsets.UTF_8).use { reader ->
                    reader.forEachLine { line ->
                        if (processError.length < 8_192) {
                            processError += if (processError.isEmpty()) line else "\n$line"
                        }
                    }
                }
            }
        }.apply {
            isDaemon = true
            name = "mpv-error-reader"
            start()
        }

        try {
            connect(endpoint)
        } catch (error: Exception) {
            val exitCode = runCatching { started.exitValue() }.getOrNull()
            val detail = processError.trim()
            close()
            throw IOException(
                listOfNotNull(error.message, detail.takeIf { it.isNotBlank() }, exitCode?.let { "mpv exit $it" })
                    .joinToString(": "),
                error
            )
        }
        setVolume(requestedVolume)
    }

    private fun connect(endpoint: IpcEndpoint): Boolean {
        var lastError: Exception? = null
        repeat(100) {
            try {
                if (endpoint.windows) {
                    val pipe = WindowsPipe.connect(endpoint.argument)
                    windowsPipe = pipe
                    input = BufferedInputStream(pipe.input)
                    output = pipe.output
                } else {
                    val opened = SocketChannel.open(StandardProtocolFamily.UNIX)
                    opened.connect(UnixDomainSocketAddress.of(endpoint.argument))
                    channel = opened
                    input = BufferedInputStream(Channels.newInputStream(opened))
                    output = Channels.newOutputStream(opened)
                }
                writer = BufferedWriter(OutputStreamWriter(output!!, Charsets.UTF_8))
                reader = BufferedReader(InputStreamReader(input!!, Charsets.UTF_8))
                return true
            } catch (error: Exception) {
                lastError = error
                channel?.close()
                channel = null
                windowsPipe?.close()
                windowsPipe = null
                Thread.sleep(100)
            }
        }
        throw IOException("mpv did not open its IPC endpoint ${endpoint.argument}", lastError)
    }

    private fun ipcEndpoint(): IpcEndpoint {
        val id = UUID.randomUUID().toString()
        val windows = System.getProperty("os.name").orEmpty().contains("Windows")
        return if (windows) {
            IpcEndpoint("\\\\.\\pipe\\anothermusic-$id", windows = true)
        } else {
            IpcEndpoint("/tmp/anothermusic-mpv-$id.sock", windows = false)
        }
    }

    private fun command(vararg parts: String) {
        if (parts.firstOrNull() != "loadfile") {
            val payload = buildJsonObject {
                put("command", kotlinx.serialization.json.JsonArray(parts.map { JsonPrimitive(it) }))
                put("async", JsonPrimitive(true))
            }
            synchronized(ipcLock) { write(payload) }
            return
        }
        val response = request(parts.toList()) ?: return
        val error = response["error"]?.jsonPrimitive?.contentOrNull
        if (!error.isNullOrBlank() && error != "success") {
            throw IOException("mpv rejected ${parts.firstOrNull().orEmpty()}: $error")
        }
    }

    private fun request(parts: List<String>): JsonObject? {
        if (writer == null || process == null) return null
        val id = nextId++
        val payload = buildJsonObject {
            put("command", kotlinx.serialization.json.JsonArray(parts.map { JsonPrimitive(it) }))
            put("request_id", JsonPrimitive(id))
        }
        try {
            synchronized(ipcLock) {
                write(payload)
                while (true) {
                    val line = readLine() ?: return null
                    val parsed = runCatching { json.parseToJsonElement(line).jsonObject }.getOrNull()
                    if (parsed != null && parsed["request_id"]?.jsonPrimitive?.contentOrNull == id.toString()) {
                        return parsed
                    }
                }
            }
        } catch (error: IOException) {
            if (writer == null || process == null) return null
            val exit = processExitCode?.let { "mpv exit $it" }
            val detail = processError.trim().takeIf { it.isNotBlank() }
            throw IOException(
                listOfNotNull(error.message, exit, detail).joinToString(": "),
                error
            )
        }
    }

    private fun property(name: String): String? {
        return request(listOf("get_property", name))?.get("data")?.jsonPrimitive?.contentOrNull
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

private data class IpcEndpoint(val argument: String, val windows: Boolean)

private interface WindowsPipeApi : Library {
    fun CreateFileW(
        fileName: WString,
        desiredAccess: Int,
        shareMode: Int,
        securityAttributes: Pointer?,
        creationDisposition: Int,
        flagsAndAttributes: Int,
        templateFile: Pointer?
    ): Pointer?

    fun ReadFile(
        file: Pointer,
        buffer: ByteArray?,
        bytesToRead: Int,
        bytesRead: IntByReference,
        overlapped: Pointer?
    ): Boolean

    fun WriteFile(
        file: Pointer,
        buffer: ByteArray?,
        bytesToWrite: Int,
        bytesWritten: IntByReference,
        overlapped: Pointer?
    ): Boolean

    fun CloseHandle(handle: Pointer): Boolean
}

private class WindowsPipe private constructor(
    private val api: WindowsPipeApi,
    private val handle: Pointer,
    private val path: String
) {
    val input: InputStream = object : InputStream() {
        private val buffer = ByteArray(8192)

        override fun read(): Int {
            val count = read(buffer, 0, 1)
            return if (count < 0) -1 else buffer[0].toInt() and 0xff
        }

        override fun read(target: ByteArray, offset: Int, length: Int): Int {
            if (length == 0) return 0
            val count = IntByReference()
            val readSize = minOf(length, buffer.size)
            if (!api.ReadFile(handle, buffer, readSize, count, null)) return -1
            val read = count.value
            if (read == 0) return -1
            System.arraycopy(buffer, 0, target, offset, minOf(length, read))
            return minOf(length, read)
        }
    }

    val output: OutputStream = object : OutputStream() {
        override fun write(value: Int) {
            write(byteArrayOf(value.toByte()), 0, 1)
        }

        override fun write(source: ByteArray, offset: Int, length: Int) {
            var writtenTotal = 0
            while (writtenTotal < length) {
                val count = IntByReference()
                val chunk = source.copyOfRange(offset + writtenTotal, offset + length)
                if (!api.WriteFile(handle, chunk, chunk.size, count, null)) {
                    throw IOException(
                        "could not write to the mpv pipe $path (Windows error ${Native.getLastError()})"
                    )
                }
                if (count.value <= 0) throw IOException("the mpv pipe stopped accepting writes")
                writtenTotal += count.value
            }
        }
    }

    fun close() {
        api.CloseHandle(handle)
    }

    companion object {
        private val api: WindowsPipeApi by lazy { Native.load("kernel32", WindowsPipeApi::class.java) }

        fun connect(path: String): WindowsPipe {
            val client = api.CreateFileW(
                WString(path),
                0xC0000000.toInt(),
                3,
                null,
                3,
                0,
                null
            )
            if (client == null || Pointer.nativeValue(client) == -1L) {
                throw IOException("could not connect the mpv pipe $path (Windows error ${Native.getLastError()})")
            }
            return WindowsPipe(api, client, path)
        }

    }
}
