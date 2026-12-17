package dev.anothermusic.desktop

import dev.anothermusic.desktop.core.CoreClient
import dev.anothermusic.desktop.core.CoreResolver
import dev.anothermusic.desktop.core.CoreSong
import dev.anothermusic.desktop.core.coreBinaryPath
import kotlinx.coroutines.runBlocking
import kotlin.test.Test
import kotlin.test.assertEquals

class CoreClientEncodingTest {
    @Test
    fun `the core client preserves Vietnamese text on every desktop platform`() = runBlocking {
        val resolver = CoreResolver(CoreClient(coreBinaryPath()))
        val expected = "Phùng Khánh Linh - mpg"
        val candidates = resolver.randomCandidates(
            history = listOf(CoreSong(
                id = "unicode-check",
                title = expected,
                artist = "Cọng Lông Vàng",
                thumbnail = "cover"
            )),
            liked = emptyList(),
            recommendations = emptyList()
        )
        assertEquals(expected, candidates.single().title)
    }
}
