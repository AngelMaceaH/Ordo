package com.ordo.ordo

import android.app.AlarmManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Bundle
import android.widget.RemoteViews
import java.util.Calendar

/**
 * A widget of the home screen. It draws what the app last told, also with
 * Ordo closed, and draws itself again when the day changes.
 */
abstract class HomeWidget : AppWidgetProvider() {
    /** The hour its day starts, when it draws itself again. */
    protected open val dayStarts = 0

    protected abstract fun views(context: Context): RemoteViews

    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) = refresh(context)

    override fun onAppWidgetOptionsChanged(context: Context, manager: AppWidgetManager, id: Int, options: Bundle) =
        refresh(context)

    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)
        when (intent.action) {
            ACTION_DAY, Intent.ACTION_TIME_CHANGED, Intent.ACTION_TIMEZONE_CHANGED -> refresh(context)
        }
    }

    override fun onDisabled(context: Context) =
        context.getSystemService(AlarmManager::class.java).cancel(broadcast(context, javaClass, ACTION_DAY))

    /** Does nothing while the user has none on the home screen. */
    fun refresh(context: Context) {
        // Null on the few devices without widgets.
        val manager = AppWidgetManager.getInstance(context) ?: return
        val me = ComponentName(context, javaClass)
        if (manager.getAppWidgetIds(me).isEmpty()) return
        manager.updateAppWidget(me, views(context))
        val now = Calendar.getInstance()
        val next = (now.clone() as Calendar).apply {
            set(Calendar.HOUR_OF_DAY, dayStarts)
            set(Calendar.MINUTE, 0)
            set(Calendar.SECOND, 1)
            if (!after(now)) add(Calendar.DAY_OF_MONTH, 1)
        }
        // It does not wake the phone up: nobody is looking then.
        context.getSystemService(AlarmManager::class.java).setWindow(
            AlarmManager.RTC,
            next.timeInMillis,
            WINDOW_MS,
            broadcast(context, javaClass, ACTION_DAY),
        )
    }

    companion object {
        private const val ACTION_DAY = "com.ordo.ordo.WIDGET_DAY"
        private const val WINDOW_MS = 10 * 60_000L

        fun broadcast(context: Context, receiver: Class<*>, action: String): PendingIntent = PendingIntent.getBroadcast(
            context,
            0,
            Intent(context, receiver).setAction(action),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }
}

/** What a tap on a widget opens. The app asks for it once it is in front. */
object WidgetOpening {
    private const val PREFIX = "com.ordo.ordo.OPEN_"

    /** Ordo at [target], one of the names of `WidgetTarget` in Dart. */
    fun intent(context: Context, target: String): PendingIntent = PendingIntent.getActivity(
        context,
        0,
        Intent(context, MainActivity::class.java)
            .setAction(PREFIX + target)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
    )

    /** Null when [intent] is not from a widget, or was already used. */
    fun target(intent: Intent?): String? {
        val action = intent?.action ?: return null
        // Coming back through the recent apps repeats the first intent.
        val old = intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0
        return if (old || !action.startsWith(PREFIX)) null else action.removePrefix(PREFIX)
    }
}
