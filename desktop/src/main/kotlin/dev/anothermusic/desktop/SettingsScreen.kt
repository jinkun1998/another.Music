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
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Slider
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
        modifier = Modifier.fillMaxSize().padding(24.dp),
        verticalArrangement = Arrangement.spacedBy(18.dp)
    ) {
        Text("Settings", style = MaterialTheme.typography.headlineMedium, color = Theme.primary)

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

        Text(
            "The library and the settings are shared with the macOS app, so both read the same files.",
            color = Theme.tertiary,
            style = MaterialTheme.typography.bodySmall
        )
    }
}
