package com.ordo.ordo

import java.util.Calendar
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class PaymentPlanTest {
    private fun at(day: Int, hour: Int, minute: Int = 0): Calendar = Calendar.getInstance().apply {
        clear()
        set(2026, Calendar.DECEMBER, day, hour, minute)
    }

    private val days = setOf("2026-12-28", "2026-12-24", "2026-12-20")

    @Test
    fun `the next one comes in the morning of its day`() {
        assertEquals(at(24, 9), PaymentPlan.next(days, null, at(23, 15)))
        assertEquals(at(24, 9), PaymentPlan.next(days, null, at(24, 7)))
    }

    @Test
    fun `the one of today comes now when it is late`() {
        assertEquals(at(24, 9, 5), PaymentPlan.next(days, "2026-12-20", at(24, 9, 5)))
    }

    @Test
    fun `each day tells once`() {
        assertEquals(at(28, 9), PaymentPlan.next(days, "2026-12-24", at(24, 9, 5)))
        assertNull(PaymentPlan.next(days, "2026-12-28", at(28, 10)))
        assertNull(PaymentPlan.next(emptySet(), null, at(24, 7)))
    }

    @Test
    fun `it crosses the year`() {
        val january = Calendar.getInstance().apply {
            clear()
            set(2027, Calendar.JANUARY, 1, 9, 0)
        }
        assertEquals(january, PaymentPlan.next(setOf("2027-01-01"), "2026-12-28", at(30, 10)))
    }

    @Test
    fun `an alarm has a while to come`() {
        assertFalse(PaymentPlan.started(at(24, 8, 59)))
        assertTrue(PaymentPlan.started(at(24, 9)))
        assertFalse(PaymentPlan.over(at(24, 9, 15)))
        assertTrue(PaymentPlan.over(at(24, 9, 16)))
    }
}
