package dev.anothermusic.desktop

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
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
import androidx.compose.material3.IconButton
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import dev.anothermusic.desktop.core.CoreSong

/**
 * The bar at the bottom, laid out like the macOS app: the mini player on the left, the tabs on
 * the right, and a progress line along the bottom.
 */
@Composable
fun PlayerBar(state: AppState) {
    Row(
        modifier = Modifier
            .clip(RoundedCornerShape(32.dp))
            .background(Theme.glass.copy(alpha = 0.92f))
            .padding(horizontal = 10.dp, vertical = 8.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        state.currentSong?.let { song ->
            MiniPlayerInfo(song = song, state = state)
            Spacer(Modifier.width(14.dp))
            TransportControls(state)
            Spacer(Modifier.width(14.dp))
            Box(Modifier.width(1.dp).height(26.dp).background(Theme.hairline.copy(alpha = 2f)))
            Spacer(Modifier.width(10.dp))
        }
        Spacer(Modifier.weight(1f))
        Tabs(state)
    }
}

@Composable
private fun MiniPlayerInfo(song: CoreSong, state: AppState) {
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .clip(RoundedCornerShape(10.dp))
            .clickable { state.isPlayerExpanded = true }
            .padding(end = 6.dp)
    ) {
        Cover(song, size = 38)
        Spacer(Modifier.width(10.dp))
        Column {
            Text(
                song.title,
                style = MaterialTheme.typography.bodyMedium,
                color = Color.White,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.width(150.dp)
            )
            Text(
                song.artist,
                style = MaterialTheme.typography.bodySmall,
                color = Color.White.copy(alpha = 0.5f),
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.width(150.dp)
            )
        }
    }
}

@Composable
private fun TransportControls(state: AppState) {
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(2.dp)) {
        IconButton(onClick = { state.playNext() }) {
            Icon(Icons.Filled.SkipPrevious, "Previous", tint = Color.White.copy(alpha = 0.8f))
        }
        IconButton(onClick = { state.togglePlay() }) {
            Icon(
                if (state.isPlaying) Icons.Filled.Pause else Icons.Filled.PlayArrow,
                if (state.isPlaying) "Pause" else "Play",
                tint = Color.White,
                modifier = Modifier.size(22.dp)
            )
        }
        IconButton(onClick = { state.playNext() }) {
            Icon(Icons.Filled.SkipNext, "Next", tint = Color.White.copy(alpha = 0.8f))
        }
    }
}

@Composable
private fun Tabs(state: AppState) {
    Row(horizontalArrangement = Arrangement.spacedBy(4.dp)) {
        for (tab in DesktopTabs.entries) {
            val selected = state.selectedTab == tab.title
            Box(
                modifier = Modifier
                    .size(width = 46.dp, height = 40.dp)
                    .clip(RoundedCornerShape(20.dp))
                    .background(if (selected) Color.White.copy(alpha = 0.20f) else Color.Transparent)
                    .clickable { state.selectedTab = tab.title },
                contentAlignment = Alignment.Center
            ) {
                Icon(tab.icon, tab.title, tint = if (selected) Color.White else Color.White.copy(alpha = 0.55f))
            }
        }
    }
}

/** The big player that opens over everything. */
@Composable
fun ExpandedPlayer(state: AppState) {
    val song = state.currentSong ?: return
    Box(
        modifier = Modifier
            .fillMaxWidth()
            .height(520.dp)
            .clip(RoundedCornerShape(28.dp))
            .background(Theme.surfaceRaised)
            .padding(28.dp)
    ) {
        Column(horizontalAlignment = Alignment.CenterHorizontally) {
            Cover(song, size = 260)
            Spacer(Modifier.height(22.dp))
            Text(song.title, style = MaterialTheme.typography.headlineSmall, color = Color.White)
            Text(song.artist, style = MaterialTheme.typography.bodyMedium, color = Color.White.copy(alpha = 0.55f))
            Spacer(Modifier.height(18.dp))
            LinearProgressIndicator(
                progress = { if (state.duration > 0) (state.position / state.duration).toFloat().coerceIn(0f, 1f) else 0f },
                modifier = Modifier.fillMaxWidth()
            )
            Spacer(Modifier.height(10.dp))
            TransportControls(state)
        }
    }
}
