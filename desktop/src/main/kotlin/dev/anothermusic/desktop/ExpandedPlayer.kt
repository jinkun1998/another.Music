package dev.anothermusic.desktop

import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.AutoAwesome
import androidx.compose.material.icons.filled.Bedtime
import androidx.compose.material.icons.filled.ArrowDownward
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.GraphicEq
import androidx.compose.material.icons.filled.QueueMusic
import androidx.compose.material.icons.filled.Repeat
import androidx.compose.material.icons.filled.RepeatOne
import androidx.compose.material.icons.filled.Share
import androidx.compose.material.icons.filled.Shuffle
import androidx.compose.material.icons.filled.Pause
import androidx.compose.material.icons.filled.VolumeDown
import androidx.compose.material.icons.filled.VolumeUp
import androidx.compose.material.icons.filled.Favorite
import androidx.compose.material.icons.filled.FavoriteBorder
import androidx.compose.material.icons.filled.PlayArrow
import androidx.compose.material.icons.filled.SkipNext
import androidx.compose.material.icons.filled.SkipPrevious
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import dev.anothermusic.desktop.core.CoverImageImpl
import dev.anothermusic.desktop.core.loadCoverImpl
import androidx.compose.material3.Slider
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalClipboardManager
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import dev.anothermusic.desktop.core.CoreSong
import kotlinx.coroutines.delay
import kotlin.math.absoluteValue

/**
 * The big player, laid out like the macOS one: the deck on the left with the title, the
 * transition toggle and the heart, the scrubber, the transport and the volume, and the lyrics
 * on the right.
 */
@Composable
fun ExpandedPlayer(state: AppState) {
    val song = state.currentSong ?: return
    var showQueue by remember { mutableStateOf(false) }
    var showStream by remember { mutableStateOf(false) }
    var showShare by remember { mutableStateOf(false) }
    val clipboard = LocalClipboardManager.current

    Box(modifier = Modifier.fillMaxSize().background(Theme.background)) {
        // Cover art wash behind the top of the window
        state.currentSong?.thumbnail?.let { thumb ->
            coverWash(thumb, enabled = state.backgroundGlow)
        }

        Column(
            modifier = Modifier
                .fillMaxSize()
                .background(Theme.background)
                .padding(horizontal = 28.dp, vertical = 18.dp)
        ) {
            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(10.dp)
            ) {
                HeaderButton(Icons.Filled.ArrowDownward, "Hide") { state.isPlayerExpanded = false }
                Spacer(Modifier.weight(1f))
                HeaderButton(Icons.Filled.QueueMusic, "Queue", selected = showQueue) { showQueue = !showQueue }
                HeaderButton(
                    Icons.Filled.Bedtime,
                    state.sleepTimerOption,
                    selected = state.sleepTimerOption != "Off"
                ) { state.cycleSleepTimer() }
                HeaderButton(Icons.Filled.GraphicEq, "Stream", selected = showStream) { showStream = true }
                HeaderButton(Icons.Filled.Share, "Share") {
                    showShare = true
                    state.loadShareLinks(song)
                }
            }
            Row(
                modifier = Modifier.fillMaxWidth().weight(1f),
                horizontalArrangement = Arrangement.spacedBy(28.dp)
            ) {
                Column(
                    modifier = Modifier.width(400.dp).fillMaxHeight(),
                    verticalArrangement = Arrangement.spacedBy(14.dp)
                ) {
                    Spacer(Modifier.height(2.dp))
                    if (state.playerStyle == "Vinyl") {
                        VinylDeck(song, state, Modifier.size(340.dp).align(Alignment.CenterHorizontally))
                    } else {
                        CoverDeck(song, state, Modifier.size(320.dp).align(Alignment.CenterHorizontally))
                    }
                    TrackHeader(song, state)
                    Scrubber(state, Modifier.fillMaxWidth())
                    Transport(state, Modifier.align(Alignment.CenterHorizontally))
                    Volume(state, Modifier.fillMaxWidth())
                }
                if (showQueue) {
                    QueueDrawer(state, Modifier.weight(1f).fillMaxHeight())
                } else {
                    LyricsPanel(state, Modifier.weight(1f).fillMaxHeight())
                }
            }
        }
    }

    if (showStream) {
        StreamDialog(state, onDismiss = { showStream = false })
    }
    if (showShare) {
        ShareDialog(
            state = state,
            song = song,
            onCopy = { text ->
                clipboard.setText(AnnotatedString(text))
                state.status = "Link copied"
            },
            onDismiss = { showShare = false }
        )
    }
}

@Composable
private fun CoverDeck(song: CoreSong, state: AppState, modifier: Modifier = Modifier) {
    Box(
        modifier = modifier
            .clip(RoundedCornerShape(24.dp))
            .background(Color(0xFF111114))
            .border(1.dp, Color.White.copy(alpha = 0.12f), RoundedCornerShape(24.dp)),
        contentAlignment = Alignment.Center
    ) {
        CoverImageImpl(
            urlString = song.thumbnail,
            modifier = Modifier.fillMaxSize().clip(RoundedCornerShape(24.dp)),
            alpha = if (state.isTransitioning) 1f - state.transitionProgress else 1f
        )
        if (state.isTransitioning) {
            CoverImageImpl(
                urlString = state.incomingSong?.thumbnail,
                modifier = Modifier.fillMaxSize().clip(RoundedCornerShape(24.dp)),
                alpha = state.transitionProgress
            )
        }
    }
}

@Composable
private fun HeaderButton(
    icon: androidx.compose.ui.graphics.vector.ImageVector,
    label: String,
    selected: Boolean = false,
    onClick: () -> Unit
) {
    Row(
        modifier = Modifier
            .clip(RoundedCornerShape(22.dp))
            .background(if (selected) Color.White.copy(alpha = 0.20f) else Color.White.copy(alpha = 0.10f))
            .border(1.dp, Color.White.copy(alpha = 0.15f), RoundedCornerShape(22.dp))
            .clickable(onClick = onClick)
            .padding(horizontal = 13.dp, vertical = 8.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(6.dp)
    ) {
        Icon(icon, label, tint = Theme.primary, modifier = Modifier.size(14.dp))
        Text(label, color = Theme.primary, style = MaterialTheme.typography.labelLarge)
    }
}

/** The turntable: a dark deck, a grooved record and the album cover in its centre. */
@Composable
private fun VinylDeck(song: CoreSong, state: AppState, modifier: Modifier = Modifier) {
    var image by remember(song.thumbnail) { mutableStateOf<ImageBitmap?>(null) }
    LaunchedEffect(song.thumbnail) { image = song.thumbnail?.let { loadCoverImpl(it) } }
    val spin = rememberInfiniteTransition(label = "deck")
    val angle by spin.animateFloat(
        initialValue = 0f,
        targetValue = 360f,
        animationSpec = infiniteRepeatable(tween(12000, easing = LinearEasing), RepeatMode.Restart),
        label = "spin"
    )

    Box(
        modifier = modifier
            .clip(RoundedCornerShape(24.dp))
            .background(Color(0xFF111114))
            .border(1.dp, Color.White.copy(alpha = 0.12f), RoundedCornerShape(24.dp)),
        contentAlignment = Alignment.Center
    ) {
        Box(
            modifier = Modifier
                .size(270.dp)
                .clip(CircleShape)
                .background(Color.Black)
                .border(2.dp, Color.White.copy(alpha = 0.13f), CircleShape)
                .border(1.dp, Color.White.copy(alpha = 0.07f), CircleShape)
                .graphicsLayer {
                    rotationZ = if (state.isPlaying && state.discRotatingAnimation) angle else 0f
                    scaleX = if (state.isPlaying) 1f else 0.96f
                    scaleY = if (state.isPlaying) 1f else 0.96f
                },
            contentAlignment = Alignment.Center
        ) {
            Box(
                modifier = Modifier.size(218.dp).clip(CircleShape).border(1.dp, Color.White.copy(alpha = 0.06f), CircleShape),
                contentAlignment = Alignment.Center
            ) {
                Box(
                    modifier = Modifier.size(168.dp).clip(CircleShape).border(1.dp, Color.White.copy(alpha = 0.06f), CircleShape),
                    contentAlignment = Alignment.Center
                ) {
                    val bitmap = image
                    if (bitmap != null) {
                        Image(
                            bitmap = bitmap,
                            contentDescription = song.title,
                            contentScale = ContentScale.Crop,
                            modifier = Modifier.size(138.dp).clip(CircleShape)
                        )
                    } else {
                        Text(
                            song.title.take(1).uppercase(),
                            color = Color.White.copy(alpha = 0.3f),
                            style = MaterialTheme.typography.displaySmall
                        )
                    }
                    if (state.isTransitioning) {
                        CoverImageImpl(
                            urlString = state.incomingSong?.thumbnail,
                            modifier = Modifier.size(138.dp).clip(CircleShape),
                            alpha = state.transitionProgress
                        )
                    }
                }
                Box(
                    modifier = Modifier.size(15.dp).clip(CircleShape).background(Color.White.copy(alpha = 0.82f))
                )
            }
        }
        Box(
            modifier = Modifier
                .align(Alignment.TopEnd)
                .padding(22.dp)
                .size(34.dp)
                .clip(CircleShape)
                .background(Color.White.copy(alpha = 0.12f)),
            contentAlignment = Alignment.Center
        ) {
            Box(
                modifier = Modifier
                    .width(2.dp)
                    .height(24.dp)
                    .background(Color.White.copy(alpha = 0.58f))
                    .graphicsLayer {
                        rotationZ = -28f
                        translationX = 3f
                        translationY = 5f
                    }
            )
        }
        Box(
            modifier = Modifier
                .align(Alignment.BottomStart)
                .padding(22.dp)
                .size(42.dp)
                .clip(RoundedCornerShape(12.dp))
                .background(Color.White.copy(alpha = 0.07f)),
            contentAlignment = Alignment.Center
        ) {
            Box(
                modifier = Modifier
                    .size(18.dp)
                    .clip(CircleShape)
                    .background(Color.White.copy(alpha = 0.16f))
            )
        }
    }
}

/** The title, the artist, the transition toggle and the heart. */
@Composable
private fun TrackHeader(song: CoreSong, state: AppState) {
    Row(
        modifier = Modifier.fillMaxWidth(),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Box(modifier = Modifier.weight(1f).height(56.dp)) {
            val incoming = state.incomingSong
            Column(modifier = Modifier.align(Alignment.CenterStart)) {
                Text(
                    song.title,
                    color = Theme.primary.copy(alpha = if (incoming == null) 1f else 1f - state.transitionProgress),
                    style = MaterialTheme.typography.titleLarge,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis
                )
                Text(
                    song.artist,
                    color = Theme.secondary.copy(alpha = if (incoming == null) 1f else 1f - state.transitionProgress),
                    style = MaterialTheme.typography.bodyMedium,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis
                )
            }
            if (incoming != null) {
                Column(modifier = Modifier.align(Alignment.CenterStart)) {
                    Text(
                        incoming.title,
                        color = Theme.primary.copy(alpha = state.transitionProgress),
                        style = MaterialTheme.typography.titleLarge,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis
                    )
                    Text(
                        incoming.artist,
                        color = Theme.secondary.copy(alpha = state.transitionProgress),
                        style = MaterialTheme.typography.bodyMedium,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis
                    )
                }
            }
        }
        // the transition toggle, the same place the macOS app keeps it
        var pulse by remember { mutableStateOf(1f) }
        LaunchedEffect(state.isTransitioning) {
            pulse = 1f
            while (state.isTransitioning) {
                pulse = 1.10f
                delay(325)
                pulse = 0.95f
                delay(325)
            }
        }
        Box(
            modifier = Modifier
                .size(36.dp)
                .clickable { state.cycleTransitionMode() },
            contentAlignment = Alignment.Center
        ) {
            Icon(
                imageVector = transitionIcon(state.transitionMode),
                contentDescription = "Transition: ${state.transitionMode}",
                tint = if (state.transitionMode == "Off") Theme.tertiary else Theme.primary,
                modifier = Modifier.size(18.dp).graphicsLayer {
                    if (state.isTransitioning) {
                        scaleX = pulse
                        scaleY = pulse
                        rotationZ = if (pulse > 1f) 5f else -5f
                    }
                }
            )
        }
        val targetSong = if (state.isTransitioning && state.transitionProgress >= 0.5f) {
            state.incomingSong ?: song
        } else {
            song
        }
        Box(
            modifier = Modifier
                .size(36.dp)
                .clip(CircleShape)
                .clickable { state.toggleLike(targetSong) },
            contentAlignment = Alignment.Center
        ) {
            Icon(
                imageVector = if (state.isLiked(targetSong)) Icons.Filled.Favorite else Icons.Filled.FavoriteBorder,
                contentDescription = "Like",
                tint = if (state.isLiked(targetSong)) Theme.primary else Theme.secondary,
                modifier = Modifier.size(19.dp)
            )
        }
    }
}

private fun transitionIcon(mode: String) = when (mode) {
    "Cross Fade" -> Icons.Filled.VolumeUp
    "Off" -> Icons.Filled.Pause
    else -> Icons.Filled.AutoAwesome
}

@Composable
private fun Scrubber(state: AppState, modifier: androidx.compose.ui.Modifier = androidx.compose.ui.Modifier) {
    var dragging by remember { mutableStateOf(false) }
    var dragValue by remember { mutableStateOf(0f) }
    val progress = if (state.duration > 0) (state.position / state.duration).toFloat() else 0f
    val displayedPosition = if (dragging) state.duration * dragValue else state.position

    Column(modifier = modifier) {
        Slider(
            value = if (dragging) dragValue else progress,
            onValueChange = {
                dragging = true
                dragValue = it
            },
            onValueChangeFinished = {
                dragging = false
                state.seekToFraction(dragValue.toDouble())
            },
            valueRange = 0f..1f
        )
        Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
            Text(formatTime(displayedPosition), color = Theme.tertiary, style = MaterialTheme.typography.bodySmall)
            Text(formatTime(state.duration), color = Theme.tertiary, style = MaterialTheme.typography.bodySmall)
        }
    }
}

@Composable
private fun Transport(state: AppState, modifier: androidx.compose.ui.Modifier = androidx.compose.ui.Modifier) {
    Row(
        modifier = modifier,
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(14.dp)
    ) {
        IconButton(onClick = { state.toggleShuffle() }) {
            Icon(
                Icons.Filled.Shuffle,
                "Shuffle",
                tint = if (state.isShuffle) Theme.accent else Theme.secondary,
                modifier = Modifier.size(19.dp)
            )
        }
        IconButton(onClick = { state.playPrevious() }) {
            Icon(Icons.Filled.SkipPrevious, "Previous", tint = Theme.primary, modifier = Modifier.size(24.dp))
        }
        Box(
            modifier = Modifier
                .size(56.dp)
                .clip(CircleShape)
                .background(Color.White.copy(alpha = 0.12f))
                .clickable { state.togglePlay() },
            contentAlignment = Alignment.Center
        ) {
            Icon(
                if (state.isPlaying) Icons.Filled.Pause else Icons.Filled.PlayArrow,
                if (state.isPlaying) "Pause" else "Play",
                tint = Theme.primary,
                modifier = Modifier.size(24.dp)
            )
        }
        IconButton(onClick = { state.playNext() }) {
            Icon(Icons.Filled.SkipNext, "Next", tint = Theme.primary, modifier = Modifier.size(24.dp))
        }
        IconButton(onClick = { state.cycleRepeatMode() }) {
            Icon(
                if (state.repeatMode == "One") Icons.Filled.RepeatOne else Icons.Filled.Repeat,
                "Repeat: ${state.repeatMode}",
                tint = if (state.repeatMode == "Off") Theme.secondary else Theme.accent,
                modifier = Modifier.size(19.dp)
            )
        }
    }
}

@Composable
private fun Volume(state: AppState, modifier: androidx.compose.ui.Modifier = androidx.compose.ui.Modifier) {
    Row(modifier = modifier, verticalAlignment = Alignment.CenterVertically) {
        Icon(Icons.Filled.VolumeDown, "Volume", tint = Theme.secondary, modifier = Modifier.size(16.dp))
        Slider(
            value = state.volume,
            onValueChange = { state.changeVolume(it) },
            valueRange = 0f..1f,
            modifier = Modifier.weight(1f).padding(horizontal = 8.dp)
        )
        Icon(Icons.Filled.VolumeUp, "Volume", tint = Theme.secondary, modifier = Modifier.size(16.dp))
    }
}

@Composable
private fun QueueDrawer(state: AppState, modifier: Modifier = Modifier) {
    Column(
        modifier = modifier
            .clip(RoundedCornerShape(Theme.cornerLarge))
            .background(Color.White.copy(alpha = 0.04f))
            .padding(horizontal = 18.dp, vertical = 16.dp)
    ) {
        Text("Queue", color = Theme.primary, style = MaterialTheme.typography.titleLarge)
        Text(
            "${state.queue.size} songs",
            color = Theme.tertiary,
            style = MaterialTheme.typography.bodySmall,
            modifier = Modifier.padding(top = 2.dp, bottom = 12.dp)
        )
        Row(
            modifier = Modifier.fillMaxWidth().padding(bottom = 10.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            Text("Autoplay", color = Theme.secondary, style = MaterialTheme.typography.bodyMedium)
            Spacer(Modifier.weight(1f))
            Switch(checked = state.isAutoplay, onCheckedChange = state::saveAutoplay)
        }
        androidx.compose.foundation.lazy.LazyColumn(verticalArrangement = Arrangement.spacedBy(5.dp)) {
            items(state.queue.size) { index ->
                val song = state.queue[index]
                val selected = song.id == state.currentSong?.id
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(12.dp))
                        .background(if (selected) Color.White.copy(alpha = 0.12f) else Color.Transparent)
                        .clickable { state.playAt(index) }
                        .padding(7.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    CoverImageImpl(
                        urlString = song.thumbnail,
                        modifier = Modifier.size(42.dp).clip(RoundedCornerShape(9.dp))
                    )
                    Spacer(Modifier.width(11.dp))
                    Column(modifier = Modifier.weight(1f)) {
                        Text(
                            song.title,
                            color = if (selected) Theme.primary else Theme.secondary,
                            style = MaterialTheme.typography.bodyMedium,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis
                        )
                        Text(
                            song.artist,
                            color = Theme.tertiary,
                            style = MaterialTheme.typography.bodySmall,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis
                        )
                    }
                    IconButton(onClick = { state.removeFromQueue(index) }) {
                        Icon(Icons.Filled.Delete, "Remove", tint = Theme.tertiary, modifier = Modifier.size(17.dp))
                    }
                }
            }
        }
    }
}

@Composable
private fun StreamDialog(state: AppState, onDismiss: () -> Unit) {
    Dialog(onDismissRequest = onDismiss, properties = DialogProperties(usePlatformDefaultWidth = false)) {
        Box(
            modifier = Modifier
                .fillMaxWidth(0.68f)
                .clip(RoundedCornerShape(24.dp))
                .background(Theme.surfaceRaised)
                .padding(26.dp)
        ) {
            Column(verticalArrangement = Arrangement.spacedBy(14.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Icon(Icons.Filled.GraphicEq, "Stream", tint = Theme.primary)
                    Spacer(Modifier.width(10.dp))
                    Text("Stream details", color = Theme.primary, style = MaterialTheme.typography.headlineSmall)
                }
                state.currentSong?.let {
                    DetailRow("Title", it.title)
                    DetailRow("Artist", it.artist)
                }
                DetailRow("Duration", formatTime(state.duration))
                DetailRow("Format", "Adaptive YouTube Music stream")
                Text(
                    state.currentStreamUrl,
                    color = Theme.tertiary,
                    style = MaterialTheme.typography.bodySmall,
                    maxLines = 4,
                    overflow = TextOverflow.Ellipsis
                )
                Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.End) {
                    Text(
                        "Close",
                        color = Theme.primary,
                        modifier = Modifier
                            .clip(RoundedCornerShape(18.dp))
                            .clickable(onClick = onDismiss)
                            .padding(horizontal = 16.dp, vertical = 9.dp)
                    )
                }
            }
        }
    }
}

@Composable
private fun ShareDialog(state: AppState, song: CoreSong, onCopy: (String) -> Unit, onDismiss: () -> Unit) {
    val platforms = listOf(
        "spotify" to "Spotify",
        "appleMusic" to "Apple Music",
        "soundcloud" to "SoundCloud",
        "tidal" to "Tidal",
        "deezer" to "Deezer"
    )
    Dialog(onDismissRequest = onDismiss, properties = DialogProperties(usePlatformDefaultWidth = false)) {
        Box(
            modifier = Modifier
                .fillMaxWidth(0.58f)
                .clip(RoundedCornerShape(24.dp))
                .background(Theme.surfaceRaised)
                .padding(24.dp)
        ) {
            Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                Text("Share", color = Theme.primary, style = MaterialTheme.typography.headlineSmall)
                Text(
                    song.title,
                    color = Theme.secondary,
                    style = MaterialTheme.typography.bodyMedium
                )
                ShareRow("YouTube Music", url = "https://music.youtube.com/watch?v=${song.id}", onCopy = onCopy)
                if (state.isResolvingShareLinks) {
                    Text("Resolving links...", color = Theme.tertiary, style = MaterialTheme.typography.bodySmall)
                } else if (state.shareLinks.isEmpty()) {
                    Text("No streaming links found", color = Theme.tertiary, style = MaterialTheme.typography.bodySmall)
                } else {
                    for ((platform, label) in platforms) {
                        state.shareLinks[platform]?.let { link ->
                            ShareRow(
                                title = label,
                                subtitle = if (link.exact) link.via ?: "Exact match" else "Search fallback",
                                url = link.url,
                                onCopy = onCopy
                            )
                        }
                    }
                }
                Text(
                    "Close",
                    color = Theme.primary,
                    modifier = Modifier
                        .align(Alignment.End)
                        .clip(RoundedCornerShape(16.dp))
                        .clickable(onClick = onDismiss)
                        .padding(horizontal = 14.dp, vertical = 8.dp)
                )
            }
        }
    }
}

@Composable
private fun ShareRow(title: String, subtitle: String? = null, url: String, onCopy: (String) -> Unit) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(12.dp))
            .background(Color.White.copy(alpha = 0.06f))
            .clickable { onCopy(url) }
            .padding(horizontal = 14.dp, vertical = 11.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Column(modifier = Modifier.weight(1f)) {
            Text(title, color = Theme.primary, style = MaterialTheme.typography.bodyMedium)
            subtitle?.let {
                Text(it, color = Theme.tertiary, style = MaterialTheme.typography.bodySmall)
            }
        }
        Text("Copy", color = Theme.secondary, style = MaterialTheme.typography.labelMedium)
    }
}

@Composable
private fun DetailRow(label: String, value: String) {
    Row(modifier = Modifier.fillMaxWidth()) {
        Text(label, color = Theme.tertiary, style = MaterialTheme.typography.bodySmall, modifier = Modifier.width(86.dp))
        Text(value, color = Theme.primary, style = MaterialTheme.typography.bodyMedium, modifier = Modifier.weight(1f))
    }
}

/** The lyrics on the right, the line that is playing highlighted. */
@Composable
private fun LyricsPanel(state: AppState, modifier: androidx.compose.ui.Modifier = androidx.compose.ui.Modifier) {
    LaunchedEffect(state.currentSong?.id) {
        state.currentSong?.let { state.loadLyrics(it) }
    }
    val positionMs = (state.position * 1000).toLong()

    Box(
        modifier = modifier
            .padding(vertical = 24.dp, horizontal = 34.dp)
    ) {
        if (state.lyrics.isEmpty()) {
            Text(
                "No lyrics yet",
                color = Theme.tertiary,
                style = MaterialTheme.typography.bodyMedium,
                modifier = Modifier.align(Alignment.Center)
            )
        } else {
            Column(
                modifier = Modifier.verticalScroll(rememberScrollState()),
                verticalArrangement = Arrangement.spacedBy(12.dp)
            ) {
                for ((index, lyric) in state.lyrics.withIndex()) {
                    val (timeMs, text) = lyric
                    val active = positionMs >= timeMs &&
                        (state.lyrics.firstOrNull { it.first > timeMs }?.first ?: Long.MAX_VALUE) > positionMs
                    Column(modifier = Modifier.fillMaxWidth()) {
                        Text(
                            text,
                            color = if (active) Theme.primary else Theme.tertiary,
                            style = if (active) MaterialTheme.typography.headlineSmall else MaterialTheme.typography.bodyLarge,
                            modifier = Modifier.fillMaxWidth()
                        )
                        state.translatedLyrics.getOrNull(index)?.takeIf { it.isNotBlank() }?.let { translated ->
                            Text(
                                translated,
                                color = if (active) Color(0xFFC7E4FF) else Theme.tertiary,
                                style = MaterialTheme.typography.bodyMedium,
                                modifier = Modifier.fillMaxWidth().padding(top = 3.dp)
                            )
                        }
                    }
                }
            }
        }
        if (state.isTranslatingLyrics) {
            Text(
                "Translating...",
                color = Theme.secondary,
                style = MaterialTheme.typography.labelMedium,
                modifier = Modifier.align(Alignment.TopCenter)
            )
        }
    }
}

private fun formatTime(seconds: Double): String {
    val total = seconds.absoluteValue.toInt()
    return "%d:%02d".format(total / 60, total % 60)
}
