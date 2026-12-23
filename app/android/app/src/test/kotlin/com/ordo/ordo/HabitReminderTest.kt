package com.ordo.ordo

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.util.Calendar
import java.util.TimeZone

class HabitReminderTest {
    private fun at(day: Int, hour: Int, minute: Int): Calendar =
        Calendar.getInstance(TimeZone.getTimeZone("America/Tegucigalpa")).apply {
            clear()
            set(2026, Calendar.DECEMBER, day, hour, minute)
        }

    @Test
    fun `the next one is today while its time has not come`() {
        assertEquals(at(30, 20, 0), HabitReminder.next(at(30, 19, 59), 20 * 60))
    }

    @Test
    fun `then it is tomorrow, also across the year`() {
        assertEquals(at(31, 20, 0), HabitReminder.next(at(30, 20, 0), 20 * 60))
        assertEquals(at(32, 7, 30), HabitReminder.next(at(31, 9, 0), 7 * 60 + 30))
    }

    @Test
    fun `it is quiet up to the day the app said`() {
        assertTrue(HabitReminder.isQuiet("2026-12-27", "2026-12-27"))
        assertTrue(HabitReminder.isQuiet("2026-12-27", "2026-12-24"))
        assertFalse(HabitReminder.isQuiet("2026-12-27", "2026-12-28"))
        assertFalse(HabitReminder.isQuiet(null, "2026-12-28"))
    }
}
