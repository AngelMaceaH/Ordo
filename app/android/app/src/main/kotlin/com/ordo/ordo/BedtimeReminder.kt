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
import android.os.PowerManager
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import java.util.Calendar

/**
 * Tells to turn the screens off, then to sleep, and insists while the phone
 * is still used. It only looks at whether the screen is on, never at which
 * app is open, and nothing of it leaves the phone.
 */
class BedtimeReminder : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val times = times(context) ?: return
        val now = Calendar.getInstance()
        when (intent.action) {
            ACTION_TICK -> tick(context, times, now, isUsed(context))
            ACTION_SKIP -> {
                save(context, BedtimePlan.skipped(times, now))
                NotificationManagerCompat.from(context).cancel(ID)
                tick(context, times, now, screenOn = false)
            }
            // Android forgot the alarm, or the clock changed: that alone is
            // no reason to insist.
            else -> tick(context, times, now, screenOn = false)
        }
    }

    companion object {
        private const val ACTION_TICK = "com.ordo.ordo.BEDTIME"
        private const val ACTION_SKIP = "com.ordo.ordo.BEDTIME_SKIP"
        private const val CHANNEL = "bedtime"
        private const val ID = 2
        private const val WINDOW_MS = 10 * 60_000L

        private fun prefs(context: Context): SharedPreferences =
            context.getSharedPreferences("bedtime_reminder", Context.MODE_PRIVATE)

        /** Null when it is off. */
        fun times(context: Context): BedtimeTimes? {
            val p = prefs(context)
            if (!p.contains("bed")) return null
            return try {
                BedtimeTimes(p.getInt("screens", -1), p.getInt("bed", -1), p.getInt("wake", -1))
            } catch (e: IllegalArgumentException) {
                null
            }
        }

        fun turnOn(context: Context, times: BedtimeTimes) {
            prefs(context).edit()
                .putInt("screens", times.screens)
                .putInt("bed", times.bed)
                .putInt("wake", times.wake)
                .apply()
            val now = Calendar.getInstance()
            // Who is choosing the times now doesn't need to be told.
            val state = BedtimePlan.caughtUp(times, now)
            save(context, state)
            val first = BedtimePlan.tick(times, state.copy(using = false), now, screenOn = true)
            schedule(context, first.nextAt, first.wakes)
            SleepWidget().refresh(context)
        }

        fun turnOff(context: Context) {
            prefs(context).edit().clear().apply()
            SleepWidget().refresh(context)
            context.getSystemService(AlarmManager::class.java).cancel(broadcast(context, ACTION_TICK))
            NotificationManagerCompat.from(context).cancel(ID)
        }

        private fun state(context: Context): BedtimeState = prefs(context).let {
            BedtimeState(
                it.getLong("night", 0),
                it.getInt("step", 0),
                it.getBoolean("using", false),
                it.getBoolean("skipped", false),
            )
        }

        private fun save(context: Context, state: BedtimeState) = prefs(context).edit()
            .putLong("night", state.night)
            .putInt("step", state.step)
            .putBoolean("using", state.using)
            .putBoolean("skipped", state.skipped)
            .apply()

        private fun isUsed(context: Context): Boolean =
            context.getSystemService(PowerManager::class.java).isInteractive

        private fun tick(context: Context, times: BedtimeTimes, now: Calendar, screenOn: Boolean) {
            val tick = BedtimePlan.tick(times, state(context), now, screenOn)
            save(context, tick.state)
            tick.notice?.let { show(context, it, now.get(Calendar.DAY_OF_YEAR) + tick.state.step) }
            schedule(context, tick.nextAt, tick.wakes)
        }

        /**
         * To the minute where Android allows it. Without [wakes] a phone that
         * rests is let be, and the alarm comes when it is used again.
         */
        private fun schedule(context: Context, at: Long, wakes: Boolean) {
            val manager = context.getSystemService(AlarmManager::class.java)
            val alarm = broadcast(context, ACTION_TICK)
            val type = if (wakes) AlarmManager.RTC_WAKEUP else AlarmManager.RTC
            val exact = Build.VERSION.SDK_INT < Build.VERSION_CODES.S || manager.canScheduleExactAlarms()
            when {
                !exact -> manager.setWindow(type, at, WINDOW_MS, alarm)
                wakes -> manager.setExactAndAllowWhileIdle(type, at, alarm)
                else -> manager.setExact(type, at, alarm)
            }
        }

        private fun broadcast(context: Context, action: String): PendingIntent = PendingIntent.getBroadcast(
            context,
            0,
            Intent(context, BedtimeReminder::class.java).setAction(action),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        private fun show(context: Context, notice: BedtimeNotice, turn: Int) {
            val manager = NotificationManagerCompat.from(context)
            if (!manager.areNotificationsEnabled()) return
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                // High: over whatever is on the screen, which is the point.
                context.getSystemService(NotificationManager::class.java).createNotificationChannel(
                    NotificationChannel(CHANNEL, "Hora de dormir", NotificationManager.IMPORTANCE_HIGH).apply {
                        enableVibration(true)
                    },
                )
            }
            val open = PendingIntent.getActivity(
                context,
                0,
                context.packageManager.getLaunchIntentForPackage(context.packageName),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
            val (title, text) = BedtimeMessages.of(notice, turn)
            val notification = NotificationCompat.Builder(context, CHANNEL)
                .setSmallIcon(R.drawable.ic_reminder)
                .setContentTitle(title)
                .setContentText(text)
                .setStyle(NotificationCompat.BigTextStyle().bigText(text))
                .setPriority(NotificationCompat.PRIORITY_HIGH)
                .setCategory(NotificationCompat.CATEGORY_REMINDER)
                .setContentIntent(open)
                .setAutoCancel(true)
                .addAction(0, "Hoy no", broadcast(context, ACTION_SKIP))
                .build()
            // A new one each time, so that it shows and sounds again.
            manager.cancel(ID)
            try {
                manager.notify(ID, notification)
            } catch (e: SecurityException) {
                // The permission was taken away just now.
            }
        }
    }
}
