package com.azurpilot.ghio.core.manage

import java.io.File
import java.nio.file.Files
import kotlin.test.*

class DeployFilesTest {
    @Test fun lanAndCloudflareAreIndependentAndReuseOnePassword() {
        val lines = mutableListOf("Deploy:", "  Webui:", "    Password: null",
            "  RemoteAccess:", "    EnableRemoteAccess: false")
        DeployFiles.configureAccess(lines, false)
        assertTrue("    WebuiHost: 127.0.0.1" in lines)
        assertTrue("    Password: null" in lines)
        DeployFiles.configureAccess(lines, true)
        assertTrue("    WebuiHost: 0.0.0.0" in lines)
        assertTrue("    EnableRemoteAccess: false" in lines)
        val secret = lines.single { it.trimStart().startsWith("Password:") }
        assertTrue(secret.substringAfter(": ").matches(Regex("[a-f0-9]{32}")))
        DeployFiles.setOption(lines, "RemoteAccess", "EnableRemoteAccess", "true")
        DeployFiles.configureAccess(lines, false)
        assertTrue("    WebuiHost: 127.0.0.1" in lines)
        assertTrue("    EnableRemoteAccess: true" in lines)
        assertTrue(secret in lines)
    }

    @Test fun partialConfigStillBindsLoopbackAndKeepsRun() {
        val lines = mutableListOf("Deploy:", "  Webui:", "    Run: ap")
        repeat(2) {
            DeployFiles.setOption(lines, "Webui", "WebuiHost", "127.0.0.1")
            DeployFiles.setOption(lines, "RemoteAccess", "RemoteAccessMode", "cloudflare")
        }
        assertEquals(listOf("Deploy:", "  RemoteAccess:", "    RemoteAccessMode: cloudflare",
            "  Webui:", "    WebuiHost: 127.0.0.1", "    Run: ap"), lines)
    }

    @Test fun readsPortForHostConnections() {
        assertEquals(25548, DeployFiles.webuiPort(""))
        assertEquals(25600, DeployFiles.webuiPort("  WebuiPort: 25600\n"))
        assertFails { DeployFiles.webuiPort("WebuiPort: 65536") }
    }

    @Test fun restoresEmptyWritesAndKeepsUserSettings() {
        val root = Files.createTempDirectory("deploy").toFile()
        try {
            val seed = File(root, "seed.yaml")
            seed.writeText("Deploy:\n  Webui:\n    WebuiHost: 127.0.0.1\n    WebuiPort: 25548\n    Password: null\n    Run: null\n  RemoteAccess:\n    EnableRemoteAccess: false\n    RemoteAccessMode: cloudflare\n")
            assertEquals(seed.readText(), DeployFiles.initialText("", seed))
            assertEquals(seed.readText(), DeployFiles.initialText("    Branch: master\n    Repository: repo\n", seed))
            val saved = seed.readText().replace("Run: null", "Run: ap").replace("false", "true")
            assertEquals(saved, DeployFiles.initialText(saved, seed))
            val template = File(root, "opt/azurpilot/config/${DeployFiles.TEMPLATE}")
            template.parentFile.mkdirs()
            template.writeText("")
            assertEquals(seed, DeployFiles.template(root, seed))
            template.writeText(seed.readText())
            assertEquals(template, DeployFiles.template(root, seed))
        } finally {
            root.deleteRecursively()
        }
    }
}
