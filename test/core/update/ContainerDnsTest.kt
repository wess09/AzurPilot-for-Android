package com.azurpilot.ghio.core.runtime

import org.junit.Assert.*
import org.junit.Test
import org.junit.Rule
import org.junit.rules.TemporaryFolder

class ContainerDnsTest {
    @get:Rule val root = TemporaryFolder()

    @Test fun staticHostsSurviveUrlParsingAndMissingManifest() {
        val dns = ContainerDns()
        val hosts = dns.criticalHosts(root.root, "")
        assertTrue(hosts.containsAll(listOf("ntp.ntsc.ac.cn", "ntp.aliyun.com", "remote.azurpilot.com", "api.azurpilot.com",
            "mirrorchyan.com", "github.com", "gitcode.com", "cnb.cool")))
        val dir = root.newFolder("opt", "azurpilot")
        dir.resolve("BUILD_MANIFEST").writeText(
            """{"azurpilot_repo":"https://github.com/example","azurpilot_update_repo":"https://source.example/git"}"""
        )
        val configured = dns.criticalHosts(root.root, "https://mirror.example/path/")
        assertTrue(configured.containsAll(hosts + listOf("source.example", "mirror.example")))
        assertEquals(configured.distinct(), configured)
    }
}
