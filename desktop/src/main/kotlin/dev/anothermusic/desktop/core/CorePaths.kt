package dev.anothermusic.desktop.core

import java.io.File

/**
 * Where the shared core lives. During development it is the built Swift binary; a shipped
 * desktop app carries it next to itself.
 */
fun coreBinaryPath(): String {
    val override = System.getenv("ANOTHERMUSIC_CORE")
    if (!override.isNullOrBlank()) return override
    // next to the jars of the running app, which is where a packaged build keeps it
    val location = runCatching { CoreClient::class.java.protectionDomain.codeSource.location.toURI() }.getOrNull()
    if (location != null) {
        val beside = File(location).parentFile?.resolve("anotherMusicCoreService")
        if (beside != null && beside.exists()) return beside.absolutePath
    }
    val here = File(".").absoluteFile
    val built = File(here, "../core-service/.build/debug/anotherMusicCoreService")
    if (built.exists()) return built.absolutePath
    return "anotherMusicCoreService"
}
