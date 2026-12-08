package com.azurpilot.ghio.core.manage

import kotlin.test.*

/** 验证热更/整包分流判断与镜像 URL 解析。 / Verifies commit-only vs full runtime detection and mirror URL resolution. */
class RuntimeUpdateCheckTest {
    @Test fun `runtime rebuild and archive hash changes require a full update`() {
        val old = "aaaa1111bbbb-0123456789-" + "a".repeat(16)
        assertTrue(RuntimeUpdateCheck(checked = true, installedVersion = old,
            latestVersion = "aaaa1111bbbb-9999999999-" + "b".repeat(16)).available)
        val archiveChanged = RuntimeUpdateCheck(checked = true, installedVersion = old,
            latestVersion = "aaaa1111bbbb-0123456789-" + "b".repeat(16))
        assertTrue(archiveChanged.available)
        assertFalse(archiveChanged.commitOnly)
        assertFalse(archiveChanged.copy(latestVersion = old).available)
        assertEquals("cccccccccccc-0123456789-" + "a".repeat(16),
            runtimeVersionWithSource(old, "aaaa1111bbbb-0123456789", "c".repeat(40)))
    }
    @Test fun `commitOnly prefers hot update when build inputs match`() {
        val current = runtimeVersionWithSource("aaaa1111bbbb-0123456789", "aaaa1111bbbb-0123456789", "c".repeat(40))
        assertEquals("cccccccccccc-0123456789", current)
        val check = RuntimeUpdateCheck(
            checking = false, checked = true,
            latestVersion = "dddd2222eeee-0123456789",
            installedVersion = current,
            deployedVersion = "aaaa1111bbbb-0123456789",
        )
        assertTrue(check.available)
        assertTrue(check.commitOnly)

        val imageChanged = check.copy(latestVersion = "dddd2222eeee-9999999999")
        assertTrue(imageChanged.available)
        assertFalse(imageChanged.commitOnly)
    }

    @Test fun `release urls resolve cnb, direct, built-in mirrors, and custom mirror`() {
        val githubUrl = "${ReleaseUrls.BASE}arm64.tar.xz"
        assertEquals("${ReleaseUrls.CNB_BASE}arm64.tar.xz", ReleaseUrls.selected(githubUrl, ReleaseUrls.CNB))
        assertEquals(githubUrl, ReleaseUrls.selected(githubUrl, ReleaseUrls.mirrorPrefix(ReleaseUrls.DIRECT, "")))
        val mirror = ReleaseUrls.MIRRORS.first()
        assertEquals("${mirror}$githubUrl", ReleaseUrls.selected(githubUrl, ReleaseUrls.mirrorPrefix(mirror, "")))
        val custom = ReleaseUrls.mirrorPrefix(ReleaseUrls.CUSTOM, "https://proxy.example.com")
        assertEquals("https://proxy.example.com/$githubUrl", ReleaseUrls.selected(githubUrl, custom))
        assertEquals("", ReleaseUrls.normalizeCustom("ftp://invalid"))
    }
}
