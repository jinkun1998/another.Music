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
    private val core = resolver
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
    var volume by mutableStateOf(0.8f)
    var lyrics by mutableStateOf<List<Pair<Long, String>>>(emptyList())
    var isTransitioning by mutableStateOf(false)
    var transitionProgress by mutableStateOf(0f)
    var incomingSong: CoreSong? = null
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
                volume = settings.volume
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

    /** Moves to the song before the current one. */
    fun playPrevious() {
        val previous = queue.lastOrNull { it.id != currentSong?.id }
        if (previous != null) play(previous, queue)
    }

    /** Moves the playhead to a fraction of the song. */
    fun seekToFraction(fraction: Double) {
        val length = engine.currentDeck().durationSeconds() ?: duration
        engine.currentDeck().seekTo(length * fraction.coerceIn(0.0, 1.0))
    }

    /** Cycles the transition mode the same way the macOS app does. */
    fun cycleTransitionMode() {
        val next = when (transitionMode) {
            "Auto Mix" -> "Cross Fade"
            "Cross Fade" -> "Off"
            else -> "Auto Mix"
        }
        saveTransitionMode(next)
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

    fun changeVolume(value: Float) {
        volume = value.coerceIn(0f, 1f)
        engine.setVolume(volume)
        scope.launch {
            val current = settingsStore.read(settingsFile().path)
            settingsStore.write(
                settingsFile().path,
                CoreSettings(
                    transitionMode = transitionMode,
                    crossfadeDuration = blendSeconds,
                    volume = volume
                )
            )
        }
    }

    /** Fetches the lyrics for the current song through the shared core. */
    fun loadLyrics(song: CoreSong) {
        scope.launch {
            val lines = core.lyrics(song.id, song.title, song.artist, song.durationSeconds ?: 0)
            if (currentSong?.id == song.id) lyrics = lines
        }
    }

    private fun tickPosition() {
        scope.launch {
            while (true) {
                position = engine.currentDeck().positionSeconds() ?: 0.0
                if (duration <= 0.0) duration = engine.currentDeck().durationSeconds() ?: 0.0
                isTransitioning = engine.isFading
                transitionProgress = engine.fadeProgress
                kotlinx.coroutines.delay(100)
            }
        }
    }
}
