package dev.anothermusic.desktop

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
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
        title = "another.Music desktop — phase 0",
        state = rememberWindowState(width = 560.dp, height = 460.dp)
    ) {
        MaterialTheme {
            Surface(modifier = Modifier.fillMaxWidth()) {
                SpikeScreen()
            }
        }
    }
}

@Composable
private fun SpikeScreen() {
    val scope = rememberCoroutineScope()
    val core = remember { CoreResolver(CoreClient(coreBinaryPath())) }
    val engine = remember { CrossfadeEngine(scope, core.userAgent) }
    var status by remember { mutableStateOf("idle") }
    var trackInput by remember { mutableStateOf(FIRST_TRACK) }
    var nextInput by remember { mutableStateOf(SECOND_TRACK) }
    var progress by remember { mutableStateOf(0f) }
    var fadeReport by remember { mutableStateOf("") }

    LaunchedEffect(Unit) {
        while (true) {
            val position = engine.currentDeck().positionSeconds() ?: 0.0
            val duration = engine.currentDeck().durationSeconds() ?: 0.0
            progress = if (duration > 0) (position / duration).toFloat().coerceIn(0f, 1f) else 0f
            delay(250)
        }
    }

    Column(
        modifier = Modifier.padding(22.dp),
        verticalArrangement = Arrangement.spacedBy(14.dp)
    ) {
        Text("another.Music desktop spike", style = MaterialTheme.typography.headlineSmall)
        Text(
            "Plays a YouTube Music stream through libmpv and crossfades into the next one.",
            style = MaterialTheme.typography.bodyMedium
        )

        Row(horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically) {
            OutlinedTextField(
                value = trackInput,
                onValueChange = { trackInput = it },
                label = { Text("Track 1 video id") },
                singleLine = true,
                modifier = Modifier.weight(1f)
            )
            Button(onClick = {
                scope.launch {
                    status = "resolving $trackInput…"
                    val stream = core.resolve(trackInput)
                    if (stream == null) {
                        status = "could not resolve $trackInput"
                    } else {
                        status = "playing ${stream.title ?: trackInput}"
                        engine.play(stream.url)
                    }
                }
            }) { Text("Play") }
        }

        Row(horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically) {
            OutlinedTextField(
                value = nextInput,
                onValueChange = { nextInput = it },
                label = { Text("Track 2 video id") },
                singleLine = true,
                modifier = Modifier.weight(1f)
            )
            Button(onClick = {
                scope.launch {
                    status = "resolving $nextInput…"
                    val stream = core.resolve(nextInput)
                    if (stream == null) {
                        status = "could not resolve $nextInput"
                    } else {
                        status = "crossfading into ${stream.title ?: nextInput}"
                        engine.crossfadeTo(stream.url, seconds = 6.0)
                    }
                }
            }) { Text("Crossfade") }
        }

        LinearProgressIndicator(progress = { progress }, modifier = Modifier.fillMaxWidth())

        Text("Status: $status", style = MaterialTheme.typography.bodyMedium)

        Card(modifier = Modifier.fillMaxWidth()) {
            Column(modifier = Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Text("Fade check", style = MaterialTheme.typography.titleMedium)
                Text(
                    fadeReport.ifEmpty { "Run a crossfade to see whether the ramp stayed smooth." },
                    style = MaterialTheme.typography.bodySmall
                )
                Button(onClick = {
                    val problems = checkFade(engine.samples())
                    fadeReport = if (problems.isEmpty()) {
                        "PASS — the ramp was smooth across ${engine.samples().size} ticks"
                    } else {
                        "FAIL — " + problems.joinToString("; ")
                    }
                }) { Text("Check the last fade") }
            }
        }
        Spacer(Modifier.height(4.dp))
    }
}
