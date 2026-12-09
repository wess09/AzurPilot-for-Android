package com.azurpilot.ghio.core.manage

import java.io.File
import java.security.MessageDigest
import java.util.concurrent.atomic.AtomicLong
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.withContext
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.intOrNull
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.Response

/** 下载错误仅携带安全的业务状态，不包含带凭据的链接。 / Download errors carry safe business status without credential-bearing URLs. */
class ArtifactDownloadException(val notice: MirrorChyanNotice?, status: Int) :
    IllegalStateException(notice?.let { "Mirror 酱下载失败：${it.name}" } ?: "Download HTTP $status")

/** 下载和校验是一项事务，完整校验前不发布可安装文件。 / Download and verification form one transaction; unverified files are never installable. */
class ArtifactDownloader(private val directory: File, private val client: OkHttpClient = OkHttpClient()) {
    data class Progress(val downloaded: Long = 0, val total: Long? = null)
    private val _progress = MutableStateFlow(Progress())
    val progress = _progress.asStateFlow()

    /**
     * Mirror 酱链路才启用四连接 Range 下载；不支持 Range 时自动回退单连接。
     * Four-way Range download is opt-in for Mirror Chyan; unsupported servers fall back to one connection.
     */
    suspend fun download(
        url: String,
        expectedHash: String,
        expectedSize: Long? = null,
        parallel: Boolean = false,
    ): File = withContext(Dispatchers.IO) {
        require(expectedHash.matches(Regex("[a-fA-F0-9]{64}")))
        val request = Request.Builder().url(url).build()
        require(request.url.isHttps) { "Artifact URL must use HTTPS" }
        directory.mkdirs()
        val temporary = File(directory, expectedHash.lowercase() + ".partial")
        val target = File(directory, expectedHash.lowercase())
        _progress.value = Progress(0, expectedSize)
        try {
            if (parallel && expectedSize != null && expectedSize > 0 &&
                runCatching { downloadParallel(request, expectedHash, expectedSize, temporary) }.getOrDefault(false)
            ) {
                return@withContext target
            }
            downloadSequential(request, expectedHash, expectedSize, temporary)
        } finally {
            temporary.delete()
            for (index in 0 until 4) File(directory, "${temporary.name}.part$index").delete()
        }
    }

    private suspend fun downloadSequential(
        request: Request,
        expectedHash: String,
        expectedSize: Long?,
        temporary: File,
    ): File {
        return client.newCall(request).execute().use { response ->
            if (!response.isSuccessful) throw response.failure()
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
                    if (expectedSize != null) check(downloaded <= expectedSize) { "Artifact exceeds declared size" }
                    val now = System.nanoTime()
                    if (now - lastReportAt >= 125_000_000L) {
                        _progress.value = Progress(downloaded, total)
                        lastReportAt = now
                    }
                }
            } }
            if (expectedSize != null) check(downloaded == expectedSize) { "Artifact size mismatch" }
            check(digest.digest().joinToString("") { "%02x".format(it) }.equals(expectedHash, true)) { "Artifact checksum mismatch" }
            commit(temporary, target(request, expectedHash), downloaded, total)
        }
    }

    private suspend fun downloadParallel(
        request: Request,
        expectedHash: String,
        expectedSize: Long,
        temporary: File,
    ): Boolean {
        val head = client.newCall(request.newBuilder().head().build()).execute().use { response ->
            if (!response.isSuccessful) return@use false to null
            val ranges = response.header("Accept-Ranges")?.equals("bytes", ignoreCase = true) == true
            ranges to response.body.contentLength().takeIf { it > 0 }
        }
        if (!head.first || (head.second != null && head.second != expectedSize)) return false

        val size = expectedSize / 4
        val ranges = (0 until 4).map { index ->
            val start = index * size
            val end = if (index == 3) expectedSize - 1 else (index + 1) * size - 1
            start to end
        }.filter { (start, end) -> start <= end }
        val copied = AtomicLong(0)
        val lastReportAt = AtomicLong(System.nanoTime())
        val parts = coroutineScope {
            ranges.mapIndexed { index, (start, end) -> async {
                val ranged = request.newBuilder().header("Range", "bytes=$start-$end").build()
                client.newCall(ranged).execute().use { response ->
                    if (response.code != 206) return@use null
                    val part = File(directory, "${temporary.name}.part$index")
                    var written = 0L
                    response.body.byteStream().use { input -> part.outputStream().use { output ->
                        val buffer = ByteArray(65536)
                        while (true) {
                            currentCoroutineContext().ensureActive()
                            val count = input.read(buffer); if (count < 0) break
                            output.write(buffer, 0, count); written += count
                            copied.addAndGet(count.toLong())
                            val now = System.nanoTime()
                            if (now - lastReportAt.get() >= 125_000_000L &&
                                lastReportAt.compareAndSet(lastReportAt.get(), now)
                            ) {
                                _progress.value = Progress(copied.get(), expectedSize)
                            }
                        }
                    } }
                    if (written != end - start + 1) { part.delete(); return@use null }
                    part
                }
            } }.awaitAll()
        }
        if (parts.any { it == null }) return false
        val digest = MessageDigest.getInstance("SHA-256")
        temporary.outputStream().use { output ->
            for (part in parts) {
                part!!.inputStream().use { input ->
                    val buffer = ByteArray(65536)
                    while (true) {
                        val count = input.read(buffer); if (count < 0) break
                        output.write(buffer, 0, count); digest.update(buffer, 0, count)
                    }
                }
            }
        }
        if (copied.get() != expectedSize) return false
        if (!digest.digest().joinToString("") { "%02x".format(it) }.equals(expectedHash, true)) return false
        commit(temporary, target(request, expectedHash), copied.get(), expectedSize)
        return true
    }

    private fun target(request: Request, expectedHash: String): File {
        val suffix = request.url.pathSegments.lastOrNull().orEmpty()
            .substringAfterLast('.', "").takeIf { it.length in 3..5 }
        return File(directory, expectedHash.lowercase() + if (!suffix.isNullOrEmpty()) ".$suffix" else "")
    }

    private fun commit(temporary: File, target: File, downloaded: Long, total: Long?): File {
        java.nio.file.Files.move(temporary.toPath(), target.toPath(), java.nio.file.StandardCopyOption.REPLACE_EXISTING)
        _progress.value = Progress(downloaded, total)
        return target
    }

    private fun Response.failure(): ArtifactDownloadException {
        val code = runCatching {
            Json.parseToJsonElement(peekBody(16_384).string()).jsonObject["code"]?.jsonPrimitive?.intOrNull
        }.getOrNull()
        return ArtifactDownloadException(code?.takeIf { it != 0 }?.let(MirrorChyanNotice::fromCode), this.code)
    }
}
