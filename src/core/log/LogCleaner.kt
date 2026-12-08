package com.azurpilot.ghio.core.log

import java.io.File
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.format.DateTimeFormatter

/**
 * 7 天日志保留期的共享日期与错误现场解析规则，被清理器与导出收集器共同使用。
 *
 * Shared 7-day retention date and error-scene parsing policy used by both [LogCleaner] and
 * [LogExportCollector].
 */
internal object LogRetentionPolicy {
    const val KEEP_DAYS = 7L
    const val MS_PER_DAY = 24L * 60L * 60L * 1000L
    const val EXPORT_DIR_NAME = "exports"
    private const val DATE_PREFIX_LENGTH = 10

    fun isExpiredByDateOrMtime(file: File, cutoffMillis: Long, cutoffDay: LocalDate): Boolean {
        val date = latestDateOf(file.name)
        return if (date != null) date.isBefore(cutoffDay) else file.lastModified() < cutoffMillis
    }

    fun isWithinWindow(file: File, baseRoot: File, cutoffMillis: Long, cutoffDay: LocalDate): Boolean {
        val timestamp = errorSceneTimestampOf(file.relativeTo(baseRoot))
        if (timestamp != null) return timestamp >= cutoffMillis
        val date = latestDateOf(file.name) ?: return true
        return !date.isBefore(cutoffDay)
    }

    fun errorSceneTimestampOf(relativeFile: File): Long? {
        val dirs = relativeFile.parentFile?.invariantSeparatorsPath?.split('/') ?: return null
        if (dirs.firstOrNull() != "error") return null
        val sceneIndex = if (dirs.getOrNull(2) == "bak") 3 else 2
        return dirs.getOrNull(sceneIndex)?.toLongOrNull() ?: dirs.getOrNull(1)?.toLongOrNull()
    }

    fun latestDateOf(name: String): LocalDate? {
        val start = datePrefixOf(name) ?: return null
        if (name.getOrNull(DATE_PREFIX_LENGTH) == '~') {
            val end = datePrefixOf(name.substring(DATE_PREFIX_LENGTH + 1)) ?: return null
            return maxOf(start, end)
        }
        return start
    }

    private fun datePrefixOf(name: String): LocalDate? = runCatching {
        if (name.length < DATE_PREFIX_LENGTH) null
        else LocalDate.parse(name.substring(0, DATE_PREFIX_LENGTH), DateTimeFormatter.ISO_LOCAL_DATE)
    }.getOrNull()

    fun cutoffDay(nowMillis: Long): LocalDate =
        Instant.ofEpochMilli(nowMillis).atZone(ZoneId.systemDefault()).toLocalDate().minusDays(KEEP_DAYS)
}

/**
 * 清理超过 7 天的宿主机日志与 AzurPilot 过期日志，保留正在写入的活跃文件与崩溃目录。
 *
 * Prunes host and AzurPilot logs older than 7 days while sparing active logs and crash reports.
 */
object LogCleaner {
    fun clean(roots: List<File>, activeLogFile: File? = null, nowMillis: Long = System.currentTimeMillis()): Int {
        val cutoffMillis = nowMillis - LogRetentionPolicy.KEEP_DAYS * LogRetentionPolicy.MS_PER_DAY
        val cutoffDay = LogRetentionPolicy.cutoffDay(nowMillis)
        var removed = 0
        for (root in roots) {
            if (!root.isDirectory) continue
            root.walkBottomUp().forEach { entry ->
                if (!entry.isFile) return@forEach
                val path = entry.invariantSeparatorsPath
                if (activeLogFile != null && entry.absolutePath == activeLogFile.absolutePath) return@forEach
                if (path.contains("/crash/") || path.contains("/${LogRetentionPolicy.EXPORT_DIR_NAME}/")) return@forEach
                val expired = runCatching {
                    val sceneTs = LogRetentionPolicy.errorSceneTimestampOf(entry.relativeTo(root))
                    if (sceneTs != null) sceneTs < cutoffMillis
                    else LogRetentionPolicy.isExpiredByDateOrMtime(entry, cutoffMillis, cutoffDay)
                }.getOrDefault(false)
                if (expired && entry.delete()) removed++
            }
        }
        return removed
    }
}

/**
 * 筛选可导出的宿主机日志与近 7 天 AzurPilot 日志。
 *
 * Collects launcher logs and 7-day-windowed AzurPilot logs for zip export.
 */
object LogExportCollector {
    private val ROLLING_MARKERS = listOf("/debug/", "/error/", "/process-exits/")

    fun collectLauncher(roots: List<File>, nowMillis: Long = System.currentTimeMillis()): List<File> {
        val rollingCutoff = nowMillis - LogRetentionPolicy.KEEP_DAYS * LogRetentionPolicy.MS_PER_DAY
        return roots.asSequence()
            .filter { it.isDirectory }
            .flatMap { it.walkTopDown() }
            .filter { it.isFile }
            .filter { file ->
                val path = file.invariantSeparatorsPath
                if (path.contains("/${LogRetentionPolicy.EXPORT_DIR_NAME}/")) return@filter false
                ROLLING_MARKERS.none { path.contains(it) } || file.lastModified() >= rollingCutoff
            }
            .toList()
    }

    fun collectAzurPilot(logDir: File, nowMillis: Long = System.currentTimeMillis()): List<File> {
        if (!logDir.isDirectory) return emptyList()
        val cutoffMillis = nowMillis - LogRetentionPolicy.KEEP_DAYS * LogRetentionPolicy.MS_PER_DAY
        val cutoffDay = LogRetentionPolicy.cutoffDay(nowMillis)
        val exportDir = File(logDir, LogRetentionPolicy.EXPORT_DIR_NAME)
        return logDir.walkTopDown()
            .onEnter { it != exportDir }
            .filter { it.isFile }
            .filter { LogRetentionPolicy.isWithinWindow(it, logDir, cutoffMillis, cutoffDay) }
            .toList()
    }
}
