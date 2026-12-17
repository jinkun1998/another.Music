package dev.anothermusic.desktop

import com.sun.net.httpserver.HttpServer
import dev.anothermusic.desktop.core.loadCoverImpl
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.runBlocking
import java.net.InetSocketAddress
import java.util.Base64
import java.util.concurrent.atomic.AtomicInteger
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNotNull

class CoverImageCacheTest {
    @Test
    fun `concurrent cover loads share one download`() = runBlocking {
        val requests = AtomicInteger()
        val server = HttpServer.create(InetSocketAddress("127.0.0.1", 0), 0)
        val image = Base64.getDecoder().decode(
            "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII="
        )
        server.createContext("/cover") { exchange ->
            requests.incrementAndGet()
            exchange.sendResponseHeaders(200, image.size.toLong())
            exchange.responseBody.use { it.write(image) }
        }
        server.start()
        try {
            val url = "http://127.0.0.1:${server.address.port}/cover"
            val images = List(2) { async { loadCoverImpl(url) } }.awaitAll()
            assertNotNull(images[0])
            assertEquals(1, requests.get())
        } finally {
            server.stop(0)
        }
    }
}
