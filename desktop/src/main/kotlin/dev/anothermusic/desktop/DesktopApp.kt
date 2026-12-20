package dev.anothermusic.desktop

import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.scaleIn
import androidx.compose.animation.scaleOut
import androidx.compose.animation.slideInHorizontally
import androidx.compose.animation.slideOutHorizontally
import androidx.compose.animation.togetherWith
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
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
        Column(modifier = Modifier.fillMaxSize()) {
            Box(modifier = Modifier.weight(1f).fillMaxWidth()) {
                AnimatedContent(
                    targetState = state.selectedTab,
                    modifier = Modifier.fillMaxSize(),
                    transitionSpec = {
                        fadeIn(tween(160)) togetherWith fadeOut(tween(100))
                    },
                    label = "screen"
                ) { tab ->
                    when (tab) {
                        "Search" -> SearchScreen(state)
                        "Library" -> LibraryScreen(state)
                        "Account" -> AccountScreen(state)
                        "Settings" -> SettingsScreen(state)
                        else -> HomeScreen(state)
                    }
                }
                androidx.compose.animation.AnimatedVisibility(
                    visible = state.selectedCollection != null,
                    enter = slideInHorizontally(tween(240)) { it / 6 } + fadeIn(tween(200)) + scaleIn(tween(220), initialScale = 0.98f),
                    exit = slideOutHorizontally(tween(180)) { it / 6 } + fadeOut(tween(160))
                ) {
                    CollectionDetailScreen(state)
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

        AnimatedVisibility(
            visible = state.isPlayerExpanded,
            enter = fadeIn(tween(180)) + scaleIn(tween(180), initialScale = 0.97f),
            exit = fadeOut(tween(140)) + scaleOut(tween(140), targetScale = 0.98f)
        ) {
            Box(
                modifier = Modifier.fillMaxSize().background(Color(0xF2000000)),
                contentAlignment = Alignment.Center
            ) {
                ExpandedPlayer(state)
            }
        }
    }
}
