package com.ordo.ordo

import android.content.Context
import android.view.View
import android.widget.RemoteViews

/** The water of today, and a button to mark a glass with Ordo closed. */
class WaterWidget : HomeWidget() {
    override fun views(context: Context): RemoteViews {
        val water = WaterReminder.today(context)
        return RemoteViews(context.packageName, R.layout.widget_water).apply {
            val counted = water != null
            for (id in listOf(R.id.widget_amount, R.id.widget_progress, R.id.widget_button)) {
                setViewVisibility(id, if (counted) View.VISIBLE else View.GONE)
            }
            if (water == null) {
                setTextViewText(R.id.widget_detail, "Abre Ordo y crea tu hábito de agua en Bienestar.")
            } else {
                setTextViewText(R.id.widget_amount, "${water.amount} de ${water.goal}")
                setTextViewText(
                    R.id.widget_detail,
                    if (water.amount >= water.goal) "¡Meta cumplida!" else "${water.unit} hoy".trim(),
                )
                setProgressBar(R.id.widget_progress, water.goal, water.amount.coerceAtMost(water.goal), false)
                setTextViewText(R.id.widget_button, water.button)
                setOnClickPendingIntent(R.id.widget_button, WaterReminder.drink(context))
            }
            setOnClickPendingIntent(android.R.id.background, WidgetOpening.intent(context, "water"))
        }
    }
}
