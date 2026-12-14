package dev.anothermusic.desktop

import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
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
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Favorite
import androidx.compose.material.icons.filled.FavoriteBorder
import androidx.compose.material.icons.filled.Home
import androidx.compose.material.icons.filled.AutoAwesome
import androidx.compose.material.icons.filled.LibraryMusic
import androidx.compose.material.icons.filled.Pause
import androidx.compose.material.icons.filled.Person
import androidx.compose.material.icons.filled.PlayArrow
import androidx.compose.material.icons.filled.Search
import androidx.compose.material.icons.filled.Settings
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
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
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.toComposeImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import dev.anothermusic.desktop.core.CoreSong
import dev.anothermusic.desktop.core.loadCoverImpl
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.jetbrains.skia.Image

enum class DesktopTabs(val title: String, val icon: androidx.compose.ui.graphics.vector.ImageVector) {
    Home("Home", Icons.Filled.Home),
    Search("Search", Icons.Filled.Search),
    Library("Library", Icons.Filled.LibraryMusic),
    Account("Account", Icons.Filled.Person)
}

@Composable
fun HomeScreen(state: AppState) {
    var showRecap by remember { mutableStateOf(false) }
    val heroPicks = remember(state.homeSections, state.library, state.currentSong) {
        val picks = mutableListOf<Pair<CoreSong, String>>()
        val seen = mutableSetOf<String>()
        fun add(song: CoreSong?, label: String) {
            if (song != null && song.id.isNotBlank() && seen.add(song.id)) picks += song to label
        }
        add(state.currentSong, "Now playing")
        state.library?.history.orEmpty().take(3).forEach { add(it, "On repeat") }
        state.library?.liked.orEmpty().take(2).forEach { add(it, "Because you like") }
        state.homeSections.flatMap { it.items }.forEach { add(it, "You may also like") }
        picks.take(6)
    }
    LazyColumn(
        modifier = Modifier.fillMaxSize(),
        contentPadding = androidx.compose.foundation.layout.PaddingValues(bottom = 28.dp),
        verticalArrangement = Arrangement.spacedBy(28.dp)
    ) {
        item {
            Row(
                modifier = Modifier.fillMaxWidth().padding(horizontal = 36.dp, vertical = 18.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                Text(
                    greeting(state.library?.username),
                    style = MaterialTheme.typography.headlineLarge,
                    color = Theme.primary
                )
                Spacer(Modifier.weight(1f))
                if (!state.library?.history.isNullOrEmpty() || !state.library?.liked.isNullOrEmpty()) {
                    Row(
                        modifier = Modifier
                            .clip(RoundedCornerShape(24.dp))
                            .background(Color.White.copy(alpha = 0.10f))
                            .border(1.dp, Color.White.copy(alpha = 0.16f), RoundedCornerShape(24.dp))
                            .clickable { showRecap = true }
                            .padding(horizontal = 14.dp, vertical = 8.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(6.dp)
                    ) {
                        Icon(Icons.Filled.AutoAwesome, "Rewrap", tint = Theme.primary, modifier = Modifier.size(14.dp))
                        Text("Rewrap", color = Theme.primary, style = MaterialTheme.typography.labelLarge)
                    }
                }
            }
        }
        if (state.homeSections.isEmpty()) {
            item { Text("Loading…", color = Theme.secondary, modifier = Modifier.padding(horizontal = 36.dp)) }
        }
        if (heroPicks.isNotEmpty()) {
            item {
                LazyRow(
                    contentPadding = androidx.compose.foundation.layout.PaddingValues(horizontal = 36.dp),
                    horizontalArrangement = Arrangement.spacedBy(16.dp)
                ) {
                    items(heroPicks) { (song, label) ->
                        HeroCard(song, label, state, Modifier.width(300.dp).height(176.dp))
                    }
                }
            }
        }
        items(state.homeSections) { section ->
            Column(verticalArrangement = Arrangement.spacedBy(14.dp)) {
                Column(modifier = Modifier.padding(horizontal = 36.dp), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    section.label?.takeIf { it.isNotBlank() }?.let {
                        Text(
                            it.uppercase(),
                            color = Theme.tertiary,
                            style = MaterialTheme.typography.labelSmall
                        )
                    }
                    Text(
                        section.title,
                        color = Theme.primary,
                        style = MaterialTheme.typography.headlineSmall
                    )
                }
                if (section.isTrackGrid) {
                    QuickPicks(section.items, state)
                } else {
                    LazyRow(
                        contentPadding = androidx.compose.foundation.layout.PaddingValues(horizontal = 36.dp),
                        horizontalArrangement = Arrangement.spacedBy(16.dp)
                    ) {
                        items(section.items) { song ->
                            SongCard(song, state, Modifier.width(150.dp))
                        }
                    }
                }
            }
        }
    }

    if (showRecap) {
        RecapDialog(state, onDismiss = { showRecap = false })
    }
}

@Composable
private fun HeroCard(song: CoreSong, label: String, state: AppState, modifier: Modifier = Modifier) {
    Box(
        modifier = modifier
            .clip(RoundedCornerShape(22.dp))
            .clickable { state.play(song, state.homeSections.flatMap { it.items }) }
    ) {
        CoverImageImpl(song.thumbnail, Modifier.matchParentSize())
        Box(
            modifier = Modifier.matchParentSize().background(
                Brush.verticalGradient(
                    0f to Color.Transparent,
                    0.58f to Color.Black.copy(alpha = 0.20f),
                    1f to Color.Black.copy(alpha = 0.82f)
                )
            )
        )
        Column(
            modifier = Modifier.align(Alignment.BottomStart).padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(3.dp)
        ) {
            Text(
                label.uppercase(),
                color = Color.White.copy(alpha = 0.72f),
                style = MaterialTheme.typography.labelSmall
            )
            Text(
                song.title,
                color = Color.White,
                style = MaterialTheme.typography.titleMedium,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis
            )
            Text(
                song.artist,
                color = Color.White.copy(alpha = 0.68f),
                style = MaterialTheme.typography.bodySmall,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis
            )
        }
        Box(
            modifier = Modifier
                .align(Alignment.TopEnd)
                .padding(14.dp)
                .size(40.dp)
                .clip(RoundedCornerShape(20.dp))
                .background(Color.White.copy(alpha = 0.18f)),
            contentAlignment = Alignment.Center
        ) {
            Icon(
                if (state.currentSong?.id == song.id && state.isPlaying) Icons.Filled.Pause else Icons.Filled.PlayArrow,
                "Play",
                tint = Color.White,
                modifier = Modifier.size(20.dp)
            )
        }
    }
}

@Composable
private fun QuickPicks(items: List<CoreSong>, state: AppState) {
    val columns = items.chunked(4)
    LazyRow(
        contentPadding = androidx.compose.foundation.layout.PaddingValues(horizontal = 36.dp),
        horizontalArrangement = Arrangement.spacedBy(16.dp)
    ) {
        items(columns.size) { columnIndex ->
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                for (song in columns[columnIndex]) {
                    QuickPickRow(song, state)
                }
            }
        }
    }
}

@Composable
private fun QuickPickRow(song: CoreSong, state: AppState) {
    Row(
        modifier = Modifier
            .width(300.dp)
            .clip(RoundedCornerShape(12.dp))
            .background(Color.White.copy(alpha = 0.05f))
            .clickable { state.play(song, state.homeSections.flatMap { it.items }) }
            .padding(8.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Cover(song, size = 44)
        Spacer(Modifier.width(12.dp))
        Column(modifier = Modifier.weight(1f)) {
            Text(
                song.title,
                color = Theme.primary,
                style = MaterialTheme.typography.bodyMedium,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis
            )
            Text(
                song.artist,
                color = Theme.secondary,
                style = MaterialTheme.typography.bodySmall,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis
            )
        }
    }
}

@Composable
private fun SongCard(song: CoreSong, state: AppState, modifier: Modifier = Modifier) {
    Column(
        modifier = modifier.clickable { state.play(song, state.homeSections.flatMap { it.items }) },
        verticalArrangement = Arrangement.spacedBy(7.dp)
    ) {
        Cover(song, size = 150)
        Text(
            song.title,
            color = Theme.primary,
            style = MaterialTheme.typography.bodyMedium,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis
        )
        Text(
            song.artist,
            color = Theme.secondary,
            style = MaterialTheme.typography.bodySmall,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis
        )
    }
}

@Composable
private fun RecapDialog(state: AppState, onDismiss: () -> Unit) {
    val history = state.library?.history.orEmpty()
    val liked = state.library?.liked.orEmpty()
    val topArtist = (history + liked).groupingBy { it.artist }.eachCount().maxByOrNull { it.value }?.key
    Dialog(onDismissRequest = onDismiss, properties = DialogProperties(usePlatformDefaultWidth = false)) {
        Box(modifier = Modifier.fillMaxWidth(0.72f).clip(RoundedCornerShape(28.dp)).background(Theme.surfaceRaised)) {
            Column(modifier = Modifier.padding(30.dp), verticalArrangement = Arrangement.spacedBy(16.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Icon(Icons.Filled.AutoAwesome, "Rewrap", tint = Theme.accent, modifier = Modifier.size(22.dp))
                    Spacer(Modifier.width(10.dp))
                    Text("Your rewrap", style = MaterialTheme.typography.headlineSmall, color = Theme.primary)
                }
                Text(
                    topArtist?.let { "$it leads your recent listening." } ?: "Your recent listening, gathered in one place.",
                    color = Theme.secondary,
                    style = MaterialTheme.typography.bodyLarge
                )
                Row(horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                    RecapStat("Recent", history.size.toString())
                    RecapStat("Loved", liked.size.toString())
                    RecapStat("Artists", (history + liked).map { it.artist }.distinct().size.toString())
                }
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    for (song in history.take(5)) {
                        QuickPickRow(song, state)
                    }
                }
                Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.End) {
                    Text(
                        "Close",
                        color = Theme.primary,
                        modifier = Modifier.clip(RoundedCornerShape(18.dp)).clickable(onClick = onDismiss).padding(horizontal = 16.dp, vertical = 9.dp)
                    )
                }
            }
        }
    }
}

@Composable
private fun RecapStat(label: String, value: String) {
    Column(
        modifier = Modifier
            .clip(RoundedCornerShape(16.dp))
            .background(Color.White.copy(alpha = 0.06f))
            .padding(horizontal = 16.dp, vertical = 12.dp)
    ) {
        Text(value, color = Theme.primary, style = MaterialTheme.typography.titleLarge)
        Text(label, color = Theme.tertiary, style = MaterialTheme.typography.labelSmall)
    }
}

private fun greeting(username: String?): String {
    val hour = java.time.LocalTime.now().hour
    val part = when (hour) {
        in 5..11 -> "Good morning"
        in 12..17 -> "Good afternoon"
        else -> "Good evening"
    }
    return username?.takeIf { it.isNotBlank() }?.let { "$part, $it" } ?: part
}

@Composable
fun SearchScreen(state: AppState) {
    Column(modifier = Modifier.fillMaxSize().padding(24.dp), verticalArrangement = Arrangement.spacedBy(14.dp)) {
        Text("Search", style = MaterialTheme.typography.headlineMedium, color = Color.White)
        OutlinedTextField(
            value = state.searchQuery,
            onValueChange = { state.search(it) },
            label = { Text("Songs, artists, albums") },
            singleLine = true,
            modifier = Modifier.fillMaxWidth()
        )
        if (state.searchQuery.isBlank() && state.recentSearches.isNotEmpty()) {
            Text("Recent Searches", color = Theme.primary, style = MaterialTheme.typography.titleMedium)
            for (recent in state.recentSearches.take(6)) {
                Text(
                    recent,
                    color = Theme.secondary,
                    style = MaterialTheme.typography.bodyMedium,
                    modifier = Modifier
                        .clip(RoundedCornerShape(12.dp))
                        .background(Color.White.copy(alpha = 0.06f))
                        .clickable { state.search(recent) }
                        .padding(horizontal = 12.dp, vertical = 9.dp)
                )
            }
        }
        LazyColumn(verticalArrangement = Arrangement.spacedBy(4.dp)) {
            items(state.searchResults) { song ->
                SongRow(song, state, state.searchResults)
            }
        }
    }
}

@Composable
fun LibraryScreen(state: AppState) {
    val library = state.library
    var selectedFilter by remember { mutableStateOf("Liked") }
    val items = if (selectedFilter == "Liked") library?.liked.orEmpty() else library?.history.orEmpty()
    LazyColumn(
        modifier = Modifier.fillMaxSize(),
        contentPadding = androidx.compose.foundation.layout.PaddingValues(bottom = 30.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp)
    ) {
        item {
            Row(
                modifier = Modifier.fillMaxWidth().padding(horizontal = 36.dp, vertical = 18.dp),
                horizontalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                for (filter in listOf("Liked", "History")) {
                    val selected = selectedFilter == filter
                    Text(
                        filter,
                        color = if (selected) Color.Black else Theme.secondary,
                        style = MaterialTheme.typography.labelLarge,
                        modifier = Modifier
                            .clip(RoundedCornerShape(18.dp))
                            .background(if (selected) Color.White else Color.White.copy(alpha = 0.10f))
                            .clickable { selectedFilter = filter }
                            .padding(horizontal = 16.dp, vertical = 8.dp)
                    )
                }
            }
        }
        if (items.isEmpty()) {
            item {
                Text(
                    if (selectedFilter == "Liked") "No liked songs yet" else "No listening history yet",
                    color = Theme.tertiary,
                    style = MaterialTheme.typography.bodyLarge,
                    modifier = Modifier.fillMaxWidth().padding(36.dp)
                )
            }
        } else {
            items(items) { song -> SongRow(song, state, items) }
        }
    }
}

@Composable
fun AccountScreen(state: AppState) {
    val library = state.library
    val history = library?.history.orEmpty()
    val liked = library?.liked.orEmpty()
    val username = library?.username?.takeIf { it.isNotBlank() } ?: "Music Listener"
    val topArtists = history.groupingBy { it.artist }.eachCount().entries.sortedByDescending { it.value }.take(6)

    LazyColumn(
        modifier = Modifier.fillMaxSize(),
        contentPadding = androidx.compose.foundation.layout.PaddingValues(bottom = 30.dp),
        verticalArrangement = Arrangement.spacedBy(30.dp)
    ) {
        item {
            Row(
                modifier = Modifier.fillMaxWidth().padding(horizontal = 36.dp, vertical = 24.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                Box(
                    modifier = Modifier.size(88.dp).clip(CircleShape).background(
                        Brush.linearGradient(listOf(Color(0xFFFF4D6D), Color(0xFF4D8DFF)))
                    ),
                    contentAlignment = Alignment.Center
                ) {
                    Text(
                        username.take(1).uppercase(),
                        color = Color.White,
                        style = MaterialTheme.typography.headlineLarge
                    )
                }
                Spacer(Modifier.width(18.dp))
                Column {
                    Text(username, color = Theme.primary, style = MaterialTheme.typography.headlineMedium)
                    Text(
                        "YouTube Music listener",
                        color = Theme.secondary,
                        style = MaterialTheme.typography.bodyMedium
                    )
                }
            }
        }
        item {
            Row(
                modifier = Modifier.fillMaxWidth().padding(horizontal = 36.dp),
                horizontalArrangement = Arrangement.spacedBy(12.dp)
            ) {
                AccountStat("TRACKS PLAYED", history.size.toString(), Modifier.weight(1f))
                AccountStat("FAVORITES", liked.size.toString(), Modifier.weight(1f))
                AccountStat("TOP ARTISTS", topArtists.size.toString(), Modifier.weight(1f))
            }
        }
        if (topArtists.isNotEmpty()) {
            item {
                Column(modifier = Modifier.fillMaxWidth().padding(horizontal = 36.dp)) {
                    Text("Top Artists", color = Theme.primary, style = MaterialTheme.typography.titleLarge)
                    Spacer(Modifier.height(12.dp))
                    for ((index, artist) in topArtists.withIndex()) {
                        Row(
                            modifier = Modifier.fillMaxWidth().padding(vertical = 8.dp),
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Text(
                                "${index + 1}",
                                color = Theme.tertiary,
                                style = MaterialTheme.typography.titleMedium,
                                modifier = Modifier.width(34.dp)
                            )
                            Text(artist.key, color = Theme.secondary, style = MaterialTheme.typography.bodyLarge)
                            Spacer(Modifier.weight(1f))
                            Text(
                                "${artist.value} plays",
                                color = Theme.tertiary,
                                style = MaterialTheme.typography.bodySmall
                            )
                        }
                    }
                }
            }
        }
        if (history.isNotEmpty()) {
            item {
                Column {
                    Text(
                        "Recently Played",
                        color = Theme.primary,
                        style = MaterialTheme.typography.titleLarge,
                        modifier = Modifier.padding(horizontal = 36.dp)
                    )
                    Spacer(Modifier.height(12.dp))
                    LazyRow(
                        contentPadding = androidx.compose.foundation.layout.PaddingValues(horizontal = 36.dp),
                        horizontalArrangement = Arrangement.spacedBy(14.dp)
                    ) {
                        items(history.take(20)) { song ->
                            ProfileSongCard(song, state, history)
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun AccountStat(title: String, value: String, modifier: Modifier = Modifier) {
    Column(
        modifier = modifier
            .clip(RoundedCornerShape(16.dp))
            .background(Color.White.copy(alpha = 0.07f))
            .border(1.dp, Color.White.copy(alpha = 0.08f), RoundedCornerShape(16.dp))
            .padding(horizontal = 14.dp, vertical = 16.dp),
        verticalArrangement = Arrangement.spacedBy(4.dp)
    ) {
        Text(value, color = Theme.primary, style = MaterialTheme.typography.headlineSmall)
        Text(title, color = Theme.tertiary, style = MaterialTheme.typography.labelSmall)
    }
}

@Composable
private fun ProfileSongCard(song: CoreSong, state: AppState, queue: List<CoreSong>) {
    Column(
        modifier = Modifier
            .width(150.dp)
            .clip(RoundedCornerShape(16.dp))
            .background(Color.White.copy(alpha = 0.06f))
            .clickable { state.play(song, queue) }
            .padding(10.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp)
    ) {
        Cover(song, size = 130)
        Text(
            song.title,
            color = Theme.primary,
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
}

@Composable
private fun SongRow(song: CoreSong, state: AppState, queue: List<CoreSong>) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(10.dp))
            .clickable { state.play(song, queue) }
            .padding(vertical = 6.dp, horizontal = 36.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Cover(song, size = 40)
        Spacer(Modifier.width(12.dp))
        Column(modifier = Modifier.weight(1f)) {
            Text(song.title, color = Color.White, maxLines = 1, overflow = TextOverflow.Ellipsis)
            Text(
                song.artist,
                color = Color.White.copy(alpha = 0.5f),
                style = MaterialTheme.typography.bodySmall,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis
            )
        }
        IconButton(onClick = { state.toggleLike(song) }) {
            Icon(
                if (state.isLiked(song)) Icons.Filled.Favorite else Icons.Filled.FavoriteBorder,
                "Like",
                tint = if (state.isLiked(song)) Color(0xFFFF4D6D) else Color.White.copy(alpha = 0.45f)
            )
        }
    }
}

@Composable
fun CoverImageImpl(url: String?, modifier: Modifier = Modifier, alpha: Float = 1f) {
    var image by remember(url) { mutableStateOf<ImageBitmap?>(null) }
    LaunchedEffect(url) { image = url?.let { loadCoverImpl(it) } }
    val bitmap = image
    if (bitmap != null) {
        Image(
            bitmap = bitmap,
            contentDescription = null,
            contentScale = ContentScale.Crop,
            alpha = alpha,
            modifier = modifier
        )
    }
}

@Composable
fun Cover(song: CoreSong, size: Int) {
    var image by remember(song.thumbnail) { mutableStateOf<ImageBitmap?>(null) }
    LaunchedEffect(song.thumbnail) {
        image = song.thumbnail?.let { loadCoverImpl(it) }
    }
    Box(
        modifier = Modifier
            .size(size.dp)
            .clip(RoundedCornerShape(10.dp))
            .background(Color.White.copy(alpha = 0.07f)),
        contentAlignment = Alignment.Center
    ) {
        val bitmap = image
        if (bitmap != null) {
            Image(bitmap = bitmap, contentDescription = song.title, contentScale = ContentScale.Crop)
        } else {
            Text(
                song.title.take(1).uppercase(),
                color = Color.White.copy(alpha = 0.35f),
                style = MaterialTheme.typography.titleLarge
            )
        }
    }
}

