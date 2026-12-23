package com.ordo.ordo

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class SpendPlanTest {
    private fun on(day: String, left: Long? = 900_050, payday: String? = "2027-01-01", told: String = day) =
        SpendPlan.text(left, payday, told, day)

    @Test
    fun `it is shared among the days until the salary`() {
        val text = on("2026-12-23")
        assertEquals("Puedes gastar al día", text.label)
        assertEquals(100_005L, text.minor)
        assertEquals("En la tarjeta, por 9 días", text.detail)
    }

    @Test
    fun `it follows the days with the app closed, and says so`() {
        val text = on("2026-12-29", told = "2026-12-23")
        assertEquals(300_016L, text.minor)
        assertEquals("Con datos del 23 dic", text.detail)
    }

    @Test
    fun `the last day has it all`() {
        val text = on("2026-12-31")
        assertEquals("Puedes gastar hoy", text.label)
        assertEquals(900_050L, text.minor)
    }

    @Test
    fun `from the salary on, the old figure is gone`() {
        assertNull(on("2027-01-01", told = "2026-12-31").minor)
        assertNull(on("2027-01-05", told = "2026-12-31").minor)
    }

    @Test
    fun `going over and having nothing are told apart`() {
        val over = on("2026-12-23", left = -12_345)
        assertTrue(over.over)
        assertEquals(12_345L, over.minor)
        assertEquals(0L, on("2026-12-23", left = 0).minor)
        assertNull(on("2026-12-23", left = null).minor)
    }

    @Test
    fun `without a fixed salary day it is the whole room`() {
        assertEquals(900_050L, on("2026-12-23", payday = null).minor)
    }

    @Test
    fun `money is written in whole lempiras`() {
        assertEquals("L1,000", SpendPlan.money(100_099))
        assertEquals("L0", SpendPlan.money(99))
    }
}
