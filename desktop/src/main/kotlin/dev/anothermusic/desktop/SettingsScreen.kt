package dev.anothermusic.desktop

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.Image
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.ArrowBack
import androidx.compose.material.icons.filled.Chat
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.Download
import androidx.compose.material.icons.filled.Favorite
import androidx.compose.material.icons.filled.LaptopMac
import androidx.compose.material.icons.filled.MusicNote
import androidx.compose.material.icons.filled.OpenInNew
import androidx.compose.material.icons.filled.Wifi
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Slider
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import dev.anothermusic.desktop.core.CoreFamilyApp
import dev.anothermusic.desktop.core.DesktopUpdate
import dev.anothermusic.desktop.core.DesktopUpdater
import java.awt.Desktop
import java.net.URI
import kotlin.system.exitProcess
import kotlinx.coroutines.launch
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties

/** The Audio Lab options, the same ones the macOS app has. */
@Composable
fun SettingsScreen(state: AppState) {
    var section by remember { mutableStateOf("General") }
    Column(
        modifier = Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(24.dp),
        verticalArrangement = Arrangement.spacedBy(18.dp)
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            IconButton(onClick = { state.selectedTab = "Account" }) {
                Icon(Icons.Filled.ArrowBack, "Back", tint = Theme.primary)
            }
            Text("Settings", style = MaterialTheme.typography.headlineMedium, color = Theme.primary)
        }

        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            listOf("General", "About").forEach { category ->
                Text(
                    category,
                    color = if (section == category) Theme.primary else Theme.secondary,
                    style = MaterialTheme.typography.labelLarge,
                    modifier = Modifier
                        .clip(RoundedCornerShape(12.dp))
                        .background(if (section == category) Color.White.copy(alpha = 0.14f) else Color.White.copy(alpha = 0.06f))
                        .clickable { section = category }
                        .padding(horizontal = 18.dp, vertical = 9.dp)
                )
            }
        }

        if (section == "About") {
            AboutSection(state)
        } else {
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
            for (mode in state.appMetadata.transitionModes) {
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
                        Icon(Icons.Filled.Check, "Selected", tint = Theme.primary)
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

        }
    }
}

@Composable
private fun AboutSection(state: AppState) {
    val metadata = state.appMetadata
    val appIcon = remember { DesktopBranding.loadIconBitmap() }
    val scope = rememberCoroutineScope()
    var updateStatus by remember { mutableStateOf("") }
    var availableUpdate by remember { mutableStateOf<DesktopUpdate?>(null) }
    var showUpdateDialog by remember { mutableStateOf(false) }
    Column(verticalArrangement = Arrangement.spacedBy(18.dp)) {
        Column(verticalArrangement = Arrangement.spacedBy(3.dp)) {
            Text("About", style = MaterialTheme.typography.headlineSmall, color = Theme.primary)
            Text(metadata.name, style = MaterialTheme.typography.bodySmall, color = Theme.secondary)
        }

        Column(modifier = Modifier.glassPanel()) {
            Row(
                modifier = Modifier.fillMaxWidth().padding(18.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                Box(
                    modifier = Modifier
                        .size(76.dp)
                        .clip(RoundedCornerShape(18.dp))
                        .background(Color.White.copy(alpha = 0.08f)),
                    contentAlignment = Alignment.Center
                ) {
                    if (appIcon != null) {
                        Image(bitmap = appIcon, contentDescription = metadata.name, modifier = Modifier.size(68.dp))
                    }
                }
                Spacer(Modifier.width(20.dp))
                Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    Text(metadata.name, style = MaterialTheme.typography.titleLarge, color = Theme.primary, fontWeight = FontWeight.Bold)
                    Text("Version ${DesktopUpdater.currentVersion}", style = MaterialTheme.typography.bodyMedium, color = Theme.secondary)
                    Text(metadata.tagline, style = MaterialTheme.typography.bodySmall, color = Theme.tertiary)
                    Text(metadata.compatibility, style = MaterialTheme.typography.bodySmall, color = Theme.tertiary)
                }
            }
        }

        AboutActionRow(
            icon = Icons.Filled.Download,
            title = "Software Update",
            subtitle = "Appcast feed with release notes and native installer",
            action = if (updateStatus == "Checking...") "Checking" else "Check Updates",
            onAction = {
                updateStatus = "Checking..."
                scope.launch {
                    runCatching { DesktopUpdater.check() }
                        .onSuccess { update ->
                            availableUpdate = update
                            updateStatus = if (update == null) {
                                "No update is available for this platform yet"
                            } else {
                                "Version ${update.version} is available"
                            }
                            showUpdateDialog = update != null
                        }
                        .onFailure { error ->
                            System.err.println("Update check failed: ${error.message ?: error::class.simpleName}")
                            updateStatus = "Could not check for updates. Check your internet connection."
                        }
                }
            }
        )

        if (updateStatus.isNotBlank() && !showUpdateDialog) {
            Text(updateStatus, color = Theme.secondary, style = MaterialTheme.typography.bodySmall)
        }

        AboutActionRow(
            icon = Icons.Filled.Favorite,
            title = "GitHub Sponsors",
            subtitle = "Support ${metadata.name} and open-source development",
            action = "Sponsor",
            onAction = { openExternalUrl(metadata.sponsorURL) }
        )

        Column(modifier = Modifier.glassPanel()) {
            Text(
                "${metadata.familyName} Family",
                style = MaterialTheme.typography.titleMedium,
                color = Theme.primary,
                modifier = Modifier.padding(start = 16.dp, top = 14.dp)
            )
            metadata.apps.filterNot { it.id == "another.music" }.forEach { app ->
                FamilyAppRow(app)
            }
        }

        Column(modifier = Modifier.glassPanel(), verticalArrangement = Arrangement.spacedBy(6.dp)) {
            Text(
                "Open-source credits",
                style = MaterialTheme.typography.titleMedium,
                color = Theme.primary,
                modifier = Modifier.padding(start = 16.dp, top = 14.dp)
            )
            Text(
                metadata.mochyCredit,
                color = Theme.secondary,
                style = MaterialTheme.typography.bodyMedium,
                modifier = Modifier.padding(horizontal = 16.dp)
            )
            Text(
                metadata.mochyURL,
                color = Theme.tertiary,
                style = MaterialTheme.typography.bodySmall,
                modifier = Modifier
                    .padding(horizontal = 16.dp, vertical = 8.dp)
                    .clickable { openExternalUrl(metadata.mochyURL) }
            )
        }

        Text(
            "The library, settings, stream resolver, and app-family details are shared with the macOS app.",
            color = Theme.tertiary,
            style = MaterialTheme.typography.bodySmall
        )
    }

    if (showUpdateDialog && availableUpdate != null) {
        val update = availableUpdate!!
        Dialog(
            onDismissRequest = { showUpdateDialog = false },
            properties = DialogProperties(usePlatformDefaultWidth = false)
        ) {
            Column(
                modifier = Modifier.fillMaxWidth(0.62f).clip(RoundedCornerShape(24.dp)).background(Theme.surfaceRaised).padding(24.dp),
                verticalArrangement = Arrangement.spacedBy(14.dp)
            ) {
                Text("anotherMusic ${update.version}", style = MaterialTheme.typography.headlineSmall, color = Theme.primary)
                Text(
                    update.notes.replace(Regex("<[^>]+>"), " ").replace(Regex("\\s+"), " ").trim(),
                    style = MaterialTheme.typography.bodyMedium,
                    color = Theme.secondary
                )
                Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    Text(
                        "Later",
                        color = Theme.secondary,
                        modifier = Modifier.clip(RoundedCornerShape(10.dp)).background(Color.White.copy(alpha = 0.08f)).clickable { showUpdateDialog = false }.padding(horizontal = 16.dp, vertical = 9.dp)
                    )
                    Text(
                        "Download & Install",
                        color = Theme.primary,
                        modifier = Modifier.clip(RoundedCornerShape(10.dp)).background(Color.White.copy(alpha = 0.14f)).clickable {
                            updateStatus = "Downloading..."
                            scope.launch {
                                runCatching {
                                    val installer = DesktopUpdater.download(update)
                                    updateStatus = "Installing..."
                                    DesktopUpdater.install(installer)
                                }.onSuccess {
                                    exitProcess(0)
                                }.onFailure { error ->
                                    updateStatus = error.message?.takeIf { it.isNotBlank() } ?: "Could not install the update"
                                    showUpdateDialog = false
                                }
                            }
                        }.padding(horizontal = 16.dp, vertical = 9.dp)
                    )
                }
            }
        }
    }
}

@Composable
private fun AboutActionRow(
    icon: ImageVector,
    title: String,
    subtitle: String,
    action: String,
    onAction: () -> Unit
) {
    Column(modifier = Modifier.glassPanel()) {
        Row(
            modifier = Modifier.fillMaxWidth().padding(16.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            Icon(icon, title, tint = Theme.secondary, modifier = Modifier.size(20.dp))
            Spacer(Modifier.width(14.dp))
            Column(modifier = Modifier.weight(1f)) {
                Text(title, color = Theme.primary, style = MaterialTheme.typography.titleSmall)
                Text(subtitle, color = Theme.tertiary, style = MaterialTheme.typography.bodySmall)
            }
            Text(
                action,
                color = Theme.primary,
                style = MaterialTheme.typography.labelLarge,
                modifier = Modifier
                    .clip(RoundedCornerShape(10.dp))
                    .background(Color.White.copy(alpha = 0.12f))
                    .clickable(onClick = onAction)
                    .padding(horizontal = 12.dp, vertical = 8.dp)
            )
        }
    }
}

@Composable
private fun FamilyAppRow(app: CoreFamilyApp) {
    val accent = colorFromHex(app.accentHex)
    Row(
        modifier = Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 10.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Box(
            modifier = Modifier
                .size(38.dp)
                .clip(RoundedCornerShape(11.dp))
                .background(Brush.linearGradient(listOf(accent.copy(alpha = 0.9f), accent.copy(alpha = 0.55f)))),
            contentAlignment = Alignment.Center
        ) {
            Icon(familyIcon(app.symbolName), app.name, tint = Color.White, modifier = Modifier.size(19.dp))
        }
        Spacer(Modifier.width(12.dp))
        Column(modifier = Modifier.weight(1f)) {
            Text(app.name, color = Theme.primary, style = MaterialTheme.typography.bodyMedium, fontWeight = FontWeight.SemiBold)
            Text(app.subtitle, color = Theme.secondary, style = MaterialTheme.typography.bodySmall)
        }
        Row(
            modifier = Modifier
                .clip(RoundedCornerShape(10.dp))
                .background(Color.White.copy(alpha = 0.12f))
                .clickable { openExternalUrl(app.downloadURL) }
                .padding(horizontal = 12.dp, vertical = 8.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            Text("Download", color = Theme.primary, style = MaterialTheme.typography.labelLarge)
            Icon(Icons.Filled.OpenInNew, "Open releases", tint = Theme.primary, modifier = Modifier.size(13.dp))
        }
    }
}

private fun familyIcon(symbolName: String): ImageVector = when (symbolName) {
    "macbook.gen2" -> Icons.Filled.LaptopMac
    "message.fill" -> Icons.Filled.Chat
    "antenna.radiowaves.left.and.right" -> Icons.Filled.Wifi
    else -> Icons.Filled.MusicNote
}

private fun colorFromHex(hex: String): Color {
    val value = hex.removePrefix("#").toLongOrNull(16) ?: 0x4C8DFF
    return Color(0xFF000000.toInt() or value.toInt())
}

private fun openExternalUrl(url: String) {
    runCatching {
        if (Desktop.isDesktopSupported()) {
            Desktop.getDesktop().browse(URI(url))
        }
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
