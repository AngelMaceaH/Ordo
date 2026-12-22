package com.ordo.ordo

import android.app.Notification
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import android.util.Log

/**
 * Android delivers every notification here. Those of apps the user did not
 * choose are dropped by package name, before looking at their content.
 */
class BankNotificationListener : NotificationListenerService() {
    /** Catches up with what was posted while Android had the listener stopped. */
    override fun onListenerConnected() {
        try {
            activeNotifications?.forEach(::capture)
            // Also after a restart, which forgets the scheduled job.
            UploadJob.schedule(this)
        } catch (e: RuntimeException) {
            Log.w(TAG, "Could not read active notifications", e)
        }
    }

    override fun onNotificationPosted(sbn: StatusBarNotification) = capture(sbn)

    private fun capture(sbn: StatusBarNotification) {
        try {
            val queue = NotificationQueue.of(this)
            if (queue.ownerOf(sbn.packageName) == null) return
            val n = sbn.notification
            // A group's summary repeats its children; ongoing ones are progress bars and the like.
            if (n.flags and Notification.FLAG_GROUP_SUMMARY != 0 || sbn.isOngoing) return

            val title = n.extras.getCharSequence(Notification.EXTRA_TITLE)?.toString().orEmpty()
            val body = (n.extras.getCharSequence(Notification.EXTRA_BIG_TEXT)?.takeIf { it.isNotBlank() }
                ?: n.extras.getCharSequence(Notification.EXTRA_TEXT))?.toString().orEmpty()
            if (title.isBlank() && body.isBlank()) return
            if (SecretFilter.isSecret("$title\n$body")) return
            queue.add(sbn.packageName, sbn.key, title, body, sbn.postTime)
            UploadJob.schedule(this)
        } catch (e: RuntimeException) {
            // Never log the content. The next notification must still be read.
            Log.e(TAG, "Could not store a notification: ${e.javaClass.simpleName}")
        }
    }

    private companion object {
        const val TAG = "OrdoNotifications"
    }
}
