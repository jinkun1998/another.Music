package dev.anothermusic.desktop

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull

class SeekTest {
    @Test
    fun `seek uses known duration when player duration is unavailable`() {
        assertEquals(60.0, seekTargetSeconds(0.5, null, 120.0))
        assertEquals(60.0, seekTargetSeconds(0.5, 0.0, 120.0))
    }

    @Test
    fun `seek clamps fraction and rejects missing duration`() {
        assertEquals(120.0, seekTargetSeconds(2.0, 120.0, 120.0))
        assertEquals(0.0, seekTargetSeconds(-1.0, 120.0, 120.0))
        assertNull(seekTargetSeconds(0.5, null, 0.0))
    }
}
