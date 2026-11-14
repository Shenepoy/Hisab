package com.shenepoy.hisab

import android.Manifest
import android.content.ComponentName
import android.content.ContentValues
import android.content.Context
import android.content.pm.PackageManager
import android.location.Geocoder
import android.location.Location
import android.location.LocationManager
import android.os.Build
import android.os.Bundle
import android.database.sqlite.SQLiteDatabase
import android.database.sqlite.SQLiteOpenHelper
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import android.util.Log
import java.util.Locale
import java.util.concurrent.CountDownLatch
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicReference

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
        const val KEY_LOCATION_ENABLED = "scanner_location_enabled"

        /**
         * Block words, one `package<US>word` pair per line (US = 0x1F). A flat
         * text format keeps parsing free of Android JSON classes so the logic
         * runs in plain JVM unit tests.
         */
        const val KEY_BLOCK_WORDS = "scanner_block_words"
        const val KEY_ALLOW_WORDS = "scanner_allow_words"
        const val BLOCK_WORD_FIELD_SEPARATOR = '\u001F'

        private const val MAX_TRANSACTION_AGE_MS = 3 * 60 * 1000L
        private const val MAX_LOCATION_AGE_MS = 3 * 60 * 1000L
        private const val LOCATION_WAIT_MS = 1000L

        /** Serialises block words for [KEY_BLOCK_WORDS]. */
        internal fun encodeBlockWords(byPackage: Map<String, List<String>>): String {
            val sb = StringBuilder()
            for ((pkg, words) in byPackage) {
                for (word in words) {
                    val clean = word.trim().lowercase(Locale.ROOT)
                    if (pkg.isBlank() || clean.isEmpty()) continue
                    sb.append(pkg).append(BLOCK_WORD_FIELD_SEPARATOR).append(clean).append('\n')
                }
            }
            return sb.toString()
        }

        /**
         * Parses the stored block words. Malformed lines are skipped so a bad
         * pref can never stop capture.
         */
        internal fun parseBlockWords(raw: String?): Map<String, List<String>> {
            if (raw.isNullOrBlank()) return emptyMap()
            val out = HashMap<String, MutableList<String>>()
            for (line in raw.lineSequence()) {
                val sep = line.indexOf(BLOCK_WORD_FIELD_SEPARATOR)
                if (sep <= 0 || sep == line.length - 1) continue
                val pkg = line.substring(0, sep)
                val word = line.substring(sep + 1).trim().lowercase(Locale.ROOT)
                if (word.isEmpty()) continue
                out.getOrPut(pkg) { ArrayList() }.add(word)
            }
            return out
        }

        /** True when any block word for [pkg] appears in [text] (case-insensitive). */
        internal fun isBlockedByWords(
            blockWords: Map<String, List<String>>,
            pkg: String,
            text: String,
        ): Boolean {
            val words = blockWords[pkg] ?: return false
            val haystack = text.lowercase(Locale.ROOT)
            return words.any { haystack.contains(it) }
        }

        /**
         * Strips spaces and punctuation so "Al Rajhi" matches "AlRajhiBank".
         */
        internal fun normalizeToken(value: String): String {
            return value.lowercase(Locale.ROOT).replace(Regex("[\\s_\\-.\\u0640]"), "")
        }

        /**
         * When [pkg] has allow words, the SMS sender title must match one of
         * them. No allow list means every title is accepted.
         */
        internal fun isAllowedByWords(
            allowWords: Map<String, List<String>>,
            pkg: String,
            title: String,
            body: String = "",
        ): Boolean {
            val words = allowWords[pkg] ?: return true
            if (words.isEmpty()) return true
            val haystack = title.trim().ifEmpty {
                body.lineSequence().map { it.trim() }.firstOrNull { it.isNotEmpty() }.orEmpty()
            }
            val normalizedTitle = normalizeToken(haystack)
            if (normalizedTitle.isEmpty()) return false
            return words.any { normalizedTitle.contains(normalizeToken(it)) }
        }
    }

    private val captureExecutor: ExecutorService = Executors.newSingleThreadExecutor()

    /**
     * Location lookups can block for over a second each. They run on their own
     * serial worker so a burst of bank notifications is persisted immediately.
     */
    private val locationExecutor: ExecutorService = Executors.newSingleThreadExecutor()

    override fun onListenerDisconnected() {
        super.onListenerDisconnected()
        // Some Android builds disconnect notification listeners temporarily
        // while reclaiming services or changing user/device state. Ask the
        // system to bind us again instead of waiting for the next app launch.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            try {
                requestRebind(ComponentName(this, TransactionNotificationListener::class.java))
            } catch (error: RuntimeException) {
                Log.w(TAG, "Unable to request notification listener rebind", error)
            }
        }
    }

    override fun onNotificationPosted(sbn: StatusBarNotification?) {
        if (sbn == null) return
        try {
            // NotificationListenerService callbacks should return quickly. The
            // reverse-geocoder can block, so do all filtering and persistence
            // on a serial worker instead of the service/main thread.
            captureExecutor.execute {
                try {
                    captureNotification(sbn)
                } catch (error: Exception) {
                    // A malformed notification must not terminate the worker;
                    // later bank notifications still need to be captured.
                    Log.w(TAG, "Unable to capture notification", error)
                }
            }
        } catch (_: RuntimeException) {
            // The service may be shutting down while Android delivers a final
            // callback. There is no useful work left in that case.
        }
    }

    private fun captureNotification(sbn: StatusBarNotification) {
        val prefs = getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        if (!prefs.getBoolean(KEY_ENABLED, false)) {
            return
        }

        val pkg = sbn.packageName ?: return
        val allowedSenders = prefs.getStringSet(KEY_SENDERS, emptySet()) ?: emptySet()
        val requireSenders = prefs.getBoolean(KEY_REQUIRE_SENDERS, true)

        if (requireSenders && allowedSenders.isEmpty()) {
            return
        }
        if (allowedSenders.isNotEmpty() && pkg !in allowedSenders) {
            return
        }

        val extras = sbn.notification?.extras ?: return
        val title = extras.getCharSequence("android.title")?.toString() ?: ""
        val body = extractNotificationText(extras, title)
        if (body.isBlank()) {
            return
        }

        // Allow/block words are applied in Flutter so every watched
        // notification can stay in history (catch, block, or dismiss later).
        Log.d(TAG, "Captured notification from $pkg")

        val db = NotificationDbHelper.getInstance(this).writableDatabase
        val values = ContentValues().apply {
            put("sender_package", pkg)
            put("sender_title", title)
            put("body", body)
            put("posted_at", sbn.postTime)
            put("captured_at", System.currentTimeMillis())
            put("is_flushed", 0)
        }
        val rowId = db.insert("captured_notifications", null, values)

        val wantsLocation = prefs.getBoolean(KEY_LOCATION_ENABLED, true)
        if (!wantsLocation || rowId < 0) {
            NotificationBridge.onNewNotification(this)
            return
        }

        // The row is already durable. Attach the location afterwards and only
        // then wake Flutter so the draft usually carries it, without holding
        // up the capture worker for the next notification.
        val postTime = sbn.postTime
        locationExecutor.execute {
            try {
                val location = locationForNotification(postTime)
                if (location != null) {
                    val update = ContentValues().apply {
                        put("latitude", location.latitude)
                        put("longitude", location.longitude)
                        if (location.address != null) put("location_address", location.address)
                    }
                    NotificationDbHelper.getInstance(this).writableDatabase.update(
                        "captured_notifications",
                        update,
                        "id = ? AND is_flushed = 0",
                        arrayOf(rowId.toString()),
                    )
                }
            } catch (error: Exception) {
                Log.w(TAG, "Unable to attach location", error)
            } finally {
                NotificationBridge.onNewNotification(this)
            }
        }
    }

    private fun locationForNotification(postedAt: Long): LocationSnapshot? {
        val now = System.currentTimeMillis()
        val transactionAge = now - postedAt
        if (transactionAge < 0 || transactionAge > MAX_TRANSACTION_AGE_MS) return null

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M &&
            checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION) !=
                PackageManager.PERMISSION_GRANTED &&
            checkSelfPermission(Manifest.permission.ACCESS_COARSE_LOCATION) !=
                PackageManager.PERMISSION_GRANTED
        ) {
            return null
        }

        val locationManager = getSystemService(Context.LOCATION_SERVICE) as? LocationManager
            ?: return null
        val providers = listOf(
            LocationManager.GPS_PROVIDER,
            LocationManager.NETWORK_PROVIDER,
        ).filter { provider ->
            try {
                locationManager.isProviderEnabled(provider)
            } catch (_: SecurityException) {
                false
            } catch (_: RuntimeException) {
                false
            }
        }

        val current = providers.mapNotNull { provider ->
            currentLocation(locationManager, provider)
        }.maxByOrNull { it.time }
        val cached = providers.mapNotNull { provider ->
            try {
                locationManager.getLastKnownLocation(provider)
            } catch (_: SecurityException) {
                null
            } catch (_: RuntimeException) {
                null
            }
        }.maxByOrNull { it.time }
        val location = current ?: cached ?: return null
        val locationAge = now - location.time
        if (locationAge < 0 || locationAge > MAX_LOCATION_AGE_MS) return null

        return LocationSnapshot(
            latitude = location.latitude,
            longitude = location.longitude,
            address = reverseGeocode(location),
        )
    }

    private fun currentLocation(
        locationManager: LocationManager,
        provider: String,
    ): Location? {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) return null

        val result = AtomicReference<Location?>(null)
        val completed = CountDownLatch(1)
        val cancellation = android.os.CancellationSignal()
        try {
            locationManager.getCurrentLocation(
                provider,
                cancellation,
                mainExecutor,
            ) { location ->
                result.set(location)
                completed.countDown()
            }
            if (!completed.await(LOCATION_WAIT_MS, TimeUnit.MILLISECONDS)) {
                cancellation.cancel()
            }
            return result.get()
        } catch (_: SecurityException) {
            return null
        } catch (_: InterruptedException) {
            Thread.currentThread().interrupt()
            return null
        } catch (_: RuntimeException) {
            return null
        }
    }

    @Suppress("DEPRECATION")
    private fun reverseGeocode(location: Location): String? {
        if (!Geocoder.isPresent()) return null
        return try {
            Geocoder(this, Locale.getDefault())
                .getFromLocation(location.latitude, location.longitude, 1)
                ?.firstOrNull()
                ?.getAddressLine(0)
                ?.trim()
                ?.takeIf { it.isNotEmpty() }
        } catch (_: RuntimeException) {
            null
        }
    }

    override fun onNotificationRemoved(sbn: StatusBarNotification?) {
        // No-op: we don't care when notifications are dismissed.
    }

    override fun onDestroy() {
        captureExecutor.shutdownNow()
        locationExecutor.shutdownNow()
        super.onDestroy()
    }
}

/**
 * Returns the useful textual content from the notification styles used by
 * banking and messaging apps.
 *
 * Android notifications can expose the visible message through different
 * extras: ordinary text, expanded big text, inbox lines, or messaging-style
 * message bundles. Keep all distinct pieces because a bank notification may
 * put the amount on one line and the merchant/date on another.
 */
@Suppress("DEPRECATION")
internal fun extractNotificationText(extras: Bundle, title: String = ""): String {
    val lines = extras.getCharSequenceArray("android.textLines")
        ?.map(CharSequence::toString)
        .orEmpty()
    val messages = try {
        extras.getParcelableArrayList<Bundle>("android.messages")
            ?.map { message ->
                NotificationMessageText(
                    text = message.getCharSequence("text")?.toString(),
                    sender = message.getCharSequence("sender")?.toString(),
                )
            }
            .orEmpty()
    } catch (_: RuntimeException) {
        // A third-party notification can contain an unexpected parcelable.
        // The ordinary text extras are still useful in that case.
        emptyList()
    }

    return composeNotificationText(
        title = title,
        bigText = extras.getCharSequence("android.bigText")?.toString(),
        text = extras.getCharSequence("android.text")?.toString(),
        textLines = lines,
        messages = messages,
        subText = extras.getCharSequence("android.subText")?.toString(),
        infoText = extras.getCharSequence("android.infoText")?.toString(),
    )
}

internal data class NotificationMessageText(
    val text: String?,
    val sender: String?,
)

/**
 * Pure text composition used by [extractNotificationText]. Keeping this
 * separate makes the notification-style behavior testable without Android's
 * local-JVM Bundle stubs.
 */
internal fun composeNotificationText(
    title: String = "",
    bigText: String? = null,
    text: String? = null,
    textLines: Iterable<String> = emptyList(),
    messages: Iterable<NotificationMessageText> = emptyList(),
    subText: String? = null,
    infoText: String? = null,
): String {
    val parts = mutableListOf<String>()

    fun add(value: String?) {
        val trimmed = value?.trim().orEmpty()
        if (trimmed.isNotEmpty() && trimmed !in parts) parts += trimmed
    }

    add(bigText)
    add(text)
    textLines.forEach(::add)
    messages.forEach { message ->
        add(message.text)
        add(message.sender)
    }
    add(subText)
    add(infoText)

    val trimmedTitle = title.trim()
    if (trimmedTitle.isNotEmpty() && trimmedTitle !in parts) {
        parts.add(0, trimmedTitle)
    }
    return parts.joinToString("\n")
}

private data class LocationSnapshot(
    val latitude: Double,
    val longitude: Double,
    val address: String?,
)

/**
 * Lightweight SQLite database for queuing captured notifications.
 * Read by [NotificationBridge] when Flutter requests pending items.
 */
class NotificationDbHelper private constructor(context: Context) :
    SQLiteOpenHelper(context, DB_NAME, null, DB_VERSION) {

    companion object {
        private const val DB_NAME = "scanner_notifications.db"
        private const val DB_VERSION = 2

        /** Flushed rows older than this are deleted; Flutter keeps its own log. */
        const val FLUSHED_RETENTION_MS = 7L * 24 * 60 * 60 * 1000

        @Volatile
        private var instance: NotificationDbHelper? = null

        fun getInstance(context: Context): NotificationDbHelper {
            return instance ?: synchronized(this) {
                instance ?: NotificationDbHelper(context.applicationContext).also {
                    instance = it
                }
            }
        }

        /** Rows captured before this instant may be pruned once flushed. */
        fun retentionCutoff(now: Long = System.currentTimeMillis()): Long =
            now - FLUSHED_RETENTION_MS

        /** Deletes flushed rows past retention. Returns the number removed. */
        fun pruneFlushed(db: SQLiteDatabase, now: Long = System.currentTimeMillis()): Int {
            return db.delete(
                "captured_notifications",
                "is_flushed = 1 AND captured_at < ?",
                arrayOf(retentionCutoff(now).toString()),
            )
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
                latitude REAL,
                longitude REAL,
                location_address TEXT,
                is_flushed INTEGER NOT NULL DEFAULT 0
            )
            """.trimIndent()
        )
    }

    override fun onUpgrade(db: SQLiteDatabase, oldVersion: Int, newVersion: Int) {
        if (oldVersion < 2) {
            db.execSQL("ALTER TABLE captured_notifications ADD COLUMN latitude REAL")
            db.execSQL("ALTER TABLE captured_notifications ADD COLUMN longitude REAL")
            db.execSQL(
                "ALTER TABLE captured_notifications ADD COLUMN location_address TEXT"
            )
        }
    }
}
