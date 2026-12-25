package com.azurpilot.ghio.core.manage

import java.io.ByteArrayInputStream
import java.io.ByteArrayOutputStream
import java.nio.file.Files
import java.security.MessageDigest
import kotlinx.coroutines.async
import kotlinx.coroutines.delay
import kotlinx.coroutines.withTimeout
import kotlinx.coroutines.runBlocking
import kotlinx.serialization.json.*
import mockwebserver3.MockResponse
import mockwebserver3.MockWebServer
import okhttp3.OkHttpClient
import okhttp3.tls.HandshakeCertificates
import okhttp3.tls.HeldCertificate
import okio.Buffer
import org.apache.commons.compress.archivers.tar.TarArchiveEntry
import org.apache.commons.compress.archivers.tar.TarArchiveOutputStream
import org.tukaani.xz.LZMA2Options
import org.tukaani.xz.XZOutputStream
import kotlin.test.*

/** 验证正式清单字段、架构选择及 HTTPS 下载到实际安装器的链路。 / Verifies published manifest fields, ABI selection, and HTTPS delivery into the actual installer. */
class ReleaseDeliveryTest {
    private fun image(): ByteArray {
        val output = ByteArrayOutputStream()
        XZOutputStream(output, LZMA2Options(0)).use { compressed -> TarArchiveOutputStream(compressed).use { tar ->
            mapOf("opt/azurpilot/gui.py" to "ap", "opt/azurpilot/.venv/bin/python" to "python",
                "opt/azurpilot/.runtime-contract.json" to "{\"format\":1,\"inference\":\"kserve-v2\"}").forEach { (name, text) ->
                val bytes = text.toByteArray()
                tar.putArchiveEntry(TarArchiveEntry(name).apply { size = bytes.size.toLong() }); tar.write(bytes); tar.closeArchiveEntry()
            }
        } }
        return output.toByteArray()
    }
    private fun manifest(base: String, bytes: ByteArray) = buildJsonObject {
        val sha = MessageDigest.getInstance("SHA-256").digest(bytes).joinToString("") { "%02x".format(it) }
        put("versionCode", 123); put("versionName", "1.4.0")
        fun entry(name: String, version: String? = null) = buildJsonObject {
            version?.let { put("version", it) }; put("url", "$base/$name"); put("sha256", sha); put("size", bytes.size)
        }
        put("runtimes", buildJsonObject { put("arm64-v8a", entry("arm64.tar.xz", "arm64-runtime")); put("x86_64", entry("x86.tar.xz", "x86-runtime")) })
        put("updateApks", buildJsonObject { put("arm64-v8a", entry("arm64.apk")); put("x86_64", entry("x86.apk")) })
        // 发布清单仍携带通用 APK；新宿主应使用本架构的轻量包。
        put("apkUrl", "$base/universal.apk")
    }

    @Test fun `selects per ABI update packages and keeps release source urls`() {
        val parsed = ReleaseCatalog.parse(manifest(ReleaseSource.GITHUB.base.trimEnd('/'), image()), "x86_64", ReleaseSource.GITHUB)
        assertEquals(123, parsed.versionCode); assertEquals("x86-runtime", parsed.runtime.version)
        assertEquals(ReleaseSource.GITHUB.base + "x86.tar.xz", parsed.runtime.url)
        assertEquals(ReleaseSource.GITHUB.base + "x86.apk", ReleaseSource.GITHUB.artifactUrl(parsed.app.url))
        assertFails { ReleaseCatalog.parse(manifest("https://example.invalid", image()), "unsupported", ReleaseSource.GITHUB) }
    }

    @Test fun `slim deployment fetches manifest verifies download and installs runtime`(): Unit = runBlocking {
        val certificate = HeldCertificate.Builder().commonName("localhost").addSubjectAlternativeName("localhost").build()
        val serverTls = HandshakeCertificates.Builder().heldCertificate(certificate).build()
        val clientTls = HandshakeCertificates.Builder().addTrustedCertificate(certificate.certificate).build()
        val client = OkHttpClient.Builder().sslSocketFactory(clientTls.sslSocketFactory(), clientTls.trustManager).build()
        val home = Files.createTempDirectory("runtime-delivery").toFile()
        val server = MockWebServer().apply { useHttps(serverTls.sslSocketFactory()); start() }
        try {
            val bytes = image()
            server.enqueue(MockResponse.Builder().body(manifest(server.url("/").toString().trimEnd('/'), bytes).toString()).build())
            val request = okhttp3.Request.Builder().url(server.url("/latest.json")).build()
            val catalog = client.newCall(request).execute().use {
                ReleaseCatalog.parse(Json.parseToJsonElement(it.body.string()).jsonObject, "x86_64", ReleaseSource.GITHUB)
            }
            val artifact = catalog.runtime
            assertEquals("/latest.json", server.takeRequest().url.encodedPath)
            val downloader = ArtifactDownloader(home.resolve("downloads"), client)
            assertFalse(downloader.cancelDownload())
            server.enqueue(MockResponse.Builder().body(Buffer().write(bytes))
                .bodyDelay(20, java.util.concurrent.TimeUnit.SECONDS).build())
            val transfer = async { downloader.download(artifact.url, artifact.sha256, artifact.size) }
            withTimeout(5000) {
                while (home.resolve("downloads").listFiles().orEmpty().none { it.extension == "partial" }) delay(10)
                assertTrue(downloader.cancelDownload())
                assertNull(transfer.await())
            }
            assertEquals("/x86.tar.xz", server.takeRequest().url.encodedPath)
            assertTrue(home.resolve("downloads").listFiles().orEmpty().isEmpty())
            server.enqueue(MockResponse.Builder().body(Buffer().write(bytes)).build())
            val downloaded = assertNotNull(downloader.download(artifact.url, artifact.sha256, artifact.size))
            assertFalse(downloader.cancelDownload())
            val installer = RuntimeInstaller(home.resolve("runtime"))
            installer.install(artifact.version) { downloaded.inputStream() }
            assertTrue(installer.installed)
            assertEquals("x86-runtime", installer.current.resolve(".host-installation").readText())
            assertEquals("/x86.tar.xz", server.takeRequest().url.encodedPath)
            val user = home.resolve("azurpilot/config/user.json").apply { parentFile.mkdirs(); writeText("keep") }
            server.enqueue(MockResponse.Builder().body(Buffer().write(ByteArray(bytes.size) { 5 })).build())
            assertFailsWith<IllegalStateException> { ArtifactDownloader(home.resolve("downloads"), client).download(artifact.url, artifact.sha256, artifact.size) }
            assertTrue(installer.installed); assertEquals("keep", user.readText())
            assertFalse(home.resolve("downloads").listFiles().orEmpty().any { it.extension == "partial" })
        } finally {
            server.close(); client.connectionPool.evictAll(); client.dispatcher.executorService.shutdown(); home.deleteRecursively()
        }
    }
}
