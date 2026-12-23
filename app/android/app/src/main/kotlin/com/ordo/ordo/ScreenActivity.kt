package com.ordo.ordo

import android.app.Activity
import android.app.AppOpsManager
import android.app.usage.UsageEvents
import android.app.usage.UsageStatsManager
import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Process
import android.provider.Settings
import androidx.annotation.RequiresApi
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMethodCodec

/**
 * Bridge to `PhoneActivity` in Dart: when the screen went on, off, locked and
 * unlocked, to work out the sleep. Android's list also says which apps were
 * open: those are dropped here without looking at them.
 */
class ScreenActivity(private val activity: Activity) : MethodChannel.MethodCallHandler {
    // Off the main thread: a few days are thousands of events.
    fun register(messenger: BinaryMessenger) = MethodChannel(
        messenger,
        "ordo/activity",
        StandardMethodCodec.INSTANCE,
        messenger.makeBackgroundTaskQueue(),
    ).setMethodCallHandler(this)

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            // Before Android 9 nothing tells about the screen.
            "allowed" -> result.success(if (Build.VERSION.SDK_INT < Build.VERSION_CODES.P) null else allowed())
            "openSettings" -> {
                openSettings()
                result.success(null)
            }
            "events" -> {
                val known = Build.VERSION.SDK_INT >= Build.VERSION_CODES.P && allowed()
                result.success(
                    if (known) events(call.argument<Long>("from")!!, call.argument<Long>("to")!!) else emptyList<Long>(),
                )
            }
            else -> result.notImplemented()
        }
    }

    @Suppress("DEPRECATION")
    private fun allowed(): Boolean {
        val ops = activity.getSystemService(AppOpsManager::class.java)
        return ops.checkOpNoThrow(
            AppOpsManager.OPSTR_GET_USAGE_STATS,
            Process.myUid(),
            activity.packageName,
        ) == AppOpsManager.MODE_ALLOWED
    }

    private fun openSettings() {
        val list = Intent(Settings.ACTION_USAGE_ACCESS_SETTINGS)
        try {
            // Straight to Ordo where the phone knows how.
            activity.startActivity(Intent(list).setData(Uri.fromParts("package", activity.packageName, null)))
        } catch (e: ActivityNotFoundException) {
            activity.startActivity(list)
        }
    }

    /** Time and type of each, one after the other. */
    @RequiresApi(Build.VERSION_CODES.P)
    private fun events(from: Long, to: Long): List<Long> {
        val out = mutableListOf<Long>()
        // Null while the phone has not been unlocked since it was turned on.
        val events = activity.getSystemService(UsageStatsManager::class.java).queryEvents(from, to) ?: return out
        val event = UsageEvents.Event()
        while (events.getNextEvent(event)) {
            if (event.eventType !in TYPES) continue
            out += event.timeStamp
            out += event.eventType.toLong()
        }
        return out
    }

    private companion object {
        /** The last is turning the phone off, named only since Android 10. */
        val TYPES = setOf(
            UsageEvents.Event.SCREEN_INTERACTIVE,
            UsageEvents.Event.SCREEN_NON_INTERACTIVE,
            UsageEvents.Event.KEYGUARD_SHOWN,
            UsageEvents.Event.KEYGUARD_HIDDEN,
            26,
        )
    }
}
