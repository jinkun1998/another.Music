package dev.anothermusic.desktop.core

import java.io.File
import kotlin.math.PI
import kotlin.math.sin

/**
 * Writes a short sine wave as a wav file, so the player can be checked without a network.
 * The build machines have no sound card and no way through to the music service.
 */
fun writeToneWav(file: File, seconds: Double, frequency: Double): File {
    val sampleRate = 44_100
    val samples = (sampleRate * seconds).toInt()
    val dataSize = samples * 2
    val bytes = java.io.ByteArrayOutputStream()

    fun writeLeShort(value: Int) {
        bytes.write(value and 0xFF)
        bytes.write((value shr 8) and 0xFF)
    }
    fun writeLeInt(value: Int) {
        bytes.write(value and 0xFF)
        bytes.write((value shr 8) and 0xFF)
        bytes.write((value shr 16) and 0xFF)
        bytes.write((value shr 24) and 0xFF)
    }

    bytes.write("RIFF".toByteArray())
    writeLeInt(36 + dataSize)
    bytes.write("WAVE".toByteArray())
    bytes.write("fmt ".toByteArray())
    writeLeInt(16)
    writeLeShort(1)            // pcm
    writeLeShort(1)            // mono
    writeLeInt(sampleRate)
    writeLeInt(sampleRate * 2)  // bytes per second
    writeLeShort(2)             // block align
    writeLeShort(16)            // bits per sample
    bytes.write("data".toByteArray())
    writeLeInt(dataSize)
    for (index in 0 until samples) {
        val value = (sin(2 * PI * frequency * index / sampleRate) * 20_000).toInt()
        writeLeShort(value)
    }

    file.parentFile?.mkdirs()
    file.writeBytes(bytes.toByteArray())
    return file
}
