package com.ordo.ordo

import android.Manifest
import android.app.Activity
import android.os.Build
import androidx.core.app.ActivityCompat
import androidx.core.app.NotificationManagerCompat
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/** Bridge to `HabitReminder` in Dart. */
class ReminderChannelHandler(private val activity: Activity) : MethodChannel.MethodCallHandler {
    /** Waiting for the user to answer Android's question. */
    private var asking: Pair<Int, MethodChannel.Result>? = null

    fun register(messenger: BinaryMessenger) =
        MethodChannel(messenger, "ordo/reminder").setMethodCallHandler(this)

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "time" -> result.success(HabitReminder.minutes(activity))
            "set" -> turnOn(call.argument<Int>("minutes")!!, result)
            "turnOff" -> {
                HabitReminder.turnOff(activity)
                result.success(null)
            }
            "quiet" -> {
                HabitReminder.setQuietThrough(activity, call.argument<String>("through"))
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    private fun turnOn(minutes: Int, result: MethodChannel.Result) {
        if (!allowed() && Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU && asking == null) {
            asking = minutes to result
            ActivityCompat.requestPermissions(activity, arrayOf(Manifest.permission.POST_NOTIFICATIONS), REQUEST)
            return
        }
        finish(minutes, result)
    }

    fun onPermissionResult(requestCode: Int) {
        if (requestCode != REQUEST) return
        val (minutes, result) = asking ?: return
        asking = null
        finish(minutes, result)
    }

    /** Answers whether it was turned on. */
    private fun finish(minutes: Int, result: MethodChannel.Result) {
        val allowed = allowed()
        if (allowed) HabitReminder.turnOn(activity, minutes)
        result.success(allowed)
    }

    private fun allowed() = NotificationManagerCompat.from(activity).areNotificationsEnabled()

    private companion object {
        /** Any number no other question of the app uses. */
        const val REQUEST = 4107
    }
}
