package com.ordo.ordo

import android.app.AlarmManager
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.os.Build
import android.view.View
import android.widget.RemoteViews
import java.text.DecimalFormat
import java.text.DecimalFormatSymbols
import java.util.Locale

/** What the widget says. Without [minor] there is no amount to show. */
data class SpendText(val label: String, val minor: Long?, val detail: String, val over: Boolean = false)

/**
 * The room left on the card, shared among the days until the salary. The same
 * figures as the card on Inicio, which stay right as the days go by.
 */
object SpendPlan {
    /** [left] is in cents; the days are written as 2026-12-23. */
    fun text(left: Long?, payday: String?, told: String?, today: String): SpendText {
        if (left == null) {
            return SpendText("Puedes gastar", null, "Abre Ordo para calcularlo con tu tarjeta, salario y presupuestos.")
        }
        val days = payday?.let { WidgetDays.between(today, it) }
        if (days != null && days <= 0) {
            return SpendText("Puedes gastar", null, "Es un mes nuevo: abre Ordo para calcularlo.")
        }
        // Purchases reach the phone when the app opens.
        val old = if (told != null && told != today) "Con datos del ${WidgetDays.short(told)}" else null
        return when {
            left < 0 -> SpendText("Te pasaste en la tarjeta", -left, old ?: "Saldrá de tu ahorro", over = true)
            days == null -> SpendText("Puedes gastar", left, old ?: "En la tarjeta")
            days == 1L -> SpendText("Puedes gastar hoy", left, old ?: "Mañana llega tu salario")
            else -> SpendText("Puedes gastar al día", left / days, old ?: "En la tarjeta, por $days días")
        }
    }

    /** Whole lempiras, rounded down: "L1,234". */
    fun money(minor: Long): String =
        "L" + DecimalFormat("#,##0", DecimalFormatSymbols(Locale.US)).format(minor / 100)
}

/**
 * How much can be spent, and a button to write an expense down. Others can
 * see the home screen and the app's lock does not cover it, so the amount
 * stays hidden until the eye is tapped, and hides again on its own.
 */
class SpendWidget : HomeWidget() {
    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)
        when (intent.action) {
            ACTION_SHOW -> {
                val now = System.currentTimeMillis()
                val until = if (peeking(context, now)) 0 else now + PEEK_MS
                prefs(context).edit().putLong("until", until).apply()
                refresh(context)
                if (until > 0) hideAt(context, until)
            }
            ACTION_HIDE -> {
                prefs(context).edit().remove("until").apply()
                refresh(context)
            }
        }
    }

    override fun views(context: Context): RemoteViews {
        val p = prefs(context)
        val text = SpendPlan.text(
            if (p.contains("left")) p.getLong("left", 0) else null,
            p.getString("payday", null),
            p.getString("told", null),
            WidgetDays.today(),
        )
        val always = alwaysShows(context) && !p.getBoolean("hidden", false)
        val visible = always || peeking(context, System.currentTimeMillis())
        val minor = text.minor
        return RemoteViews(context.packageName, R.layout.widget_spend).apply {
            // Hidden, not even whether it went over shows.
            val secret = minor != null && !visible
            setTextViewText(R.id.widget_label, if (secret) "Puedes gastar" else text.label)
            setTextViewText(R.id.widget_detail, if (secret) "Toca el ojo para verlo" else text.detail)
            setViewVisibility(R.id.widget_amount, if (minor == null) View.GONE else View.VISIBLE)
            if (minor != null) {
                setTextViewText(R.id.widget_amount, if (secret) "L ••••" else SpendPlan.money(minor))
                setContentDescription(R.id.widget_amount, if (secret) "Monto oculto" else null)
                val color = if (text.over && !secret) R.color.widget_expense else R.color.widget_text
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                    // The launcher reads it, so it follows the light and dark modes.
                    setColor(R.id.widget_amount, "setTextColor", color)
                } else {
                    setTextColor(R.id.widget_amount, context.getColor(color))
                }
            }
            setViewVisibility(R.id.widget_eye, if (minor == null || always) View.GONE else View.VISIBLE)
            setImageViewResource(R.id.widget_eye, if (visible) R.drawable.ic_widget_eye_off else R.drawable.ic_widget_eye)
            setContentDescription(R.id.widget_eye, if (visible) "Ocultar el monto" else "Mostrar el monto")
            setOnClickPendingIntent(R.id.widget_eye, broadcast(context, SpendWidget::class.java, ACTION_SHOW))
            setOnClickPendingIntent(android.R.id.background, WidgetOpening.intent(context, "home"))
            setOnClickPendingIntent(R.id.widget_button, WidgetOpening.intent(context, "expense"))
        }
    }

    private fun hideAt(context: Context, at: Long) {
        val manager = context.getSystemService(AlarmManager::class.java)
        val alarm = broadcast(context, SpendWidget::class.java, ACTION_HIDE)
        // Also with the screen off, or the amount would be there when it
        // turns on.
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S || manager.canScheduleExactAlarms()) {
            manager.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, alarm)
        } else {
            manager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, alarm)
        }
    }

    companion object {
        private const val ACTION_SHOW = "com.ordo.ordo.SPEND_SHOW"
        private const val ACTION_HIDE = "com.ordo.ordo.SPEND_HIDE"

        /** Long enough to read it. */
        private const val PEEK_MS = 15_000L

        private fun prefs(context: Context): SharedPreferences =
            context.getSharedPreferences("spend_widget", Context.MODE_PRIVATE)

        /** A clock set back must not leave it in sight. */
        private fun peeking(context: Context, now: Long): Boolean =
            prefs(context).getLong("until", 0) - now in 1..PEEK_MS

        /** Without [left] there is nothing to show. [hidden]: the app hides its amounts. */
        fun tell(context: Context, left: Long?, payday: String?, hidden: Boolean) {
            prefs(context).edit().apply {
                if (left == null) remove("left") else putLong("left", left)
                putString("payday", payday)
                putString("told", WidgetDays.today())
                putBoolean("hidden", hidden)
            }.apply()
            SpendWidget().refresh(context)
        }

        fun alwaysShows(context: Context): Boolean = prefs(context).getBoolean("always", false)

        fun setAlwaysShows(context: Context, on: Boolean) {
            prefs(context).edit().putBoolean("always", on).remove("until").apply()
            SpendWidget().refresh(context)
        }
    }
}
