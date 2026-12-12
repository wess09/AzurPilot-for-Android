package com.azurpilot.ghio.core.manage

import kotlinx.coroutines.runBlocking
import okhttp3.OkHttpClient
import okhttp3.Protocol
import okhttp3.Request
import okhttp3.Response
import okhttp3.ResponseBody.Companion.toResponseBody
import org.junit.Assert.*
import org.junit.Test

class MirrorChyanClientTest {
    private val requests = mutableListOf<Request>()
    private val responses = ArrayDeque<String>()
    private val client = MirrorChyanClient(OkHttpClient.Builder().addInterceptor { chain ->
        requests.add(chain.request())
        Response.Builder().request(chain.request()).protocol(Protocol.HTTP_1_1)
            .code(200).message("OK").body(responses.removeFirst().toResponseBody()).build()
    }.build())
    private val config = HostConfiguration(mirrorChyanEnabled = true, mirrorChyanCdk = "test-only")
    private val sha = "a".repeat(64)
    private val resource = MirrorChyanResource.RUNTIME_ARM64
    private val full = """{"code":0,"data":{"version_name":"avp2.arm64-v8a.7.abcdef.aaaaaaaaaaaaaaaa","url":"https://example.org/file","filesize":20,"sha256":"$sha","update_type":"full"}}"""

    @Test fun discoveryAndDownloadUseSeparateFreshResponses() = runBlocking {
        responses.add("""{"code":0,"data":{"version_name":"avp2.arm64-v8a.7.123456.bbbbbbbbbbbbbbbb"}}""")
        responses.add(full)
        responses.add(full.replace(".7.", ".8."))
        assertTrue(client.latestArtifact(resource).version.contains(".7."))
        val first = resolveDownload(resource, config, client) { error("Unexpected catalog") }
        assertEquals("avp2.arm64-v8a.7.abcdef.aaaaaaaaaaaaaaaa", first.version)
        assertEquals(sha, first.sha256)
        assertEquals(20L, first.size)
        assertTrue(resolveDownload(resource, config, client) { error("Unexpected catalog") }.version.contains(".8."))
        assertEquals(listOf(null, "test-only", "test-only"), requests.map { it.url.queryParameter("cdk") })
        assertTrue(requests.all { it.cacheControl.noCache && it.url.queryParameter("arch") == "arm64" })
    }

    @Test fun directAndCdnUseOnlyCurrentCatalog() = runBlocking {
        val direct = HostConfiguration()
        val app = Artifact("1.3.366", ReleaseUrls.BASE + "app.apk", sha, 20)
        val runtime = Artifact("avp2.arm64-v8a.7.abcdef.aaaaaaaaaaaaaaaa", ReleaseUrls.CDN_BASE + "runtime.tar.xz", sha, 24)
        val catalog = ReleaseCatalog(1, runtime, app)
        assertEquals(runtime, resolveDownload(resource, direct.copy(mirrorId = ReleaseUrls.CDN), client) { catalog })
        assertEquals(app, resolveDownload(MirrorChyanResource.UPDATE_ARM64, direct, client) { catalog })
        assertTrue(requests.isEmpty())
    }

    @Test fun rejectsInvalidMirrorResponsesWithoutChangingSource() = runBlocking {
        for (body in listOf("""{"code":7001}""", "<html>", full.replace(sha, "bad"),
                full.replace("https:", "http:"), full.replace("full", "incremental"), full.replace(":20", ":0"))) {
            responses.add(body)
            val failure = runCatching {
                resolveDownload(resource, config, client) { throw AssertionError("Unexpected fallback") }
            }.exceptionOrNull()
            assertTrue(failure is IllegalStateException)
        }
    }

    @Test fun `compares app versions numerically including prereleases`() {
        assertTrue(appVersionNewer("v1.3.330", "1.3.99"))
        assertFalse(appVersionNewer("1.3.9", "1.3.330"))
        assertFalse(appVersionNewer("1.3.330", "v1.3.330"))
        assertFalse(appVersionNewer("1.3.330-beta.2", "1.3.330"))
        assertTrue(appVersionNewer("1.3.330-beta.10", "1.3.330-beta.2"))
        assertTrue(appVersionNewer("1.3.330", "1.3.330-beta.2"))
    }
}
