package com.mochyy.mochymusic.linkresolver

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

/**
 * Checks this app against `shared/feature-spec.json`, the file every app agrees on. If the link
 * resolver changes in one app and not in the others, this test says so.
 */
class FeatureSpecTest {

    private fun spec(): JsonObject {
        val root = System.getProperty("repoRoot")?.let { File(it) } ?: File("..").absoluteFile
        val file = File(root, "shared/feature-spec.json")
        assertTrue("shared/feature-spec.json was not found", file.exists())
        return Json.parseToJsonElement(file.readText()).jsonObject
    }

    @Test
    fun `the link resolver matches the shared spec`() {
        val resolver = spec()["linkResolver"]!!.jsonObject
        assertEquals(resolver["endpoint"]!!.jsonPrimitive.content, KurlResolver.PUBLIC_ENDPOINT)
        assertEquals(resolver["path"]!!.jsonPrimitive.content, "/api/kurl")

        val platforms = resolver["platforms"]!!.jsonArray.map { it.jsonObject }
        assertEquals(platforms.size, StreamingPlatform.entries.size)
        for (platform in StreamingPlatform.entries) {
            val expected = platforms.firstOrNull { it["id"]!!.jsonPrimitive.content == platform.id }
            assertNotNull("the spec is missing ${platform.id}", expected)
            assertEquals(expected!!["label"]!!.jsonPrimitive.content, platform.label)
        }
    }
}
