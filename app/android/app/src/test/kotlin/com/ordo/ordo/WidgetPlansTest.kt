package com.ordo.ordo

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class WidgetPlansTest {
    private val today = "2026-12-23"

    @Test
    fun `a streak counts today, waits, ends or is not known`() {
        assertEquals(StreakText(4, "¡Hoy ya cuenta!"), StreakPlan.text(4, today, today, today))
        assertEquals(StreakText(4, "Gana XP hoy para seguirla"), StreakPlan.text(4, "2026-12-22", "2026-12-22", today))
        assertEquals(0, StreakPlan.text(4, "2026-12-20", today, today).days)
        // Told days ago, it may have gone on in another device.
        assertNull(StreakPlan.text(4, "2026-12-20", "2026-12-20", today).days)
        assertNull(StreakPlan.text(null, null, null, today).days)
        assertEquals(4, StreakPlan.text(4, null, today, today).days)
    }

    @Test
    fun `the weight says when it was and the target`() {
        assertEquals("Anota tu primer peso", WeightPlan.detail(null, "165.0 lb", today))
        assertEquals("Hoy · Meta: 165.0 lb", WeightPlan.detail(today, "165.0 lb", today))
        assertEquals("Ayer", WeightPlan.detail("2026-12-22", null, today))
        assertEquals("30 nov", WeightPlan.detail("2026-11-30", null, today))
    }
}
