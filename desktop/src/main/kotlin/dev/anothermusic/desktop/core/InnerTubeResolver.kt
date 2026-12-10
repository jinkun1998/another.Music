package dev.anothermusic.desktop.core

import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import java.net.URI
import java.net.http.HttpClient
import java.net.http.HttpRequest
import java.net.http.HttpResponse
import java.time.Duration

data class ResolvedStream(val url: String, val durationMillis: Long, val title: String?)

/**
 * Resolves a YouTube Music stream URL. This mirrors what the shared core does on macOS; once the
 * core runs as a service this whole file goes away and the service answers instead.
 */
object InnerTubeResolver {
    const val VISITOR_USER_AGENT =
        "Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:140.0) Gecko/20100101 Firefox/140.0"

    private val VISITOR_PATTERN = Regex("\"(Cg[ts][a-zA-Z0-9_%-]+)\"")

    const val USER_AGENT =
        "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15"

    private val json = Json { ignoreUnknownKeys = true }
    private val client = HttpClient.newBuilder()
        .connectTimeout(Duration.ofSeconds(10))
        .build()

    private data class ClientContext(
        val name: String,
        val version: String,
        val clientId: String,
        val osName: String,
        val osVersion: String,
        val make: String,
        val model: String,
        val userAgent: String
    )

    private val clients = listOf(
        ClientContext("VISIONOS", "0.1", "101", "visionOS", "1.3.21O771", "Apple", "RealityDevice14,1", USER_AGENT),
        ClientContext("ANDROID_VR", "1.61.48", "28", "Android", "12", "Oculus", "Quest 3",
            "com.google.android.apps.youtube.vr.oculus/1.61.48 (Linux; U; Android 12; en_US; Quest 3; Build/SQ3A.220605.009.A1; Cronet/132.0.6808.3)")
    )

    /** YouTube only hands out streams to a client that carries a visitor id. */
    @Volatile
    private var visitorData: String? = null

    private suspend fun visitorData(): String? {
        visitorData?.let { return it }
        return withContext(Dispatchers.IO) {
            val request = HttpRequest.newBuilder(URI.create("https://music.youtube.com/sw.js_data"))
                .header("User-Agent", VISITOR_USER_AGENT)
                .GET()
                .build()
            val body = runCatching {
                client.send(request, HttpResponse.BodyHandlers.ofString()).body()
            }.getOrNull() ?: return@withContext null
            val token = VISITOR_PATTERN.find(body)?.groupValues?.getOrNull(1)
            visitorData = token
            token
        }
    }

    suspend fun resolve(videoId: String): ResolvedStream? = withContext(Dispatchers.IO) {
        val visitor = visitorData()
        for (clientContext in clients) {
            val resolved = runCatching { resolveWith(videoId, clientContext, visitor) }.getOrNull()
            if (resolved != null) return@withContext resolved
        }
        null
    }

    private fun resolveWith(videoId: String, clientContext: ClientContext, visitor: String?): ResolvedStream? {
        val body = buildString {
            append("{\"context\":{\"client\":{")
            append("\"clientName\":\"${clientContext.name}\",")
            append("\"clientVersion\":\"${clientContext.version}\",")
            append("\"osName\":\"${clientContext.osName}\",")
            append("\"osVersion\":\"${clientContext.osVersion}\",")
            append("\"deviceMake\":\"${clientContext.make}\",")
            append("\"deviceModel\":\"${clientContext.model}\",")
            append("\"hl\":\"en\",\"gl\":\"US\"")
            if (visitor != null) append(",\"visitorData\":\"$visitor\"")
            append("}},\"videoId\":\"$videoId\"}")
        }
        val request = HttpRequest.newBuilder(URI.create("https://music.youtube.com/youtubei/v1/player"))
            .header("Content-Type", "application/json")
            .header("User-Agent", clientContext.userAgent)
            .header("X-YouTube-Client-Name", clientContext.clientId)
            .header("X-YouTube-Client-Version", clientContext.version)
            .apply { if (visitor != null) header("X-Goog-Visitor-Id", visitor) }
            .POST(HttpRequest.BodyPublishers.ofString(body))
            .build()
        val response = client.send(request, HttpResponse.BodyHandlers.ofString())
        if (response.statusCode() != 200) return null

        val root = json.parseToJsonElement(response.body()) as? JsonObject ?: return null
        val streamingData = root["streamingData"] as? JsonObject ?: return null
        val formats = streamingData["adaptiveFormats"]?.jsonArray ?: return null

        var bestUrl: String? = null
        var bestBitrate = -1L
        var bestDuration = 0L
        for (element in formats) {
            val format = element.jsonObject
            val mime = format["mimeType"]?.jsonPrimitive?.content.orEmpty()
            val url = format["url"]?.jsonPrimitive?.content
            val isDrc = format["isDrc"]?.jsonPrimitive?.content == "true"
            if (!mime.startsWith("audio/mp4") || url.isNullOrEmpty() || isDrc) continue
            val bitrate = format["averageBitrate"]?.jsonPrimitive?.content?.toLongOrNull()
                ?: format["bitrate"]?.jsonPrimitive?.content?.toLongOrNull()
                ?: 0L
            if (bitrate > bestBitrate) {
                bestBitrate = bitrate
                bestUrl = url
                bestDuration = format["approxDurationMs"]?.jsonPrimitive?.content?.toLongOrNull() ?: 0L
            }
        }
        val title = (root["videoDetails"] as? JsonObject)?.get("title")?.jsonPrimitive?.content
        return bestUrl?.let { ResolvedStream(it, bestDuration, title) }
    }
}
