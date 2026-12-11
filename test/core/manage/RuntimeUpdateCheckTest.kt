package com.azurpilot.ghio.core.manage

import org.junit.Assert.*
import org.junit.Test

/** 验证 avp2 版本解析与整包更新判断。 / Verifies avp2 parsing and full-update detection. */
class RuntimeUpdateCheckTest {
    private fun v(abi: String, seq: Int, commit: String = "a".repeat(12), image: String = "b".repeat(16)) =
        "avp2.$abi.$seq.$commit.$image"

    @Test fun `avp2 parses abi sequence commit and image`() {
        val parsed = RuntimeVersion.parse(v("x86_64", 12, "abcdef123456", "deadbeefcafe1234"))!!
        assertEquals("x86_64", parsed.abi)
        assertEquals(12L, parsed.seq)
        assertEquals("abcdef123456", parsed.commit)
        assertEquals("deadbeefcafe1234", parsed.image)
        assertNull(RuntimeVersion.parse("619dfb3740e9-0a1b2147c0")) // 老格式 / legacy marker
        assertNull(RuntimeVersion.parse("avp2.x86_64.12.short.z"))   // 段太短 / too short
    }

    @Test fun `lower sequence requires full update while equal and higher are up to date`() {
        val latest = v("x86_64", 12)
        assertTrue(RuntimeUpdateCheck(checked = true, installedVersion = v("x86_64", 11), latestVersion = latest).available)
        assertFalse(RuntimeUpdateCheck(checked = true, installedVersion = v("x86_64", 12), latestVersion = latest).available)
        assertFalse(RuntimeUpdateCheck(checked = true, installedVersion = v("x86_64", 13), latestVersion = latest).available)
    }

    @Test fun `only sequence and abi matter while commit and image changes are ignored`() {
        val installed = v("x86_64", 12, "a".repeat(12), "b".repeat(16))
        assertFalse(RuntimeUpdateCheck(checked = true, installedVersion = installed,
            latestVersion = v("x86_64", 12, "c".repeat(12), "d".repeat(16))).available)
        assertTrue(RuntimeUpdateCheck(checked = true, installedVersion = installed,
            latestVersion = v("arm64-v8a", 12)).available)
    }

    @Test fun `legacy or malformed installed marker triggers migration while malformed latest is ignored`() {
        assertTrue(RuntimeUpdateCheck(checked = true, installedVersion = "619dfb3740e9-0a1b2147c0",
            latestVersion = v("x86_64", 1)).available)
        assertFalse(RuntimeUpdateCheck(checked = true, installedVersion = v("x86_64", 12),
            latestVersion = "garbage").available)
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
