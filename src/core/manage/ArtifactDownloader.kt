package com.azurpilot.ghio.core.manage

import java.io.File
import java.security.MessageDigest
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.withContext
import okhttp3.Call
import okhttp3.OkHttpClient
import okhttp3.Request

/**
 * 唯一下载路径：临时文件校验全部通过后才改名为正式文件，校验不过绝不产出可安装文件。
 * 所有下载源统一使用单连接流式下载，边下边校验文件大小与 SHA-256。
 */
class ArtifactDownloader(private val directory: File, private val client: OkHttpClient = OkHttpClient()) {
    data class Progress(val downloaded: Long = 0, val total: Long? = null)
    private val _progress = MutableStateFlow(Progress())
    val progress = _progress.asStateFlow()

    // The same instance serves both APK and runtime transfers, serialized by Core.
    private val active = java.util.concurrent.atomic.AtomicReference<Call?>()

    fun cancelDownload(): Boolean {
        val call = active.getAndSet(null) ?: return false
        call.cancel()
        return true
    }

    suspend fun download(
        url: String,
        expectedHash: String,
        expectedSize: Long? = null,
        onStarted: () -> Unit = {},
    ): File? = withContext(Dispatchers.IO) {
        require(expectedHash.matches(Regex("[a-fA-F0-9]{64}")))
        val request = Request.Builder().url(url).build()
        require(request.url.isHttps) { "下载地址必须使用 HTTPS" }
        directory.mkdirs()
        val temporary = File(directory, expectedHash.lowercase() + ".partial")
        val target = target(request, expectedHash)
        val call = client.newCall(request)
        check(active.compareAndSet(null, call))
        try {
            onStarted()
            try {
                singleDownload(call, temporary, expectedSize, expectedHash)
            } catch (failure: java.io.IOException) {
                if (active.get() !== call) return@withContext null
                throw failure
            }
            // Only one side can win the race between cancellation and installation.
            if (!active.compareAndSet(call, null)) return@withContext null
            java.nio.file.Files.move(temporary.toPath(), target.toPath(), java.nio.file.StandardCopyOption.REPLACE_EXISTING)
            target
        } finally {
            active.compareAndSet(call, null)
            temporary.delete()
        }
    }

    /** 单连接流式下载，边下边算摘要。 */
    private suspend fun singleDownload(call: Call, temporary: File, expectedSize: Long?, expectedHash: String) {
        _progress.value = Progress(0, expectedSize)
        call.execute().use { response ->
            if (!response.isSuccessful) error("下载失败：HTTP ${response.code}")
            val total = expectedSize ?: response.body.contentLength().takeIf { it >= 0 }
            val digest = MessageDigest.getInstance("SHA-256")
            var downloaded = 0L
            var lastReportAt = System.nanoTime()
            _progress.value = Progress(0, total)
            response.body.byteStream().use { input -> temporary.outputStream().use { output ->
                val buffer = ByteArray(65536)
                while (true) {
                    currentCoroutineContext().ensureActive()
                    val count = input.read(buffer); if (count < 0) break
                    output.write(buffer, 0, count); digest.update(buffer, 0, count); downloaded += count
                    if (expectedSize != null) check(downloaded <= expectedSize) { "文件超出声明大小" }
                    val now = System.nanoTime()
                    if (now - lastReportAt >= 125_000_000L) {
                        _progress.value = Progress(downloaded, total)
                        lastReportAt = now
                    }
                }
            } }
            if (expectedSize != null) check(downloaded == expectedSize) { "文件大小不符" }
            check(digest.digest().joinToString("") { "%02x".format(it) }.equals(expectedHash, true)) { "文件校验不符" }
            _progress.value = Progress(downloaded, total)
        }
    }

    private fun target(request: Request, expectedHash: String): File {
        val suffix = request.url.pathSegments.lastOrNull().orEmpty()
            .substringAfterLast('.', "").takeIf { it.length in 3..5 }
        return File(directory, expectedHash.lowercase() + if (!suffix.isNullOrEmpty()) ".$suffix" else "")
    }
}
