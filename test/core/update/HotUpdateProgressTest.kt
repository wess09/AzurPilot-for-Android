package com.azurpilot.ghio.core.manage

import kotlinx.serialization.json.*
import org.junit.Assert.*
import org.junit.Test

class HotUpdateProgressTest {
    private fun status(head: String?, busy: Boolean = false, target: String? = null, error: String = "") =
        buildJsonObject {
            put("localHead", JsonPrimitive(head))
            put("upstreamHead", JsonPrimitive(target))
            put("busy", busy)
            put("error", error)
        }

    @Test fun mirrorRestart() {
        val progress = HotUpdateProgress(status("old"))
        assertFalse(progress.completed(status("new", busy = true)))
        assertTrue(progress.completed(status("new")))
    }

    @Test fun gitUpdate() {
        assertTrue(HotUpdateProgress(status("old", target = "new")).completed(status("new")))
    }

    @Test fun failureAndNoChange() {
        val progress = HotUpdateProgress(status("old"))
        for (result in listOf(status("old"), status(null), status("new", error = "failed"))) {
            assertThrows(IllegalStateException::class.java) { progress.completed(result) }
        }
    }
}
