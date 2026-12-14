package dev.anothermusic.desktop

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.material3.Button
import androidx.compose.material3.Card
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Window
import androidx.compose.ui.window.application
import androidx.compose.ui.window.rememberWindowState
import dev.anothermusic.desktop.core.CoreClient
import dev.anothermusic.desktop.core.coreBinaryPath
import dev.anothermusic.desktop.core.CoreResolver
import dev.anothermusic.desktop.player.CrossfadeEngine
import dev.anothermusic.desktop.player.checkFade
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

const val FIRST_TRACK = "fJ9rUzIMcZQ"
const val SECOND_TRACK = "dQw4w9WgXcQ"

fun main(args: Array<String>) {
    if (args.contains("selftest")) {
        kotlin.system.exitProcess(runSelfTest())
    }
    runDesktop()
}

private fun runDesktop() = application {
    Window(
        onCloseRequest = ::exitApplication,
        title = "another.Music",
        state = rememberWindowState(width = 1040.dp, height = 720.dp)
    ) {
        MaterialTheme {
            Surface(modifier = Modifier.fillMaxSize()) {
                DesktopApp()
            }
        }
    }
}
