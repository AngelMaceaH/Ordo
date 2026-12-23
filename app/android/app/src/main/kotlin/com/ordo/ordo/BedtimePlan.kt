package com.ordo.ordo

import java.util.Calendar

/** The three times of every night, in minutes after midnight. */
data class BedtimeTimes(val screens: Int, val bed: Int, val wake: Int) {
    init {
        require(listOf(screens, bed, wake).all { it in 0 until DAY })
        require(minutesTo(screens, bed) in 1..MAX_WIND_DOWN)
        require(minutesTo(bed, wake) in MIN_NIGHT..MAX_NIGHT)
    }

    companion object {
        const val DAY = 24 * 60
        private const val MAX_WIND_DOWN = 4 * 60
        private const val MIN_NIGHT = 4 * 60
        private const val MAX_NIGHT = 14 * 60

        /** From one time of the clock to the next time it says the other. */
        internal fun minutesTo(from: Int, to: Int): Int = Math.floorMod(to - from, DAY)
    }
}

/**
 * How far the night went. [night] is when its screens had to go off, in
 * milliseconds; [step] is 0 before the first notice, 1 after it, 2 after the
 * one to sleep and one more with each insistence.
 */
data class BedtimeState(
    val night: Long = 0,
    val step: Int = 0,
    val using: Boolean = false,
    val skipped: Boolean = false,
)

/** What to show now, and when to look again. */
data class BedtimeTick(
    val state: BedtimeState,
    val notice: BedtimeNotice?,
    val nextAt: Long,
    /** False: it can wait until the phone is used again. */
    val wakes: Boolean,
)

enum class BedtimeStage { SCREENS, BED, INSIST }

data class BedtimeNotice(val stage: BedtimeStage, val level: Int = 0)

/** Decides the notices of a night. It knows nothing of Android. */
object BedtimePlan {
    /** Before getting up nobody is sent back to sleep. */
    private const val LAST_HOUR = 60

    /** A notice this late only makes sense with the phone in the hand. */
    private const val LATE = 15

    /** Minutes to the next insistence: each one comes sooner. */
    internal fun gap(step: Int): Int = when (step) {
        2 -> 10
        3 -> 8
        else -> 5
    }

    fun tick(times: BedtimeTimes, saved: BedtimeState, now: Calendar, screenOn: Boolean): BedtimeTick {
        val night = Night.of(times, now)
        val state = if (saved.night == night.start.timeInMillis) saved else BedtimeState(night.start.timeInMillis)
        val rest = BedtimeTick(state, null, night.nextStart.timeInMillis, wakes = true)
        if (state.skipped || !now.before(night.end)) return rest

        if (now.before(night.bed)) {
            return BedtimeTick(
                state.copy(step = maxOf(state.step, 1)),
                if (state.step == 0) BedtimeNotice(BedtimeStage.SCREENS) else null,
                night.bed.timeInMillis,
                wakes = true,
            )
        }

        fun again(state: BedtimeState, notice: BedtimeNotice?, minutes: Int): BedtimeTick {
            val at = now.timeInMillis + minutes * MINUTE
            return if (at < night.end.timeInMillis) BedtimeTick(state, notice, at, wakes = false) else rest.copy(state = state, notice = notice)
        }

        if (state.step < 2) {
            val onTime = now.timeInMillis - night.bed.timeInMillis <= LATE * MINUTE
            return again(
                state.copy(step = 2, using = screenOn),
                if (onTime || screenOn) BedtimeNotice(BedtimeStage.BED) else null,
                gap(2),
            )
        }
        // Someone who wakes up to look at the time is let be: it insists
        // only when the screen was also on the time before.
        if (!screenOn || !state.using) return again(state.copy(using = screenOn), null, gap(state.step))
        val next = state.copy(step = state.step + 1)
        return again(next, BedtimeNotice(BedtimeStage.INSIST, state.step - 1), gap(next.step))
    }

    /** The state that shows nothing for what already went by, as when it is turned on late. */
    fun caughtUp(times: BedtimeTimes, now: Calendar): BedtimeState {
        val night = Night.of(times, now)
        return BedtimeState(night.start.timeInMillis, if (now.before(night.bed)) 1 else 2, using = true)
    }

    /** No more until tomorrow. */
    fun skipped(times: BedtimeTimes, now: Calendar): BedtimeState =
        BedtimeState(Night.of(times, now).start.timeInMillis, skipped = true)

    private const val MINUTE = 60_000L

    /** The night [now] is in, or the last one. */
    private class Night(val start: Calendar, val bed: Calendar, val end: Calendar, val nextStart: Calendar) {
        companion object {
            fun of(times: BedtimeTimes, now: Calendar): Night {
                val nextStart = HabitReminder.next(now, times.screens)
                val start = (nextStart.clone() as Calendar).apply { add(Calendar.DAY_OF_MONTH, -1) }
                val bed = HabitReminder.next(start, times.bed)
                val end = HabitReminder.next(bed, times.wake).apply { add(Calendar.MINUTE, -LAST_HOUR) }
                return Night(start, bed, end, nextStart)
            }
        }
    }
}
