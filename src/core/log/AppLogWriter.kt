package com.azurpilot.ghio.core.log

import android.content.Context
import android.os.Build
import android.util.Log
import com.azurpilot.ghio.BuildConfig
import com.azurpilot.ghio.constant.AppPaths
import java.io.BufferedOutputStream
import java.io.File
import java.io.FileOutputStream
import java.time.ZonedDateTime
import java.time.format.DateTimeFormatter
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.launch

/**
 * 应用侧日志文件写入器：将 Timber 日志异步落盘到 `app.log`，按 4 MB × 5 份滚动轮转。
 *
 * App-side file log writer: asynchronously persists Timber logs to `app.log` with 4 MB × 5
 * size-based rotation.
 */
class AppLogWriter(context: Context) {
    private val logDir = AppPaths.LOG_DIR
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO.limitedParallelism(1))
    private val channel = Channel<String>(capacity = QUEUE_CAPACITY)
    private val timestampFormat = DateTimeFormatter.ofPattern("yyyy-MM-dd HH:mm:ss.SSS")
    private var stream: BufferedOutputStream? = null
    private var writtenBytes: Long = -1L

    init {
        scope.launch {
            for (entry in channel) {
                append(entry)
                while (true) append(channel.tryReceive().getOrNull() ?: break)
                flush()
            }
        }
    }

    /** 当前活跃的 app.log 文件路径。 / Active app.log path. */
    fun activeFile(): File = File(logDir, LOG_FILE_NAME)

    /** 宿主日志根目录（含 crash 与轮转文件）。 / Host log root directory. */
    fun directory(): File = logDir

    /** 非阻塞提交一条日志，队列满时丢弃以避免反压主线程。 / Non-blocking log enqueue; drops on overflow. */
    fun submit(priority: Int, tag: String?, message: String, throwable: Throwable?) {
        channel.trySend(format(priority, tag, message, throwable))
    }

    /** 写入一次启动会话分隔头。 / Writes one startup session banner into app.log. */
    fun setup() {
        channel.trySend(
            buildString {
                append('\n').append("=".repeat(60)).append('\n')
                append("Startup time : ").append(ZonedDateTime.now().format(timestampFormat)).append('\n')
                append("Version      : ").append(BuildConfig.VERSION_NAME)
                    .append(" (").append(BuildConfig.VERSION_CODE).append(") ")
                    .append(BuildConfig.BUILD_TYPE).append('\n')
                append("Device       : ").append(Build.MANUFACTURER).append(' ').append(Build.MODEL).append('\n')
                append("OS           : Android ").append(Build.VERSION.RELEASE)
                    .append(" (API ").append(Build.VERSION.SDK_INT).append(")\n")
                append("ABI          : ").append(Build.SUPPORTED_ABIS.joinToString()).append('\n')
                append("=".repeat(60)).append("\n\n")
            },
        )
    }

    private fun append(entry: String) {
        runCatching {
            rotateIfNeeded()
            val bytes = entry.toByteArray(Charsets.UTF_8)
            openStream().write(bytes)
            writtenBytes += bytes.size
        }.onFailure {
            // Avoid logging via Timber here to prevent self-recursion.
            Log.w(TAG, "Failed to write app log", it)
            closeStream()
        }
    }

    private fun flush() {
        runCatching { stream?.flush() }.onFailure {
            Log.w(TAG, "Failed to flush app log", it)
            closeStream()
        }
    }

    private fun openStream(): BufferedOutputStream = stream ?: BufferedOutputStream(
        FileOutputStream(activeFile().also { it.parentFile?.mkdirs() }, true),
        BUFFER_SIZE,
    ).also {
        stream = it
        writtenBytes = activeFile().length()
    }

    private fun rotateIfNeeded() {
        val currentSize = if (writtenBytes >= 0L) writtenBytes else activeFile().length()
        if (currentSize < MAX_FILE_BYTES) return
        closeStream()
        for (index in MAX_FILES - 1 downTo 1) {
            val from = rotatedFile(index - 1)
            val to = rotatedFile(index)
            if (from.exists()) {
                to.delete()
                from.renameTo(to)
            }
        }
        writtenBytes = 0L
    }

    private fun rotatedFile(index: Int): File =
        if (index == 0) activeFile() else File(logDir, "app.$index.log")

    private fun closeStream() {
        runCatching { stream?.close() }
        stream = null
    }

    private fun format(priority: Int, tag: String?, message: String, throwable: Throwable?): String {
        val level = when (priority) {
            Log.VERBOSE -> 'V'
            Log.DEBUG -> 'D'
            Log.INFO -> 'I'
            Log.WARN -> 'W'
            Log.ERROR -> 'E'
            Log.ASSERT -> 'A'
            else -> '?'
        }
        return buildString {
            append(ZonedDateTime.now().format(timestampFormat))
            append(' ').append(level).append('/').append(tag ?: "-").append(": ").append(message)
            if (throwable != null) append('\n').append(Log.getStackTraceString(throwable))
            append('\n')
        }
    }

    companion object {
        private const val TAG = "AppLogWriter"
        private const val LOG_FILE_NAME = "app.log"
        private const val MAX_FILE_BYTES = 4L * 1024L * 1024L
        private const val MAX_FILES = 5
        private const val QUEUE_CAPACITY = 2048
        private const val BUFFER_SIZE = 16 * 1024
        val FILE_PATTERN = Regex("""app(\.\d+)?\.log""")
    }
}
