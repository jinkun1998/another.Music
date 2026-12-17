package dev.anothermusic.desktop

import dev.anothermusic.desktop.core.CoreSong
import kotlin.test.Test
import kotlin.test.assertEquals

class PlaybackQueueTest {
    @Test
    fun `selected track stays first when missing from queue`() {
        val selected = CoreSong(id = "", title = "MPG", artist = "Liito", kind = "song")
        val queue = listOf(
            CoreSong(id = "christmas", title = "All I Want for Christmas Is You", artist = "Mariah Carey"),
            CoreSong(id = "other", title = "Other", artist = "Artist")
        )

        val result = preparePlaybackQueue(selected, queue, shuffle = false)

        assertEquals(selected, result.first())
    }

    @Test
    fun `shuffle keeps selected track first`() {
        val selected = CoreSong(id = "selected", title = "MPG", artist = "Liito")
        val queue = listOf(
            CoreSong(id = "christmas", title = "All I Want for Christmas Is You", artist = "Mariah Carey"),
            selected
        )

        val result = preparePlaybackQueue(selected, queue, shuffle = true)

        assertEquals(selected, result.first())
        assertEquals(2, result.size)
    }
}
