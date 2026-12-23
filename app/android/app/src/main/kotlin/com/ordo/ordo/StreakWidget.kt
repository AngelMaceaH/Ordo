package com.ordo.ordo

import android.content.Context
import android.content.SharedPreferences
import android.view.View
import android.widget.RemoteViews

/** Without [days] there is no streak to show. */
data class StreakText(val days: Int?, val detail: String)

object StreakPlan {
    /** [last] is the last day with XP; null until the server tells it. */
    fun text(streak: Int?, last: String?, told: String?, today: String): StreakText {
        if (streak == null) return StreakText(null, "Abre Ordo para ver tu racha.")
        if (last == null) return StreakText(streak, if (streak == 0) "Gana XP hoy y empieza una" else "")
        val gap = WidgetDays.between(last, today) ?: 0
        return when {
            gap <= 0 -> StreakText(streak, "¡Hoy ya cuenta!")
            gap == 1L -> StreakText(streak, "Gana XP hoy para seguirla")
            told == today -> StreakText(0, "Gana XP hoy y empieza otra")
            // It may have gone on in another device.
            else -> StreakText(null, "Abre Ordo para poner tu racha al día.")
        }
    }
}

/** The days in a row and how far the next level is. */
class StreakWidget : HomeWidget() {
    override fun views(context: Context): RemoteViews {
        val p = prefs(context)
        val known = p.contains("streak")
        val text = StreakPlan.text(
            if (known) p.getInt("streak", 0) else null,
            p.getString("last", null),
            p.getString("told", null),
            WidgetDays.today(),
        )
        val level = p.getInt("level", 1)
        val (into, size) = p.getInt("into", 0) to p.getInt("size", 1)
        return RemoteViews(context.packageName, R.layout.widget_streak).apply {
            setTextViewText(R.id.widget_label, if (known) "Racha · Nivel $level" else "Racha")
            setViewVisibility(R.id.widget_amount, if (text.days == null) View.GONE else View.VISIBLE)
            setTextViewText(R.id.widget_amount, "${text.days} ${if (text.days == 1) "día" else "días"}")
            setTextViewText(R.id.widget_detail, text.detail)
            setViewVisibility(R.id.widget_detail, if (text.detail.isEmpty()) View.GONE else View.VISIBLE)
            for (id in listOf(R.id.widget_progress, R.id.widget_extra)) {
                setViewVisibility(id, if (known) View.VISIBLE else View.GONE)
            }
            setProgressBar(R.id.widget_progress, size, into, false)
            setTextViewText(R.id.widget_extra, "${size - into} XP para el nivel ${level + 1}")
            setOnClickPendingIntent(android.R.id.background, WidgetOpening.intent(context, "level"))
        }
    }

    companion object {
        private fun prefs(context: Context): SharedPreferences =
            context.getSharedPreferences("streak_widget", Context.MODE_PRIVATE)

        /** [into] of the [size] XP of [level] are done. Null: nobody is signed in. */
        fun tell(context: Context, streak: Int?, last: String?, level: Int, into: Int, size: Int) {
            prefs(context).edit().clear().apply {
                if (streak != null) {
                    putInt("streak", streak)
                    putString("last", last)
                    putInt("level", level)
                    putInt("into", into)
                    putInt("size", size)
                    putString("told", WidgetDays.today())
                }
            }.apply()
            StreakWidget().refresh(context)
        }
    }
}
