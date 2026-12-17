package dev.anothermusic.desktop

import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.toComposeImageBitmap
import org.jetbrains.skia.Image
import java.awt.Image as AwtImage
import javax.imageio.ImageIO

object DesktopBranding {
    const val displayName = "anotherMusic"

    fun loadAwtIcon(): AwtImage? {
        return Thread.currentThread().contextClassLoader.getResourceAsStream("app-icon.png")?.use(ImageIO::read)
    }

    fun loadIconBitmap(): ImageBitmap? {
        val bytes = Thread.currentThread().contextClassLoader.getResourceAsStream("app-icon.png")?.use { it.readBytes() }
            ?: return null
        return Image.makeFromEncoded(bytes).toComposeImageBitmap()
    }
}
