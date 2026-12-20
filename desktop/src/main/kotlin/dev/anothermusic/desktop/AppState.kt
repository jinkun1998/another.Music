package dev.anothermusic.desktop

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import dev.anothermusic.desktop.core.CoreClient
import dev.anothermusic.desktop.core.CoreAppMetadata
import dev.anothermusic.desktop.core.CoreCollection
import dev.anothermusic.desktop.core.CoreLibraryStore
import dev.anothermusic.desktop.core.CoreSettings
import dev.anothermusic.desktop.core.CoreLibrary
import dev.anothermusic.desktop.core.CoreSettingsStore
import dev.anothermusic.desktop.core.CoreResolver
import dev.anothermusic.desktop.core.CoreSection
import dev.anothermusic.desktop.core.CoreSong
import dev.anothermusic.desktop.core.ResolvedStream
import dev.anothermusic.desktop.core.ResolvedLink
import dev.anothermusic.desktop.core.coreBinaryPath
import dev.anothermusic.desktop.core.libraryFile
import dev.anothermusic.desktop.core.settingsFile
import dev.anothermusic.desktop.player.CrossfadeEngine
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.coroutineScope
import java.nio.file.Files
import java.nio.file.Path

/** Everything the desktop app shows, in one place. */
class AppState(val scope: CoroutineScope) {
    private val client = CoreClient(coreBinaryPath())
    val resolver = CoreResolver(client)
    private val core = resolver
    private val libraryStore = CoreLibraryStore(client)
    private val settingsStore = CoreSettingsStore(client)

    var selectedTab by mutableStateOf("Home")
    var homeSections by mutableStateOf<List<CoreSection>>(emptyList())
    var randomCandidates by mutableStateOf<List<CoreSong>>(emptyList())
    var isHomeLoading by mutableStateOf(false)
    var homeError by mutableStateOf("")
    var searchResults by mutableStateOf<List<CoreSong>>(emptyList())
    var searchQuery by mutableStateOf("")
    var searchFilter by mutableStateOf("All")
    var searchSuggestions by mutableStateOf<List<String>>(emptyList())
    var selectedCollection by mutableStateOf<CoreSong?>(null)
    var collection by mutableStateOf<CoreCollection?>(null)
    var isCollectionLoading by mutableStateOf(false)
    var collectionFailed by mutableStateOf(false)
    var library by mutableStateOf<CoreLibrary?>(null)
    var appMetadata by mutableStateOf(CoreAppMetadata())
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
    var translatedLyrics by mutableStateOf<List<String>>(emptyList())
    var isTranslatingLyrics by mutableStateOf(false)
    var playerStyle by mutableStateOf("Vinyl")
    var discRotatingAnimation by mutableStateOf(true)
    var backgroundGlow by mutableStateOf(true)
    var lyricsFontSize by mutableStateOf("Regular")
    var lyricsDisplayMode by mutableStateOf("Original")
    var lyricsTargetLanguage by mutableStateOf("en")
    var lyricsTranslationProvider by mutableStateOf("Google Translate")
    var recentSearches by mutableStateOf<List<String>>(emptyList())
    var isAutoplay by mutableStateOf(true)
    var dynamicUpNextEnabled by mutableStateOf(true)
    var isTransitioning by mutableStateOf(false)
    var transitionProgress by mutableStateOf(0f)
    var incomingSong: CoreSong? = null
    var currentStreamUrl by mutableStateOf("")
    var shareLinks by mutableStateOf<Map<String, ResolvedLink>>(emptyMap())
    var isResolvingShareLinks by mutableStateOf(false)
    var isShuffle by mutableStateOf(false)
    var repeatMode by mutableStateOf("Off")
    var sleepTimerOption by mutableStateOf("Off")
    var sleepTimerRemainingSeconds by mutableStateOf(0)
    private var queueIndex by mutableStateOf(-1)
    private var originalQueue by mutableStateOf<List<CoreSong>>(emptyList())
    private var sleepTimerJob: Job? = null
    private var positionJob: Job? = null
    private var searchJob: Job? = null
    private var suggestionJob: Job? = null
    private var homeJob: Job? = null
    private val radioRequestedIds = mutableSetOf<String>()
    private var trackEndHandled = false

    val engine = CrossfadeEngine(scope, resolver.userAgent)

    init {
        scope.launch {
            loadTemporaryYouTubeAuth()
            try {
                appMetadata = core.appMetadata()
            } catch (_: Exception) {
            }
            library = libraryStore.read(libraryFile().path)
            val settings = settingsStore.read(settingsFile().path)
            if (settings != null) {
                transitionMode = settings.transitionMode
                blendSeconds = settings.crossfadeDuration
                volume = settings.volume
                engine.transitionMode = settings.transitionMode
                playerStyle = settings.defaultPlayerStyle
                discRotatingAnimation = settings.discRotatingAnimation
                backgroundGlow = settings.backgroundGlow
                lyricsFontSize = settings.lyricsFontSize
                lyricsDisplayMode = settings.lyricsDisplayMode
                lyricsTargetLanguage = settings.lyricsTargetLanguage
                lyricsTranslationProvider = settings.lyricsTranslationProvider
                recentSearches = settings.recentSearches
                isAutoplay = settings.isAutoplay
                dynamicUpNextEnabled = settings.dynamicUpNextEnabled
            }
            engine.setVolume(volume)
            loadHome()
        }
    }

    private suspend fun loadTemporaryYouTubeAuth() {
        val path = System.getenv("ANOTHERMUSIC_YOUTUBE_AUTH_FILE")?.trim().orEmpty()
        if (path.isEmpty()) return
        val file = Path.of(path)
        val cookie = runCatching { Files.readString(file).trim() }.getOrDefault("")
        runCatching { Files.deleteIfExists(file) }
        if (cookie.isNotBlank() && resolver.setAuth(cookie)) {
            status = "YouTube session connected"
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

    fun savePlayerStyle(style: String) {
        playerStyle = style
        scope.launch {
            settingsStore.writeDisplaySettings(
                settingsFile().path,
                playerStyle,
                discRotatingAnimation,
                backgroundGlow
            )
        }
    }

    fun saveDiscRotatingAnimation(enabled: Boolean) {
        discRotatingAnimation = enabled
        scope.launch {
            settingsStore.writeDisplaySettings(
                settingsFile().path,
                playerStyle,
                discRotatingAnimation,
                backgroundGlow
            )
        }
    }

    fun saveBackgroundGlow(enabled: Boolean) {
        backgroundGlow = enabled
        scope.launch {
            settingsStore.writeDisplaySettings(
                settingsFile().path,
                playerStyle,
                discRotatingAnimation,
                backgroundGlow
            )
        }
    }

    fun saveLyricsDisplayMode(mode: String) {
        lyricsDisplayMode = mode
        scope.launch {
            settingsStore.writeLyricsSettings(settingsFile().path, mode, lyricsTargetLanguage)
        }
        currentSong?.let(::loadLyrics)
    }

    fun saveLyricsTargetLanguage(language: String) {
        lyricsTargetLanguage = language
        scope.launch {
            settingsStore.writeLyricsSettings(settingsFile().path, lyricsDisplayMode, language)
        }
        currentSong?.let(::loadLyrics)
    }

    fun saveAutoplay(enabled: Boolean) {
        isAutoplay = enabled
        scope.launch {
            settingsStore.writePlaybackSettings(
                settingsFile().path,
                isAutoplay,
                dynamicUpNextEnabled
            )
        }
    }

    fun saveDynamicUpNext(enabled: Boolean) {
        dynamicUpNextEnabled = enabled
        scope.launch {
            settingsStore.writePlaybackSettings(
                settingsFile().path,
                isAutoplay,
                dynamicUpNextEnabled
            )
        }
    }

    fun loadShareLinks(song: CoreSong) {
        if (isResolvingShareLinks) return
        isResolvingShareLinks = true
        shareLinks = emptyMap()
        scope.launch {
            val platforms = listOf("spotify", "appleMusic", "soundcloud", "tidal", "deezer")
            val links = coroutineScope {
                platforms.map { platform ->
                    async {
                        platform to runCatching { resolver.resolveLink(song.id, platform) }.getOrNull()
                    }
                }.awaitAll().mapNotNull { (platform, link) -> link?.let { platform to it } }.toMap()
            }
            shareLinks = links
            isResolvingShareLinks = false
        }
    }

    fun loadHome() {
        homeJob?.cancel()
        isHomeLoading = true
        homeError = ""
        homeJob = scope.launch {
            try {
                homeSections = resolver.home()
                randomCandidates = runCatching {
                    resolver.randomCandidates(
                        history = library?.history.orEmpty(),
                        liked = library?.liked.orEmpty(),
                        recommendations = homeSections.flatMap { it.items }
                    )
                }.getOrDefault(emptyList())
                if (homeSections.isEmpty()) {
                    homeError = "No recommendations found"
                }
            } catch (error: Exception) {
                homeError = error.message?.takeIf { it.isNotBlank() } ?: "Could not load recommendations"
            } finally {
                isHomeLoading = false
            }
        }
    }

    fun updateSearch(query: String) {
        searchQuery = query
        searchJob?.cancel()
        suggestionJob?.cancel()
        status = ""
        if (query.isBlank()) {
            searchResults = emptyList()
            searchSuggestions = emptyList()
            return
        }
        searchResults = emptyList()
        suggestionJob = scope.launch {
            delay(300)
            if (query != searchQuery) return@launch
            searchSuggestions = runCatching { resolver.searchSuggestions(query) }.getOrDefault(emptyList())
        }
    }

    fun submitSearch() {
        val query = searchQuery.trim()
        if (query.isEmpty()) return
        searchJob?.cancel()
        suggestionJob?.cancel()
        searchJob = scope.launch {
            status = "Searching..."
            searchResults = resolver.search(query, resolver.searchParams(searchFilter))
            status = ""
            searchSuggestions = emptyList()
            recentSearches = (listOf(query) + recentSearches.filterNot { it.equals(query, ignoreCase = true) }).take(10)
            scope.launch {
                settingsStore.writeRecentSearches(settingsFile().path, recentSearches)
            }
        }
    }

    fun selectSearchFilter(filter: String) {
        searchFilter = filter
        if (searchQuery.isNotBlank()) submitSearch()
    }

    fun play(song: CoreSong, queue: List<CoreSong> = listOf(song)) {
        if (song.kind != "song" && song.kind != "video") {
            openCollection(song)
            return
        }
        val requested = preparePlaybackQueue(song, queue, isShuffle)
        originalQueue = requested
        this.queue = requested
        queueIndex = this.queue.indexOfFirst { it == song }
            .takeIf { it >= 0 }
            ?: this.queue.indexOfFirst { song.id.isNotBlank() && it.id == song.id }.coerceAtLeast(0)
        startCurrentQueueSong()
    }

    fun openCollection(item: CoreSong) {
        selectedCollection = item
        collection = null
        collectionFailed = false
        isCollectionLoading = true
        scope.launch {
            val browseId = item.browseId ?: item.id
            val detail = runCatching { resolver.browse(browseId) }.getOrNull()
            val resolved = detail?.takeIf { it.tracks.isNotEmpty() } ?: if (item.kind == "artist") {
                val songs = runCatching {
                    resolver.search(item.title, resolver.searchParams("Songs")).filter { it.kind == "song" }
                }.getOrDefault(emptyList())
                if (songs.isEmpty()) null else CoreCollection(item.title, item.artist, item.thumbnail, songs)
            } else {
                null
            }
            collection = resolved
            collectionFailed = resolved == null
            isCollectionLoading = false
        }
    }

    fun closeCollection() {
        selectedCollection = null
        collection = null
        collectionFailed = false
        isCollectionLoading = false
    }

    private fun startCurrentQueueSong() {
        if (queueIndex !in queue.indices) return
        val song = queue[queueIndex]
        scope.launch {
            try {
                status = "Playing ${song.title}..."
                val stream = resolver.resolve(song.id)
                if (stream == null) {
                    status = "Could not play ${song.title}"
                    return@launch
                }
                if (currentSong != null && isPlaying && transitionMode != "Off") {
                    incomingSong = song
                    engine.crossfadeTo(
                        url = stream.url,
                        seconds = blendSeconds,
                        automix = transitionMode == "Auto Mix",
                        streamUserAgent = stream.userAgent
                    ) {
                        currentSong = song
                        incomingSong = null
                        currentStreamUrl = stream.url
                        duration = stream.durationMillis / 1000.0
                        isPlaying = true
                        trackEndHandled = false
                    }
                } else {
                    engine.play(stream.url, stream.userAgent)
                    currentSong = song
                    currentStreamUrl = stream.url
                    isPlaying = true
                    duration = stream.durationMillis / 1000.0
                    trackEndHandled = false
                    tickPosition()
                }
                status = ""
                recordPlay(song)
                extendQueueWithRadio(song)
            } catch (error: CancellationException) {
                throw error
            } catch (error: Exception) {
                incomingSong = null
                isPlaying = false
                status = "Could not play ${song.title}: ${error.message ?: "audio engine failed"}"
            }
        }
    }

    /** Moves to the song before the current one. */
    fun playPrevious() {
        if (position > 3.0) {
            seekToFraction(0.0)
            return
        }
        if (queueIndex > 0) {
            queueIndex -= 1
            startCurrentQueueSong()
        } else if (repeatMode == "All" && queue.isNotEmpty()) {
            queueIndex = queue.lastIndex
            startCurrentQueueSong()
        } else {
            seekToFraction(0.0)
        }
    }

    /** Moves the playhead to a fraction of the song. */
    fun seekToFraction(fraction: Double) {
        val deck = engine.currentDeck() ?: return
        val target = seekTargetSeconds(fraction, deck.durationSeconds(), duration) ?: return
        position = target
        trackEndHandled = false
        deck.seekTo(target)
    }

    /** Cycles the transition mode the same way the macOS app does. */
    fun cycleTransitionMode() {
        saveTransitionMode(nextOption(transitionMode, appMetadata.transitionModes))
    }

    fun playNext() {
        if (repeatMode == "One" && currentSong != null) {
            seekToFraction(0.0)
            return
        }
        if (queueIndex + 1 in queue.indices) {
            queueIndex += 1
            startCurrentQueueSong()
        } else if (repeatMode == "All" && queue.isNotEmpty()) {
            queueIndex = 0
            startCurrentQueueSong()
        } else if (isAutoplay && currentSong != null) {
            playRadioNext()
        } else {
            togglePlayPause(false)
            seekToFraction(0.0)
        }
    }

    private fun extendQueueWithRadio(seed: CoreSong) {
        if (!isAutoplay || !dynamicUpNextEnabled) return
        if (queue.size > 6 && queueIndex < queue.lastIndex - 1) return
        if (!radioRequestedIds.add(seed.id)) return
        scope.launch {
            val additions = resolver.radio(seed.id).filter { candidate ->
                candidate.id.isNotBlank() && queue.none { it.id == candidate.id }
            }.take(20)
            if (additions.isEmpty()) {
                radioRequestedIds.remove(seed.id)
            } else {
                queue = queue + additions
            }
        }
    }

    private fun playRadioNext() {
        val seed = currentSong ?: return
        scope.launch {
            val additions = resolver.radio(seed.id).filter { candidate ->
                candidate.id.isNotBlank() && queue.none { it.id == candidate.id }
            }.take(20)
            if (additions.isEmpty()) {
                togglePlayPause(false)
                seekToFraction(0.0)
                return@launch
            }
            queue = queue + additions
            queueIndex += 1
            startCurrentQueueSong()
        }
    }

    fun togglePlay() {
        togglePlayPause(null)
    }

    private fun togglePlayPause(playing: Boolean?) {
        if (currentSong == null) {
            searchResults.firstOrNull { it.kind == "song" || it.kind == "video" }?.let { play(it, searchResults) }
            return
        }
        isPlaying = playing ?: !isPlaying
        if (isPlaying) engine.resume() else engine.pause()
    }

    fun toggleShuffle() {
        isShuffle = !isShuffle
        val current = currentSong
        if (current == null) return
        if (isShuffle) {
            if (originalQueue.isEmpty()) originalQueue = queue
            queue = listOf(current) + queue.filter { it.id != current.id }.shuffled()
        } else if (originalQueue.isNotEmpty()) {
            queue = originalQueue
        }
        queueIndex = queue.indexOfFirst { it.id == current.id }.coerceAtLeast(0)
    }

    fun playRandom() {
        val song = randomCandidates.randomOrNull() ?: return
        play(song, randomCandidates)
    }

    fun cycleRepeatMode() {
        repeatMode = nextOption(repeatMode, appMetadata.repeatModes)
    }

    fun cycleSleepTimer() {
        setSleepTimer(nextOption(sleepTimerOption, appMetadata.sleepTimerOptions))
    }

    private fun setSleepTimer(option: String) {
        sleepTimerJob?.cancel()
        sleepTimerJob = null
        sleepTimerOption = option
        sleepTimerRemainingSeconds = 0
        val minutes = option.substringBefore(" ").toIntOrNull()
        if (minutes == null) return
        sleepTimerRemainingSeconds = minutes * 60
        sleepTimerJob = scope.launch {
            while (sleepTimerRemainingSeconds > 0) {
                delay(1_000)
                sleepTimerRemainingSeconds -= 1
            }
            if (sleepTimerOption != "Off") {
                togglePlayPause(false)
                sleepTimerOption = "Off"
            }
        }
    }

    fun playAt(index: Int) {
        if (index !in queue.indices) return
        queueIndex = index
        startCurrentQueueSong()
    }

    fun removeFromQueue(index: Int) {
        if (index !in queue.indices) return
        val removingCurrent = index == queueIndex
        val removed = queue[index]
        queue = queue.filterIndexed { itemIndex, _ -> itemIndex != index }
        originalQueue = originalQueue.filter { it.id != removed.id }
        if (queue.isEmpty()) {
            queueIndex = -1
            currentSong = null
            isPlaying = false
            isTransitioning = false
            engine.stop()
            return
        }
        if (removingCurrent) {
            queueIndex = index.coerceAtMost(queue.lastIndex)
            startCurrentQueueSong()
        } else if (index < queueIndex) {
            queueIndex -= 1
        }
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

    private fun recordPlay(song: CoreSong) {
        val current = library ?: CoreLibrary(emptyList(), emptyList(), null)
        val updated = current.copy(history = (listOf(song) + current.history).distinctBy { it.id }.take(500))
        library = updated
        scope.launch {
            libraryStore.write(libraryFile().path, updated)
        }
    }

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
            if (currentSong?.id != song.id) return@launch
            lyrics = lines
            translatedLyrics = emptyList()
            if (lyricsDisplayMode == "Translate" || lyricsDisplayMode == "Both") {
                isTranslatingLyrics = true
                val translated = resolver.translateLyrics(
                    videoId = song.id,
                    lines = lines,
                    targetLanguage = lyricsTargetLanguage,
                    provider = "Google Translate"
                )
                if (currentSong?.id == song.id) translatedLyrics = translated
                isTranslatingLyrics = false
            }
        }
    }

    private fun tickPosition() {
        positionJob?.cancel()
        positionJob = scope.launch {
            while (true) {
                val deck = engine.currentDeck()
                position = deck?.positionSeconds() ?: 0.0
                deck?.durationSeconds()?.let { deckDuration ->
                    if (deckDuration > 0.0) duration = deckDuration
                }
                isTransitioning = engine.isFading
                transitionProgress = engine.fadeProgress
                if (isPlaying && !trackEndHandled && !engine.isFading && duration > 0.0 && position >= duration) {
                    trackEndHandled = true
                    if (sleepTimerOption == "End of track") {
                        togglePlayPause(false)
                        sleepTimerOption = "Off"
                    } else {
                        playNext()
                    }
                }
                delay(200)
            }
        }
    }
}

private fun nextOption(current: String, options: List<String>): String {
    if (options.isEmpty()) return current
    val index = options.indexOf(current)
    return options[(index + 1) % options.size]
}

internal fun preparePlaybackQueue(
    song: CoreSong,
    queue: List<CoreSong>,
    shuffle: Boolean
): List<CoreSong> {
    val playable = queue.filter { it.kind == "song" || it.kind == "video" }
    val selected = playable.firstOrNull { it == song }
        ?: playable.firstOrNull { song.id.isNotBlank() && it.id == song.id }
    val combined = if (selected == null) listOf(song) + playable else playable
    if (!shuffle) return combined
    val others = combined.filterNot {
        it == song || (song.id.isNotBlank() && it.id == song.id)
    }.shuffled()
    return listOf(song) + others
}

internal fun seekTargetSeconds(fraction: Double, deckDuration: Double?, knownDuration: Double): Double? {
    val length = sequenceOf(deckDuration, knownDuration)
        .filterNotNull()
        .firstOrNull { it.isFinite() && it > 0.0 }
        ?: return null
    return length * fraction.coerceIn(0.0, 1.0)
}
