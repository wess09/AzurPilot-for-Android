package com.azurpilot.ghio.core.log

import android.content.Context
import android.os.Build
import com.azurpilot.ghio.BuildConfig
import com.azurpilot.ghio.constant.AppPaths
import java.io.File
import java.io.PrintWriter
import java.io.StringWriter
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/**
 * 全局未捕获异常落盘器：在交还系统默认处理器前将现场写入 `log/crash/`，保留最近 10 份。
 *
 * Uncaught-exception dumper that writes crash reports to `log/crash/` (retaining the latest 10)
 * before delegating to the previous handler.
 */
class CrashHandler(context: Context) : Thread.UncaughtExceptionHandler {
    private val crashDir = File(AppPaths.LOG_DIR, "crash")
    private var previous: Thread.UncaughtExceptionHandler? = null

    /** 安装崩溃捕获并修剪过期报告，应在 Application 启动早期调用一次。 / Installs crash capture once at startup. */
    fun install() {
        previous = Thread.getDefaultUncaughtExceptionHandler()
        Thread.setDefaultUncaughtExceptionHandler(this)
        pruneOld()
    }

    override fun uncaughtException(thread: Thread, throwable: Throwable) {
        runCatching { write(report(thread, throwable)) }
        previous?.uncaughtException(thread, throwable)
    }

    private fun report(thread: Thread, throwable: Throwable): String {
        val stack = StringWriter().also { throwable.printStackTrace(PrintWriter(it)) }.toString()
        val timeFmt = SimpleDateFormat("yyyy-MM-dd HH:mm:ss.SSS", Locale.US)
        return buildString {
            append("Time     : ").append(timeFmt.format(Date())).append('\n')
            append("Thread   : ").append(thread.name).append('\n')
            append("Version  : ").append(BuildConfig.VERSION_NAME)
                .append(" (").append(BuildConfig.VERSION_CODE).append(") ")
                .append(BuildConfig.BUILD_TYPE).append('\n')
            append("Device   : ").append(Build.MANUFACTURER).append(' ').append(Build.MODEL).append('\n')
            append("System   : Android ").append(Build.VERSION.RELEASE)
                .append(" (API ").append(Build.VERSION.SDK_INT).append(")\n")
            append("ABI      : ").append(Build.SUPPORTED_ABIS.joinToString()).append('\n')
            append('\n').append(stack)
        }
    }

    private fun write(content: String) {
        val dir = crashDir.apply { mkdirs() }
        val stamp = SimpleDateFormat("yyyyMMdd_HHmmss", Locale.US).format(Date())
        File(dir, "crash_$stamp.txt").writeText(content)
    }

    private fun pruneOld() {
        runCatching {
            crashDir.listFiles()
                ?.filter { it.isFile }
                ?.sortedByDescending { it.lastModified() }
                ?.drop(MAX_FILES)
                ?.forEach { it.delete() }
        }
    }

    /** 列出按时间倒序的崩溃报告文件。 / Lists retained crash report files newest-first. */
    fun listReports(): List<File> =
        crashDir.listFiles()?.filter { it.isFile }?.sortedByDescending { it.lastModified() }.orEmpty()

    private companion object {
        const val MAX_FILES = 10
    }
}
