package com.shenepoy.hisab

import org.junit.Assert.assertTrue
import org.junit.Test

class NotificationContentExtractorTest {

    @Test
    fun extractsInboxLinesWhenOrdinaryTextIsEmpty() {
        val body = composeNotificationText(
            title = "Bank",
            textLines = listOf("شراء نقاط البيع", "المبلغ 100 MYR (94.83 SAR)"),
        )

        assertTrue(body.contains("100 MYR (94.83 SAR)"))
        assertTrue(body.contains("شراء نقاط البيع"))
    }

    @Test
    fun extractsMessagingStyleMessages() {
        val body = composeNotificationText(
            messages = listOf(
                NotificationMessageText(
                    text = "Purchase 12.34 SAR at Merchant",
                    sender = "Bank",
                ),
            ),
        )

        assertTrue(body.contains("Purchase 12.34 SAR at Merchant"))
        assertTrue(body.contains("Bank"))
    }
}
