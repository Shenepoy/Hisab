package com.shenepoy.hisab

import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.database.sqlite.SQLiteDatabase
import android.database.sqlite.SQLiteOpenHelper
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import android.util.Log

/**
 * Captures transaction-related notifications from whitelisted senders.
 *
 * Runs as a system service — persists even when the app is killed.
 * Stores captured notifications in a lightweight SQLite database that
 * the Flutter MethodChannel bridge reads on app resume.
 */
class TransactionNotificationListener : NotificationListenerService() {

    companion object {
        private const val TAG = "TxnNotifListener"
        const val PREFS_NAME = "scanner_prefs"
        const val KEY_ENABLED = "scanner_enabled"
        const val KEY_SENDERS = "scanner_senders"
        const val KEY_REQUIRE_SENDERS = "scanner_require_senders"
        const val KEY_ENABLED_SINCE = "scanner_enabled_since"

        /** Last time the scanner was known to be running; see [ScannerWatchdog]. */
        const val KEY_LAST_SEEN = "scanner_last_seen"
        private const val LAST_SEEN_STEP_MS = 5 * 1000L

        /** Whether Android is delivering notifications to us right now. */
        @Volatile
        var connected = false
            private set

        fun isCapturing(context: Context): Boolean =
            context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                .getBoolean(KEY_ENABLED, false)

        /** Notifications up to now are handled, so a restart must not add them. */
        fun markSeen(context: Context, now: Long = System.currentTimeMillis()) {
            context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                .edit().putLong(KEY_LAST_SEEN, now).apply()
        }
    }

    private var lastSeenSaved = 0L

    override fun onListenerConnected() {
        super.onListenerConnected()
        connected = true
        if (!isCapturing(this)) return
        // A force stop also clears the checks.
        ScannerWatchdog.schedule(this)
        try {
            val prefs = getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            // Android does not replay onNotificationPosted for alerts that
            // arrived while we were stopped.
            val from = ScannerWatchdog.recoveryStart(
                lastSeen = prefs.getLong(KEY_LAST_SEEN, 0),
                enabledSince = prefs.getLong(KEY_ENABLED_SINCE, 0),
                now = System.currentTimeMillis(),
            )
            if (from != null) {
                activeNotifications.orEmpty()
                    .filter { it.postTime >= from }
                    .sortedBy { it.postTime }
                    .forEach(::capture)
            }
        } catch (error: Exception) {
            Log.w(TAG, "Unable to recover missed notifications", error)
        }
        noteSeen()
    }

    override fun onListenerDisconnected() {
        super.onListenerDisconnected()
        connected = false
    }

    override fun onDestroy() {
        connected = false
        super.onDestroy()
    }

    /** Every app's notifications arrive here, so save the time only now and then. */
    private fun noteSeen() {
        val now = System.currentTimeMillis()
        if (now - lastSeenSaved in 0 until LAST_SEEN_STEP_MS || !isCapturing(this)) return
        lastSeenSaved = now
        markSeen(this, now)
    }

    override fun onNotificationPosted(sbn: StatusBarNotification?) {
        if (sbn == null) return
        capture(sbn)
        noteSeen()
    }

    private fun capture(sbn: StatusBarNotification) {
        val prefs = getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        if (!prefs.getBoolean(KEY_ENABLED, false)) return

        val pkg = sbn.packageName ?: return
        val allowedSenders = prefs.getStringSet(KEY_SENDERS, emptySet()) ?: emptySet()
        val requireSenders = prefs.getBoolean(KEY_REQUIRE_SENDERS, true)

        if (requireSenders && allowedSenders.isEmpty()) return
        if (allowedSenders.isNotEmpty() && pkg !in allowedSenders) return

        val extras = sbn.notification?.extras ?: return
        val title = extras.getCharSequence("android.title")?.toString() ?: ""
        val text = extras.getCharSequence("android.text")?.toString() ?: ""
        val bigText = extras.getCharSequence("android.bigText")?.toString() ?: ""

        val body = bigText.ifEmpty { text }
        if (body.isBlank()) return

        // Quick heuristic: skip if no digits at all (no amount to extract).
        if (!body.any { it.isDigit() }) return

        val db = NotificationDbHelper.getInstance(this).writableDatabase
        // The catch-up after a restart can overlap with what is already saved.
        val alreadyCaptured = db.rawQuery(
            "SELECT 1 FROM captured_notifications WHERE posted_at = ? AND sender_package = ? AND body = ? LIMIT 1",
            arrayOf(sbn.postTime.toString(), pkg, body),
        ).use { it.moveToFirst() }
        if (alreadyCaptured) return

        Log.d(TAG, "Captured notification from $pkg")
        val values = ContentValues().apply {
            put("sender_package", pkg)
            put("sender_title", title)
            put("body", body)
            put("posted_at", sbn.postTime)
            put("captured_at", System.currentTimeMillis())
            put("is_flushed", 0)
        }
        db.insert("captured_notifications", null, values)

        // Notify Flutter if engine is alive.
        NotificationBridge.onNewNotification(this)
    }

    override fun onNotificationRemoved(sbn: StatusBarNotification?) {
        // No-op: we don't care when notifications are dismissed.
    }
}

/**
 * Lightweight SQLite database for queuing captured notifications.
 * Read by [NotificationBridge] when Flutter requests pending items.
 */
class NotificationDbHelper private constructor(context: Context) :
    SQLiteOpenHelper(context, DB_NAME, null, DB_VERSION) {

    companion object {
        private const val DB_NAME = "scanner_notifications.db"
        private const val DB_VERSION = 1

        @Volatile
        private var instance: NotificationDbHelper? = null

        fun getInstance(context: Context): NotificationDbHelper {
            return instance ?: synchronized(this) {
                instance ?: NotificationDbHelper(context.applicationContext).also {
                    instance = it
                }
            }
        }
    }

    override fun onCreate(db: SQLiteDatabase) {
        db.execSQL(
            """
            CREATE TABLE captured_notifications (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                sender_package TEXT NOT NULL,
                sender_title TEXT,
                body TEXT NOT NULL,
                posted_at INTEGER NOT NULL,
                captured_at INTEGER NOT NULL,
                is_flushed INTEGER NOT NULL DEFAULT 0
            )
            """.trimIndent()
        )
    }

    override fun onUpgrade(db: SQLiteDatabase, oldVersion: Int, newVersion: Int) {
        // Future migrations go here.
    }
}
