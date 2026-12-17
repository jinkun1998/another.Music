@file:OptIn(androidx.compose.ui.text.ExperimentalTextApi::class)

package dev.anothermusic.desktop

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.platform.Font as PlatformFont
import androidx.compose.ui.unit.dp
import androidx.compose.material3.Typography
import androidx.compose.material3.darkColorScheme
import dev.anothermusic.desktop.core.CoverImageImpl

/** The look of the macOS app, in one place. */
object Theme {
    val background = Color(0xFF000000)
    val surface = Color(0xFF161618)
    val surfaceRaised = Color(0xFF1E1E21)
    val glass = Color(0xFF232327)
    val primary = Color.White
    val secondary = Color.White.copy(alpha = 0.55f)
    val tertiary = Color.White.copy(alpha = 0.35f)
    val hairline = Color.White.copy(alpha = 0.08f)
    val accent = Color(0xFFFF4D6D)

    val cornerLarge = 18.dp
    val cornerMedium = 14.dp
    val cornerSmall = 10.dp
}

val desktopFontFamily = FontFamily(
    PlatformFont("inter_regular.ttf", FontWeight.Normal),
    PlatformFont("inter_medium.ttf", FontWeight.Medium),
    PlatformFont("inter_semibold.ttf", FontWeight.SemiBold),
    PlatformFont("inter_bold.ttf", FontWeight.Bold)
)

val desktopTypography = Typography(fontFamily = desktopFontFamily)

val desktopColorScheme = darkColorScheme(
    primary = Theme.primary,
    onPrimary = Theme.background,
    secondary = Theme.secondary,
    onSecondary = Theme.background,
    background = Theme.background,
    onBackground = Theme.primary,
    surface = Theme.surface,
    onSurface = Theme.primary,
    surfaceVariant = Theme.surfaceRaised,
    onSurfaceVariant = Theme.secondary,
    outline = Theme.hairline,
    error = Theme.accent,
    onError = Theme.background
)

/** The soft white veil the macOS app puts over its cards. */
fun Modifier.glassPanel(corner: androidx.compose.ui.unit.Dp = Theme.cornerLarge): Modifier = this
    .clip(RoundedCornerShape(corner))
    .background(Theme.glass.copy(alpha = 0.72f))
    .border(1.dp, Color.White.copy(alpha = 0.06f), RoundedCornerShape(corner))

/** The dimmed artwork wash behind the top of the window. */
@Composable
fun BoxScope.coverWash(thumbnail: String?, enabled: Boolean = true, modifier: Modifier = Modifier) {
    Box(modifier = modifier.matchParentSize()) {
        if (enabled && thumbnail != null) {
            CoverImageImpl(urlString = thumbnail, modifier = Modifier.matchParentSize(), alpha = 0.22f)
        }
        Box(
            modifier = Modifier
                .matchParentSize()
                .drawWithContent {
                    drawContent()
                    drawRect(
                        brush = Brush.verticalGradient(
                            0f to Color.White.copy(alpha = 0.10f),
                            0.45f to Color.Transparent
                        )
                    )
                }
        )
    }
}
