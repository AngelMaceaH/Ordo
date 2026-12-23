package com.ordo.ordo

import android.content.Context
import android.content.SharedPreferences
import android.text.format.DateFormat
import android.view.View
import android.widget.RemoteViews
import java.util.Calendar

/** How long the last night was, and when to go to bed today. */
class SleepWidget : HomeWidget() {
    // Who is still up at one has not slept the next night yet.
    override val dayStarts = DAY_STARTS

    override fun views(context: Context): RemoteViews {
        val p = prefs(context)
        val slept = p.getString("day", null) == WidgetDays.today(dayStarts)
        val bed = BedtimeReminder.times(context)?.bed
        return RemoteViews(context.packageName, R.layout.widget_sleep).apply {
            for (id in listOf(R.id.widget_amount, R.id.widget_progress)) {
                setViewVisibility(id, if (slept) View.VISIBLE else View.GONE)
            }
            setViewVisibility(R.id.widget_button, if (slept) View.GONE else View.VISIBLE)
            setViewVisibility(R.id.widget_extra, if (bed == null) View.GONE else View.VISIBLE)
            setTextViewText(R.id.widget_amount, p.getString("text", ""))
            setTextViewText(R.id.widget_detail, if (slept) p.getString("verdict", "") else "Aún sin anotar")
            setProgressBar(R.id.widget_progress, p.getInt("enough", 1), p.getInt("minutes", 0), false)
            if (bed != null) setTextViewText(R.id.widget_extra, "Hoy, a dormir a las ${clock(context, bed)}")
            val open = WidgetOpening.intent(context, "sleep")
            setOnClickPendingIntent(android.R.id.background, open)
            setOnClickPendingIntent(R.id.widget_button, open)
        }
    }

    private fun clock(context: Context, minutes: Int): String {
        val time = Calendar.getInstance().apply {
            set(Calendar.HOUR_OF_DAY, minutes / 60)
            set(Calendar.MINUTE, minutes % 60)
        }
        return DateFormat.getTimeFormat(context).format(time.time)
    }

    companion object {
        private const val DAY_STARTS = 4

        private fun prefs(context: Context): SharedPreferences =
            context.getSharedPreferences("sleep_widget", Context.MODE_PRIVATE)

        /** The night before [day]; null without any. [enough] fills the bar. */
        fun tell(context: Context, day: String?, minutes: Int, enough: Int, text: String?, verdict: String?) {
            prefs(context).edit().clear()
                .putString("day", day)
                .putInt("minutes", minutes)
                .putInt("enough", enough)
                .putString("text", text)
                .putString("verdict", verdict)
                .apply()
            SleepWidget().refresh(context)
        }
    }
}
