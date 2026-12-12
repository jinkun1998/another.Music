package dev.anothermusic.desktop

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import dev.anothermusic.desktop.core.CoreClient
import dev.anothermusic.desktop.core.CoreLibraryStore
import dev.anothermusic.desktop.core.CoreSettings
import dev.anothermusic.desktop.core.CoreLibrary
import dev.anothermusic.desktop.core.CoreSettingsStore
import dev.anothermusic.desktop.core.CoreResolver
import dev.anothermusic.desktop.core.CoreSection
import dev.anothermusic.desktop.core.CoreSong
import dev.anothermusic.desktop.core.ResolvedStream
import dev.anothermusic.desktop.core.coreBinaryPath
import dev.anothermusic.desktop.core.libraryFile
import dev.anothermusic.desktop.core.settingsFile
import dev.anothermusic.desktop.player.CrossfadeEngine
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.launch

/** Everything the desktop app shows, in one place. */
class AppState(val scope: CoroutineScope) {
    private val client = CoreClient(coreBinaryPath())
    val resolver = CoreResolver(client)
    private val libraryStore = CoreLibraryStore(client)
    private val settingsStore = CoreSettingsStore(client)

    var selectedTab by mutableStateOf("Home")
    var homeSections by mutableStateOf<List<CoreSection>>(emptyList())
    var searchResults by mutableStateOf<List<CoreSong>>(emptyList())
    var searchQuery by mutableStateOf("")
    var library by mutableStateOf<CoreLibrary?>(null)
    var currentSong by mutableStateOf<CoreSong?>(null)
    var queue by mutableStateOf<List<CoreSong>>(emptyList())
    var isPlaying by mutableStateOf(false)
    var status by mutableStateOf("")
    var isPlayerExpanded by mutableStateOf(false)
    var position by mutableStateOf(0.0)
    var duration by mutableStateOf(0.0)
    var blendSeconds by mutableStateOf(8.0)
    var transitionMode by mutableStateOf("Auto Mix")
    private var nextSong: CoreSong? = null
    private var nextStream: ResolvedStream? = null

    val engine = CrossfadeEngine(scope, resolver.userAgent)

    init {
        scope.launch {
            library = libraryStore.read(libraryFile().path)
            val settings = settingsStore.read(settingsFile().path)
            if (settings != null) {
                transitionMode = settings.transitionMode
                blendSeconds = settings.crossfadeDuration
                engine.transitionMode = settings.transitionMode
            }
            loadHome()
        }
    }

    /** Saves the settings and puts the new mode straight into the player. */
    fun saveTransitionMode(mode: String) {
        transitionMode = mode
        engine.transitionMode = mode
        scope.launch {
            val current = settingsStore.read(settingsFile().path)
            settingsStore.write(
                settingsFile().path,
                CoreSettings(
                    transitionMode = mode,
                    crossfadeDuration = blendSeconds,
                    volume = current?.volume ?: 0.8f
                )
            )
        }
    }

    fun saveBlendDuration(seconds: Double) {
        blendSeconds = seconds
        scope.launch {
            val current = settingsStore.read(settingsFile().path)
            settingsStore.write(
                settingsFile().path,
                CoreSettings(
                    transitionMode = transitionMode,
                    crossfadeDuration = seconds,
                    volume = current?.volume ?: 0.8f
                )
            )
        }
    }

    fun loadHome() {
        scope.launch {
            status = "Loading your home…"
            val sections = resolver.home()
            homeSections = sections
            status = ""
        }
    }

    fun search(query: String) {
        searchQuery = query
        if (query.isBlank()) {
            searchResults = emptyList()
            return
        }
        scope.launch {
            status = "Searching…"
            searchResults = resolver.search(query)
            status = ""
        }
    }

    fun play(song: CoreSong, queue: List<CoreSong> = listOf(song)) {
        this.queue = queue
        scope.launch {
            status = "Playing ${song.title}…"
            val stream = resolver.resolve(song.id)
            if (stream == null) {
                status = "Could not play ${song.title}"
                return@launch
            }
            currentSong = song
            engine.play(stream.url, stream.userAgent)
            isPlaying = true
            duration = stream.durationMillis / 1000.0
            status = ""
            tickPosition()
        }
    }

    fun playNext() {
        val next = queue.firstOrNull { it.id != currentSong?.id }
        if (next != null) play(next, queue)
    }

    fun togglePlay() {
        if (currentSong == null) {
            if (searchResults.isNotEmpty()) play(searchResults.first(), searchResults)
            return
        }
        isPlaying = !isPlaying
        if (isPlaying) engine.currentDeck().resume() else engine.currentDeck().pause()
    }

    fun toggleLike(song: CoreSong) {
        scope.launch {
            val current = library ?: CoreLibrary(emptyList(), emptyList(), null)
            val liked = if (current.liked.any { it.id == song.id }) {
                current.liked.filterNot { it.id == song.id }
            } else {
                current.liked + song
            }
            val updated = current.copy(liked = liked)
            library = updated
            libraryStore.write(libraryFile().path, updated)
        }
    }

    fun isLiked(song: CoreSong): Boolean = library?.liked?.any { it.id == song.id } == true

    private fun tickPosition() {
        scope.launch {
            while (true) {
                position = engine.currentDeck().positionSeconds() ?: 0.0
                if (duration <= 0.0) duration = engine.currentDeck().durationSeconds() ?: 0.0
                kotlinx.coroutines.delay(250)
            }
        }
    }
}
