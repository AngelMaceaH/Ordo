package com.ordo.ordo

import android.content.Context
import android.content.SharedPreferences
import android.view.View
import android.widget.RemoteViews

object WeightPlan {
    /** "Ayer · Meta: 165.0 lb" */
    fun detail(day: String?, target: String?, today: String): String {
        if (day == null) return "Anota tu primer peso"
        val written = when (WidgetDays.between(day, today)) {
            0L -> "Hoy"
            1L -> "Ayer"
            else -> WidgetDays.short(day)
        }
        return listOfNotNull(written, target?.let { "Meta: $it" }).joinToString(" · ")
    }
}

/** The last weight, and a button to write down the one of today. */
class WeightWidget : HomeWidget() {
    override fun views(context: Context): RemoteViews {
        val p = prefs(context)
        val day = p.getString("day", null)
        return RemoteViews(context.packageName, R.layout.widget_weight).apply {
            setViewVisibility(R.id.widget_amount, if (day == null) View.GONE else View.VISIBLE)
            setTextViewText(R.id.widget_amount, p.getString("text", ""))
            setTextViewText(R.id.widget_detail, WeightPlan.detail(day, p.getString("target", null), WidgetDays.today()))
            setOnClickPendingIntent(android.R.id.background, WidgetOpening.intent(context, "progress"))
            setOnClickPendingIntent(R.id.widget_button, WidgetOpening.intent(context, "weight"))
        }
    }

    companion object {
        private fun prefs(context: Context): SharedPreferences =
            context.getSharedPreferences("weight_widget", Context.MODE_PRIVATE)

        /** [text] and [target] in the unit of the user. Null [day]: none yet. */
        fun tell(context: Context, day: String?, text: String?, target: String?) {
            prefs(context).edit().putString("day", day).putString("text", text).putString("target", target).apply()
            WeightWidget().refresh(context)
        }
    }
}
