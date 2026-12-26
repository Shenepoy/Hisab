package com.shenepoy.hisab

import android.content.Context
import android.database.sqlite.SQLiteDatabase
import android.os.Bundle
import android.service.notification.StatusBarNotification

/**
 * Tells a new message from one that is only being shown again.
 *
 * Messaging apps post their unread messages again after the phone restarts,
 * each with a new post time. The time of the message itself stays the same, so
 * that is what identifies it.
 */
internal object CapturedMessage {

    private const val MAX_AGE_MS = 365L * 24 * 60 * 60 * 1000

    /** Longest expected gap between a message arriving and being shown. */
    private const val LEGACY_WINDOW_MS = 60 * 1000L

    fun timeOf(sbn: StatusBarNotification): Long {
        val notification = sbn.notification
        return resolveTime(
            messageTime = lastMessageTime(notification?.extras),
            shownTime = notification?.`when` ?: 0,
            postTime = sbn.postTime,
        )
    }

    /** The first usable time. Some apps leave these empty or set odd values. */
    fun resolveTime(messageTime: Long, shownTime: Long, postTime: Long): Long =
        listOf(messageTime, shownTime)
            .firstOrNull { it > 0 && postTime - it in 0..MAX_AGE_MS }
            ?: postTime

    @Suppress("DEPRECATION")
    private fun lastMessageTime(extras: Bundle?): Long = try {
        extras?.getParcelableArray("android.messages")
            ?.maxOfOrNull { (it as? Bundle)?.getLong("time") ?: 0L }
            ?: 0L
    } catch (_: RuntimeException) {
        // A third-party notification can contain an unexpected parcelable.
        0L
    }

    /**
     * Whether this message is already saved. Rows from before the last app
     * update may hold the post time, which is slightly after the message.
     */
    fun isSaved(
        context: Context,
        db: SQLiteDatabase,
        pkg: String,
        body: String,
        time: Long,
    ): Boolean {
        @Suppress("DEPRECATION")
        val updatedAt = context.packageManager
            .getPackageInfo(context.packageName, 0).lastUpdateTime
        return db.rawQuery(
            """
            SELECT 1 FROM captured_notifications
            WHERE sender_package = ? AND body = ? AND (
                posted_at = CAST(? AS INTEGER) OR (
                    captured_at < CAST(? AS INTEGER) AND
                    posted_at BETWEEN CAST(? AS INTEGER) AND CAST(? AS INTEGER)
                )
            ) LIMIT 1
            """.trimIndent(),
            arrayOf(
                pkg,
                body,
                time.toString(),
                updatedAt.toString(),
                time.toString(),
                (time + LEGACY_WINDOW_MS).toString(),
            ),
        ).use { it.moveToFirst() }
    }
}
