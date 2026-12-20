package dev.anothermusic.desktop.core

import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.w3c.dom.Element
import java.net.HttpURLConnection
import java.net.URL
import java.nio.file.Files
import java.nio.file.Path
import javax.xml.parsers.DocumentBuilderFactory

data class DesktopUpdate(
    val version: String,
    val notes: String,
    val artifactUrl: String,
    val artifactLength: Long = 0
)

object DesktopUpdater {
    const val currentVersion = "10.3.0-beta.2"
    const val feedUrl = "https://raw.githubusercontent.com/jinkun1998/another.Music/macos-window-linux-support/updater/appcast.xml"

    fun platformKey(): String {
        val os = System.getProperty("os.name").orEmpty().lowercase()
        val arm = System.getProperty("os.arch").orEmpty().lowercase().contains("aarch64") ||
            System.getProperty("os.arch").orEmpty().lowercase().contains("arm64")
        return when {
            os.contains("windows") && arm -> "windows-arm64"
            os.contains("windows") -> "windows-x86_64"
            arm -> "linux-arm64"
            else -> "linux-x86_64"
        }
    }

    suspend fun check(): DesktopUpdate? = withContext(Dispatchers.IO) {
        val connection = open(feedUrl)
        try {
            if (connection.responseCode !in 200..299) return@withContext null
            val xml = connection.inputStream.bufferedReader(Charsets.UTF_8).use { it.readText() }
            parseFeed(xml, platformKey(), currentVersion)
        } finally {
            connection.disconnect()
        }
    }

    suspend fun download(update: DesktopUpdate): Path = withContext(Dispatchers.IO) {
        val suffix = if (update.artifactUrl.endsWith(".msi", ignoreCase = true)) ".msi" else ".deb"
        val target = Files.createTempFile("anotherMusic-update-", suffix)
        val connection = open(update.artifactUrl)
        try {
            if (connection.responseCode !in 200..299) {
                error("Update download failed with HTTP ${connection.responseCode}")
            }
            connection.inputStream.use { input ->
                Files.newOutputStream(target).use { output -> input.copyTo(output) }
            }
        } catch (error: Exception) {
            Files.deleteIfExists(target)
            throw error
        } finally {
            connection.disconnect()
        }
        target
    }

    private fun open(url: String): HttpURLConnection = (URL(url).openConnection() as HttpURLConnection).apply {
        connectTimeout = 15_000
        readTimeout = 30_000
        instanceFollowRedirects = true
        requestMethod = "GET"
    }

    fun install(installer: Path) {
        val windows = System.getProperty("os.name").orEmpty().contains("Windows")
        val process = if (windows) {
            ProcessBuilder("msiexec.exe", "/i", installer.toString()).inheritIO().start()
        } else {
            ProcessBuilder("pkexec", "apt", "install", "-y", installer.toString()).inheritIO().start()
        }
        if (windows) process
    }

    internal fun parseFeed(xml: String, platform: String, installedVersion: String): DesktopUpdate? {
        val factory = DocumentBuilderFactory.newInstance().apply {
            setFeature("http://apache.org/xml/features/disallow-doctype-decl", true)
            isExpandEntityReferences = false
            isXIncludeAware = false
        }
        val document = factory.newDocumentBuilder().parse(xml.byteInputStream())
        val items = document.getElementsByTagName("item")
        for (index in 0 until items.length) {
            val item = items.item(index) as? Element ?: continue
            val version = item.childText("shortVersionString") ?: item.childText("title") ?: continue
            if (!isNewer(version, installedVersion)) continue
            val artifact = item.descendants("artifact").firstOrNull { it.getAttribute("platform") == platform } ?: continue
            val url = artifact.getAttribute("url").takeIf { it.isNotBlank() } ?: continue
            return DesktopUpdate(
                version = version,
                notes = item.childText("description").orEmpty(),
                artifactUrl = url,
                artifactLength = artifact.getAttribute("length").toLongOrNull() ?: 0
            )
        }
        return null
    }

    private fun Element.childText(name: String): String? {
        val child = descendants(name).firstOrNull() ?: return null
        return child.textContent.trim().takeIf { it.isNotEmpty() }
    }

    private fun Element.descendants(name: String): List<Element> {
        val result = mutableListOf<Element>()
        val nodes = getElementsByTagName("*")
        for (index in 0 until nodes.length) {
            val node = nodes.item(index) as? Element ?: continue
            if (node.localName == name || node.tagName.substringAfter(':') == name) result += node
        }
        return result
    }

    private fun isNewer(candidate: String, installed: String): Boolean =
        compareVersions(candidate, installed) > 0

    internal fun compareVersions(left: String, right: String): Int {
        val leftVersion = parseVersion(left)
        val rightVersion = parseVersion(right)
        val coreSize = maxOf(leftVersion.core.size, rightVersion.core.size)
        for (index in 0 until coreSize) {
            val difference = leftVersion.core.getOrElse(index) { 0 }.compareTo(rightVersion.core.getOrElse(index) { 0 })
            if (difference != 0) return difference
        }
        if (leftVersion.prerelease.isEmpty() != rightVersion.prerelease.isEmpty()) {
            return if (leftVersion.prerelease.isEmpty()) 1 else -1
        }
        val prereleaseSize = maxOf(leftVersion.prerelease.size, rightVersion.prerelease.size)
        for (index in 0 until prereleaseSize) {
            val leftPart = leftVersion.prerelease.getOrNull(index) ?: return -1
            val rightPart = rightVersion.prerelease.getOrNull(index) ?: return 1
            val leftNumber = leftPart.toIntOrNull()
            val rightNumber = rightPart.toIntOrNull()
            val difference = when {
                leftNumber != null && rightNumber != null -> leftNumber.compareTo(rightNumber)
                leftNumber != null -> -1
                rightNumber != null -> 1
                else -> leftPart.compareTo(rightPart)
            }
            if (difference != 0) return difference
        }
        return 0
    }

    private fun parseVersion(version: String): ParsedVersion {
        val withoutBuild = version.trim().removePrefix("v").substringBefore('+')
        val separator = withoutBuild.indexOf('-')
        val core = if (separator >= 0) withoutBuild.substring(0, separator) else withoutBuild
        val prerelease = if (separator >= 0) withoutBuild.substring(separator + 1) else ""
        return ParsedVersion(
            core = core.split('.').map { part -> part.takeWhile(Char::isDigit).toIntOrNull() ?: 0 },
            prerelease = prerelease.split('.').filter(String::isNotEmpty)
        )
    }

    private data class ParsedVersion(val core: List<Int>, val prerelease: List<String>)
}
