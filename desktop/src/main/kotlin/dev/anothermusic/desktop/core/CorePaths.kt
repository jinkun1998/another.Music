package dev.anothermusic.desktop.core

import java.io.File

/**
 * Where the shared core lives. During development it is the built Swift binary; a shipped
 * desktop app carries it next to itself.
 */
fun coreBinaryPath(): String {
    val override = System.getenv("ANOTHERMUSIC_CORE")
    if (!override.isNullOrBlank()) return override
    val executable = if (System.getProperty("os.name").orEmpty().contains("Windows")) {
        "anotherMusicCoreService.exe"
    } else {
        "anotherMusicCoreService"
    }
    // next to the jars of the running app, which is where a packaged build keeps it
    val location = runCatching { CoreClient::class.java.protectionDomain.codeSource.location.toURI() }.getOrNull()
    if (location != null) {
        val beside = File(location).parentFile?.resolve(executable)
        if (beside != null && beside.exists()) return beside.absolutePath
    }
    // the core sits in the project next door while developing, in either build
    val here = File(".").absoluteFile
    val roots = generateSequence(here) { it.parentFile }.take(6)
    for (root in roots) {
        for (kind in listOf("release", "debug")) {
            val built = File(root, "core-service/.build/$kind/$executable")
            if (built.exists()) return built.absolutePath
        }
    }
    return executable
}
