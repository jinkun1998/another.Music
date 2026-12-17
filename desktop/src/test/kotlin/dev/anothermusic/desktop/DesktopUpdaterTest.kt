package dev.anothermusic.desktop

import dev.anothermusic.desktop.core.DesktopUpdater
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull
import kotlin.test.assertTrue

class DesktopUpdaterTest {
    @Test
    fun `the appcast selects the matching desktop artifact`() {
        val update = DesktopUpdater.parseFeed(
            """
            <rss xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle"
                 xmlns:another="https://github.com/jinkun1998/another.Music/appcast">
              <channel><item>
                <title>10.3.0</title>
                <sparkle:shortVersionString>10.3.0</sparkle:shortVersionString>
                <description>Release notes</description>
                <another:artifact platform="windows-x86_64" url="https://example.com/app.msi" length="42" />
              </item></channel>
            </rss>
            """.trimIndent(),
            platform = "windows-x86_64",
            installedVersion = "10.2.1"
        )
        assertEquals("10.3.0", update?.version)
        assertEquals("https://example.com/app.msi", update?.artifactUrl)
        assertEquals(42, update?.artifactLength)
    }

    @Test
    fun `the appcast ignores newer versions without a matching artifact`() {
        val update = DesktopUpdater.parseFeed(
            """
            <rss xmlns:another="https://github.com/jinkun1998/another.Music/appcast"><channel><item>
              <title>10.3.0</title>
              <another:artifact platform="linux-arm64" url="https://example.com/app.deb" />
            </item></channel></rss>
            """.trimIndent(),
            platform = "windows-x86_64",
            installedVersion = "10.2.1"
        )
        assertNull(update)
    }

    @Test
    fun `stable releases are newer than beta releases`() {
        assertTrue(DesktopUpdater.compareVersions("10.3.0", "10.3.0-beta.1") > 0)
        assertTrue(DesktopUpdater.compareVersions("10.3.0-beta.1", "10.3.0") < 0)
    }

    @Test
    fun `beta numbers are compared in order`() {
        assertTrue(DesktopUpdater.compareVersions("10.3.0-beta.2", "10.3.0-beta.1") > 0)
        assertTrue(DesktopUpdater.compareVersions("10.3.0-beta.10", "10.3.0-beta.2") > 0)
        assertTrue(DesktopUpdater.compareVersions("10.3.0-beta.1", "10.3.0-beta.1") == 0)
    }
}
