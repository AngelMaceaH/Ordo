package com.ordo.ordo

import android.app.AlarmManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Date
import java.util.Locale

/** From when to when, in minutes after midnight, and how many minutes apart. */
data class WaterTimes(val from: Int, val to: Int, val every: Int) {
    init {
        require(from in 0 until DAY && to in 0 until DAY && from < to)
        require(every in 15..DAY)
    }

    private companion object {
        const val DAY = 24 * 60
    }
}

/** The water of today, with the glasses the app does not know about yet. */
data class WaterCount(val amount: Int, val goal: Int, val unit: String, val button: String)

/** When the next one comes. The same rule as `nextWater` in Dart. */
object WaterPlan {
    /** An alarm may come this late and still be of its time. */
    private const val LATE = 15

    /** [last] is the last glass or the last notice, whichever came later. */
    fun next(times: WaterTimes, last: Calendar, now: Calendar, done: Boolean): Calendar {
        val start = at(now, times.from)
        val tomorrow = (start.clone() as Calendar).apply { add(Calendar.DAY_OF_MONTH, 1) }
        if (done) return tomorrow
        val due = (last.clone() as Calendar).apply { add(Calendar.MINUTE, times.every) }
        val next = maxOf(due, start, now)
        return if (next.after(at(now, times.to))) tomorrow else next
    }

    fun inTime(times: WaterTimes, now: Calendar): Boolean =
        !now.before(at(now, times.from)) && !now.after(at(now, times.to).apply { add(Calendar.MINUTE, LATE) })

    private fun at(day: Calendar, minutes: Int): Calendar = (day.clone() as Calendar).apply {
        set(Calendar.HOUR_OF_DAY, minutes / 60)
        set(Calendar.MINUTE, minutes % 60)
        set(Calendar.SECOND, 0)
        set(Calendar.MILLISECOND, 0)
    }
}

/**
 * Reminds to drink water, also with Ordo closed. It waits after each glass
 * and is quiet for the day once the goal is met. The glasses marked in the
 * notification or in the widget wait here until the app writes them down.
 */
class WaterReminder : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val now = Calendar.getInstance()
        when (intent.action) {
            ACTION_REMIND -> if (times(context)?.let { WaterPlan.inTime(it, now) } == true && goal(context) > 0 && !done(context)) {
                show(context, now)
                setLast(context)
            }
            ACTION_DRINK -> {
                val drunk = drunk(context).toMutableMap()
                drunk[today()] = (drunk[today()] ?: 0) + 1
                saveDrunk(context, drunk)
                setLast(context)
                NotificationManagerCompat.from(context).cancel(ID)
                WaterWidget().refresh(context)
            }
        }
        // Also after a restart, an update or a change of the clock.
        schedule(context)
    }

    companion object {
        private const val ACTION_REMIND = "com.ordo.ordo.WATER"
        private const val ACTION_DRINK = "com.ordo.ordo.WATER_DRINK"
        private const val CHANNEL = "water"
        private const val ID = 3
        private const val WINDOW_MS = 10 * 60_000L

        private val PHRASES = listOf(
            "Hora de un vaso de agua",
            "Una pausa y un poco de agua",
            "Tu cuerpo pide agua",
            "¿Un vaso de agua?",
            "Agua ahora, más energía luego",
        )

        private fun prefs(context: Context): SharedPreferences =
            context.getSharedPreferences("water_reminder", Context.MODE_PRIVATE)

        private fun today(): String = SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Date())

        /** Null when it is off. */
        fun times(context: Context): WaterTimes? {
            val p = prefs(context)
            if (!p.contains("every")) return null
            return try {
                WaterTimes(p.getInt("from", -1), p.getInt("to", -1), p.getInt("every", -1))
            } catch (e: IllegalArgumentException) {
                null
            }
        }

        fun turnOn(context: Context, times: WaterTimes) {
            val first = times(context) == null
            prefs(context).edit()
                .putInt("from", times.from)
                .putInt("to", times.to)
                .putInt("every", times.every)
                .apply()
            if (first) setLast(context)
            schedule(context)
        }

        /** Keeps the glasses the app has not written down yet. */
        fun turnOff(context: Context) {
            prefs(context).edit().remove("from").remove("to").remove("every").apply()
            context.getSystemService(AlarmManager::class.java).cancel(broadcast(context, ACTION_REMIND))
            NotificationManagerCompat.from(context).cancel(ID)
        }

        /** What was drunk on [day]. A [goal] of 0: there is nothing to remind. */
        fun tell(context: Context, day: String, amount: Int, goal: Int, step: Int, unit: String, button: String) {
            val p = prefs(context)
            val before = if (p.getString("day", null) == day) p.getInt("amount", 0) else 0
            p.edit()
                .putString("day", day)
                .putInt("amount", amount)
                .putInt("goal", goal)
                .putInt("step", step)
                .putString("unit", unit)
                .putString("button", button)
                .apply()
            if (amount > before) setLast(context)
            if (amount > before || goal == 0 || done(context)) NotificationManagerCompat.from(context).cancel(ID)
            schedule(context)
            WaterWidget().refresh(context)
        }

        /** Null when it is not counted, or nobody is signed in. */
        fun today(context: Context): WaterCount? {
            val p = prefs(context)
            val goal = goal(context)
            return if (goal <= 0) {
                null
            } else {
                WaterCount(amount(context), goal, p.getString("unit", "")!!, p.getString("button", "Ya tomé")!!)
            }
        }

        /** Marks a glass, also with the reminders off. */
        fun drink(context: Context): PendingIntent = broadcast(context, ACTION_DRINK)

        /** Glasses marked with the app closed, by day. */
        fun drunk(context: Context): Map<String, Int> = prefs(context).getStringSet("drunk", emptySet())!!
            .associate { it.substringBefore('=') to it.substringAfter('=').toInt() }

        /** The app wrote [saved] down; one marked meanwhile still waits. */
        fun forgetDrunk(context: Context, saved: Map<String, Int>) {
            saveDrunk(
                context,
                drunk(context).mapValues { (day, count) -> count - (saved[day] ?: 0) }.filterValues { it > 0 },
            )
            // Until now they counted twice, which can look like the goal is met.
            schedule(context)
            WaterWidget().refresh(context)
        }

        private fun saveDrunk(context: Context, all: Map<String, Int>) =
            prefs(context).edit().putStringSet("drunk", all.map { "${it.key}=${it.value}" }.toSet()).apply()

        private fun setLast(context: Context) =
            prefs(context).edit().putLong("last", System.currentTimeMillis()).apply()

        private fun goal(context: Context): Int = prefs(context).getInt("goal", 0)

        /** Today's, with the glasses the app does not know about yet. */
        private fun amount(context: Context): Int {
            val p = prefs(context)
            val told = if (p.getString("day", null) == today()) p.getInt("amount", 0) else 0
            return told + (drunk(context)[today()] ?: 0) * p.getInt("step", 1)
        }

        private fun done(context: Context): Boolean = goal(context).let { it > 0 && amount(context) >= it }

        /** A few minutes late at most, which water does not mind. */
        private fun schedule(context: Context) {
            val times = times(context) ?: return
            val last = Calendar.getInstance().apply { timeInMillis = prefs(context).getLong("last", 0) }
            context.getSystemService(AlarmManager::class.java).setWindow(
                AlarmManager.RTC_WAKEUP,
                WaterPlan.next(times, last, Calendar.getInstance(), done(context)).timeInMillis,
                WINDOW_MS,
                broadcast(context, ACTION_REMIND),
            )
        }

        private fun broadcast(context: Context, action: String): PendingIntent = PendingIntent.getBroadcast(
            context,
            0,
            Intent(context, WaterReminder::class.java).setAction(action),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        private fun show(context: Context, now: Calendar) {
            val manager = NotificationManagerCompat.from(context)
            if (!manager.areNotificationsEnabled()) return
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                context.getSystemService(NotificationManager::class.java).createNotificationChannel(
                    NotificationChannel(CHANNEL, "Recordatorio de agua", NotificationManager.IMPORTANCE_DEFAULT),
                )
            }
            val open = PendingIntent.getActivity(
                context,
                0,
                context.packageManager.getLaunchIntentForPackage(context.packageName),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
            val p = prefs(context)
            val goal = "${goal(context)} ${p.getString("unit", "")}".trim()
            val turn = now.get(Calendar.DAY_OF_YEAR) + now.get(Calendar.HOUR_OF_DAY)
            val notification = NotificationCompat.Builder(context, CHANNEL)
                .setSmallIcon(R.drawable.ic_reminder)
                .setContentTitle(PHRASES[turn % PHRASES.size])
                .setContentText(if (goal(context) > 1) "Llevas ${amount(context)} de $goal hoy." else "Aún no lo marcas hoy.")
                .setCategory(NotificationCompat.CATEGORY_REMINDER)
                .setContentIntent(open)
                .setAutoCancel(true)
                .addAction(0, p.getString("button", "Ya tomé"), broadcast(context, ACTION_DRINK))
                .build()
            try {
                manager.notify(ID, notification)
            } catch (e: SecurityException) {
                // The permission was taken away just now.
            }
        }
    }
}
