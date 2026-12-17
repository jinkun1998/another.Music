package dev.anothermusic.desktop.core

import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.int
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

data class ResolvedLink(
    val url: String,
    val title: String? = null,
    val artist: String? = null,
    val exact: Boolean = false,
    val via: String? = null,
    val resolver: String? = null
)

data class CoreSection(
    val id: String,
    val title: String,
    val label: String? = null,
    val isTrackGrid: Boolean = false,
    val items: List<CoreSong>
)

data class CoreSong(
    val id: String,
    val title: String,
    val artist: String,
    val album: String? = null,
    val durationSeconds: Int? = null,
    val thumbnail: String? = null,
    val kind: String = "song",
    val browseId: String? = null
)

data class CoreCollection(
    val title: String,
    val artist: String,
    val thumbnail: String? = null,
    val tracks: List<CoreSong>
)

data class CoreFamilyApp(
    val id: String,
    val name: String,
    val subtitle: String,
    val symbolName: String,
    val accentHex: String,
    val downloadURL: String
)

data class CoreAppMetadata(
    val name: String = "anotherMusic",
    val tagline: String = "Sleek music player with synced lyrics & AutoMix",
    val familyName: String = "another.*",
    val navigationSections: List<String> = listOf("Home", "Search", "Library", "Account"),
    val transitionModes: List<String> = listOf("Auto Mix", "Cross Fade", "Off"),
    val repeatModes: List<String> = listOf("Off", "All", "One"),
    val sleepTimerOptions: List<String> = listOf("Off", "15 min", "30 min", "45 min", "60 min", "End of track"),
    val searchFilters: List<String> = listOf("All", "Songs", "Videos", "Albums", "Artists", "Playlists"),
    val compatibility: String = "Compatible with Mochy Music & YouTube InnerTube",
    val mochyCredit: String = "Built on top of Mochy Music by realidkroo.",
    val mochyURL: String = "https://github.com/realidkroo/mochy-music",
    val sponsorURL: String = "https://github.com/sponsors/jinkun1998",
    val releasesURL: String = "https://github.com/jinkun1998/another.Music/releases/latest",
    val apps: List<CoreFamilyApp> = emptyList()
)

/** The desktop app's view of the shared core. */
class CoreResolver(private val client: CoreClient) {

    /** The user agent the streams need, handed over by the core. */
    var userAgent: String = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15"

    suspend fun setAuth(cookie: String, visitorData: String? = null, dataSyncId: String? = null): Boolean {
        val cookies = cookie.split(';').mapNotNull { part ->
            val trimmed = part.trim()
            val separator = trimmed.indexOf('=')
            if (separator <= 0) null else trimmed.substring(0, separator) to trimmed.substring(separator + 1)
        }.toMap()
        val sapisid = cookies["SAPISID"]
            ?: cookies["__Secure-3PAPISID"]
            ?: cookies["__Secure-1PAPISID"]
            ?: return false
        val payload = buildJsonObject {
            put("cookie", cookie)
            put("sapisid", sapisid)
            visitorData?.takeIf { it.isNotBlank() }?.let { put("visitorData", it) }
            dataSyncId?.takeIf { it.isNotBlank() }?.let { put("dataSyncId", it) }
        }
        client.request("setAuth", payload)
        return true
    }

    suspend fun appMetadata(): CoreAppMetadata {
        val result = client.request("appMetadata")
        val obj = result as? JsonObject ?: return CoreAppMetadata()
        val apps = (obj["apps"] as? JsonArray)?.mapNotNull { element ->
            val app = element.jsonObject
            CoreFamilyApp(
                id = app["id"]?.jsonPrimitive?.contentOrNull ?: return@mapNotNull null,
                name = app["name"]?.jsonPrimitive?.contentOrNull.orEmpty(),
                subtitle = app["subtitle"]?.jsonPrimitive?.contentOrNull.orEmpty(),
                symbolName = app["symbolName"]?.jsonPrimitive?.contentOrNull.orEmpty(),
                accentHex = app["accentHex"]?.jsonPrimitive?.contentOrNull.orEmpty(),
                downloadURL = app["downloadURL"]?.jsonPrimitive?.contentOrNull.orEmpty()
            )
        }.orEmpty()
        return CoreAppMetadata(
            name = obj["name"]?.jsonPrimitive?.contentOrNull ?: "anotherMusic",
            tagline = obj["tagline"]?.jsonPrimitive?.contentOrNull ?: "Sleek music player with synced lyrics & AutoMix",
            familyName = obj["familyName"]?.jsonPrimitive?.contentOrNull ?: "another.*",
            navigationSections = obj.stringList("navigationSections") ?: listOf("Home", "Search", "Library", "Account"),
            transitionModes = obj.stringList("transitionModes") ?: listOf("Auto Mix", "Cross Fade", "Off"),
            repeatModes = obj.stringList("repeatModes") ?: listOf("Off", "All", "One"),
            sleepTimerOptions = obj.stringList("sleepTimerOptions") ?: listOf("Off", "15 min", "30 min", "45 min", "60 min", "End of track"),
            searchFilters = obj.stringList("searchFilters") ?: listOf("All", "Songs", "Videos", "Albums", "Artists", "Playlists"),
            compatibility = obj["compatibility"]?.jsonPrimitive?.contentOrNull ?: "Compatible with Mochy Music & YouTube InnerTube",
            mochyCredit = obj["mochyCredit"]?.jsonPrimitive?.contentOrNull ?: "Built on top of Mochy Music by realidkroo.",
            mochyURL = obj["mochyURL"]?.jsonPrimitive?.contentOrNull ?: "https://github.com/realidkroo/mochy-music",
            sponsorURL = obj["sponsorURL"]?.jsonPrimitive?.contentOrNull ?: "https://github.com/sponsors/jinkun1998",
            releasesURL = obj["releasesURL"]?.jsonPrimitive?.contentOrNull ?: "https://github.com/jinkun1998/another.Music/releases/latest",
            apps = apps
        )
    }

    suspend fun search(query: String, params: String? = null): List<CoreSong> {
        val result = client.request("search", buildJsonObject {
            put("query", query)
            params?.takeIf { it.isNotBlank() }?.let { put("params", it) }
        })
        return (result as? JsonArray)?.map { it.jsonObject.toSong() } ?: emptyList()
    }

    suspend fun searchParams(filter: String): String? {
        val result = client.request("searchParams", buildJsonObject { put("filter", filter) })
        return (result as? JsonPrimitive)?.contentOrNull
    }

    suspend fun searchSuggestions(query: String): List<String> {
        val result = client.request("searchSuggestions", buildJsonObject { put("query", query) })
        return (result as? JsonArray)?.mapNotNull { it.jsonPrimitive.contentOrNull } ?: emptyList()
    }

    suspend fun randomCandidates(
        history: List<CoreSong>,
        liked: List<CoreSong>,
        recommendations: List<CoreSong>
    ): List<CoreSong> {
        val result = client.request("randomCandidates", buildJsonObject {
            put("history", JsonArray(history.map { it.toRequestJson() }))
            put("liked", JsonArray(liked.map { it.toRequestJson() }))
            put("recommendations", JsonArray(recommendations.map { it.toRequestJson() }))
        })
        return (result as? JsonArray)?.map { it.jsonObject.toSong() } ?: emptyList()
    }

    suspend fun browse(browseId: String): CoreCollection? {
        val result = client.request("browse", buildJsonObject { put("browseId", browseId) })
        val obj = result as? JsonObject ?: return null
        val tracks = (obj["tracks"] as? JsonArray)?.map { it.jsonObject.toSong() } ?: emptyList()
        if (tracks.isEmpty()) return null
        return CoreCollection(
            title = obj["title"]?.jsonPrimitive?.contentOrNull.orEmpty(),
            artist = obj["artist"]?.jsonPrimitive?.contentOrNull.orEmpty(),
            thumbnail = obj["thumbnail"]?.jsonPrimitive?.contentOrNull,
            tracks = tracks
        )
    }

    suspend fun home(): List<CoreSection> {
        val result = client.request("home")
        return (result as? JsonArray)?.mapNotNull { element ->
            val obj = element.jsonObject
            val id = obj["id"]?.jsonPrimitive?.content ?: return@mapNotNull null
            val title = obj["title"]?.jsonPrimitive?.content ?: return@mapNotNull null
            val label = obj["label"]?.jsonPrimitive?.contentOrNull
            val isTrackGrid = obj["isTrackGrid"]?.jsonPrimitive?.contentOrNull?.toBoolean() ?: false
            val items = (obj["items"] as? JsonArray)?.map { it.jsonObject.toSong() } ?: emptyList()
            CoreSection(id = id, title = title, label = label, isTrackGrid = isTrackGrid, items = items)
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

    suspend fun translateLyrics(
        videoId: String,
        lines: List<Pair<Long, String>>,
        targetLanguage: String,
        provider: String = "Google Translate"
    ): List<String> {
        if (lines.isEmpty()) return emptyList()
        val payload = buildJsonObject {
            put("trackId", videoId)
            put("lines", kotlinx.serialization.json.JsonArray(lines.map { (timeMs, text) ->
                buildJsonObject {
                    put("timeMs", timeMs)
                    put("text", text)
                }
            }))
            put("targetLanguage", targetLanguage)
            put("provider", provider)
        }
        val result = client.request("translate", payload)
        return (result as? JsonArray)?.mapNotNull { it.jsonPrimitive.contentOrNull } ?: emptyList()
    }

    suspend fun radio(videoId: String): List<CoreSong> {
        val result = client.request("radio", buildJsonObject { put("videoId", videoId) })
        return (result as? JsonArray)?.map { it.jsonObject.toSong() } ?: emptyList()
    }

    suspend fun resolveLink(videoId: String, platform: String): ResolvedLink? {
        val result = client.request("linkResolve", buildJsonObject {
            put("videoId", videoId)
            put("platform", platform)
        })
        val obj = result as? JsonObject ?: return null
        val url = obj["url"]?.jsonPrimitive?.contentOrNull ?: return null
        return ResolvedLink(
            url = url,
            title = obj["title"]?.jsonPrimitive?.contentOrNull,
            artist = obj["artist"]?.jsonPrimitive?.contentOrNull,
            exact = obj["exact"]?.jsonPrimitive?.content?.toBoolean() ?: false,
            via = obj["via"]?.jsonPrimitive?.contentOrNull,
            resolver = obj["resolver"]?.jsonPrimitive?.contentOrNull
        )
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
}

private fun CoreSong.toRequestJson() = buildJsonObject {
    put("id", id)
    put("title", title)
    put("artist", artist)
    album?.let { put("album", it) }
    durationSeconds?.let { put("duration", it) }
    thumbnail?.let { put("thumbnail", it) }
    put("kind", kind)
    browseId?.let { put("browseId", it) }
}

private fun JsonObject.stringList(name: String): List<String>? {
    val values = this[name] as? JsonArray ?: return null
    return values.mapNotNull { it.jsonPrimitive.contentOrNull }
}
