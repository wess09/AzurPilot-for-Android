package com.azurpilot.ghio.core.log

import java.io.File
import java.nio.file.Files
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import org.junit.Assert.*
import org.junit.Test

class LogRetentionAndTailTest {
    @Test
    fun prunesExpiredLogsWhilePreservingActiveCrashAndExports() {
        val root = Files.createTempDirectory("log-clean-test").toFile()
        try {
            val nowMs = 1_800_000_000_000L
            val dayFmt = DateTimeFormatter.ISO_LOCAL_DATE.withZone(ZoneId.systemDefault())
            val oldDate = dayFmt.format(Instant.ofEpochMilli(nowMs - 10 * LogRetentionPolicy.MS_PER_DAY))
            val recentDate = dayFmt.format(Instant.ofEpochMilli(nowMs - 2 * LogRetentionPolicy.MS_PER_DAY))

            val expiredDated = File(root, "${oldDate}_ap.txt").apply { writeText("old") }
            val recentDated = File(root, "${recentDate}_ap.txt").apply { writeText("new") }
            val expiredScene = File(root, "error/main/${nowMs - 9 * LogRetentionPolicy.MS_PER_DAY}/screen.png").apply {
                parentFile.mkdirs()
                writeText("img")
            }
            val recentScene = File(root, "error/main/${nowMs - 1 * LogRetentionPolicy.MS_PER_DAY}/screen.png").apply {
                parentFile.mkdirs()
                writeText("img")
            }
            val crashFile = File(root, "crash/crash_1.txt").apply {
                parentFile.mkdirs()
                writeText("stack")
                setLastModified(nowMs - 30 * LogRetentionPolicy.MS_PER_DAY)
            }
            val activeLog = File(root, "app.log").apply {
                writeText("active")
                setLastModified(nowMs - 30 * LogRetentionPolicy.MS_PER_DAY)
            }
            val exportZip = File(root, "exports/old.zip").apply {
                parentFile.mkdirs()
                writeText("zip")
                setLastModified(nowMs - 30 * LogRetentionPolicy.MS_PER_DAY)
            }

            val exported = LogExportCollector.collectAzurPilot(root, nowMs).map { it.name }.toSet()
            assertFalse("${oldDate}_ap.txt" in exported)
            assertTrue("${recentDate}_ap.txt" in exported)

            val removed = LogCleaner.clean(listOf(root), activeLogFile = activeLog, nowMillis = nowMs)
            assertEquals(2, removed)
            assertFalse(expiredDated.exists())
            assertFalse(expiredScene.exists())
            assertTrue(recentDated.exists())
            assertTrue(recentScene.exists())
            assertTrue(crashFile.exists())
            assertTrue(activeLog.exists())
            assertTrue(exportZip.exists())
        } finally {
            root.deleteRecursively()
        }
    }

    @Test
    fun tailReaderPagesLargeFileInCleanNewlineChunks() {
        val file = Files.createTempFile("tail-test", ".log").toFile()
        try {
            val payload = buildString {
                repeat(12000) { idx -> append("line-").append(idx).append("-0123456789abcdefghijklmnopqrstuvwxyz\n") }
            }
            file.writeText(payload)
            val tail = LogTailReader.readTail(file)
            assertTrue(tail.hasMore)
            assertTrue(tail.text.endsWith("line-11999-0123456789abcdefghijklmnopqrstuvwxyz\n"))
            val prev = LogTailReader.readChunk(file, tail.fromOffset)
            assertFalse(prev.hasMore)
            assertTrue(prev.text.startsWith("line-0-"))
        } finally {
            file.delete()
        }
    }
}
