package com.azurpilot.ghio.core.manage

import java.io.File
import java.io.RandomAccessFile
import java.security.MessageDigest
import java.util.concurrent.atomic.AtomicLong
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.withContext
import okhttp3.OkHttpClient
import okhttp3.Request

/**
 * 唯一下载路径：临时文件校验全部通过后才改名为正式文件，校验不过绝不产出可安装文件。
 * 默认单连接流式下载、边下边算摘要；Mirror 酱直链可走多线程分段下载（服务器须支持
 * Range，不支持时自动退回单流），完成后整文件重算摘要，完整性结论与单流完全一致。
 */
class ArtifactDownloader(private val directory: File, private val client: OkHttpClient = OkHttpClient()) {
    data class Progress(val downloaded: Long = 0, val total: Long? = null)
    private val _progress = MutableStateFlow(Progress())
    val progress = _progress.asStateFlow()

    suspend fun download(
        url: String,
        expectedHash: String,
        expectedSize: Long? = null,
        parallel: Boolean = false,
    ): File = withContext(Dispatchers.IO) {
        require(expectedHash.matches(Regex("[a-fA-F0-9]{64}")))
        val request = Request.Builder().url(url).build()
        require(request.url.isHttps) { "下载地址必须使用 HTTPS" }
        directory.mkdirs()
        val temporary = File(directory, expectedHash.lowercase() + ".partial")
        val target = target(request, expectedHash)
        try {
            if (parallel) {
                try {
                    val total = parallelDownload(request, temporary, expectedSize)
                    verify(temporary, expectedHash, expectedSize)
                    _progress.value = Progress(temporary.length(), total)
                    java.nio.file.Files.move(temporary.toPath(), target.toPath(), java.nio.file.StandardCopyOption.REPLACE_EXISTING)
                    return@withContext target
                } catch (cancelled: CancellationException) {
                    throw cancelled
                } catch (_: Exception) {
                    // 分段被服务器拒绝或中途失败：退回单流从头下载，结论不变。
                    // Ranged download rejected or failed mid-way; restart from a
                    // single stream, the verification outcome is unchanged.
                }
            }
            singleDownload(request, temporary, expectedSize, expectedHash)
            java.nio.file.Files.move(temporary.toPath(), target.toPath(), java.nio.file.StandardCopyOption.REPLACE_EXISTING)
            target
        } finally {
            temporary.delete()
        }
    }

    /** 单连接流式下载，边下边算摘要。 */
    private suspend fun singleDownload(request: Request, temporary: File, expectedSize: Long?, expectedHash: String) {
        _progress.value = Progress(0, expectedSize)
        client.newCall(request).execute().use { response ->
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
        }
    }

    /**
     * 多线程分段下载：先探一段确认 Range 支持与总长，再按 4 段并行写入同一临时
     * 文件的各自区间；任一分段失败由调用方退回单流。
     * Multi-connection ranged download: probe one byte to confirm Range support and
     * the total length, then write 4 concurrent slices into their own regions of the
     * same partial file; any failing slice makes the caller fall back to a single stream.
     */
    private suspend fun parallelDownload(request: Request, temporary: File, expectedSize: Long?): Long? {
        val probed = client.newCall(request.newBuilder().header("Range", "bytes=0-0").build()).execute().use { response ->
            if (response.code != 206) return@use null
            // Content-Range: bytes 0-0/TOTAL
            response.header("Content-Range")?.substringAfterLast('/')?.toLongOrNull()
        }
        val total = expectedSize ?: probed ?: return null
        if (probed == null || total < 16L * 1024 * 1024) return null
        if (expectedSize != null && probed != expectedSize) return null
        RandomAccessFile(temporary, "rw").use { file -> file.setLength(total) }
        val overall = AtomicLong(0)
        val lastReportAt = AtomicLong(System.nanoTime())
        val slices = 4
        val part = total / slices
        val ranges = buildList {
            repeat(slices) { index ->
                val start = index * part
                val end = if (index == slices - 1) total - 1 else start + part - 1
                add(start to end)
            }
        }
        coroutineScope {
            ranges.map { (start, end) ->
                async(Dispatchers.IO) {                    client.newCall(request.newBuilder().header("Range", "bytes=$start-$end").build()).execute().use { response ->
                        check(response.code == 206) { "分段下载被拒绝: HTTP ${response.code}" }
                        val slice = (end - start + 1)
                        var written = 0L
                        response.body.byteStream().use { input ->
                            RandomAccessFile(temporary, "rw").use { file ->
                                file.seek(start)
                                val buffer = ByteArray(65536)
                                while (written < slice) {
                                    currentCoroutineContext().ensureActive()
                                    val count = input.read(buffer)
                                    check(count > 0) { "分段下载提前结束" }
                                    val take = minOf(count.toLong(), slice - written).toInt()
                                    file.write(buffer, 0, take)
                                    written += take
                                    val seen = overall.addAndGet(take.toLong())
                                    val now = System.nanoTime()
                                    if (now - lastReportAt.get() >= 125_000_000L) {
                                        lastReportAt.set(now)
                                        _progress.value = Progress(seen, total)
                                    }
                                }
                            }
                        }
                        check(written == slice) { "分段长度不符" }
                    }
                }
            }.awaitAll()
        }
        _progress.value = Progress(total, total)
        return total
    }

    /** 并行路径没有按序字节流，完整性靠整文件重算摘要收口。 */
    private fun verify(temporary: File, expectedHash: String, expectedSize: Long?) {
        val digest = MessageDigest.getInstance("SHA-256")
        temporary.inputStream().use { input ->
            val buffer = ByteArray(65536)
            while (true) {
                val count = input.read(buffer); if (count < 0) break
                digest.update(buffer, 0, count)
            }
        }
        if (expectedSize != null) check(temporary.length() == expectedSize) { "文件大小不符" }
        check(digest.digest().joinToString("") { "%02x".format(it) }.equals(expectedHash, true)) { "文件校验不符" }
    }

    private fun target(request: Request, expectedHash: String): File {
        val suffix = request.url.pathSegments.lastOrNull().orEmpty()
            .substringAfterLast('.', "").takeIf { it.length in 3..5 }
        return File(directory, expectedHash.lowercase() + if (!suffix.isNullOrEmpty()) ".$suffix" else "")
    }
}
