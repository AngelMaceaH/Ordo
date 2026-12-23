package com.ordo.ordo

import android.Manifest
import android.app.Activity
import android.os.Build
import androidx.core.app.ActivityCompat
import androidx.core.app.NotificationManagerCompat
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/** Bridge to `HabitReminder` and `BedtimeReminder` in Dart. */
class ReminderChannelHandler(private val activity: Activity) : MethodChannel.MethodCallHandler {
    /** What to turn on once the user answers Android's question. */
    private var asking: Pair<() -> Unit, MethodChannel.Result>? = null

    fun register(messenger: BinaryMessenger) =
        MethodChannel(messenger, "ordo/reminder").setMethodCallHandler(this)

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "time" -> result.success(HabitReminder.minutes(activity))
            "set" -> {
                val minutes = call.argument<Int>("minutes")!!
                turnOn(result) { HabitReminder.turnOn(activity, minutes) }
            }
            "turnOff" -> {
                HabitReminder.turnOff(activity)
                result.success(null)
            }
            "quiet" -> {
                HabitReminder.setQuietThrough(activity, call.argument<String>("through"))
                result.success(null)
            }
            "bedtime" -> result.success(
                BedtimeReminder.times(activity)?.let { mapOf("screens" to it.screens, "bed" to it.bed, "wake" to it.wake) },
            )
            "setBedtime" -> {
                val times = BedtimeTimes(
                    call.argument<Int>("screens")!!,
                    call.argument<Int>("bed")!!,
                    call.argument<Int>("wake")!!,
                )
                turnOn(result) { BedtimeReminder.turnOn(activity, times) }
            }
            "turnOffBedtime" -> {
                BedtimeReminder.turnOff(activity)
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    private fun turnOn(result: MethodChannel.Result, reminder: () -> Unit) {
        if (!allowed() && Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU && asking == null) {
            asking = reminder to result
            ActivityCompat.requestPermissions(activity, arrayOf(Manifest.permission.POST_NOTIFICATIONS), REQUEST)
            return
        }
        finish(reminder, result)
    }

    fun onPermissionResult(requestCode: Int) {
        if (requestCode != REQUEST) return
        val (reminder, result) = asking ?: return
        asking = null
        finish(reminder, result)
    }

    /** Answers whether it was turned on. */
    private fun finish(reminder: () -> Unit, result: MethodChannel.Result) {
        val allowed = allowed()
        if (allowed) reminder()
        result.success(allowed)
    }

    private fun allowed() = NotificationManagerCompat.from(activity).areNotificationsEnabled()

    private companion object {
        /** Any number no other question of the app uses. */
        const val REQUEST = 4107
    }
}
