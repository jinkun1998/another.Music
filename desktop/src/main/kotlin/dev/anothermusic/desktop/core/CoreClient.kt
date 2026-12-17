package dev.anothermusic.desktop.core

import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.TimeoutCancellationException
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeout
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.put
import kotlinx.serialization.json.jsonPrimitive
import java.io.BufferedReader
import java.io.InputStreamReader
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.atomic.AtomicLong

/**
 * Talks to the shared Swift core. The core runs as a child process and answers one JSON object
 * per line, so the desktop app uses the same resolving, lyrics and library logic the macOS app
 * runs instead of keeping a second copy of it.
 */
class CoreClient(private val coreBinary: String) {
    private val json = Json { ignoreUnknownKeys = true }
    private val pending = ConcurrentHashMap<String, CompletableDeferred<JsonElement>>()
    private val nextId = AtomicLong(1)

    private var process: Process? = null
    private var reader: Thread? = null
    private var errorReader: Thread? = null
    @Volatile private var lastError: String = ""

    @Synchronized
    fun start() {
        if (process != null) return
        val builder = ProcessBuilder(coreBinary)
        builder.redirectErrorStream(false)
        val started = builder.start()
        process = started
        reader = Thread {
            BufferedReader(InputStreamReader(started.inputStream, Charsets.UTF_8)).use { input ->
                while (true) {
                    val line = input.readLine() ?: break
                    handle(line)
                }
            }
            // the core is gone, so nothing is going to answer
            val detail = lastError.takeIf { it.isNotBlank() }?.let { ": $it" }.orEmpty()
            pending.values.forEach { it.completeExceptionally(IllegalStateException("the core stopped$detail")) }
            pending.clear()
        }.apply {
            isDaemon = true
            name = "core-reader"
            start()
        }
        errorReader = Thread {
            BufferedReader(InputStreamReader(started.errorStream, Charsets.UTF_8)).use { input ->
                input.forEachLine { line -> lastError = line }
            }
        }.apply {
            isDaemon = true
            name = "core-error-reader"
            start()
        }
    }

    @Synchronized
    fun stop() {
        process?.destroy()
        process = null
        reader = null
        errorReader = null
    }

    suspend fun request(method: String, params: JsonObject = buildJsonObject { }): JsonElement {
        start()
        val id = nextId.getAndIncrement().toString()
        val deferred = CompletableDeferred<JsonElement>()
        pending[id] = deferred
        val request = buildJsonObject {
            put("id", id)
            put("method", method)
            put("params", params)
        }
        val payload = (json.encodeToString(JsonElement.serializer(), request) + "\n").toByteArray(Charsets.UTF_8)
        val process = process ?: error("the core is not running")
        try {
            synchronized(process) {
                process.outputStream.write(payload)
                process.outputStream.flush()
            }
        } catch (error: Exception) {
            pending.remove(id)?.completeExceptionally(error)
            val exitCode = runCatching { process.exitValue() }.getOrNull()
            throw IllegalStateException("cannot talk to the shared core at $coreBinary (exit $exitCode)", error)
        }
        return try {
            withTimeout(30_000) { deferred.await() }
        } catch (error: TimeoutCancellationException) {
            pending.remove(id)
            throw IllegalStateException("the shared core did not answer $method within 30 seconds", error)
        }
    }

    private fun handle(line: String) {
        val parsed = runCatching { json.parseToJsonElement(line).jsonObject }.getOrNull() ?: return
        val id = parsed["id"]?.jsonPrimitive?.content ?: return
        val waiter = pending.remove(id) ?: return
        val error = parsed["error"]?.jsonPrimitive?.content
        if (error != null) {
            waiter.completeExceptionally(IllegalStateException(error))
        } else {
            waiter.complete(parsed["result"] ?: kotlinx.serialization.json.JsonNull)
        }
    }
}
