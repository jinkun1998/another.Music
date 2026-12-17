package dev.anothermusic.desktop

import com.sun.jna.Library
import com.sun.jna.Native
import com.sun.jna.Pointer
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.window.WindowDraggableArea
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Window
import androidx.compose.ui.window.WindowScope
import androidx.compose.ui.window.application
import androidx.compose.ui.window.rememberWindowState
import java.awt.Window

const val FIRST_TRACK = "fJ9rUzIMcZQ"
const val SECOND_TRACK = "dQw4w9WgXcQ"

fun main(args: Array<String>) {
    if (args.contains("selftest")) {
        kotlin.system.exitProcess(runSelfTest())
    }
    runDesktop()
}

private fun runDesktop() = application {
    val windows = System.getProperty("os.name").orEmpty().contains("Windows")
    val closeWindow = { exitApplication() }
    Window(
        onCloseRequest = closeWindow,
        title = DesktopBranding.displayName,
        state = rememberWindowState(width = 1040.dp, height = 720.dp),
        undecorated = windows
    ) {
        LaunchedEffect(Unit) {
            applyWindowIcon(window)
        }
        MaterialTheme(colorScheme = desktopColorScheme, typography = desktopTypography) {
            Surface(modifier = Modifier.fillMaxSize(), color = Theme.background) {
                if (windows) {
                    Column(modifier = Modifier.fillMaxSize()) {
                        WindowsTitleBar(window.windowHandle, onClose = closeWindow)
                        Box(modifier = Modifier.weight(1f)) {
                            DesktopApp()
                        }
                    }
                } else {
                    DesktopApp()
                }
            }
        }
    }
}

private fun applyWindowIcon(window: Window) {
    val icon = DesktopBranding.loadAwtIcon()
    if (icon != null) window.setIconImage(icon)
}

@Composable
private fun WindowScope.WindowsTitleBar(windowHandle: Long, onClose: () -> Unit) {
    val actions = remember(windowHandle) { WindowsWindowActions(Pointer(windowHandle)) }
    Box(
        modifier = Modifier
            .fillMaxWidth()
            .height(32.dp)
            .background(Theme.background)
    ) {
        WindowDraggableArea(modifier = Modifier.fillMaxSize()) {}
        Text(
            DesktopBranding.displayName,
            color = Theme.secondary,
            style = MaterialTheme.typography.labelMedium,
            fontFamily = desktopFontFamily,
            modifier = Modifier.align(Alignment.CenterStart).padding(start = 12.dp)
        )
        Row(
            modifier = Modifier.align(Alignment.TopEnd),
            verticalAlignment = Alignment.CenterVertically
        ) {
            WindowControlButton("Minimize") { actions.minimize() }
            WindowControlButton("Maximize") { actions.toggleMaximize() }
            WindowControlButton("Close", close = true, onClick = onClose)
        }
    }
}

@Composable
private fun WindowControlButton(
    label: String,
    close: Boolean = false,
    onClick: () -> Unit
) {
    Box(
        modifier = Modifier
            .size(width = 46.dp, height = 32.dp)
            .background(if (close) Color(0x00C42B1C) else Color.Transparent)
            .clickable(onClick = onClick),
        contentAlignment = Alignment.Center
    ) {
        Canvas(modifier = Modifier.size(14.dp).semantics { contentDescription = label }) {
            val color = Theme.secondary
            when (label) {
                "Minimize" -> drawLine(color, Offset(1f, 7f), Offset(13f, 7f), strokeWidth = 1.5f)
                "Maximize" -> drawRect(color, Offset(1.5f, 1.5f), Size(11f, 11f), style = Stroke(1.5f))
                else -> {
                    drawLine(color, Offset(2f, 2f), Offset(12f, 12f), strokeWidth = 1.5f)
                    drawLine(color, Offset(12f, 2f), Offset(2f, 12f), strokeWidth = 1.5f)
                }
            }
        }
    }
}

private class WindowsWindowActions(private val handle: Pointer) {
    private val api = Native.load("user32", User32Api::class.java)

    fun minimize() {
        api.ShowWindow(handle, 6)
    }

    fun toggleMaximize() {
        api.ShowWindow(handle, if (api.IsZoomed(handle)) 9 else 3)
    }
}

private interface User32Api : Library {
    fun ShowWindow(window: Pointer?, command: Int): Boolean
    fun IsZoomed(window: Pointer?): Boolean
}
