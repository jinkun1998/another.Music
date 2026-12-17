package dev.anothermusic.desktop

import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Pause
import androidx.compose.material.icons.filled.PlayArrow
import androidx.compose.material.icons.filled.SkipNext
import androidx.compose.material.icons.filled.SkipPrevious
import androidx.compose.material.icons.filled.Home
import androidx.compose.material.icons.filled.Search
import androidx.compose.material.icons.filled.LibraryMusic
import androidx.compose.material.icons.filled.Person
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import dev.anothermusic.desktop.core.CoreSong
import dev.anothermusic.desktop.core.CoverImageImpl

/**
 * The bar at the bottom, laid out like the macOS app: the mini player on the left, the tabs on
 * the right.
 */
@Composable
fun PlayerBar(state: AppState) {
    Box(contentAlignment = Alignment.Center) {
        Row(
            modifier = Modifier
                .clip(RoundedCornerShape(32.dp))
                .background(Theme.glass.copy(alpha = 0.88f))
                .border(1.dp, Color.White.copy(alpha = 0.10f), RoundedCornerShape(32.dp))
                .padding(horizontal = 8.dp, vertical = 6.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            state.currentSong?.let { song ->
                MiniPlayerInfo(song = song, state = state)
                Spacer(Modifier.width(12.dp))
                TransportControls(state)
                Spacer(Modifier.width(12.dp))
                Box(Modifier.width(1.dp).height(26.dp).background(Theme.hairline))
                Spacer(Modifier.width(6.dp))
            }
            Tabs(state)
        }
    }
}

@Composable
private fun MiniPlayerInfo(song: CoreSong, state: AppState) {
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
                .clip(RoundedCornerShape(10.dp))
                .clickable(role = Role.Button) { state.isPlayerExpanded = true }
                .padding(end = 4.dp)
    ) {
        Box(
                modifier = Modifier.size(40.dp).clip(CircleShape).background(Color.White.copy(alpha = 0.08f)),
            contentAlignment = Alignment.Center
        ) {
            CoverImageImpl(
                urlString = song.thumbnail,
                modifier = Modifier.fillMaxSize(),
                alpha = if (state.isTransitioning) 1f - state.transitionProgress else 1f
            )
            if (state.isTransitioning) {
                CoverImageImpl(
                    urlString = state.incomingSong?.thumbnail,
                    modifier = Modifier.fillMaxSize(),
                    alpha = state.transitionProgress
                )
            }
        }
        Spacer(Modifier.width(9.dp))
        Column(modifier = Modifier.width(140.dp)) {
            Text(
                song.title,
                style = MaterialTheme.typography.bodyMedium,
                fontWeight = FontWeight.Medium,
                color = Color.White,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
            if (state.isTransitioning && state.incomingSong != null) {
                Text(
                    state.incomingSong?.artist.orEmpty(),
                    style = MaterialTheme.typography.bodySmall,
                    color = Color.White.copy(alpha = 0.5f * state.transitionProgress),
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis
                )
            } else {
                Text(
                    song.artist,
                    style = MaterialTheme.typography.bodySmall,
                    color = Color.White.copy(alpha = 0.5f),
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis
                )
            }
        }
    }
}

@Composable
private fun TransportControls(state: AppState) {
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(3.dp)) {
        TransportButton(
            size = 30.dp,
            onClick = { state.playPrevious() }
        ) {
            Icon(Icons.Filled.SkipPrevious, "Previous", tint = Color.White.copy(alpha = 0.78f))
        }
        TransportButton(
            size = 36.dp,
            emphasized = true,
            onClick = { state.togglePlay() }
        ) {
            Icon(
                if (state.isPlaying) Icons.Filled.Pause else Icons.Filled.PlayArrow,
                if (state.isPlaying) "Pause" else "Play",
                tint = Color.White,
                modifier = Modifier.size(19.dp)
            )
        }
        TransportButton(
            size = 30.dp,
            onClick = { state.playNext() }
        ) {
            Icon(Icons.Filled.SkipNext, "Next", tint = Color.White.copy(alpha = 0.8f))
        }
    }
}

@Composable
private fun TransportButton(
    size: androidx.compose.ui.unit.Dp,
    emphasized: Boolean = false,
    onClick: () -> Unit,
    content: @Composable () -> Unit
) {
    val interactionSource = remember { MutableInteractionSource() }
    val pressed by interactionSource.collectIsPressedAsState()
    val scale by animateFloatAsState(
        targetValue = if (pressed) 0.88f else 1f,
        animationSpec = spring(dampingRatio = 0.55f, stiffness = 700f),
        label = "transport-press"
    )
    Box(
        modifier = Modifier
            .size(size)
            .clip(CircleShape)
            .background(if (emphasized) Color.White.copy(alpha = 0.15f) else Color.Transparent)
            .then(if (emphasized) Modifier.border(1.dp, Color.White.copy(alpha = 0.16f), CircleShape) else Modifier)
            .graphicsLayer {
                scaleX = scale
                scaleY = scale
            }
            .clickable(interactionSource = interactionSource, role = Role.Button, onClick = onClick),
        contentAlignment = Alignment.Center
    ) {
        content()
    }
}

@Composable
private fun Tabs(state: AppState) {
    Row(horizontalArrangement = Arrangement.spacedBy(2.dp)) {
        for (tab in DesktopTabs.entries.filter { it.title in state.appMetadata.navigationSections }) {
            val selected = state.selectedTab == tab.title
            val interactionSource = remember(tab) { MutableInteractionSource() }
            val pressed by interactionSource.collectIsPressedAsState()
            val scale by animateFloatAsState(
                targetValue = if (pressed) 0.88f else 1f,
                animationSpec = spring(dampingRatio = 0.55f, stiffness = 700f),
                label = "tab-press"
            )
            val selectionAlpha by animateFloatAsState(
                targetValue = if (selected) 0.18f else 0f,
                animationSpec = tween(160),
                label = "tab-selection"
            )
            Box(
                modifier = Modifier
                    .size(width = 44.dp, height = 38.dp)
                    .clip(RoundedCornerShape(19.dp))
                    .background(Color.White.copy(alpha = selectionAlpha))
                    .graphicsLayer {
                        scaleX = scale
                        scaleY = scale
                    }
                    .clickable(interactionSource = interactionSource, role = Role.Tab) { state.selectedTab = tab.title },
                contentAlignment = Alignment.Center
            ) {
                Icon(
                    tab.icon,
                    tab.title,
                    tint = if (selected) Color.White else Color.White.copy(alpha = 0.52f),
                    modifier = Modifier.size(19.dp)
                )
            }
        }
    }
}
