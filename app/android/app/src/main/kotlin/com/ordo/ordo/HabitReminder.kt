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

/**
 * One notification a day at the time the user picked, unless the app said
 * there is nothing left to mark. It names no habit: it shows on the lock
 * screen.
 */
class HabitReminder : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (minutes(context) == null) return
        if (intent.action == ACTION_REMIND && !isQuiet(prefs(context).getString(QUIET, null), today())) show(context)
        // Also after a restart, an update or a change of the clock.
        schedule(context)
    }

    companion object {
        private const val ACTION_REMIND = "com.ordo.ordo.REMIND"
        private const val CHANNEL = "habits"
        private const val ID = 1
        private const val MINUTES = "minutes"
        private const val QUIET = "quietThrough"
        private const val WINDOW_MS = 10 * 60_000L

        private fun prefs(context: Context): SharedPreferences =
            context.getSharedPreferences("habit_reminder", Context.MODE_PRIVATE)

        private fun today(): String = SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Date())

        /** Both as yyyy-MM-dd, which sort as dates. */
        internal fun isQuiet(through: String?, today: String): Boolean = through != null && today <= through

        /** The next time the clock says [minutes] after midnight. */
        internal fun next(now: Calendar, minutes: Int): Calendar = (now.clone() as Calendar).apply {
            set(Calendar.HOUR_OF_DAY, minutes / 60)
            set(Calendar.MINUTE, minutes % 60)
            set(Calendar.SECOND, 0)
            set(Calendar.MILLISECOND, 0)
            if (!after(now)) add(Calendar.DAY_OF_MONTH, 1)
        }

        /** Minutes after midnight; null when it is off. */
        fun minutes(context: Context): Int? = prefs(context).getInt(MINUTES, -1).takeIf { it in 0 until 24 * 60 }

        fun turnOn(context: Context, minutes: Int) {
            require(minutes in 0 until 24 * 60)
            prefs(context).edit().putInt(MINUTES, minutes).apply()
            schedule(context)
        }

        fun turnOff(context: Context) {
            prefs(context).edit().remove(MINUTES).apply()
            context.getSystemService(AlarmManager::class.java).cancel(alarm(context))
            NotificationManagerCompat.from(context).cancel(ID)
        }

        /** Nothing left to mark up to that day; null when there is. */
        fun setQuietThrough(context: Context, day: String?) {
            prefs(context).edit().putString(QUIET, day).apply()
            // Already done: the one on screen is old.
            if (isQuiet(day, today())) NotificationManagerCompat.from(context).cancel(ID)
        }

        /** A few minutes late at most; exact alarms need a permission of their own. */
        private fun schedule(context: Context) {
            val minutes = minutes(context) ?: return
            context.getSystemService(AlarmManager::class.java).setWindow(
                AlarmManager.RTC_WAKEUP,
                next(Calendar.getInstance(), minutes).timeInMillis,
                WINDOW_MS,
                alarm(context),
            )
        }

        private fun alarm(context: Context): PendingIntent = PendingIntent.getBroadcast(
            context,
            0,
            Intent(context, HabitReminder::class.java).setAction(ACTION_REMIND),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        private fun show(context: Context) {
            val manager = NotificationManagerCompat.from(context)
            if (!manager.areNotificationsEnabled()) return
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                context.getSystemService(NotificationManager::class.java).createNotificationChannel(
                    NotificationChannel(CHANNEL, "Recordatorio de hábitos", NotificationManager.IMPORTANCE_DEFAULT),
                )
            }
            val open = PendingIntent.getActivity(
                context,
                0,
                // As its icon does: brings back the one already open.
                context.packageManager.getLaunchIntentForPackage(context.packageName),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
            val notification = NotificationCompat.Builder(context, CHANNEL)
                .setSmallIcon(R.drawable.ic_reminder)
                .setContentTitle("¿Cómo va tu día?")
                .setContentText("Te falta algo por marcar en Ordo.")
                .setContentIntent(open)
                .setAutoCancel(true)
                .build()
            try {
                manager.notify(ID, notification)
            } catch (e: SecurityException) {
                // The permission was taken away just now.
            }
        }
    }
}
