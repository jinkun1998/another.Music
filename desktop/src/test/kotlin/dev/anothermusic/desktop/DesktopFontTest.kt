package dev.anothermusic.desktop

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNotNull
import org.jetbrains.skia.Data
import org.jetbrains.skia.FontMgr

class DesktopFontTest {
    @Test
    fun `the bundled desktop font contains Vietnamese glyphs`() {
        val resource = assertNotNull(
            Thread.currentThread().contextClassLoader.getResource("inter_regular.ttf")
        )

        val typeface = FontMgr.default.makeFromData(Data.makeFromBytes(resource.readBytes()))
            ?: error("Inter is missing")
        val glyphs = typeface.getStringGlyphs("Phùng Khánh Linh - mpg")

        assertEquals(0, glyphs.count { it == 0.toShort() })
    }
}
