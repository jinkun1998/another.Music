package dev.anothermusic.desktop.core

import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.double
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.put
import kotlinx.serialization.json.contentOrNull

data class CoreSettings(
    val transitionMode: String,
    val crossfadeDuration: Double,
    val volume: Float,
    val defaultPlayerStyle: String = "Vinyl",
    val discRotatingAnimation: Boolean = true,
    val backgroundGlow: Boolean = true,
    val lyricsFontSize: String = "Regular",
    val lyricsDisplayMode: String = "Original",
    val lyricsTargetLanguage: String = "en",
    val lyricsTranslationProvider: String = "Google Translate",
    val recentSearches: List<String> = emptyList(),
    val isAutoplay: Boolean = true,
    val dynamicUpNextEnabled: Boolean = true
)

/**
 * The settings, read and written through the shared core, so the desktop app and the macOS
 * app keep the same shape.
 */
class CoreSettingsStore(private val client: CoreClient) {

    suspend fun read(path: String): CoreSettings? {
        val result = client.request("settingsRead", buildJsonObject { put("path", path) })
        val obj = result as? JsonObject ?: return null
        return CoreSettings(
            transitionMode = obj["transitionMode"]?.jsonPrimitive?.content ?: "Auto Mix",
            crossfadeDuration = obj["crossfadeDuration"]?.jsonPrimitive?.double ?: 5.0,
            volume = obj["volume"]?.jsonPrimitive?.content?.toFloatOrNull() ?: 0.8f,
            defaultPlayerStyle = obj["defaultPlayerStyle"]?.jsonPrimitive?.content ?: "Vinyl",
            discRotatingAnimation = obj["discRotatingAnimation"]?.jsonPrimitive?.content?.toBoolean() ?: true,
            backgroundGlow = obj["backgroundGlow"]?.jsonPrimitive?.content?.toBoolean() ?: true,
            lyricsFontSize = obj["lyricsFontSize"]?.jsonPrimitive?.content ?: "Regular",
            lyricsDisplayMode = obj["lyricsDisplayMode"]?.jsonPrimitive?.content ?: "Original",
            lyricsTargetLanguage = obj["lyricsTargetLanguage"]?.jsonPrimitive?.content ?: "en",
            lyricsTranslationProvider = obj["lyricsTranslationProvider"]?.jsonPrimitive?.content ?: "Google Translate",
            recentSearches = (obj["recentSearches"] as? JsonArray)?.mapNotNull { it.jsonPrimitive.contentOrNull } ?: emptyList(),
            isAutoplay = obj["isAutoplay"]?.jsonPrimitive?.content?.toBoolean() ?: true,
            dynamicUpNextEnabled = obj["dynamicUpNextEnabled"]?.jsonPrimitive?.content?.toBoolean() ?: true
        )
    }

    suspend fun write(path: String, settings: CoreSettings) {
        val payload = buildJsonObject {
            put("transitionMode", settings.transitionMode)
            put("crossfadeDuration", settings.crossfadeDuration)
            put("volume", settings.volume)
        }
        client.request("settingsWrite", buildJsonObject {
            put("path", path)
            put("settings", payload)
        })
    }

    suspend fun writeDisplaySettings(path: String, playerStyle: String, rotating: Boolean, glow: Boolean) {
        val payload = buildJsonObject {
            put("defaultPlayerStyle", playerStyle)
            put("discRotatingAnimation", rotating)
            put("backgroundGlow", glow)
        }
        client.request("settingsWrite", buildJsonObject {
            put("path", path)
            put("settings", payload)
        })
    }

    suspend fun writeLyricsSettings(path: String, displayMode: String, targetLanguage: String) {
        val payload = buildJsonObject {
            put("lyricsDisplayMode", displayMode)
            put("lyricsTargetLanguage", targetLanguage)
        }
        client.request("settingsWrite", buildJsonObject {
            put("path", path)
            put("settings", payload)
        })
    }

    suspend fun writeRecentSearches(path: String, searches: List<String>) {
        val payload = buildJsonObject {
            put("recentSearches", JsonArray(searches.map { kotlinx.serialization.json.JsonPrimitive(it) }))
        }
        client.request("settingsWrite", buildJsonObject {
            put("path", path)
            put("settings", payload)
        })
    }

    suspend fun writePlaybackSettings(path: String, autoplay: Boolean, dynamicUpNext: Boolean) {
        val payload = buildJsonObject {
            put("isAutoplay", autoplay)
            put("dynamicUpNextEnabled", dynamicUpNext)
        }
        client.request("settingsWrite", buildJsonObject {
            put("path", path)
            put("settings", payload)
        })
    }
}
