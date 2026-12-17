package dev.anothermusic.desktop.core

import androidx.compose.foundation.Image as ComposeImage
import androidx.compose.foundation.layout.Box
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.toComposeImageBitmap
import org.jetbrains.skia.Image
import org.jetbrains.skia.Bitmap
import org.jetbrains.skia.Canvas
import org.jetbrains.skia.Rect
import org.jetbrains.skia.SurfaceProps
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Deferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.async
import java.net.HttpURLConnection
import java.net.URI
import java.util.LinkedHashMap
import java.util.concurrent.ConcurrentHashMap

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

private object CoverCache {
    private const val maxEntries = 16
    private val entries = object : LinkedHashMap<String, ImageBitmap>(16, 0.75f, true) {
        override fun removeEldestEntry(eldest: MutableMap.MutableEntry<String, ImageBitmap>?): Boolean =
            size > maxEntries
    }

    @Synchronized
    fun get(url: String): ImageBitmap? = entries[url]

    @Synchronized
    fun put(url: String, image: ImageBitmap) {
        entries[url] = image
    }
}

private val coverLoader = CoroutineScope(SupervisorJob() + Dispatchers.IO)
private val inFlight = ConcurrentHashMap<String, Deferred<ImageBitmap?>>()

/** Downloads a cover once, then reuses the decoded bitmap across cards and the background wash. */
suspend fun loadCoverImpl(url: String): ImageBitmap? {
    CoverCache.get(url)?.let { return it }
    val pending = inFlight.computeIfAbsent(url) {
        coverLoader.async { downloadCover(url) }
    }
    return try {
        pending.await()?.also { CoverCache.put(url, it) }
    } finally {
        inFlight.remove(url, pending)
    }
}

private fun downloadCover(url: String): ImageBitmap? = runCatching {
    val connection = URI(url).toURL().openConnection() as HttpURLConnection
    connection.connectTimeout = 10_000
    connection.readTimeout = 10_000
        connection.setRequestProperty("User-Agent", "anotherMusic/1.0")
    if (connection.responseCode !in 200..299) return null
    val bytes = connection.inputStream.use { it.readBytes() }
    connection.disconnect()
    val source = Image.makeFromEncoded(bytes)
    val maxDimension = 360
    val scale = minOf(1f, maxDimension.toFloat() / maxOf(source.width, source.height).toFloat())
    val width = maxOf(1, (source.width * scale).toInt())
    val height = maxOf(1, (source.height * scale).toInt())
    val bitmap = Bitmap()
    bitmap.allocN32Pixels(width, height)
    Canvas(bitmap, SurfaceProps()).drawImageRect(
        source,
        Rect.makeWH(source.width.toFloat(), source.height.toFloat()),
        Rect.makeWH(width.toFloat(), height.toFloat())
    )
    Image.makeFromBitmap(bitmap).toComposeImageBitmap()
}.getOrNull()

