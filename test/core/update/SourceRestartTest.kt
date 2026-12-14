package com.azurpilot.ghio.core.manage

import org.junit.Assert.*
import org.junit.Test

class SourceRestartTest {
    private val direct = HostConfiguration(oobeCompleted = true)
    private val cdn = direct.copy(mirrorId = ReleaseUrls.CDN)
    private val mirror = cdn.copy(mirrorChyanEnabled = true, mirrorChyanCdk = "one")

    @Test fun switchingSourcesRestartsInBothDirections() {
        for ((from, to) in listOf(direct to cdn, cdn to mirror, mirror to direct)) {
            assertTrue(from.needsSourceRestart(to))
            assertTrue(to.needsSourceRestart(from))
        }
    }

    @Test fun restartOnlyForActiveCredentials() {
        assertTrue(mirror.needsSourceRestart(mirror.copy(mirrorChyanCdk = "two")))
        assertFalse(cdn.needsSourceRestart(cdn.copy(mirrorChyanCdk = "two")))
        assertFalse(mirror.needsSourceRestart(mirror.copy(mirrorChyanCdk = " one ")))
    }

    @Test fun noRestartOnSetupSameSourceOrPreferences() {
        assertFalse(HostConfiguration().needsSourceRestart(cdn.copy(oobeCompleted = false)))
        assertFalse(cdn.needsSourceRestart(cdn.copy()))
        assertFalse(cdn.needsSourceRestart(cdn.copy(autoUpdateEnabled = false,
            autoHotUpdateEnabled = false, updateNotifyEnabled = false)))
    }
}
