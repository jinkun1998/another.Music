package dev.anothermusic.desktop

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Settings
import androidx.compose.material3.Icon
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.draw.clip
import androidx.compose.ui.unit.dp
import androidx.compose.material3.Text

/**
 * The desktop app, laid out like the macOS one: the screen fills the window, the bar with the
 * player and the tabs sits at the bottom, and the big player opens over everything.
 */
@Composable
fun DesktopApp() {
    val scope = rememberCoroutineScope()
    val state = remember(scope) { AppState(scope) }

    Box(modifier = Modifier.fillMaxSize().background(Theme.background)) {
        // the dimmed artwork wash behind the top of the window
        coverWash(state.currentSong?.thumbnail, enabled = state.backgroundGlow)

        Column(modifier = Modifier.fillMaxSize()) {
            Box(modifier = Modifier.weight(1f).fillMaxWidth()) {
                when (state.selectedTab) {
                    "Search" -> SearchScreen(state)
                    "Library" -> LibraryScreen(state)
                    "Account" -> AccountScreen(state)
                    "Settings" -> SettingsScreen(state)
                    else -> HomeScreen(state)
                }
            }
            if (state.status.isNotBlank()) {
                Text(
                    state.status,
                    color = Color.White.copy(alpha = 0.55f),
                    style = androidx.compose.material3.MaterialTheme.typography.bodySmall,
                    modifier = Modifier.padding(start = 24.dp, bottom = 4.dp)
                )
            }
            Box(
                modifier = Modifier.fillMaxWidth().padding(horizontal = 24.dp, vertical = 18.dp),
                contentAlignment = Alignment.Center
            ) {
                PlayerBar(state)
            }
        }

        Box(
            modifier = Modifier
                .align(Alignment.TopEnd)
                .padding(18.dp)
                .size(38.dp)
                .clip(CircleShape)
                .background(Color.White.copy(alpha = 0.08f))
                .clickable { state.selectedTab = "Settings" },
            contentAlignment = Alignment.Center
        ) {
            Icon(Icons.Filled.Settings, "Settings", tint = Color.White.copy(alpha = 0.72f), modifier = Modifier.size(18.dp))
        }

        if (state.isPlayerExpanded) {
            Box(
                modifier = Modifier.fillMaxSize().background(Color(0xF2000000)),
                contentAlignment = Alignment.Center
            ) {
                ExpandedPlayer(state)
            }
        }
    }
}
