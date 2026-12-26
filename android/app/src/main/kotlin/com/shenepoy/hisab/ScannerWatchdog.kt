package com.shenepoy.hisab

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.service.notification.NotificationListenerService
import android.util.Log

/**
 * Brings the transaction scanner back after Android stops it.
 *
 * Android restarts a stopped listener by itself, but waits longer each time it
 * is stopped, which can reach half an hour, while access still shows as
 * granted. Starting this process ends that wait: Android reconnects the
 * listener as soon as the app is running. A light repeating alarm does that. It
 * runs in battery saver too, and never wakes a sleeping device: an incoming
 * notification wakes it, and the overdue check runs then.
 */
class ScannerWatchdog : BroadcastReceiver() {

    override fun onReceive(context: Context, intent: Intent) {
        val app = context.applicationContext
        if (!isWanted(app)) {
            cancel(app)
            return
        }
        schedule(app)
        val pending = goAsync()
        Handler(Looper.getMainLooper()).postDelayed({
            try {
                reconnect(app)
            } finally {
                pending.finish()
            }
        }, SETTLE_MS)
    }

    companion object {
        private const val TAG = "ScannerWatchdog"
        private const val INTERVAL_MS = 10 * 60 * 1000L

        /** Time for Android to reconnect the listener by itself. */
        private const val SETTLE_MS = 3 * 1000L

        /** Covers the gap between saves of the last-seen time. */
        private const val OVERLAP_MS = 15 * 1000L
        private const val MAX_LOOKBACK_MS = 24 * 60 * 60 * 1000L

        /**
         * Where to resume after the listener was away. Null when it has never
         * run, so turning the scanner on does not import older notifications.
         */
        internal fun recoveryStart(lastSeen: Long, enabledSince: Long, now: Long): Long? {
            if (lastSeen <= 0) return null
            return maxOf(
                minOf(lastSeen, now) - OVERLAP_MS,
                enabledSince,
                now - MAX_LOOKBACK_MS,
            )
        }

        /** Starts or stops the checks to match the scanner's settings. */
        fun sync(context: Context) {
            val app = context.applicationContext
            if (!isWanted(app)) {
                cancel(app)
                return
            }
            schedule(app)
            Handler(Looper.getMainLooper()).postDelayed({ reconnect(app) }, SETTLE_MS)
        }

        private fun isWanted(context: Context) =
            TransactionNotificationListener.isCapturing(context) &&
                NotificationBridge.isNotificationListenerEnabled(context)

        private fun reconnect(context: Context) {
            if (TransactionNotificationListener.connected || !isWanted(context)) return
            val listener = ComponentName(context, TransactionNotificationListener::class.java)
            try {
                // Android ignores a rebind request unless the listener was
                // unbound on request first.
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
                    NotificationListenerService.requestUnbind(listener)
                }
                NotificationListenerService.requestRebind(listener)
            } catch (error: RuntimeException) {
                Log.w(TAG, "Unable to reconnect the scanner", error)
            }
        }

        /** Sets the next check, replacing the one already set. */
        fun schedule(context: Context) {
            // Inexact, so it needs no permission. Runs in Doze and battery saver.
            context.getSystemService(AlarmManager::class.java)?.setAndAllowWhileIdle(
                AlarmManager.ELAPSED_REALTIME,
                SystemClock.elapsedRealtime() + INTERVAL_MS,
                alarm(context),
            )
        }

        private fun cancel(context: Context) {
            context.getSystemService(AlarmManager::class.java)?.cancel(alarm(context))
        }

        private fun alarm(context: Context): PendingIntent = PendingIntent.getBroadcast(
            context,
            0,
            Intent(context, ScannerWatchdog::class.java),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }
}
