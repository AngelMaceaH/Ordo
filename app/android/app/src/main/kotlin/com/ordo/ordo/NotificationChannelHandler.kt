package com.ordo.ordo

import android.app.Activity
import android.content.ComponentName
import android.content.Intent
import android.net.Uri
import android.os.PowerManager
import android.provider.Settings
import android.service.notification.NotificationListenerService
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMethodCodec

/** Bridge to `DeviceNotifications` in Dart. */
class NotificationChannelHandler(private val activity: Activity) : MethodChannel.MethodCallHandler {
    private val queue = NotificationQueue.of(activity)
    private val listener = ComponentName(activity, BankNotificationListener::class.java)

    fun register(messenger: BinaryMessenger) {
        // Off the main thread: it reads the database and the installed apps.
        MethodChannel(
            messenger,
            "ordo/notifications",
            StandardMethodCodec.INSTANCE,
            messenger.makeBackgroundTaskQueue(),
        ).setMethodCallHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        try {
            when (call.method) {
                "status" -> result.success(status(call.argument<String>("userId")!!))
                "installedApps" -> result.success(installedApps())
                "setApps" -> {
                    queue.setApps(call.argument<String>("userId")!!, call.argument<Map<String, String>>("apps")!!)
                    result.success(null)
                }
                "pending" -> result.success(
                    queue.pending(call.argument<String>("userId")!!, call.argument<Int>("limit")!!),
                )
                "markSent" -> {
                    queue.markSent(call.argument<List<String>>("ids")!!)
                    result.success(null)
                }
                // Nothing to set up while no bank app is chosen.
                "needsUpload" -> {
                    val userId = call.argument<String>("userId")!!
                    val upload = queue.upload()
                    result.success(
                        queue.apps(userId).isNotEmpty() &&
                            (upload?.userId != userId || upload.url != call.argument<String>("url")!!),
                    )
                }
                "setUpload" -> {
                    queue.setUpload(
                        NotificationQueue.Upload(
                            call.argument<String>("userId")!!,
                            call.argument<String>("url")!!,
                            call.argument<String>("key")!!,
                        ),
                    )
                    result.success(null)
                }
                "clearUpload" -> {
                    queue.setUpload(null)
                    result.success(null)
                }
                "openAccessSettings" -> {
                    activity.startActivity(Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS))
                    result.success(null)
                }
                "openAppSettings" -> {
                    activity.startActivity(
                        Intent(
                            Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                            Uri.fromParts("package", activity.packageName, null),
                        ),
                    )
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        } catch (e: RuntimeException) {
            result.error("notifications", e.javaClass.simpleName, null)
        }
    }

    private fun status(userId: String): Map<String, Any> {
        val access = hasAccess()
        // Some phones stop the listener to save battery; ask for it back.
        if (access) NotificationListenerService.requestRebind(listener)
        val power = activity.getSystemService(PowerManager::class.java)
        return mapOf(
            "access" to access,
            "unrestrictedBattery" to power.isIgnoringBatteryOptimizations(activity.packageName),
            "apps" to queue.apps(userId),
        )
    }

    private fun hasAccess(): Boolean =
        Settings.Secure.getString(activity.contentResolver, "enabled_notification_listeners")
            ?.split(":")
            ?.any { ComponentName.unflattenFromString(it) == listener } ?: false

    /** Apps with an icon, which is all the `queries` entry in the manifest lets Ordo see. */
    private fun installedApps(): List<Map<String, String>> {
        val pm = activity.packageManager
        return pm.queryIntentActivities(Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER), 0)
            .map { it.activityInfo.packageName to it.loadLabel(pm).toString() }
            .filter { it.first != activity.packageName }
            .distinctBy { it.first }
            .map { mapOf("app" to it.first, "label" to it.second) }
    }
}
