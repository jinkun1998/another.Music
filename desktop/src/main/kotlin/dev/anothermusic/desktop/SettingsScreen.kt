package dev.anothermusic.desktop

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Slider
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.dp

/** The Audio Lab options, the same ones the macOS app has. */
@Composable
fun SettingsScreen(state: AppState) {
    Column(
        modifier = Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(24.dp),
        verticalArrangement = Arrangement.spacedBy(18.dp)
    ) {
        Text("Settings", style = MaterialTheme.typography.headlineMedium, color = Theme.primary)

        Column(
            modifier = Modifier.glassPanel(),
            verticalArrangement = Arrangement.spacedBy(8.dp)
        ) {
            Text(
                "Playback",
                style = MaterialTheme.typography.titleMedium,
                color = Theme.primary,
                modifier = Modifier.padding(start = 16.dp, top = 14.dp)
            )
            ToggleSetting(
                title = "Autoplay",
                enabled = state.isAutoplay,
                onChange = state::saveAutoplay
            )
            ToggleSetting(
                title = "Dynamic Up Next",
                enabled = state.dynamicUpNextEnabled,
                onChange = state::saveDynamicUpNext
            )
            Spacer(Modifier.height(4.dp))
        }

        Column(
            modifier = Modifier.glassPanel(),
            verticalArrangement = Arrangement.spacedBy(8.dp)
        ) {
            Text(
                "Player",
                style = MaterialTheme.typography.titleMedium,
                color = Theme.primary,
                modifier = Modifier.padding(start = 16.dp, top = 14.dp)
            )
            ChoiceSetting(
                title = "Player Style",
                options = listOf("Vinyl" to "Turntable", "Cover" to "Cover Art"),
                selected = state.playerStyle,
                onSelect = state::savePlayerStyle
            )
            ToggleSetting(
                title = "Rotating Disc",
                enabled = state.discRotatingAnimation,
                onChange = state::saveDiscRotatingAnimation
            )
            ToggleSetting(
                title = "Backdrop Cover Glow",
                enabled = state.backgroundGlow,
                onChange = state::saveBackgroundGlow
            )
            Spacer(Modifier.height(4.dp))
        }

        Column(
            modifier = Modifier.glassPanel(),
            verticalArrangement = Arrangement.spacedBy(10.dp)
        ) {
            Text(
                "Transition Mode",
                style = MaterialTheme.typography.titleMedium,
                color = Theme.primary,
                modifier = Modifier.padding(start = 16.dp, top = 14.dp)
            )
            for (mode in listOf("Auto Mix", "Cross Fade", "Off")) {
                val selected = state.transitionMode == mode
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(horizontal = 10.dp)
                        .clip(RoundedCornerShape(Theme.cornerMedium))
                        .background(if (selected) Color.White.copy(alpha = 0.12f) else Color.Transparent)
                        .clickable { state.saveTransitionMode(mode) }
                        .padding(horizontal = 12.dp, vertical = 10.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Text(
                        mode,
                        color = if (selected) Theme.primary else Theme.secondary,
                        style = MaterialTheme.typography.bodyMedium
                    )
                    Spacer(Modifier.weight(1f))
                    if (selected) {
                        Text("✓", color = Theme.primary, style = MaterialTheme.typography.bodyMedium)
                    }
                }
            }
            Spacer(Modifier.height(4.dp))
        }

        Column(
            modifier = Modifier.glassPanel(),
            verticalArrangement = Arrangement.spacedBy(8.dp)
        ) {
            Text(
                "Lyrics",
                style = MaterialTheme.typography.titleMedium,
                color = Theme.primary,
                modifier = Modifier.padding(start = 16.dp, top = 14.dp)
            )
            ChoiceSetting(
                title = "Lyrics Mode",
                options = listOf("Original" to "Original", "Translate" to "Translate"),
                selected = state.lyricsDisplayMode,
                onSelect = state::saveLyricsDisplayMode
            )
            CycleSetting(
                title = "Translation Language",
                selected = state.lyricsTargetLanguage,
                value = languageName(state.lyricsTargetLanguage),
                values = listOf("en", "vi", "ja", "ko", "zh-CN", "zh-TW", "es", "fr", "de", "th", "id", "ru"),
                onSelect = state::saveLyricsTargetLanguage
            )
            Spacer(Modifier.height(4.dp))
        }

        Column(
            modifier = Modifier.glassPanel(),
            verticalArrangement = Arrangement.spacedBy(8.dp)
        ) {
            Row(
                modifier = Modifier.fillMaxWidth().padding(start = 16.dp, end = 16.dp, top = 14.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                Text("Blend Duration", style = MaterialTheme.typography.titleMedium, color = Theme.primary)
                Spacer(Modifier.weight(1f))
                Text(
                    String.format("%.1fs", state.blendSeconds),
                    color = Theme.secondary,
                    style = MaterialTheme.typography.bodyMedium
                )
            }
            Slider(
                value = state.blendSeconds.toFloat(),
                onValueChange = { state.saveBlendDuration(it.toDouble()) },
                valueRange = 2f..12f,
                steps = 19,
                modifier = Modifier.fillMaxWidth().padding(horizontal = 12.dp)
            )
            Spacer(Modifier.height(4.dp))
        }

        Column(
            modifier = Modifier.glassPanel(),
            verticalArrangement = Arrangement.spacedBy(6.dp)
        ) {
            Text(
                "About",
                style = MaterialTheme.typography.titleMedium,
                color = Theme.primary,
                modifier = Modifier.padding(start = 16.dp, top = 14.dp)
            )
            Text(
                "another.Music Desktop 1.0.0",
                color = Theme.secondary,
                style = MaterialTheme.typography.bodyMedium,
                modifier = Modifier.padding(horizontal = 16.dp)
            )
            Text(
                "Started life as a fork of Mochy Music by realidkroo.",
                color = Theme.tertiary,
                style = MaterialTheme.typography.bodySmall,
                modifier = Modifier.padding(horizontal = 16.dp)
            )
            Text(
                "github.com/realidkroo/mochy-music",
                color = Theme.tertiary,
                style = MaterialTheme.typography.bodySmall,
                modifier = Modifier.padding(horizontal = 16.dp, vertical = 8.dp)
            )
        }

        Text(
            "The library and the settings are shared with the macOS app, so both read the same files.",
            color = Theme.tertiary,
            style = MaterialTheme.typography.bodySmall
        )
    }
}

@Composable
private fun ChoiceSetting(
    title: String,
    options: List<Pair<String, String>>,
    selected: String,
    onSelect: (String) -> Unit
) {
    Column(
        modifier = Modifier.fillMaxWidth().padding(horizontal = 12.dp, vertical = 6.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp)
    ) {
        Text(title, color = Theme.secondary, style = MaterialTheme.typography.bodyMedium)
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            for ((value, label) in options) {
                val active = selected == value
                Text(
                    label,
                    color = if (active) Theme.primary else Theme.secondary,
                    style = MaterialTheme.typography.labelLarge,
                    modifier = Modifier
                        .weight(1f)
                        .clip(RoundedCornerShape(12.dp))
                        .background(if (active) Color.White.copy(alpha = 0.14f) else Color.White.copy(alpha = 0.06f))
                        .clickable { onSelect(value) }
                        .padding(horizontal = 10.dp, vertical = 9.dp)
                )
            }
        }
    }
}

@Composable
private fun ToggleSetting(title: String, enabled: Boolean, onChange: (Boolean) -> Unit) {
    Row(
        modifier = Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 6.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Text(title, color = Theme.secondary, style = MaterialTheme.typography.bodyMedium)
        Spacer(Modifier.weight(1f))
        Switch(checked = enabled, onCheckedChange = onChange)
    }
}

@Composable
private fun CycleSetting(title: String, selected: String, value: String, values: List<String>, onSelect: (String) -> Unit) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(12.dp))
            .clickable {
                val index = values.indexOf(selected).coerceAtLeast(0)
                onSelect(values[(index + 1) % values.size])
            }
            .padding(horizontal = 16.dp, vertical = 10.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Text(title, color = Theme.secondary, style = MaterialTheme.typography.bodyMedium)
        Spacer(Modifier.weight(1f))
        Text(value, color = Theme.primary, style = MaterialTheme.typography.bodyMedium)
    }
}

private fun languageName(code: String): String = when (code) {
    "en" -> "English"
    "vi" -> "Vietnamese"
    "ja" -> "Japanese"
    "ko" -> "Korean"
    "zh-CN" -> "Chinese (Simplified)"
    "zh-TW" -> "Chinese (Traditional)"
    "es" -> "Spanish"
    "fr" -> "French"
    "de" -> "German"
    "th" -> "Thai"
    "id" -> "Indonesian"
    "ru" -> "Russian"
    else -> code
}
