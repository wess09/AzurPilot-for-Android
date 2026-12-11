package com.azurpilot.ghio.core.log

import android.content.Context
import android.system.Os
import java.io.File
import java.io.IOException
import java.nio.file.FileVisitResult
import java.nio.file.Files
import java.nio.file.Path
import java.nio.file.SimpleFileVisitor
import java.nio.file.attribute.BasicFileAttributes
import kotlinx.serialization.json.*

/**
 * 统计 APK、运行环境、OCR 模型与各类缓存存储占用，并提供安全清理缓存入口。
 *
 * Measures storage across APK, runtime, OCR models, and caches, and safely clears transient
 * caches without touching AP instances or active runtime state.
 */
object AppStorageDiagnostics {
    fun measure(context: Context): JsonObject {
        val seen = mutableSetOf<Pair<Long, Long>>()
        val groups = mutableMapOf<String, Size>()
        var symlinks = 0L
        var failures = 0L
        val roots = linkedMapOf(
            "apk" to listOf(context.applicationInfo.sourceDir) + context.applicationInfo.splitSourceDirs.orEmpty(),
            "native_libraries" to listOf(context.applicationInfo.nativeLibraryDir),
            "files" to listOf(context.filesDir.absolutePath),
            "no_backup" to listOf(context.noBackupFilesDir.absolutePath),
            "cache" to listOf(context.cacheDir.absolutePath, context.codeCacheDir.absolutePath),
            "external_files" to listOfNotNull(context.getExternalFilesDir(null)?.absolutePath),
            "external_cache" to listOfNotNull(context.externalCacheDir?.absolutePath),
        )
        for ((scope, paths) in roots) for (path in paths) {
            val root = File(path).toPath()
            if (!Files.exists(root)) continue
            Files.walkFileTree(root, object : SimpleFileVisitor<Path>() {
                override fun visitFile(file: Path, attributes: BasicFileAttributes): FileVisitResult {
                    if (attributes.isSymbolicLink) symlinks++
                    if (!attributes.isRegularFile) return FileVisitResult.CONTINUE
                    val relative = root.relativize(file).toString().replace('\\', '/')
                    val group = classifyGroup(scope, relative)
                    try {
                        val stat = Os.lstat(file.toString())
                        if (seen.add(stat.st_dev to stat.st_ino)) {
                            groups.getOrPut(group, ::Size).add(stat.st_size, stat.st_blocks * 512)
                        }
                    } catch (_: Throwable) {
                        failures++
                    }
                    return FileVisitResult.CONTINUE
                }

                override fun visitFileFailed(file: Path, exc: IOException): FileVisitResult {
                    failures++
                    return FileVisitResult.CONTINUE
                }
            })
        }
        val totalLogical = groups.values.sumOf { it.logical }
        val totalAllocated = groups.values.sumOf { it.allocated }
        return buildJsonObject {
            put("total_logical_bytes", totalLogical)
            put("total_allocated_bytes", totalAllocated)
            put("symlinks", symlinks)
            put("failures", failures)
            put("groups", buildJsonObject {
                groups.toSortedMap().forEach { (key, size) ->
                    put(key, buildJsonObject {
                        put("logical_bytes", size.logical)
                        put("allocated_bytes", size.allocated)
                        put("files", size.files)
                    })
                }
            })
        }
    }

    /** 清理全部应用缓存与临时目录；不动 AP 配置、运行环境或崩溃日志。 / Clears all transient app caches. */
    fun clearCaches(context: Context): JsonObject {
        val dirs = listOfNotNull(
            context.cacheDir,
            context.codeCacheDir,
            context.externalCacheDir,
        )
        return deleteDirectoryContents(dirs)
    }

    /** 删除版本升级保留的回滚运行环境目录。 / Deletes rollback runtime backups under runtime/previous. */
    fun clearRollback(context: Context): JsonObject = deleteDirectoryContents(
        listOf(
            File(context.filesDir, "runtime/previous"),
            File(context.noBackupFilesDir, "runtime/previous"),
        ),
    )

    private fun deleteDirectoryContents(dirs: List<File>): JsonObject {
        var reclaimed = 0L
        var removed = 0
        for (dir in dirs) {
            if (!dir.exists()) continue
            dir.walkBottomUp().forEach { file ->
                if (file == dir) return@forEach
                val size = if (file.isFile) file.length() else 0L
                if (file.delete()) {
                    reclaimed += size
                    removed++
                }
            }
        }
        return buildJsonObject {
            put("reclaimed_bytes", reclaimed)
            put("removed_entries", removed)
        }
    }

    private fun classifyGroup(scope: String, relative: String): String = when {
        scope in setOf("files", "no_backup") && relative.startsWith("runtime/") -> when {
            relative.startsWith("runtime/current/opt/azurpilot/.venv/") -> "runtime_python_dependencies"
            relative.startsWith("runtime/current/opt/azurpilot/") -> "runtime_ap_code"
            relative.startsWith("runtime/previous/") -> "runtime_rollback"
            relative.startsWith("runtime/staging/") -> "runtime_staging"
            relative.endsWith(".tar.xz") -> "runtime_downloads"
            else -> "runtime_rootfs"
        }
        scope == "external_files" && relative.startsWith("azurpilot/") -> when {
            relative.startsWith("azurpilot/log/") -> "ap_logs"
            else -> "external_files"
        }
        scope == "external_files" && relative.startsWith("log/crash/") -> "crash_reports"
        scope == "external_files" && relative.startsWith("log/") -> "app_logs"
        scope == "external_files" && relative.startsWith("debug/") -> "diagnostics"
        scope == "files" && relative.startsWith("azurpilot/log/") -> "ap_logs"
        scope == "files" && relative.startsWith("azurpilot/config/") -> "ap_configuration"
        scope == "files" && relative.startsWith("azurpilot/screenshots/") -> "ap_screenshots"
        scope == "files" && relative.startsWith("log/crash/") -> "crash_reports"
        scope == "files" && relative.startsWith("log/") -> "app_logs"
        scope == "files" && relative.startsWith("debug/") -> "diagnostics"
        scope == "no_backup" && relative.startsWith("mnn-models/") -> "ocr_model_cache"
        else -> scope
    }

    private class Size {
        var logical = 0L
        var allocated = 0L
        var files = 0L
        fun add(bytes: Long, alloc: Long) {
            logical += bytes
            allocated += alloc
            files++
        }
    }
}
