package dev.anothermusic.desktop

import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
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
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.AutoAwesome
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
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import dev.anothermusic.desktop.core.CoreSong
import kotlin.math.absoluteValue

/**
 * The big player, laid out like the macOS one: the deck on the left with the title, the
 * transition toggle and the heart, the scrubber, the transport and the volume, and the lyrics
 * on the right.
 */
@Composable
fun ExpandedPlayer(state: AppState) {
    val song = state.currentSong ?: return

    Box(modifier = Modifier.fillMaxSize().background(Theme.background)) {
        // Cover art wash behind the top of the window
        state.currentSong?.thumbnail?.let { thumb ->
            coverWash(thumb)
        }

        Row(
            modifier = Modifier
                .fillMaxSize()
                .background(Theme.background)
                .padding(horizontal = 28.dp, vertical = 22.dp),
            horizontalArrangement = Arrangement.spacedBy(24.dp)
        ) {
            Column(
                modifier = Modifier.width(380.dp).fillMaxHeight(),
                verticalArrangement = Arrangement.spacedBy(14.dp)
            ) {
                Spacer(Modifier.height(4.dp))
                Deck(state.currentSong!!, state, Modifier.size(320.dp).align(Alignment.CenterHorizontally))
                TrackHeader(state.currentSong!!, state)
                Scrubber(state, Modifier.fillMaxWidth())
                Transport(state, Modifier.align(Alignment.CenterHorizontally))
                Volume(state, Modifier.fillMaxWidth())
            }

            LyricsPanel(state, Modifier.weight(1f).fillMaxHeight())
        }
    }
}

/** The cover, turning while the music plays, like the turntable on macOS. */
@Composable
private fun Deck(song: CoreSong, state: AppState, modifier: Modifier = Modifier) {
    var image by remember(song.thumbnail) { mutableStateOf<ImageBitmap?>(null) }
    LaunchedEffect(song.thumbnail) { image = song.thumbnail?.let { loadCoverImpl(it) } }
    val spin = rememberInfiniteTransition(label = "deck")
    val angle by spin.animateFloat(
        initialValue = 0f,
        targetValue = 360f,
        animationSpec = infiniteRepeatable(tween(12000, easing = LinearEasing), RepeatMode.Restart),
        label = "spin"
    )

    Box(modifier = modifier, contentAlignment = Alignment.Center) {
        Box(
            modifier = Modifier
                .size(300.dp)
                .clip(RoundedCornerShape(18.dp))
                .background(Color.White.copy(alpha = 0.06f)),
            contentAlignment = Alignment.Center
        ) {
            val bitmap = image
            if (bitmap != null) {
                Image(
                    bitmap = bitmap,
                    contentDescription = song.title,
                    contentScale = ContentScale.Crop,
                    modifier = Modifier
                        .size(296.dp)
                        .clip(RoundedCornerShape(16.dp))
                        .graphicsLayer {
                            rotationZ = if (state.isPlaying) angle else 0f
                            scaleX = if (state.isPlaying) 1f else 0.92f
                            scaleY = if (state.isPlaying) 1f else 0.92f
                        }
                )
                // the incoming cover takes over while the blend runs
                if (state.isTransitioning) {
                    CoverImageImpl(
                        urlString = state.incomingSong?.thumbnail,
                        modifier = Modifier
                            .size(296.dp)
                            .clip(RoundedCornerShape(16.dp)),
                        alpha = state.transitionProgress
                    )
                }
            } else {
                Text(
                    song.title.take(1).uppercase(),
                    color = Color.White.copy(alpha = 0.3f),
                    style = MaterialTheme.typography.displaySmall
                )
            }
        }
        // the needle, the same mark the macOS turntable has
        Box(
            modifier = Modifier
                .align(Alignment.TopEnd)
                .padding(14.dp)
                .size(26.dp)
                .clip(CircleShape)
                .background(Color.White.copy(alpha = 0.10f)),
            contentAlignment = Alignment.Center
        ) {
            Box(
                modifier = Modifier
                    .width(2.dp)
                    .height(14.dp)
                    .background(Color.White.copy(alpha = 0.55f))
                    .graphicsLayer { rotationZ = -28f }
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
        Column(modifier = Modifier.weight(1f)) {
            val incoming = state.incomingSong
            if (incoming != null && state.isTransitioning) {
                // the incoming title takes over as the blend runs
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
                Text(
                    song.title,
                    color = Theme.primary.copy(alpha = 1f - state.transitionProgress),
                    style = MaterialTheme.typography.titleLarge,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis
                )
                Text(
                    song.artist,
                    color = Theme.secondary.copy(alpha = 1f - state.transitionProgress),
                    style = MaterialTheme.typography.bodyMedium,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis
                )
            } else {
                Text(
                    song.title,
                    color = Theme.primary,
                    style = MaterialTheme.typography.titleLarge,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis
                )
                Text(
                    song.artist,
                    color = Theme.secondary,
                    style = MaterialTheme.typography.bodyMedium,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis
                )
            }
        }
        // the transition toggle, the same place the macOS app keeps it
        Box(
            modifier = Modifier
                .size(36.dp)
                .clip(CircleShape)
                .background(
                    if (state.isTransitioning) Color.White.copy(alpha = 0.22f) else Color.Transparent
                )
                .clickable { state.cycleTransitionMode() },
            contentAlignment = Alignment.Center
        ) {
            Icon(
                imageVector = transitionIcon(state.transitionMode),
                contentDescription = "Transition: ${state.transitionMode}",
                tint = if (state.transitionMode == "Off") Theme.tertiary else Theme.primary,
                modifier = Modifier.size(18.dp)
            )
        }
        Box(
            modifier = Modifier
                .size(36.dp)
                .clip(CircleShape)
                .clickable { state.toggleLike(song) },
            contentAlignment = Alignment.Center
        ) {
            Icon(
                imageVector = if (state.isLiked(song)) Icons.Filled.Favorite else Icons.Filled.FavoriteBorder,
                contentDescription = "Like",
                tint = if (state.isLiked(song)) Theme.accent else Theme.secondary,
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
            Text(formatTime(state.position), color = Theme.tertiary, style = MaterialTheme.typography.bodySmall)
            Text(formatTime(state.duration), color = Theme.tertiary, style = MaterialTheme.typography.bodySmall)
        }
    }
}

@Composable
private fun Transport(state: AppState, modifier: androidx.compose.ui.Modifier = androidx.compose.ui.Modifier) {
    Row(
        modifier = modifier,
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(18.dp)
    ) {
        IconButton(onClick = { state.playPrevious() }) {
            Icon(Icons.Filled.SkipPrevious, "Previous", tint = Theme.primary, modifier = Modifier.size(28.dp))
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
            Icon(Icons.Filled.SkipNext, "Next", tint = Theme.primary, modifier = Modifier.size(28.dp))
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

/** The lyrics on the right, the line that is playing highlighted. */
@Composable
private fun LyricsPanel(state: AppState, modifier: androidx.compose.ui.Modifier = androidx.compose.ui.Modifier) {
    LaunchedEffect(state.currentSong?.id) {
        state.currentSong?.let { state.loadLyrics(it) }
    }
    val positionMs = (state.position * 1000).toLong()

    Box(
        modifier = modifier
            .clip(RoundedCornerShape(Theme.cornerLarge))
            .background(Color.White.copy(alpha = 0.04f))
            .padding(vertical = 18.dp, horizontal = 22.dp)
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
                for ((timeMs, text) in state.lyrics) {
                    val active = positionMs >= timeMs &&
                        (state.lyrics.firstOrNull { it.first > timeMs }?.first ?: Long.MAX_VALUE) > positionMs
                    Text(
                        text,
                        color = if (active) Theme.primary else Theme.tertiary,
                        style = if (active) MaterialTheme.typography.titleMedium else MaterialTheme.typography.bodyLarge,
                        modifier = Modifier.fillMaxWidth()
                    )
                }
            }
        }
    }
}

private fun formatTime(seconds: Double): String {
    val total = seconds.absoluteValue.toInt()
    return "%d:%02d".format(total / 60, total % 60)
}
