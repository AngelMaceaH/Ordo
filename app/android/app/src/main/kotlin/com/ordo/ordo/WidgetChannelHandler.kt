package com.ordo.ordo

import android.app.Activity
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Intent
import android.os.Build
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/** Bridge to the widgets of the home screen in Dart. */
class WidgetChannelHandler(private val activity: Activity) : MethodChannel.MethodCallHandler {
    /** What the last tap on a widget opens, until the app takes it. */
    private var opened: String? = null

    fun register(messenger: BinaryMessenger) =
        MethodChannel(messenger, "ordo/widgets").setMethodCallHandler(this)

    fun onIntent(intent: Intent?) {
        WidgetOpening.target(intent)?.let { opened = it }
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "tellSpend" -> {
                SpendWidget.tell(
                    activity,
                    call.argument<Number>("left")?.toLong(),
                    call.argument<String>("payday"),
                    call.argument<Boolean>("hidden")!!,
                )
                result.success(null)
            }
            "tellStreak" -> {
                StreakWidget.tell(
                    activity,
                    call.argument<Int>("streak"),
                    call.argument<String>("last"),
                    call.argument<Int>("level")!!,
                    call.argument<Int>("into")!!,
                    call.argument<Int>("size")!!,
                )
                result.success(null)
            }
            "tellNight" -> {
                SleepWidget.tell(
                    activity,
                    call.argument<String>("day"),
                    call.argument<Int>("minutes")!!,
                    call.argument<Int>("enough")!!,
                    call.argument<String>("text"),
                    call.argument<String>("verdict"),
                )
                result.success(null)
            }
            "tellWeight" -> {
                WeightWidget.tell(
                    activity,
                    call.argument<String>("day"),
                    call.argument<String>("text"),
                    call.argument<String>("target"),
                )
                result.success(null)
            }
            "alwaysShows" -> result.success(SpendWidget.alwaysShows(activity))
            "setAlwaysShows" -> {
                SpendWidget.setAlwaysShows(activity, call.arguments<Boolean>()!!)
                result.success(null)
            }
            "takeOpened" -> {
                result.success(opened)
                opened = null
            }
            "add" -> {
                val widget = WIDGETS[call.arguments<String>()]
                result.success(widget != null && add(widget))
            }
            else -> result.notImplemented()
        }
    }

    /** Android asks the user. False when the home screen can't do it. */
    private fun add(widget: Class<*>): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return false
        val manager = AppWidgetManager.getInstance(activity) ?: return false
        return manager.isRequestPinAppWidgetSupported &&
            manager.requestPinAppWidget(ComponentName(activity, widget), null, null)
    }

    private companion object {
        /** By the names of `HomeWidgetKind` in Dart. */
        val WIDGETS = mapOf(
            "spend" to SpendWidget::class.java,
            "water" to WaterWidget::class.java,
            "streak" to StreakWidget::class.java,
            "sleep" to SleepWidget::class.java,
            "weight" to WeightWidget::class.java,
        )
    }
}
