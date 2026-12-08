package com.azurpilot.ghio.core.manage

import java.io.ByteArrayInputStream
import java.io.ByteArrayOutputStream
import java.nio.file.Files
import kotlin.test.*
import kotlinx.coroutines.runBlocking
import org.apache.commons.compress.archivers.tar.TarArchiveEntry
import org.apache.commons.compress.archivers.tar.TarArchiveOutputStream
import org.apache.commons.compress.archivers.tar.TarConstants
import org.tukaani.xz.LZMA2Options
import org.tukaani.xz.XZOutputStream

/** 验证安装事务和真实 tar 路径约束。 / Verifies install transactions and actual tar path confinement. */
class RuntimeInstallerTest {
    private fun image(version: String, extra: List<Pair<TarArchiveEntry, ByteArray>> = emptyList()): ByteArray {
        val bytes = ByteArrayOutputStream()
        XZOutputStream(bytes, LZMA2Options(0)).use { compressed -> TarArchiveOutputStream(compressed).use { archive ->
            val files = listOf("opt/azurpilot/gui.py" to version, "opt/azurpilot/.venv/bin/python" to "python",
                "opt/azurpilot/.runtime-contract.json" to "{\"format\":1,\"inference\":\"kserve-v2\"}")
                .map { (name, value) -> TarArchiveEntry(name).apply { size = value.toByteArray().size.toLong() } to value.toByteArray() }
            for ((entry, content) in files + extra) {
                archive.putArchiveEntry(entry); archive.write(content); archive.closeArchiveEntry()
            }
        } }
        return bytes.toByteArray()
    }
    @Test fun `failed extraction preserves active image and data`(): Unit = runBlocking {
        val home = Files.createTempDirectory("runtime-install").toFile()
        try {
            val installer = RuntimeInstaller(home.resolve("runtime"))
            val user = home.resolve("azurpilot/config/user.json").apply { parentFile.mkdirs(); writeText("user") }
            installer.install("one") { ByteArrayInputStream(image("one")) }
            assertFails { installer.install("broken") { ByteArrayInputStream(byteArrayOf(1, 2, 3)) } }
            assertTrue(installer.installed)
            assertEquals("one", installer.current.resolve("opt/azurpilot/gui.py").readText())
            assertEquals("user", user.readText())
        } finally { home.deleteRecursively() }
    }
    @Test fun `health rollback restores previous version`(): Unit = runBlocking {
        val home = Files.createTempDirectory("runtime-rollback").toFile()
        try {
            val installer = RuntimeInstaller(home)
            installer.install("one") { ByteArrayInputStream(image("one")) }
            installer.install("two") { ByteArrayInputStream(image("two")) }
            installer.rollback()
            assertEquals("one", installer.current.resolve(".host-installation").readText())
            assertEquals("one", installer.current.resolve("opt/azurpilot/gui.py").readText())
        } finally { home.deleteRecursively() }
    }
    @Test fun `tar traversal cannot escape staging`(): Unit = runBlocking {
        val home = Files.createTempDirectory("runtime-traversal").toFile()
        try {
            val installer = RuntimeInstaller(home.resolve("runtime"))
            val entry = TarArchiveEntry("../../escaped").apply { size = 1 }
            assertFails { installer.install("bad") { ByteArrayInputStream(image("bad", listOf(entry to byteArrayOf(1)))) } }
            assertFalse(home.resolve("escaped").exists())
            assertFalse(installer.installed)
        } finally { home.deleteRecursively() }
    }
    @Test fun `symlink parent cannot redirect extraction`(): Unit = runBlocking {
        val home = Files.createTempDirectory("runtime-links").toFile()
        try {
            val installer = RuntimeInstaller(home.resolve("runtime"))
            val link = TarArchiveEntry("escape", TarConstants.LF_SYMLINK).apply { linkName = home.absolutePath }
            val entry = TarArchiveEntry("escape/escaped").apply { size = 1 }
            assertFails { installer.install("bad") { ByteArrayInputStream(image("bad", listOf(link to byteArrayOf(), entry to byteArrayOf(1)))) } }
            assertFalse(home.resolve("escaped").exists())
        } finally { home.deleteRecursively() }
    }
}
