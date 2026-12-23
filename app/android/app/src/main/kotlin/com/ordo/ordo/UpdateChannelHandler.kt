package com.ordo.ordo

import android.app.Activity
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.IntentSender
import android.content.pm.PackageInstaller
import android.content.pm.PackageManager
import android.os.Build
import androidx.core.content.ContextCompat
import androidx.core.content.IntentCompat
import androidx.core.content.pm.PackageInfoCompat
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMethodCodec
import java.io.File
import java.io.IOException
import java.security.MessageDigest

/**
 * Bridge to `UpdateInstaller` in Dart. Installs a downloaded version of Ordo
 * over this one. Android itself refuses another app, an older version or one
 * signed with another key.
 */
class UpdateChannelHandler(private val activity: Activity) : MethodChannel.MethodCallHandler {
    private val installer = activity.packageManager.packageInstaller

    fun register(messenger: BinaryMessenger) {
        // Off the main thread: it copies the whole file.
        MethodChannel(
            messenger,
            "ordo/updates",
            StandardMethodCodec.INSTANCE,
            messenger.makeBackgroundTaskQueue(),
        ).setMethodCallHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        try {
            when (call.method) {
                "installed" -> {
                    val info = activity.packageManager.getPackageInfo(activity.packageName, 0)
                    result.success(
                        mapOf(
                            "code" to PackageInfoCompat.getLongVersionCode(info),
                            "name" to info.versionName.orEmpty(),
                        ),
                    )
                }
                "install" -> install(
                    File(call.argument<String>("path")!!),
                    call.argument<String>("sha256")!!,
                    result,
                )
                else -> result.notImplemented()
            }
        } catch (e: IOException) {
            result.error("updates", e.javaClass.simpleName, null)
        } catch (e: RuntimeException) {
            result.error("updates", e.javaClass.simpleName, null)
        }
    }

    /** Answers with how it ended. When it works, Android closes Ordo first. */
    private fun install(apk: File, sha256: String, result: MethodChannel.Result) {
        // Left behind by an attempt that never ended.
        installer.mySessions.forEach { runCatching { installer.abandonSession(it.sessionId) } }

        val params = PackageInstaller.SessionParams(PackageInstaller.SessionParams.MODE_FULL_INSTALL).apply {
            setAppPackageName(activity.packageName)
            setSize(apk.length())
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                setInstallReason(PackageManager.INSTALL_REASON_USER)
            }
            // The user has just accepted in Ordo. Android asks again when it wants to.
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                setRequireUserAction(PackageInstaller.SessionParams.USER_ACTION_NOT_REQUIRED)
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                setPackageSource(PackageInstaller.PACKAGE_SOURCE_OTHER)
            }
        }
        val id = installer.createSession(params)
        try {
            installer.openSession(id).use { session ->
                // The hash is of the very bytes that get installed.
                if (copy(apk, session) != sha256) {
                    installer.abandonSession(id)
                    result.success("damaged")
                    return
                }
                session.commit(listen(id, result))
            }
        } catch (e: Exception) {
            runCatching { installer.abandonSession(id) }
            throw e
        } finally {
            apk.delete()
        }
    }

    private fun copy(apk: File, session: PackageInstaller.Session): String {
        val digest = MessageDigest.getInstance("SHA-256")
        apk.inputStream().use { input ->
            session.openWrite("ordo.apk", 0, apk.length()).use { output ->
                val buffer = ByteArray(BUFFER)
                while (true) {
                    val read = input.read(buffer)
                    if (read < 0) break
                    digest.update(buffer, 0, read)
                    output.write(buffer, 0, read)
                }
                session.fsync(output)
            }
        }
        return digest.digest().joinToString("") { "%02x".format(it) }
    }

    /** Where Android tells how session [id] goes. */
    private fun listen(id: Int, result: MethodChannel.Result): IntentSender {
        val app = activity.applicationContext
        val action = "${app.packageName}.UPDATE_STATUS.$id"
        val receiver = object : BroadcastReceiver() {
            override fun onReceive(context: Context, intent: Intent) {
                val status = intent.getIntExtra(PackageInstaller.EXTRA_STATUS, PackageInstaller.STATUS_FAILURE)
                if (status == PackageInstaller.STATUS_PENDING_USER_ACTION) {
                    val confirm = IntentCompat.getParcelableExtra(intent, Intent.EXTRA_INTENT, Intent::class.java)
                    if (confirm != null && runCatching { activity.startActivity(confirm) }.isSuccess) return
                    runCatching { installer.abandonSession(id) }
                }
                app.unregisterReceiver(this)
                result.success(outcome(status))
            }
        }
        ContextCompat.registerReceiver(app, receiver, IntentFilter(action), ContextCompat.RECEIVER_NOT_EXPORTED)
        // Mutable because Android writes the status in it; only Ordo can receive it.
        val mutable = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) PendingIntent.FLAG_MUTABLE else 0
        return PendingIntent.getBroadcast(
            app,
            id,
            Intent(action).setPackage(app.packageName),
            PendingIntent.FLAG_UPDATE_CURRENT or mutable,
        ).intentSender
    }

    private fun outcome(status: Int): String = when (status) {
        PackageInstaller.STATUS_SUCCESS -> "installed"
        PackageInstaller.STATUS_FAILURE_ABORTED -> "cancelled"
        PackageInstaller.STATUS_FAILURE_BLOCKED -> "blocked"
        PackageInstaller.STATUS_FAILURE_STORAGE -> "noSpace"
        else -> "failed"
    }

    private companion object {
        const val BUFFER = 64 * 1024
    }
}
