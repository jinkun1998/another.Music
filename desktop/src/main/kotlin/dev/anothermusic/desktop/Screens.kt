package dev.anothermusic.desktop

import androidx.compose.foundation.Image
import androidx.compose.foundation.background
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
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Favorite
import androidx.compose.material.icons.filled.FavoriteBorder
import androidx.compose.material.icons.filled.Home
import androidx.compose.material.icons.filled.LibraryMusic
import androidx.compose.material.icons.filled.Person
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
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.toComposeImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import dev.anothermusic.desktop.core.CoreSong
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.jetbrains.skia.Image

enum class DesktopTabs(val title: String, val icon: androidx.compose.ui.graphics.vector.ImageVector) {
    Home("Home", Icons.Filled.Home),
    Search("Search", Icons.Filled.Search),
    Library("Library", Icons.Filled.LibraryMusic),
    Account("Account", Icons.Filled.Person),
    Settings("Settings", Icons.Filled.Settings)
}

@Composable
fun HomeScreen(state: AppState) {
    LazyColumn(
        modifier = Modifier.fillMaxSize(),
        contentPadding = androidx.compose.foundation.layout.PaddingValues(24.dp),
        verticalArrangement = Arrangement.spacedBy(24.dp)
    ) {
        item {
            Text("Home", style = MaterialTheme.typography.headlineMedium, color = Color.White)
        }
        if (state.homeSections.isEmpty()) {
            item { Text("Loading…", color = Color.White.copy(alpha = 0.5f)) }
        }
        items(state.homeSections) { section ->
            Column(
                modifier = Modifier.glassPanel(),
                verticalArrangement = Arrangement.spacedBy(10.dp)
            ) {
                Text(
                    section.title,
                    style = MaterialTheme.typography.titleMedium,
                    color = Theme.primary,
                    modifier = Modifier.padding(start = 14.dp, top = 12.dp)
                )
                LazyRow(horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                    items(section.items) { song ->
                        Column(
                            modifier = Modifier.width(140.dp).padding(bottom = 14.dp),
                            verticalArrangement = Arrangement.spacedBy(6.dp)
                        ) {
                            Cover(song, size = 140)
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
            }
        }
    }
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
        LazyColumn(verticalArrangement = Arrangement.spacedBy(4.dp)) {
            items(state.searchResults) { song ->
                SongRow(song, state)
            }
        }
    }
}

@Composable
fun LibraryScreen(state: AppState) {
    val library = state.library
    LazyColumn(
        modifier = Modifier.fillMaxSize(),
        contentPadding = androidx.compose.foundation.layout.PaddingValues(24.dp),
        verticalArrangement = Arrangement.spacedBy(4.dp)
    ) {
        item { Text("Library", style = MaterialTheme.typography.headlineMedium, color = Color.White) }
        item {
            Text(
                "Liked songs",
                style = MaterialTheme.typography.titleMedium,
                color = Color.White,
                modifier = Modifier.padding(top = 12.dp)
            )
        }
        items(library?.liked.orEmpty()) { song -> SongRow(song, state) }
        item {
            Text(
                "Recently played",
                style = MaterialTheme.typography.titleMedium,
                color = Color.White,
                modifier = Modifier.padding(top = 12.dp)
            )
        }
        items(library?.history.orEmpty()) { song -> SongRow(song, state) }
    }
}

@Composable
fun AccountScreen(state: AppState) {
    Column(modifier = Modifier.fillMaxSize().padding(24.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
        Text("Account", style = MaterialTheme.typography.headlineMedium, color = Color.White)
        Text(
            state.library?.username?.let { "Signed in as $it" } ?: "Not signed in",
            color = Color.White.copy(alpha = 0.6f)
        )
        Text(
            "The library and the settings are shared with the macOS app, so both read the same file.",
            color = Color.White.copy(alpha = 0.4f),
            style = MaterialTheme.typography.bodySmall
        )
    }
}

@Composable
private fun SongRow(song: CoreSong, state: AppState) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(10.dp))
            .clickable { state.play(song) }
            .padding(vertical = 6.dp, horizontal = 4.dp),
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
fun CoverImage(url: String, modifier: Modifier = Modifier, alpha: Float = 1f) {
    var image by remember(url) { mutableStateOf<ImageBitmap?>(null) }
    LaunchedEffect(url) { image = loadCover(url) }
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
        image = song.thumbnail?.let { loadCover(it) }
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

private suspend fun loadCover(url: String): ImageBitmap? = withContext(Dispatchers.IO) {
    runCatching {
        val bytes = java.net.URI(url).toURL().openStream().use { it.readBytes() }
        Image.makeFromEncoded(bytes).toComposeImageBitmap()
    }.getOrNull()
}
