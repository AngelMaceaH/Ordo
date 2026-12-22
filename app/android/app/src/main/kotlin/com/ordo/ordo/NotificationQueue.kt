package com.ordo.ordo

import android.content.ContentValues
import android.content.Context
import android.database.sqlite.SQLiteDatabase
import android.database.sqlite.SQLiteOpenHelper
import java.io.File
import java.security.MessageDigest

/**
 * Bank notifications waiting for the app to send them, and which apps the user
 * chose. Private to Ordo and left out of Android backups. The service writes it
 * even when the app is closed or the phone is offline.
 */
class NotificationQueue private constructor(context: Context) : SQLiteOpenHelper(
    context,
    File(context.noBackupFilesDir, "notifications.db").path,
    null,
    2,
) {
    override fun onCreate(db: SQLiteDatabase) {
        db.execSQL(
            """create table queue (
                 id text primary key, user_id text not null, app text not null,
                 institution text not null, title text not null, body text not null,
                 posted_at integer not null, tag text not null, digest text not null,
                 sent integer not null default 0)""",
        )
        db.execSQL("create table apps (app text primary key, user_id text not null, institution text not null)")
        onUpgrade(db, 1, 2)
    }

    override fun onUpgrade(db: SQLiteDatabase, oldVersion: Int, newVersion: Int) {
        db.execSQL("create table upload (user_id text not null, url text not null, device_key text not null)")
    }

    /** What the background job needs to send [userId]'s queue. The phone sends for one user at a time. */
    data class Upload(val userId: String, val url: String, val key: String)

    fun upload(): Upload? = readableDatabase.rawQuery("select user_id, url, device_key from upload", null).use {
        if (it.moveToFirst()) Upload(it.getString(0), it.getString(1), it.getString(2)) else null
    }

    /** Null turns background sending off. */
    fun setUpload(upload: Upload?) = transaction { db ->
        db.delete("upload", null, null)
        if (upload != null) {
            db.insertOrThrow("upload", null, ContentValues().apply {
                put("user_id", upload.userId)
                put("url", upload.url)
                put("device_key", upload.key)
            })
        }
    }

    /** Bank assigned to [app] and the Ordo user who assigned it; null when not chosen. */
    fun ownerOf(app: String): Pair<String, String>? =
        readableDatabase.rawQuery("select user_id, institution from apps where app = ?", arrayOf(app)).use {
            if (it.moveToFirst()) it.getString(0) to it.getString(1) else null
        }

    fun apps(userId: String): Map<String, String> =
        readableDatabase.rawQuery("select app, institution from apps where user_id = ?", arrayOf(userId)).use {
            buildMap { while (it.moveToNext()) put(it.getString(0), it.getString(1)) }
        }

    /**
     * Replaces the chosen apps. The phone captures for one Ordo user at a time.
     * Texts already read from an app that is no longer chosen are erased.
     */
    fun setApps(userId: String, apps: Map<String, String>) = transaction { db ->
        db.delete("apps", null, null)
        for ((app, institution) in apps) {
            db.insertOrThrow("apps", null, ContentValues().apply {
                put("app", app)
                put("user_id", userId)
                put("institution", institution)
            })
        }
        db.execSQL("delete from queue where not exists (select 1 from apps a where a.app = queue.app and a.user_id = queue.user_id)")
    }

    /** [tag] identifies the notification slot, which Android reuses when an app updates it. */
    fun add(app: String, tag: String, title: String, body: String, postedAt: Long) = transaction { db ->
        val (userId, institution) = ownerOf(app) ?: return@transaction
        val digest = sha256("$app\n$title\n$body")
        // The same text posted again right away is the app refreshing it, not another purchase.
        val repeated = db.rawQuery(
            "select 1 from queue where tag = ? and digest = ? and abs(posted_at - ?) < $REPOST_MS",
            arrayOf(tag, digest, postedAt.toString()),
        ).use { it.moveToFirst() }
        if (repeated) return@transaction
        db.insertWithOnConflict("queue", null, ContentValues().apply {
            put("id", sha256("$tag\n$postedAt\n$digest"))
            put("user_id", userId)
            put("app", app)
            put("institution", institution)
            put("title", title.take(MAX_TITLE))
            put("body", body.take(MAX_BODY))
            put("posted_at", postedAt)
            put("tag", tag)
            put("digest", digest)
        }, SQLiteDatabase.CONFLICT_IGNORE)
        // Sent rows only stay, without their text, to recognize a notification still on screen.
        db.delete("queue", "sent = 1 and posted_at < ?", arrayOf((System.currentTimeMillis() - KEEP_SENT_MS).toString()))
        db.execSQL("delete from queue where id not in (select id from queue order by sent, posted_at desc limit $MAX_ROWS)")
    }

    fun pending(userId: String, limit: Int): List<Map<String, Any>> = readableDatabase.rawQuery(
        "select id, app, institution, title, body, posted_at from queue where sent = 0 and user_id = ? order by posted_at limit $limit",
        arrayOf(userId),
    ).use {
        buildList {
            while (it.moveToNext()) {
                add(
                    mapOf(
                        "id" to it.getString(0),
                        "app" to it.getString(1),
                        "institution" to it.getString(2),
                        "title" to it.getString(3),
                        "text" to it.getString(4),
                        "postedAt" to it.getLong(5),
                    ),
                )
            }
        }
    }

    fun markSent(ids: List<String>) = transaction { db ->
        for (id in ids) db.execSQL("update queue set sent = 1, title = '', body = '' where id = ?", arrayOf(id))
    }

    private fun transaction(block: (SQLiteDatabase) -> Unit) {
        val db = writableDatabase
        db.beginTransaction()
        try {
            block(db)
            db.setTransactionSuccessful()
        } finally {
            db.endTransaction()
        }
    }

    companion object {
        private const val REPOST_MS = 5_000L
        private const val KEEP_SENT_MS = 7L * 24 * 60 * 60 * 1000
        private const val MAX_ROWS = 1_000
        private const val MAX_TITLE = 500
        private const val MAX_BODY = 4_000

        @Volatile
        private var instance: NotificationQueue? = null

        fun of(context: Context): NotificationQueue = instance ?: synchronized(this) {
            instance ?: NotificationQueue(context.applicationContext).also { instance = it }
        }

        private fun sha256(s: String): String =
            MessageDigest.getInstance("SHA-256").digest(s.toByteArray()).joinToString("") { "%02x".format(it) }
    }
}
