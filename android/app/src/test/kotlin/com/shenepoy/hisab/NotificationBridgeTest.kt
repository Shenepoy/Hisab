package com.shenepoy.hisab

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * Pure-JVM coverage for the native capture filters and queue retention math.
 * SQLite-backed behaviour (getPending/markFlushed/prune) needs an instrumented
 * run; the cutoff and filtering logic they rely on is verified here.
 */
class NotificationBridgeTest {

    @Test
    fun blockWordsRoundTripThroughPrefsEncoding() {
        val encoded = TransactionNotificationListener.encodeBlockWords(
            mapOf(
                "com.bank" to listOf("Promo", " OTP "),
                "com.wallet" to listOf("cashback"),
                "" to listOf("ignored"),
                "com.empty" to listOf("  "),
            )
        )
        val parsed = TransactionNotificationListener.parseBlockWords(encoded)

        assertEquals(setOf("com.bank", "com.wallet"), parsed.keys)
        assertEquals(listOf("promo", "otp"), parsed["com.bank"])
        assertEquals(listOf("cashback"), parsed["com.wallet"])
    }

    @Test
    fun malformedBlockWordLinesAreSkipped() {
        val sep = TransactionNotificationListener.BLOCK_WORD_FIELD_SEPARATOR
        val raw = "no-separator\n${sep}word-without-package\ncom.bank$sep\ncom.bank${sep}ok\n"
        val parsed = TransactionNotificationListener.parseBlockWords(raw)

        assertEquals(mapOf("com.bank" to listOf("ok")), parsed)
        assertTrue(TransactionNotificationListener.parseBlockWords(null).isEmpty())
        assertTrue(TransactionNotificationListener.parseBlockWords("   ").isEmpty())
    }

    @Test
    fun blockWordsMatchCaseInsensitivelyPerPackage() {
        val words = mapOf("com.bank" to listOf("promo", "رمز التحقق"))

        assertTrue(
            TransactionNotificationListener.isBlockedByWords(
                words, "com.bank", "Bank\nPROMO: 50% off today"
            )
        )
        assertTrue(
            TransactionNotificationListener.isBlockedByWords(
                words, "com.bank", "رمز التحقق الخاص بك 1234"
            )
        )
        assertFalse(
            TransactionNotificationListener.isBlockedByWords(
                words, "com.bank", "Purchase of 20.00 SAR"
            )
        )
        assertFalse(
            TransactionNotificationListener.isBlockedByWords(
                words, "com.other", "PROMO"
            )
        )
    }

    @Test
    fun allowWordsMatchNormalizedSenderTitles() {
        val words = mapOf("com.google.android.apps.messaging" to listOf("Al Rajhi", "SNB"))

        assertTrue(
            TransactionNotificationListener.isAllowedByWords(
                words,
                "com.google.android.apps.messaging",
                "AlRajhiBank",
            )
        )
        assertTrue(
            TransactionNotificationListener.isAllowedByWords(
                words,
                "com.google.android.apps.messaging",
                "",
                "SNB\nPurchase of 20 SAR",
            )
        )
        assertFalse(
            TransactionNotificationListener.isAllowedByWords(
                words,
                "com.google.android.apps.messaging",
                "Mom",
                "Paid 20 SAR at Al Rajhi",
            )
        )
        assertTrue(
            TransactionNotificationListener.isAllowedByWords(
                emptyMap(),
                "com.google.android.apps.messaging",
                "Mom",
            )
        )
    }

    @Test
    fun retentionCutoffIsSevenDaysBeforeNow() {
        val now = 1_700_000_000_000L
        assertEquals(
            now - NotificationDbHelper.FLUSHED_RETENTION_MS,
            NotificationDbHelper.retentionCutoff(now),
        )
        assertEquals(7L * 24 * 60 * 60 * 1000, NotificationDbHelper.FLUSHED_RETENTION_MS)
    }
}
