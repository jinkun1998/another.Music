package dev.anothermusic.desktop.core

import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.int
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.put
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.longOrNull

data class ResolvedStream(
    val url: String,
    val durationMillis: Long,
    val title: String? = null,
    val userAgent: String = ""
)

data class CoreSection(
    val id: String,
    val title: String,
    val items: List<CoreSong>
)

data class CoreSong(
    val id: String,
    val title: String,
    val artist: String,
    val album: String? = null,
    val durationSeconds: Int? = null,
    val thumbnail: String? = null
)

/** The desktop app's view of the shared core. */
class CoreResolver(private val client: CoreClient) {

    /** The user agent the streams need, handed over by the core. */
    var userAgent: String = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15"

    suspend fun search(query: String): List<CoreSong> {
        val result = client.request("search", buildJsonObject { put("query", query) })
        return (result as? JsonArray)?.map { it.jsonObject.toSong() } ?: emptyList()
    }

    suspend fun home(): List<CoreSection> {
        val result = client.request("home")
        return (result as? JsonArray)?.mapNotNull { element ->
            val obj = element.jsonObject
            val id = obj["id"]?.jsonPrimitive?.content ?: return@mapNotNull null
            val title = obj["title"]?.jsonPrimitive?.content ?: return@mapNotNull null
            val items = (obj["items"] as? JsonArray)?.map { it.jsonObject.toSong() } ?: emptyList()
            CoreSection(id = id, title = title, items = items)
        } ?: emptyList()
    }

    suspend fun resolve(videoId: String): ResolvedStream? {
        val result = client.request("resolveStream", buildJsonObject { put("videoId", videoId) })
        val obj = result as? JsonObject ?: return null
        val url = obj["url"]?.jsonPrimitive?.content ?: return null
        obj["userAgent"]?.jsonPrimitive?.content?.let { userAgent = it }
        return ResolvedStream(
            url = url,
            durationMillis = obj["durationMs"]?.jsonPrimitive?.longOrNull ?: 0,
            title = obj["title"]?.jsonPrimitive?.content,
            userAgent = obj["userAgent"]?.jsonPrimitive?.content.orEmpty()
        )
    }

    suspend fun lyrics(videoId: String, title: String, artist: String, durationSeconds: Int): List<Pair<Long, String>> {
        val result = client.request("lyrics", buildJsonObject {
            put("videoId", videoId)
            put("title", title)
            put("artist", artist)
            put("durationSec", durationSeconds)
        })
        return (result as? JsonArray)?.map { line ->
            val obj = line.jsonObject
            (obj["timeMs"]?.jsonPrimitive?.longOrNull ?: 0L) to (obj["text"]?.jsonPrimitive?.content ?: "")
        } ?: emptyList()
    }

    private fun JsonObject.toSong() = CoreSong(
        id = this["id"]?.jsonPrimitive?.contentOrNull.orEmpty(),
        title = this["title"]?.jsonPrimitive?.contentOrNull.orEmpty(),
        artist = this["artist"]?.jsonPrimitive?.contentOrNull.orEmpty(),
        album = this["album"]?.jsonPrimitive?.contentOrNull,
        durationSeconds = this["duration"]?.jsonPrimitive?.contentOrNull?.toIntOrNull(),
        thumbnail = this["thumbnail"]?.jsonPrimitive?.contentOrNull
    )
}
