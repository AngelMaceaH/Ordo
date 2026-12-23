package com.ordo.ordo

import java.text.ParseException
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Locale
import java.util.TimeZone

/** Days written as 2026-12-23, as the app tells them to the widgets. */
object WidgetDays {
    private val MONTHS = listOf("ene", "feb", "mar", "abr", "may", "jun", "jul", "ago", "sep", "oct", "nov", "dic")

    /** The day it is, for who starts it at the hour [starts]. */
    fun today(starts: Int = 0): String = SimpleDateFormat("yyyy-MM-dd", Locale.US)
        .format(Calendar.getInstance().apply { add(Calendar.HOUR_OF_DAY, -starts) }.time)

    /** Null when one of them is not a day. */
    fun between(from: String, to: String): Long? {
        val format = SimpleDateFormat("yyyy-MM-dd", Locale.US).apply { timeZone = TimeZone.getTimeZone("UTC") }
        return try {
            (format.parse(to)!!.time - format.parse(from)!!.time) / 86_400_000
        } catch (e: ParseException) {
            null
        }
    }

    /** "23 dic" */
    fun short(day: String): String {
        val (_, month, date) = day.split('-').map { it.toInt() }
        return "$date ${MONTHS[month - 1]}"
    }
}
