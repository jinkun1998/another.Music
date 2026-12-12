package dev.anothermusic.desktop.core

import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.double
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.put

data class CoreSettings(
    val transitionMode: String,
    val crossfadeDuration: Double,
    val volume: Float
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
            volume = obj["volume"]?.jsonPrimitive?.content?.toFloatOrNull() ?: 0.8f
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
}
