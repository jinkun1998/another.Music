package dev.anothermusic.desktop.player

import com.sun.jna.Library
import com.sun.jna.Native
import com.sun.jna.Pointer
import java.io.File

/** The slice of libmpv's C API the player needs. */
internal interface MpvLibrary : Library {
    fun mpv_create(): Pointer?
    fun mpv_initialize(ctx: Pointer?): Int
    fun mpv_destroy(ctx: Pointer?)
    fun mpv_set_option_string(ctx: Pointer?, name: String, value: String?): Int
    fun mpv_command_string(ctx: Pointer?, command: String): Int
    fun mpv_set_property_string(ctx: Pointer?, name: String, value: String?): Int
    fun mpv_get_property_string(ctx: Pointer?, name: String): Pointer?
    fun mpv_free(ptr: Pointer?)
}

/** The bits of libc the player needs. */
internal interface CLibrary : Library {
    fun setlocale(category: Int, locale: String?): String?
}

/**
 * Loads libmpv for the running platform. Homebrew and the usual package managers install it
 * under a different name per OS, so each one is tried before falling back to the plain name.
 */
internal object Mpv {
    val lib: MpvLibrary by lazy { load() }

    /**
     * mpv refuses to start outside the C locale, and a desktop app inherits whatever the
     * user's shell set. LC_NUMERIC is 4 on both glibc and macOS.
     */
    fun useCLocale() {
        try {
            Native.load("c", CLibrary::class.java).setlocale(LC_NUMERIC, "C")
        } catch (_: Throwable) {
            // nothing to do, mpv will complain about it
        }
    }

    private const val LC_NUMERIC = 4

    /**
     * The audio output to use. "auto" picks the system device, "null" plays without one, which
     * is what a build machine has.
     */
    val audioOutput: String = System.getenv("ANOTHERMUSIC_AUDIO_OUTPUT") ?: run {
        val osName = System.getProperty("os.name").orEmpty()
        when {
            osName.contains("Windows") -> "wasapi"
            osName.contains("Linux") -> "pulse"
            else -> "auto"
        }
    }

    /** True when the shared library is there, so the player can link to it. */
    val hasLibrary: Boolean
        get() = System.getenv("ANOTHERMUSIC_PLAYER") != "ipc" && runCatching { load() }.isSuccess

    /** The mpv program, for the platforms that only ship that. */
    val programPath: String?
        get() {
            val osName = System.getProperty("os.name").orEmpty()
            val codeDirectory = runCatching {
                MpvIpcDeck::class.java.protectionDomain.codeSource.location.toURI()
            }.getOrNull()?.let { location -> File(location).parentFile }
            val candidates = when {
                osName.contains("Mac") -> listOf("/opt/homebrew/bin/mpv", "/usr/local/bin/mpv")
                osName.contains("Windows") -> listOfNotNull(
                    codeDirectory?.resolve("mpv.exe")?.path,
                    "mpv.exe",
                    "mpv"
                )
                else -> listOf("/usr/bin/mpv", "/usr/local/bin/mpv", "mpv")
            }
            val search = System.getenv("PATH").orEmpty()
                .split(File.pathSeparator)
                .filter { it.isNotBlank() }
            candidates.firstOrNull { path ->
                path.contains("/") || path.contains("\\")
            }?.let { path ->
                if (File(path).exists()) return path
            }
            candidates.forEach { candidate ->
                search.forEach { directory ->
                    val resolved = File(directory, candidate)
                    if (resolved.exists()) return resolved.absolutePath
                }
            }
            return null
        }

    private fun load(): MpvLibrary {
        val osName = System.getProperty("os.name").orEmpty()
        // a packaged app carries the library next to itself
        val appDirectory = System.getProperty("compose.application.dir")
            ?.let { java.io.File(it) }
        val candidates = when {
            osName.contains("Mac") -> listOfNotNull(
                appDirectory?.resolve("lib/libmpv.dylib")?.path,
                appDirectory?.resolve("libmpv.dylib")?.path,
                "/opt/homebrew/lib/libmpv.dylib",
                "/usr/local/lib/libmpv.dylib",
                "/opt/homebrew/lib/libmpv.2.dylib"
            )
            osName.contains("Windows") -> listOfNotNull(
                appDirectory?.resolve("mpv.dll")?.path,
                appDirectory?.resolve("lib/mpv.dll")?.path,
                "mpv.dll"
            )
            else -> listOfNotNull(
                appDirectory?.resolve("lib/libmpv.so.2")?.path,
                appDirectory?.resolve("libmpv.so.2")?.path,
                "libmpv.so.2",
                "libmpv.so"
            )
        }
        for (path in candidates) {
            try {
                return Native.load(path, MpvLibrary::class.java)
            } catch (_: UnsatisfiedLinkError) {
                // try the next one
            }
        }
        return Native.load("mpv", MpvLibrary::class.java)
    }
}
