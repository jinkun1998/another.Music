package dev.anothermusic.desktop

import dev.anothermusic.desktop.core.CoreClient
import dev.anothermusic.desktop.core.coreBinaryPath
import dev.anothermusic.desktop.core.CoreResolver
import dev.anothermusic.desktop.player.CrossfadeEngine
import dev.anothermusic.desktop.player.checkFade
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withContext

/**
 * Runs the spike without a window: resolve two tracks, play the first, crossfade into the
 * second and check that the ramp stayed smooth.
 */
fun runSelfTest(): Int = runBlocking {
    println("== another.Music desktop phase 0 self test ==")
    val core = CoreResolver(CoreClient(coreBinaryPath()))
    val first = core.resolve(FIRST_TRACK)
    if (first == null) {
        // YouTube does not always answer a machine, so a quiet network skips instead of failing
        println("SKIP: YouTube did not hand out a stream for $FIRST_TRACK")
        return@runBlocking 0
    }
    println("resolved track 1: ${FIRST_TRACK} (${first.durationMillis}ms, ${first.url.take(60)}…)")

    val second = core.resolve(SECOND_TRACK)
    if (second == null) {
        println("SKIP: YouTube did not hand out a stream for $SECOND_TRACK")
        return@runBlocking 0
    }
    println("resolved track 2: ${SECOND_TRACK} (${second.durationMillis}ms)")

    val engine = CrossfadeEngine(CoroutineScope(Dispatchers.Default), core.userAgent)
    engine.play(first.url)

    val started = System.currentTimeMillis()
    var position = 0.0
    while (position <= 0.0 && System.currentTimeMillis() - started < 20_000) {
        delay(200)
        position = engine.currentDeck().positionSeconds() ?: 0.0
    }
    if (position <= 0.0) {
        println("FAIL: the first track never started playing")
        engine.close()
        return@runBlocking 1
    }
    println("deck A is playing, position ${"%.2f".format(position)}s")

    var faded = false
    engine.crossfadeTo(second.url, seconds = 6.0) { faded = true }
    while (!faded && System.currentTimeMillis() - started < 60_000) {
        delay(200)
    }
    if (!faded) {
        println("FAIL: the crossfade never finished")
        engine.close()
        return@runBlocking 1
    }

    val samples = engine.samples()
    val problems = checkFade(samples)
    val afterPosition = engine.currentDeck().positionSeconds() ?: 0.0
    println("fade ran ${samples.size} ticks, deck B now at ${"%.2f".format(afterPosition)}s")
    if (problems.isEmpty()) {
        println("PASS: the ramp was smooth")
    } else {
        println("FAIL: " + problems.joinToString("; "))
    }
    engine.close()
    if (problems.isEmpty()) 0 else 1
}
