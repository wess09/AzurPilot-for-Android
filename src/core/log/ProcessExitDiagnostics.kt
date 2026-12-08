package com.azurpilot.ghio.core.log

import android.app.ActivityManager
import android.app.ApplicationExitInfo
import android.content.Context
import android.os.Build
import java.io.ByteArrayOutputStream
import java.io.File
import kotlinx.serialization.json.*
import timber.log.Timber

/**
 * 收集本应用的历史退出原因与系统保留的原生崩溃 / ANR 堆栈（Android 11+）。
 *
 * Collects historical process exit reasons and retained native/ANR traces (Android 11+).
 */
internal object ProcessExitDiagnostics {
    private val format = Json { prettyPrint = true }

    @Synchronized
    fun collect(context: Context, directory: File) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) return
        runCatching {
            check(directory.isDirectory || directory.mkdirs())
            val manager = context.getSystemService(ActivityManager::class.java)
            val exits = manager.getHistoricalProcessExitReasons(context.packageName, 0, 16)
            var traceCount = 0
            val records = buildJsonArray {
                exits.forEach { exit ->
                    add(buildJsonObject {
                        put("timestamp_ms", exit.timestamp)
                        put("pid", exit.pid)
                        put("process", exit.processName)
                        put("reason", exit.reason)
                        put("status", exit.status)
                        put("description", exit.description ?: "")
                        put("rss_kib", exit.rss)
                        if (traceCount < 4 && exit.reason in setOf(
                                ApplicationExitInfo.REASON_CRASH_NATIVE,
                                ApplicationExitInfo.REASON_ANR,
                            )
                        ) {
                            traceCount++
                            val suffix = if (exit.reason == ApplicationExitInfo.REASON_CRASH_NATIVE) "pb" else "txt"
                            val file = File(directory, "trace_${exit.timestamp}_${exit.pid}.$suffix")
                            runCatching {
                                exit.traceInputStream?.use { input ->
                                    val bytes = ByteArrayOutputStream()
                                    val buffer = ByteArray(8192)
                                    while (bytes.size() <= MAX_TRACE_BYTES) {
                                        val count = input.read(buffer)
                                        if (count == -1) break
                                        bytes.write(buffer, 0, count)
                                    }
                                    if (bytes.size() <= MAX_TRACE_BYTES) file.writeBytes(bytes.toByteArray())
                                    else put("trace_omitted_too_large", true)
                                }
                            }.onFailure { put("trace_error", it.javaClass.simpleName) }
                            if (file.isFile) put("trace_file", file.name)
                        }
                    })
                }
            }
            File(directory, "process-exits.json").writeText(format.encodeToString(JsonArray.serializer(), records))
            directory.listFiles()?.filter { it.name.startsWith("trace_") }
                ?.sortedByDescending { it.name }?.drop(4)?.forEach { it.delete() }
        }.onFailure { Timber.w(it, "Process exit diagnostics unavailable") }
    }

    private const val MAX_TRACE_BYTES = 4 * 1024 * 1024
}
