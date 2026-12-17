package dev.anothermusic.desktop

import dev.anothermusic.desktop.player.TransitionSpec
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.double
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import java.io.File
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNotNull

/**
 * Checks this app against `shared/feature-spec.json`, the file every app agrees on. If a curve
 * or a setting changes in one app and not in the others, this test says so.
 */
class FeatureSpecTest {

    private fun spec(): JsonObject {
        val root = System.getProperty("repoRoot") ?: error("the repo root was not passed to the test")
        val file = File(root, "shared/feature-spec.json")
        assertNotNull(file.takeIf { it.exists() }, "shared/feature-spec.json was not found")
        return Json.parseToJsonElement(file.readText()).jsonObject
    }

    private fun JsonObject.points(name: String) = this[name]!!.jsonArray.map { it.jsonObject }

    @Test
    fun `the app identity and layout match the spec`() {
        val identity = spec()["identity"]!!.jsonObject
        assertEquals(DesktopBranding.displayName, identity["displayName"]!!.jsonPrimitive.content)
        assertEquals(
            DesktopTabs.entries.map { it.title },
            identity["navigationSections"]!!.jsonArray.map { it.jsonPrimitive.content }
        )
    }

    @Test
    fun `the desktop icon is the macos icon`() {
        val root = System.getProperty("repoRoot") ?: error("the repo root was not passed to the test")
        val macIcon = File(root, "macos/Resources/icon.png")
        val desktopIcon = File(root, "desktop/src/main/resources/app-icon.png")
        assertEquals(macIcon.readBytes().toList(), desktopIcon.readBytes().toList())
    }

    @Test
    fun `the transition modes match the spec`() {
        val modes = spec()["transitions"]!!.jsonObject["modes"]!!.jsonArray.map { it.jsonPrimitive.content }
        assertEquals(TransitionSpec.modeNames, modes)
    }

    @Test
    fun `the automix curve matches the spec`() {
        val automix = spec()["transitions"]!!.jsonObject["automix"]!!.jsonObject
        assertEquals(TransitionSpec.AUTOMIX_DEFAULT_SECONDS, automix["defaultSeconds"]!!.jsonPrimitive.double, 0.0001)
        assertEquals(TransitionSpec.AUTOMIX_MIN_SECONDS, automix["minSeconds"]!!.jsonPrimitive.double, 0.0001)
        assertEquals(TransitionSpec.AUTOMIX_MAX_SECONDS, automix["maxSeconds"]!!.jsonPrimitive.double, 0.0001)
        for (point in automix.points("gainCurve")) {
            val progress = point["p"]!!.jsonPrimitive.double
            val (outgoing, incoming) = TransitionSpec.automixGains(progress)
            assertEquals(point["outgoing"]!!.jsonPrimitive.double, outgoing, 0.0001, "AutoMix outgoing at $progress")
            assertEquals(point["incoming"]!!.jsonPrimitive.double, incoming, 0.0001, "AutoMix incoming at $progress")
        }
    }

    @Test
    fun `the crossfade curve matches the spec`() {
        val crossfade = spec()["transitions"]!!.jsonObject["crossfade"]!!.jsonObject
        assertEquals(TransitionSpec.CROSSFADE_DEFAULT_SECONDS, crossfade["defaultSeconds"]!!.jsonPrimitive.double, 0.0001)
        assertEquals(TransitionSpec.CROSSFADE_MIN_SECONDS, crossfade["minSeconds"]!!.jsonPrimitive.double, 0.0001)
        assertEquals(TransitionSpec.CROSSFADE_MAX_SECONDS, crossfade["maxSeconds"]!!.jsonPrimitive.double, 0.0001)
        for (point in crossfade.points("gainCurve")) {
            val progress = point["p"]!!.jsonPrimitive.double
            val (outgoing, incoming) = TransitionSpec.crossfadeGains(progress)
            assertEquals(point["outgoing"]!!.jsonPrimitive.double, outgoing, 0.0001, "Crossfade outgoing at $progress")
            assertEquals(point["incoming"]!!.jsonPrimitive.double, incoming, 0.0001, "Crossfade incoming at $progress")
        }
    }

    @Test
    fun `the pause fade matches the spec`() {
        val pause = spec()["transitions"]!!.jsonObject["pause"]!!.jsonObject
        assertEquals(TransitionSpec.PAUSE_FADE_SECONDS, pause["durationSeconds"]!!.jsonPrimitive.double, 0.0001)
        for (point in pause.points("gainCurve")) {
            val progress = point["p"]!!.jsonPrimitive.double
            assertEquals(
                point["outgoing"]!!.jsonPrimitive.double,
                TransitionSpec.pauseFadeGain(progress),
                0.0001,
                "Pause fade at $progress"
            )
        }
    }
}
