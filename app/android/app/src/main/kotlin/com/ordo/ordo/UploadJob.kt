package com.ordo.ordo

import android.app.job.JobInfo
import android.app.job.JobParameters
import android.app.job.JobScheduler
import android.app.job.JobService
import android.content.ComponentName
import android.content.Context
import android.util.Log
import org.json.JSONArray
import org.json.JSONException
import org.json.JSONObject
import java.io.IOException
import java.net.HttpURLConnection
import java.net.URL
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.TimeZone
import java.util.concurrent.Executors

/**
 * Sends the queue with the app closed, as soon as there is a connection.
 * Android runs it and retries it. The app sends the same queue when open; the
 * server ignores repeated ids.
 */
class UploadJob : JobService() {
    override fun onStartJob(params: JobParameters): Boolean {
        EXECUTOR.execute {
            val retry = try {
                !send(NotificationQueue.of(this))
            } catch (e: IOException) {
                true
            } catch (e: JSONException) {
                true
            } catch (e: RuntimeException) {
                Log.e(TAG, "Could not send: ${e.javaClass.simpleName}")
                true
            }
            jobFinished(params, retry)
        }
        return true
    }

    /** The connection was lost or the time is up: try again later. */
    override fun onStopJob(params: JobParameters): Boolean = true

    /** False when something is left to send. */
    private fun send(queue: NotificationQueue): Boolean {
        while (true) {
            val upload = queue.upload() ?: return true
            val batch = queue.pending(upload.userId, BATCH)
            if (batch.isEmpty()) return true
            val done = post(queue, upload, batch) ?: return true
            queue.markSent(done)
            if (done.size < batch.size) return false
        }
    }

    /** Ids the server is done with; null when it no longer accepts the key. */
    private fun post(
        queue: NotificationQueue,
        upload: NotificationQueue.Upload,
        batch: List<Map<String, Any>>,
    ): List<String>? {
        val items = JSONArray()
        for (n in batch) {
            items.put(
                JSONObject()
                    .put("id", n["id"])
                    .put("app", n["app"])
                    .put("institution", n["institution"])
                    .put("title", n["title"])
                    .put("text", n["text"])
                    .put("posted_at", isoUtc(n["postedAt"] as Long)),
            )
        }
        val connection = URL(upload.url).openConnection() as HttpURLConnection
        try {
            connection.requestMethod = "POST"
            connection.connectTimeout = TIMEOUT_MS
            connection.readTimeout = TIMEOUT_MS
            connection.instanceFollowRedirects = false
            connection.doOutput = true
            connection.setRequestProperty("content-type", "application/json")
            connection.setRequestProperty("x-ordo-device", upload.key)
            connection.outputStream.use { it.write(JSONObject().put("notifications", items).toString().toByteArray()) }
            val status = connection.responseCode
            if (status == HttpURLConnection.HTTP_UNAUTHORIZED) {
                // The app asks for a new key next time it opens. Unless it just did.
                if (queue.upload() == upload) queue.setUpload(null)
                return null
            }
            if (status != HttpURLConnection.HTTP_OK) throw IOException("HTTP $status")
            val results = JSONObject(connection.inputStream.bufferedReader().use { it.readText() }).getJSONArray("results")
            return (0 until results.length()).map(results::getJSONObject)
                .filter { it.getString("status") != "error" }
                .map { it.getString("id") }
        } finally {
            connection.disconnect()
        }
    }

    companion object {
        private const val TAG = "OrdoUpload"
        private const val JOB_ID = 1
        private const val BATCH = 50
        private const val TIMEOUT_MS = 30_000

        /** One at a time, also when a new notification restarts the job. */
        private val EXECUTOR = Executors.newSingleThreadExecutor()

        /** java.time needs Android 8; Ordo supports 7. */
        private fun isoUtc(millis: Long): String =
            SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss.SSS'Z'", Locale.US)
                .apply { timeZone = TimeZone.getTimeZone("UTC") }
                .format(Date(millis))

        fun schedule(context: Context) {
            val queue = NotificationQueue.of(context)
            val upload = queue.upload() ?: return
            if (queue.pending(upload.userId, 1).isEmpty()) return
            val job = JobInfo.Builder(JOB_ID, ComponentName(context, UploadJob::class.java))
                .setRequiredNetworkType(JobInfo.NETWORK_TYPE_ANY)
                .setBackoffCriteria(JobInfo.DEFAULT_INITIAL_BACKOFF_MILLIS, JobInfo.BACKOFF_POLICY_EXPONENTIAL)
                .build()
            context.getSystemService(JobScheduler::class.java).schedule(job)
        }
    }
}
