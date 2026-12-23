package com.ordo.ordo

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test
import java.util.Calendar
import java.util.TimeZone

class WaterPlanTest {
    private val times = WaterTimes(from = 8 * 60, to = 20 * 60, every = 90)

    private fun at(day: Int, hour: Int, minute: Int): Calendar =
        Calendar.getInstance(TimeZone.getTimeZone("America/Tegucigalpa")).apply {
            clear()
            set(2026, Calendar.DECEMBER, day, hour, minute)
        }

    private fun next(last: Calendar, now: Calendar, done: Boolean = false) = WaterPlan.next(times, last, now, done)

    @Test
    fun `it comes a while after the last glass`() {
        assertEquals(at(23, 11, 40), next(at(23, 10, 10), at(23, 10, 15)))
    }

    @Test
    fun `the first is when the day starts`() {
        assertEquals(at(23, 8, 0), next(at(22, 19, 0), at(23, 6, 0)))
    }

    @Test
    fun `with the phone off it does not wait again`() {
        assertEquals(at(23, 14, 0), next(at(23, 9, 0), at(23, 14, 0)))
    }

    @Test
    fun `at night or with the goal met it waits for tomorrow`() {
        assertEquals(at(24, 8, 0), next(at(23, 19, 0), at(23, 19, 5)))
        assertEquals(at(24, 8, 0), next(at(23, 9, 0), at(23, 22, 0)))
        assertEquals(at(32, 8, 0), next(at(31, 9, 0), at(31, 9, 1), done = true))
    }

    @Test
    fun `an alarm that comes too late says nothing`() {
        assertTrue(WaterPlan.inTime(times, at(23, 20, 10)))
        assertFalse(WaterPlan.inTime(times, at(23, 20, 16)))
        assertFalse(WaterPlan.inTime(times, at(23, 7, 59)))
    }

    @Test
    fun `impossible times are refused`() {
        assertThrows(IllegalArgumentException::class.java) { WaterTimes(20 * 60, 8 * 60, 90) }
        assertThrows(IllegalArgumentException::class.java) { WaterTimes(8 * 60, 20 * 60, 0) }
    }
}
