package dev.anothermusic.desktop.core

import androidx.compose.foundation.Image as ComposeImage
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.toComposeImageBitmap
import org.jetbrains.skia.Image
import androidx.compose.ui.layout.ContentScale
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

@Composable
fun CoverImageImpl(
    urlString: String?,
    modifier: androidx.compose.ui.Modifier = androidx.compose.ui.Modifier,
    alpha: Float = 1f
) {
    var image by remember(urlString) { mutableStateOf<androidx.compose.ui.graphics.ImageBitmap?>(null) }
    LaunchedEffect(urlString) {
        image = urlString?.let { loadCoverImpl(it) }
    }
    val bitmap = image
    if (bitmap != null) {
        Box(modifier = modifier) {
            ComposeImage(
                bitmap = bitmap,
                contentDescription = null,
                contentScale = androidx.compose.ui.layout.ContentScale.Crop,
                alpha = alpha,
                modifier = androidx.compose.ui.Modifier.matchParentSize()
            )
        }
    }
}

/** Downloads a cover and turns it into something Compose can draw. */
suspend fun loadCoverImpl(url: String): ImageBitmap? = withContext(Dispatchers.IO) {
    runCatching {
        val bytes = java.net.URI(url).toURL().openStream().use { it.readBytes() }
        Image.makeFromEncoded(bytes).toComposeImageBitmap()
    }.getOrNull()
}

