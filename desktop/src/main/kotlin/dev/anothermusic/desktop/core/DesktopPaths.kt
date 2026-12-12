package dev.anothermusic.desktop.core

import java.io.File

/**
 * Where the app keeps its data. The macOS folder is the same one the macOS app uses, so the
 * two apps can share one library file.
 */
fun dataDirectory(): File {
    val home = File(System.getProperty("user.home"))
    val os = System.getProperty("os.name").orEmpty()
    val directory = when {
        os.contains("Mac") -> File(home, "Library/Application Support/anotherMusic")
        os.contains("Windows") -> File(System.getenv("APPDATA") ?: File(home, "AppData/Roaming").path, "anotherMusic")
        else -> File(System.getenv("XDG_DATA_HOME") ?: File(home, ".local/share").path, "anotherMusic")
    }
    directory.mkdirs()
    return directory
}

fun libraryFile(): File = File(dataDirectory(), "library.json")

fun settingsFile(): File = File(dataDirectory(), "settings.json")
