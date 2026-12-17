package dev.anothermusic.desktop.core

import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.put

data class CoreLibrary(
    val liked: List<CoreSong>,
    val history: List<CoreSong>,
    val username: String?
)

/**
 * The library, read and written through the shared core, so the file format and the merge
 * rules are the same on every platform.
 */
class CoreLibraryStore(private val client: CoreClient) {

    /** The file as it was read, so writing back only touches what changed. */
    private var lastSnapshot: JsonObject? = null

    suspend fun read(path: String): CoreLibrary? {
        val result = client.request("libraryRead", buildJsonObject { put("path", path) })
        val obj = result as? JsonObject ?: return null
        lastSnapshot = obj
        val liked = (obj["likedSongs"] as? JsonArray)?.map { it.jsonObject.toSong() } ?: emptyList()
        val history = (obj["history"] as? JsonArray)?.map { it.jsonObject.toSong() } ?: emptyList()
        return CoreLibrary(liked = liked, history = history, username = obj["username"]?.jsonPrimitive?.contentOrNull)
    }

    suspend fun write(path: String, library: CoreLibrary) {
        // The file holds more than this app knows about, so only the two lists are replaced.
        val snapshot = buildJsonObject {
            lastSnapshot?.forEach { (key, value) -> put(key, value) }
            put("schemaVersion", 2)
            put("username", library.username ?: "User")
            put("likedSongs", JsonArray(library.liked.map { it.toJson() }))
            put("history", JsonArray(library.history.map { it.toJson() }))
        }
        client.request("libraryWrite", buildJsonObject {
            put("path", path)
            put("snapshot", snapshot)
        })
        lastSnapshot = snapshot
    }
}

private fun CoreSong.toJson(): JsonObject = buildJsonObject {
    put("id", id)
    put("title", title)
    put("artist", artist)
    put("kind", kind)
    browseId?.let { put("browseId", it) }
    album?.let { put("album", it) }
    durationSeconds?.let { put("duration", it) }
    thumbnail?.let { put("thumbnail", it) }
}

private fun JsonObject.toSong() = CoreSong(
    id = this["id"]?.jsonPrimitive?.contentOrNull.orEmpty(),
    title = this["title"]?.jsonPrimitive?.contentOrNull.orEmpty(),
    artist = this["artist"]?.jsonPrimitive?.contentOrNull.orEmpty(),
    album = this["album"]?.jsonPrimitive?.contentOrNull,
    durationSeconds = this["duration"]?.jsonPrimitive?.contentOrNull?.toIntOrNull(),
    thumbnail = this["thumbnail"]?.jsonPrimitive?.contentOrNull,
    kind = this["kind"]?.jsonPrimitive?.contentOrNull ?: "song",
    browseId = this["browseId"]?.jsonPrimitive?.contentOrNull
)
