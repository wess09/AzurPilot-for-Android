package com.azurpilot.ghio.core.log

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.provider.OpenableColumns
import androidx.core.content.FileProvider
import com.azurpilot.ghio.constant.AppPaths
import java.io.BufferedOutputStream
import java.io.File
import java.io.FileOutputStream
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.zip.ZipEntry
import java.util.zip.ZipOutputStream
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import timber.log.Timber

enum class LogExportKind(val filePrefix: String) {
    AZURPILOT("azurpilot_logs_"),
    LAUNCHER("launcher_logs_"),
}

/**
 * 打包最近 7 天的宿主机或 AzurPilot 日志为 ZIP，支持系统分享与 SAF 导出及尾部读取。
 *
 * Packages recent host or AzurPilot logs as ZIP bundles for sharing or SAF export, and lists
 * log files for tail inspection.
 */
class LogExportService(private val context: Context) {
    private val hostLogRoot: File get() = AppPaths.LOG_DIR
    private val debugRoot: File get() = AppPaths.DEBUG_DIR
    private val apLogRoot: File get() = AppPaths.AP_LOG_DIR
    private val exportDir: File get() = File(context.cacheDir, LogRetentionPolicy.EXPORT_DIR_NAME)

    suspend fun exportZip(kind: LogExportKind): File? = withContext(Dispatchers.IO) {
        if (kind == LogExportKind.LAUNCHER) {
            ProcessExitDiagnostics.collect(context, File(debugRoot, "process-exits"))
        }
        val now = System.currentTimeMillis()
        val files = when (kind) {
            LogExportKind.AZURPILOT -> LogExportCollector.collectAzurPilot(apLogRoot, now)
            LogExportKind.LAUNCHER -> LogExportCollector.collectLauncher(listOf(hostLogRoot, debugRoot), now)
        }
        if (files.isEmpty()) {
            Timber.w("No logs available to export for %s", kind)
            return@withContext null
        }
        runCatching {
            exportDir.mkdirs()
            exportDir.listFiles()
                ?.filter { it.name.startsWith(kind.filePrefix) }
                ?.forEach { it.delete() }
            val stamp = SimpleDateFormat("yyyyMMdd_HHmmss", Locale.US).format(Date())
            val zip = File(exportDir, "${kind.filePrefix}$stamp.zip")
            writeZip(kind, zip, files)
            zip
        }.onFailure { Timber.w(it, "Export log bundle failed: %s", kind) }.getOrNull()
    }

    suspend fun shareZip(kind: LogExportKind): Boolean {
        val zip = exportZip(kind) ?: return false
        val uri = FileProvider.getUriForFile(context, "${context.packageName}.updates", zip)
        val intent = Intent(Intent.ACTION_SEND).apply {
            type = MIME_ZIP
            putExtra(Intent.EXTRA_STREAM, uri)
            putExtra(Intent.EXTRA_SUBJECT, "AzurPilot Logs (${kind.name.lowercase(Locale.US)})")
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        context.startActivity(Intent.createChooser(intent, null).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        return true
    }

    suspend fun copyToUri(kind: LogExportKind, destination: Uri): String? = withContext(Dispatchers.IO) {
        val zip = exportZip(kind) ?: return@withContext null
        runCatching {
            context.contentResolver.openOutputStream(destination)?.use { out ->
                zip.inputStream().use { it.copyTo(out, BUFFER_SIZE) }
            } ?: error("Cannot open destination URI")
            displayName(destination) ?: zip.name
        }.onFailure { Timber.w(it, "Copy log bundle to SAF URI failed") }.getOrNull()
    }

    /** 列出可用宿主机与崩溃日志文件供尾部查看。 / Lists host and crash log files for tail viewing. */
    fun listHostLogFiles(): List<File> = buildList {
        hostLogRoot.walkTopDown().filter { it.isFile }.forEach(::add)
        debugRoot.walkTopDown().filter { it.isFile && (it.name.endsWith(".log") || it.name.endsWith(".txt") || it.name.endsWith(".json")) }.forEach(::add)
        apLogRoot.listFiles()?.filter { it.isFile && (it.name.endsWith(".log") || it.name.endsWith(".txt")) }?.forEach(::add)
    }.sortedByDescending { it.lastModified() }

    /** 按安全路径解析日志文件，拒绝逃逸出应用内部与外部日志根的路径。 / Resolves a log file inside app-private and app-external roots. */
    fun resolveSafeLogFile(absolutePath: String): File {
        val candidate = File(absolutePath).canonicalFile
        val roots = sequenceOf(context.filesDir, AppPaths.ROOT).map { it.canonicalFile.path + File.separator }
        require(roots.any { candidate.path.startsWith(it) } && candidate.isFile) {
            "Invalid log file path"
        }
        return candidate
    }

    private fun writeZip(kind: LogExportKind, zip: File, files: List<File>) {
        ZipOutputStream(BufferedOutputStream(FileOutputStream(zip))).use { out ->
            if (kind == LogExportKind.LAUNCHER) appendDeviceProperties(out)
            files.forEach { file ->
                val entry = ZipEntry(entryName(kind, file)).apply { time = file.lastModified() }
                out.putNextEntry(entry)
                file.inputStream().use { it.copyTo(out, BUFFER_SIZE) }
                out.closeEntry()
            }
        }
    }

    private fun entryName(kind: LogExportKind, file: File): String = when (kind) {
        LogExportKind.AZURPILOT -> "log/" + file.relativeTo(apLogRoot).invariantSeparatorsPath
        LogExportKind.LAUNCHER -> file.relativeTo(AppPaths.ROOT).invariantSeparatorsPath
    }

    private fun appendDeviceProperties(out: ZipOutputStream) {
        runCatching {
            val process = Runtime.getRuntime().exec("getprop")
            out.putNextEntry(ZipEntry(PROPERTIES_ENTRY))
            process.inputStream.use { it.copyTo(out, BUFFER_SIZE) }
            out.closeEntry()
            process.waitFor()
        }.onFailure { Timber.w(it, "Failed to collect device properties") }
    }

    private fun displayName(uri: Uri): String? = runCatching {
        context.contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { cursor ->
            if (cursor.moveToFirst() && !cursor.isNull(0)) cursor.getString(0) else null
        }
    }.getOrNull()

    private companion object {
        const val PROPERTIES_ENTRY = "properties.txt"
        const val MIME_ZIP = "application/zip"
        const val BUFFER_SIZE = 8 * 1024
    }
}
