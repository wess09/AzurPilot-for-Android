package com.azurpilot.ghio.core.manage

import java.io.File
import java.security.MessageDigest
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.withContext
import kotlinx.serialization.json.*
import okhttp3.OkHttpClient
import okhttp3.Request

/** 下载错误仅携带安全的业务状态，不包含带凭据的链接。 / Download errors carry safe business status without credential-bearing URLs. */
class ArtifactDownloadException(val notice: MirrorChyanNotice?, status: Int) :
    IllegalStateException(notice?.let { "Mirror 酱下载失败：${it.name}" } ?: "Download HTTP $status")

/** 下载和校验是一项事务，完整校验前不发布可安装文件。 / Download and verification form one transaction; unverified files are never installable. */
class ArtifactDownloader(private val directory: File, private val client: OkHttpClient = OkHttpClient()) {
    data class Progress(val downloaded: Long = 0, val total: Long? = null)
    private val _progress = MutableStateFlow(Progress())
    val progress = _progress.asStateFlow()
    suspend fun download(url: String, expectedHash: String, expectedSize: Long? = null): File = withContext(Dispatchers.IO) {
        require(expectedHash.matches(Regex("[a-fA-F0-9]{64}")))
        val request = Request.Builder().url(url).build()
        require(request.url.isHttps) { "Artifact URL must use HTTPS" }
        directory.mkdirs()
        val temporary = File(directory, expectedHash.lowercase() + ".partial")
        val target = File(directory, expectedHash.lowercase())
        // 每次下载前清零，避免 UI 读到上一轮的字节数。
        _progress.value = Progress(0, expectedSize)
        try {
            client.newCall(request).execute().use { response ->
                if (!response.isSuccessful) {
                    val code = runCatching {
                        Json.parseToJsonElement(response.peekBody(16_384).string()).jsonObject["code"]?.jsonPrimitive?.intOrNull
                    }.getOrNull()
                    throw ArtifactDownloadException(code?.takeIf { it != 0 }?.let(MirrorChyanNotice::fromCode), response.code)
                }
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
                        // 全量状态经过主线程推送给 UI，限制上报频率以减少掉帧。
                        val now = System.nanoTime()
                        if (now - lastReportAt >= 125_000_000L) {
                            _progress.value = Progress(downloaded, total)
                            lastReportAt = now
                        }
                    }
                } }
                if (expectedSize != null) check(downloaded == expectedSize) { "Artifact size mismatch" }
                check(digest.digest().joinToString("") { "%02x".format(it) }.equals(expectedHash, true)) { "Artifact checksum mismatch" }
                java.nio.file.Files.move(temporary.toPath(), target.toPath(), java.nio.file.StandardCopyOption.REPLACE_EXISTING)
                _progress.value = Progress(downloaded, total)
            }
            target
        } finally { temporary.delete() }
    }
}
