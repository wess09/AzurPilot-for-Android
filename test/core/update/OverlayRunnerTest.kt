package com.azurpilot.ghio.core.manage

import kotlinx.serialization.json.*
import org.junit.Assert.assertEquals
import org.junit.Test

class OverlayRunnerTest {
    private fun checkToggle(target: String, status: String, command: String) {
        val state = buildJsonObject {
            put("target", target)
            put("instance", "Alas")
            putJsonObject("topics") {
                putJsonObject("overview") { put("status", status) }
            }
        }
        val (actual, args) = HostSnapshotReader.runnerToggle(state)
        assertEquals(command, actual)
        assertEquals(target, args.getValue("target").jsonPrimitive.content)
        assertEquals("Alas", args.getValue("instance").jsonPrimitive.content)
    }

    @Test fun startsLocal() = checkToggle("local", "stopped", "startRunner")
    @Test fun stopsLocal() = checkToggle("local", "running", "stopRunner")
    @Test fun startsRemote() = checkToggle("remote-2", "idle", "startRunner")
    @Test fun stopsRemote() = checkToggle("remote-2", "running", "stopRunner")
}
