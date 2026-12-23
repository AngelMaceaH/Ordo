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
import java.util.Locale

/** When the notices of the payments come: once in the morning of their days. */
object PaymentPlan {
    private const val HOUR = 9

    /** An alarm may come this many minutes late. */
    private const val LATE = 15

    fun key(day: Calendar): String = SimpleDateFormat("yyyy-MM-dd", Locale.US).format(day.time)

    /**
     * The next of [days] (yyyy-MM-dd) with a notice to show, or now for the one
     * of today. [seen] is the last day already told. Null without any.
     */
    fun next(days: Set<String>, seen: String?, now: Calendar): Calendar? {
        val today = key(now)
        val day = days.filter { it >= today && (seen == null || it > seen) }.minOrNull() ?: return null
        val (year, month, date) = day.split("-").map(String::toInt)
        val at = (now.clone() as Calendar).apply {
            clear()
            set(year, month - 1, date, HOUR, 0)
        }
        return maxOf(at, now)
    }

    fun started(now: Calendar): Boolean = now.get(Calendar.HOUR_OF_DAY) >= HOUR

    /** Whether the one of today came already or never will. */
    fun over(now: Calendar): Boolean =
        now.get(Calendar.HOUR_OF_DAY) * 60 + now.get(Calendar.MINUTE) > HOUR * 60 + LATE
}

/**
 * Tells about the payments coming up, also with Ordo closed. The app says
 * which days and with what words each time something changes.
 */
class PaymentReminder : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (!isOn(context)) return
        val now = Calendar.getInstance()
        val today = PaymentPlan.key(now)
        val p = prefs(context)
        // Also when the phone was off at that time.
        if (PaymentPlan.started(now) && today in days(context) && p.getString("seen", "")!! < today) {
            show(context, p.getString("title_$today", "")!!, p.getString("text_$today", "")!!)
            p.edit().putString("seen", today).apply()
        }
        schedule(context)
    }

    companion object {
        private const val ACTION = "com.ordo.ordo.PAYMENT"
        private const val CHANNEL = "payments"
        private const val ID = 4
        private const val WINDOW_MS = 10 * 60_000L

        private fun prefs(context: Context): SharedPreferences =
            context.getSharedPreferences("payment_reminder", Context.MODE_PRIVATE)

        fun isOn(context: Context): Boolean = prefs(context).getBoolean("on", false)

        private fun days(context: Context): Set<String> = prefs(context).getStringSet("days", emptySet())!!

        fun turnOn(context: Context) {
            prefs(context).edit().putBoolean("on", true).apply()
            seenInApp(context)
            schedule(context)
        }

        fun turnOff(context: Context) {
            prefs(context).edit().putBoolean("on", false).apply()
            context.getSystemService(AlarmManager::class.java).cancel(broadcast(context))
            NotificationManagerCompat.from(context).cancel(ID)
        }

        /** [notices] by day, as title and text; they replace the ones before. */
        fun tell(context: Context, notices: Map<String, Pair<String, String>>) {
            val edit = prefs(context).edit()
            for (day in days(context)) edit.remove("title_$day").remove("text_$day")
            for ((day, notice) in notices) {
                edit.putString("title_$day", notice.first).putString("text_$day", notice.second)
            }
            edit.putStringSet("days", notices.keys.toSet()).apply()
            // It was paid.
            if (PaymentPlan.key(Calendar.getInstance()) !in notices) NotificationManagerCompat.from(context).cancel(ID)
            if (!isOn(context)) return
            seenInApp(context)
            schedule(context)
        }

        /** With the app open later in the day, what is due is on the screen. */
        private fun seenInApp(context: Context) {
            val now = Calendar.getInstance()
            if (PaymentPlan.over(now)) prefs(context).edit().putString("seen", PaymentPlan.key(now)).apply()
        }

        private fun schedule(context: Context) {
            val alarms = context.getSystemService(AlarmManager::class.java)
            val next = PaymentPlan.next(days(context), prefs(context).getString("seen", null), Calendar.getInstance())
            if (next == null) {
                alarms.cancel(broadcast(context))
            } else {
                alarms.setWindow(AlarmManager.RTC_WAKEUP, next.timeInMillis, WINDOW_MS, broadcast(context))
            }
        }

        private fun broadcast(context: Context): PendingIntent = PendingIntent.getBroadcast(
            context,
            0,
            Intent(context, PaymentReminder::class.java).setAction(ACTION),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        private fun show(context: Context, title: String, text: String) {
            val manager = NotificationManagerCompat.from(context)
            if (!manager.areNotificationsEnabled()) return
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                context.getSystemService(NotificationManager::class.java).createNotificationChannel(
                    NotificationChannel(CHANNEL, "Próximos pagos", NotificationManager.IMPORTANCE_DEFAULT),
                )
            }
            val open = PendingIntent.getActivity(
                context,
                0,
                context.packageManager.getLaunchIntentForPackage(context.packageName),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
            fun builder() = NotificationCompat.Builder(context, CHANNEL)
                .setSmallIcon(R.drawable.ic_reminder)
                .setCategory(NotificationCompat.CATEGORY_REMINDER)
                .setContentIntent(open)
                .setAutoCancel(true)
            // A lock screen that hides private notices does not say what is owed.
            val locked = builder().setContentTitle("Tienes un pago cerca").build()
            val notification = builder()
                .setContentTitle(title)
                .setContentText(text)
                .setStyle(NotificationCompat.BigTextStyle().bigText(text))
                .setVisibility(NotificationCompat.VISIBILITY_PRIVATE)
                .setPublicVersion(locked)
                .build()
            try {
                manager.notify(ID, notification)
            } catch (e: SecurityException) {
                // The permission was taken away just now.
            }
        }
    }
}
