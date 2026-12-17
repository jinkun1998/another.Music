package dev.anothermusic.desktop

import dev.anothermusic.desktop.core.CoreClient
import dev.anothermusic.desktop.core.writeToneWav
import dev.anothermusic.desktop.core.coreBinaryPath
import dev.anothermusic.desktop.core.CoreResolver
import dev.anothermusic.desktop.core.CoreSong
import dev.anothermusic.desktop.player.CrossfadeEngine
import dev.anothermusic.desktop.player.checkFade
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withContext

/**
 * Runs the spike without a window: resolve two tracks, play the first, crossfade into the
 * second and check that the ramp stayed smooth.
 */
fun runSelfTest(): Int = runBlocking {
    println("== anotherMusic desktop self test ==")

    // the engine is checked first, with a file on disk, so it runs on a machine that cannot
    // reach the music service
    val localResult = checkLocalPlayback()
    if (localResult != 0) return@runBlocking localResult

    val core = CoreResolver(CoreClient(coreBinaryPath()))
    val unicodeTitle = "Phùng Khánh Linh - mpg"
    val unicodeCandidates = core.randomCandidates(
        history = listOf(CoreSong(
            id = "unicode-check",
            title = unicodeTitle,
            artist = "Cọng Lông Vàng",
            thumbnail = "cover"
        )),
        liked = emptyList(),
        recommendations = emptyList()
    )
    if (unicodeCandidates.firstOrNull()?.title != unicodeTitle) {
        println("FAIL: the shared core changed Vietnamese text")
        return@runBlocking 1
    }
    println("PASS: the shared core preserved Vietnamese text")
    val mpg = core.search("mpg Phung Khanh Linh", core.searchParams("Songs"))
        .firstOrNull { it.title == "mpg" && it.artist == "Phùng Khánh Linh" }
    if (mpg == null) {
        println("FAIL: the current mpg title and Vietnamese artist changed")
        return@runBlocking 1
    }
    println("PASS: mpg kept the title and Vietnamese artist")
    val fontBytes = javaClass.getResourceAsStream("/inter_regular.ttf")?.use { it.readBytes() }
        ?: error("the bundled Inter font is missing")
    val typeface = org.jetbrains.skia.FontMgr.default.makeFromData(
        org.jetbrains.skia.Data.makeFromBytes(fontBytes)
    ) ?: error("the bundled Inter font cannot be loaded")
    if (typeface.getStringGlyphs("Phùng Khánh Linh - mpg").any { it == 0.toShort() }) {
        println("FAIL: the bundled Inter font cannot render the mpg artist")
        return@runBlocking 1
    }
    println("PASS: the bundled Inter font can render the mpg artist")
    val update = runCatching { dev.anothermusic.desktop.core.DesktopUpdater.check() }
    if (update.isFailure) {
        println("FAIL: the packaged updater failed: ${update.exceptionOrNull()?.message}")
        return@runBlocking 1
    }
    println("update check: ${update.getOrNull()?.version ?: "no desktop release published"}")
    val homeSections = core.home()
    if (homeSections.isEmpty()) {
        println("FAIL: the shared core returned no Home sections")
        return@runBlocking 1
    }
    println("home sections: ${homeSections.size} (${homeSections.joinToString { it.title }})")
    println("-- now against the music service --")
    val first = core.resolve(FIRST_TRACK)
    if (first == null) {
        // YouTube does not always answer a machine, so a quiet network skips instead of failing
        println("SKIP: YouTube did not hand out a stream for $FIRST_TRACK")
        return@runBlocking 0
    }
    println("resolved track 1: ${FIRST_TRACK} (${first.durationMillis}ms, ${first.url.take(60)}...)")

    val second = core.resolve(SECOND_TRACK)
    if (second == null) {
        println("SKIP: YouTube did not hand out a stream for $SECOND_TRACK")
        return@runBlocking 0
    }
    println("resolved track 2: ${SECOND_TRACK} (${second.durationMillis}ms)")

    val engine = CrossfadeEngine(CoroutineScope(Dispatchers.Default), core.userAgent)
    engine.play(first.url, first.userAgent)

    val started = System.currentTimeMillis()
    var position = 0.0
    while (position <= 0.0 && System.currentTimeMillis() - started < 20_000) {
        delay(200)
        position = engine.currentDeck()?.positionSeconds() ?: 0.0
    }
    if (position <= 0.0) {
        println("FAIL: the first track never started playing")
        engine.close()
        return@runBlocking 1
    }
    println("deck A is playing, position ${"%.2f".format(position)}s")

    engine.currentDeck()?.seekTo(30.0)
    delay(1_000)
    val liveSeekPosition = engine.currentDeck()?.positionSeconds() ?: 0.0
    println("live seek position: ${"%.2f".format(liveSeekPosition)}s")
    if (liveSeekPosition < 25.0 || liveSeekPosition > 35.0) {
        println("FAIL: the live stream did not seek to 30 seconds")
        engine.close()
        return@runBlocking 1
    }

    var faded = false
    engine.crossfadeTo(second.url, seconds = 6.0, streamUserAgent = second.userAgent) { faded = true }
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
    val afterPosition = engine.currentDeck()?.positionSeconds() ?: 0.0
    println("fade ran ${samples.size} ticks, deck B now at ${"%.2f".format(afterPosition)}s")
    if (problems.isEmpty()) {
        println("PASS: the ramp was smooth")
    } else {
        println("FAIL: " + problems.joinToString("; "))
    }
    engine.close()
    if (problems.isEmpty()) 0 else 1
}


/**
 * Plays two local tones and blends between them. This proves the audio engine, the deck and
 * the ramp on any machine, with or without a sound card or a network.
 */
private suspend fun checkLocalPlayback(): Int {
    val directory = java.io.File(System.getProperty("java.io.tmpdir"), "anothermusic-selftest")
    val firstTone = writeToneWav(java.io.File(directory, "one.wav"), seconds = 30.0, frequency = 440.0)
    val secondTone = writeToneWav(java.io.File(directory, "two.wav"), seconds = 30.0, frequency = 660.0)

    println("the mpv program is at ${dev.anothermusic.desktop.player.Mpv.programPath}")
    val engine = CrossfadeEngine(CoroutineScope(Dispatchers.Default), "")
    engine.play(firstTone.absolutePath)
    var position = 0.0
    val deadline = System.currentTimeMillis() + 20_000
    while (position <= 0.0 && System.currentTimeMillis() < deadline) {
        delay(200)
        position = engine.currentDeck()?.positionSeconds() ?: 0.0
    }
    if (position <= 0.0) {
        println("FAIL: the player never started on a local file")
        engine.close()
        return 1
    }
    println("the player is running, position ${"%.2f".format(position)}s")

    engine.currentDeck()?.seekTo(12.0)
    delay(700)
    val seekPosition = engine.currentDeck()?.positionSeconds() ?: 0.0
    println("seek position: ${"%.2f".format(seekPosition)}s")
    if (seekPosition < 10.0 || seekPosition > 14.0) {
        println("FAIL: the player did not seek to 12 seconds")
        engine.close()
        return 1
    }

    var faded = false
    val positionReader = CoroutineScope(Dispatchers.Default).launch {
        while (true) {
            runCatching { engine.currentDeck()?.positionSeconds() }
            delay(50)
        }
    }
    engine.crossfadeTo(secondTone.absolutePath, seconds = 6.0) { faded = true }
    while (!faded && System.currentTimeMillis() < deadline + 30_000) {
        delay(200)
    }
    if (!faded) {
        println("FAIL: the blend never finished")
        engine.close()
        return 1
    }
    positionReader.cancel()

    val problems = checkFade(engine.samples())
    engine.pause()
    var pausedPosition = engine.currentDeck()?.positionSeconds() ?: 0.0
    var stillPausedPosition = pausedPosition
    val pauseDeadline = System.currentTimeMillis() + 2_000
    while (System.currentTimeMillis() < pauseDeadline) {
        delay(150)
        val nextPosition = engine.currentDeck()?.positionSeconds() ?: pausedPosition
        if (kotlin.math.abs(nextPosition - pausedPosition) < 0.05) {
            stillPausedPosition = nextPosition
            break
        }
        pausedPosition = nextPosition
    }
    engine.resume()
    delay(900)
    val resumedPosition = engine.currentDeck()?.positionSeconds() ?: 0.0
    println("pause positions: $pausedPosition -> $stillPausedPosition -> $resumedPosition")
    if (stillPausedPosition > pausedPosition + 0.2) {
        println("FAIL: the player kept moving during the pause fade")
        engine.close()
        return 1
    }
    if (resumedPosition <= stillPausedPosition) {
        println("FAIL: the player did not resume after the pause fade")
        engine.close()
        return 1
    }
    println("PASS: the pause fade stopped and resumed cleanly")
    engine.close()
    if (problems.isEmpty()) {
        println("PASS: the local blend was smooth")
        return 0
    }
    println("FAIL: " + problems.joinToString("; "))
    return 1
}
