package com.ordo.ordo

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test
import java.util.Calendar
import java.util.TimeZone

class BedtimePlanTest {
    private val times = BedtimeTimes(screens = 21 * 60 + 30, bed = 22 * 60, wake = 6 * 60)

    private fun at(day: Int, hour: Int, minute: Int): Calendar =
        Calendar.getInstance(TimeZone.getTimeZone("America/Tegucigalpa")).apply {
            clear()
            set(2026, Calendar.DECEMBER, day, hour, minute)
        }

    private fun of(millis: Long): Calendar = at(1, 0, 0).apply { timeInMillis = millis }

    /** Every notice from [from] to the morning, with its time. */
    private fun night(
        times: BedtimeTimes = this.times,
        from: Calendar = at(22, 21, 30),
        until: Calendar = at(23, 21, 0),
        screenOn: (Calendar) -> Boolean,
    ): List<Pair<String, BedtimeNotice>> {
        val shown = mutableListOf<Pair<String, BedtimeNotice>>()
        var state = BedtimeState()
        var now = from
        while (now.before(until)) {
            val tick = BedtimePlan.tick(times, state, now, screenOn(now))
            tick.notice?.let { shown += "%d:%02d".format(now.get(Calendar.HOUR_OF_DAY), now.get(Calendar.MINUTE)) to it }
            assertTrue("always later", tick.nextAt > now.timeInMillis)
            state = tick.state
            now = of(tick.nextAt)
        }
        assertEquals("and again the next night", at(23, 21, 30), now)
        return shown
    }

    @Test
    fun `who puts the phone down hears it twice`() {
        assertEquals(
            listOf("21:30" to BedtimeNotice(BedtimeStage.SCREENS), "22:00" to BedtimeNotice(BedtimeStage.BED)),
            night { it.before(at(22, 22, 5)) },
        )
    }

    @Test
    fun `who goes on hears it more often and more seriously`() {
        val shown = night { it.before(at(22, 22, 30)) }
        assertEquals(listOf("21:30", "22:00", "22:10", "22:18", "22:23", "22:28"), shown.map { it.first })
        assertEquals(listOf(1, 2, 3, 4), shown.drop(2).map { it.second.level })
    }

    @Test
    fun `it is over an hour before getting up`() {
        val last = night { true }.last().first
        assertTrue(last, last.startsWith("4:5"))
    }

    @Test
    fun `a look at the time in the night is let be`() {
        val look = at(23, 3, 0)
        val before = BedtimeState(at(22, 21, 30).timeInMillis, step = 3, using = false)
        val tick = BedtimePlan.tick(times, before, look, screenOn = true)
        assertNull(tick.notice)
        val still = BedtimePlan.tick(times, tick.state, of(tick.nextAt), screenOn = true)
        assertEquals(BedtimeStage.INSIST, still.notice?.stage)
    }

    @Test
    fun `a phone at rest is not woken up to look at it`() {
        val bed = BedtimePlan.tick(times, BedtimeState(at(22, 21, 30).timeInMillis, step = 1), at(22, 22, 0), false)
        assertFalse(bed.wakes)
        assertTrue(BedtimePlan.tick(times, BedtimeState(), at(22, 21, 30), false).wakes)
    }

    @Test
    fun `after hoy no it waits for tomorrow`() {
        val tick = BedtimePlan.tick(times, BedtimePlan.skipped(times, at(22, 22, 20)), at(22, 22, 20), true)
        assertNull(tick.notice)
        assertEquals(at(23, 21, 30).timeInMillis, tick.nextAt)
        assertEquals(BedtimeStage.SCREENS, BedtimePlan.tick(times, tick.state, at(23, 21, 30), true).notice?.stage)
    }

    @Test
    fun `turned on late it does not repeat what went by`() {
        val state = BedtimePlan.caughtUp(times, at(22, 21, 45))
        val tick = BedtimePlan.tick(times, state, at(22, 21, 45), true)
        assertNull(tick.notice)
        assertEquals(at(22, 22, 0).timeInMillis, tick.nextAt)
    }

    @Test
    fun `in the day it only waits`() {
        val tick = BedtimePlan.tick(times, BedtimeState(), at(22, 12, 0), true)
        assertNull(tick.notice)
        assertEquals(at(22, 21, 30).timeInMillis, tick.nextAt)
    }

    @Test
    fun `a night after midnight works the same`() {
        val late = BedtimeTimes(screens = 23 * 60 + 45, bed = 15, wake = 8 * 60)
        val bed = BedtimePlan.tick(late, BedtimeState(at(22, 23, 45).timeInMillis, step = 1), at(23, 0, 15), true)
        assertEquals(BedtimeStage.BED, bed.notice?.stage)
    }

    @Test
    fun `times that make no night are refused`() {
        assertThrows(IllegalArgumentException::class.java) { BedtimeTimes(22 * 60, 21 * 60, 6 * 60) }
        assertThrows(IllegalArgumentException::class.java) { BedtimeTimes(22 * 60, 22 * 60, 6 * 60) }
        assertThrows(IllegalArgumentException::class.java) { BedtimeTimes(3 * 60, 4 * 60, 6 * 60) }
        assertThrows(IllegalArgumentException::class.java) { BedtimeTimes(-1, 22 * 60, 6 * 60) }
    }

    @Test
    fun `every notice says something, and not the same the next night`() {
        for (stage in BedtimeStage.entries) for (level in 0..9) {
            val notice = BedtimeNotice(stage, level)
            val (title, text) = BedtimeMessages.of(notice, 5)
            assertTrue(title.isNotBlank() && text.isNotBlank())
            assertNotEquals(title, BedtimeMessages.of(notice, 6).first)
        }
    }
}
