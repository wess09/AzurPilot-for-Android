package com.azurpilot.ghio.core.manage

import com.azurpilot.ghio.core.communication.ApiException
import kotlinx.coroutines.runBlocking
import okhttp3.OkHttpClient
import okhttp3.Protocol
import okhttp3.Request
import okhttp3.Response
import okhttp3.ResponseBody.Companion.toResponseBody
import org.junit.Assert.*
import org.junit.Test
import java.io.IOException
import java.net.SocketTimeoutException

class MirrorChyanClientTest {
    private data class StubResponse(val status: Int, val body: String)

    private val requests = mutableListOf<Request>()
    private val responses = ArrayDeque<StubResponse>()
    private val client = MirrorChyanClient(OkHttpClient.Builder().addInterceptor { chain ->
        requests.add(chain.request())
        val next = responses.removeFirst()
        Response.Builder().request(chain.request()).protocol(Protocol.HTTP_1_1)
            .code(next.status).message("Status ${next.status}").body(next.body.toResponseBody()).build()
    }.build())
    private val config = HostConfiguration(mirrorChyanEnabled = true, mirrorChyanCdk = "test-only")
    private val sha = "a".repeat(64)
    private val resource = MirrorChyanResource.RUNTIME_ARM64
    private val full = """{"code":0,"data":{"version_name":"avp2.arm64-v8a.7.abcdef.aaaaaaaaaaaaaaaa","url":"https://example.org/file","filesize":20,"sha256":"$sha","update_type":"full"}}"""

    private fun enqueue(body: String, status: Int = 200) {
        responses.add(StubResponse(status, body))
    }

    @Test fun discoveryAndDownloadUseSeparateFreshResponses() = runBlocking {
        enqueue("""{"code":0,"data":{"version_name":"avp2.arm64-v8a.7.123456.bbbbbbbbbbbbbbbb"}}""")
        enqueue(full)
        enqueue(full.replace(".7.", ".8."))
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
        for (body in listOf(
            full.replace(sha, "bad"),
            full.replace("https:", "http:"),
            full.replace("full", "incremental"),
            full.replace(":20", ":0"),
        )) {
            enqueue(body)
            val failure = runCatching {
                resolveDownload(resource, config, client) { throw AssertionError("Unexpected fallback") }
            }.exceptionOrNull()
            assertTrue(failure is ApiException)
            assertEquals("MIRRORCHYAN_INVALID_PAYLOAD", (failure as ApiException).code)
        }
        enqueue("<html>502 Bad Gateway</html>", status = 502)
        val nonJsonFailure = runCatching {
            resolveDownload(resource, config, client) { throw AssertionError("Unexpected fallback") }
        }.exceptionOrNull()
        assertTrue(nonJsonFailure is IOException)
    }

    @Test fun mapsHttpAndBusinessErrorCodesExplicitly() = runBlocking {
        val cases = listOf(
            Triple(403, """{"code":7001,"msg":"expired"}""", "MIRRORCHYAN_7001" to "过期"),
            Triple(403, """{"code":7002,"msg":"invalid"}""", "MIRRORCHYAN_7002" to "无效"),
            Triple(403, """{"code":7003,"msg":"quota"}""", "MIRRORCHYAN_7003" to "上限"),
            Triple(403, """{"code":7004,"msg":"mismatch"}""", "MIRRORCHYAN_7004" to "不匹配"),
            Triple(403, """{"code":7005,"msg":"blocked"}""", "MIRRORCHYAN_7005" to "封禁"),
            Triple(404, """{"code":8001,"msg":"not found"}""", "MIRRORCHYAN_8001" to "暂无可用更新"),
            Triple(400, """{"code":1001,"msg":"bad params"}""", "MIRRORCHYAN_1001" to "参数不正确"),
            Triple(400, """{"code":8002,"msg":"bad os"}""", "MIRRORCHYAN_8002" to "系统参数错误"),
            Triple(400, """{"code":8003,"msg":"bad arch"}""", "MIRRORCHYAN_8003" to "架构参数错误"),
            Triple(400, """{"code":8004,"msg":"bad channel"}""", "MIRRORCHYAN_8004" to "通道参数错误"),
            Triple(403, """{"code":8009,"msg":"test cdk"}""", "MIRRORCHYAN_8009" to "测试 CDK"),
            Triple(400, """{"code":1,"msg":"自定义业务错误"}""", "MIRRORCHYAN_1" to "自定义业务错误"),
            Triple(500, """{"code":-1,"msg":"internal"}""", "MIRRORCHYAN_-1" to "服务端异常"),
        )
        for ((status, body, expected) in cases) {
            enqueue(body, status = status)
            val failure = runCatching {
                resolveDownload(resource, config, client) { throw AssertionError("Unexpected fallback") }
            }.exceptionOrNull()
            assertTrue("Expected ApiException for $body", failure is ApiException)
            val apiError = failure as ApiException
            assertEquals(expected.first, apiError.code)
            assertTrue("Unexpected message '${apiError.message}' for $body", apiError.message?.contains(expected.second) == true)
            assertFalse(UpdateManager.isNetworkFailure(apiError))
        }
    }

    @Test fun networkErrorsPropagateAsIOExceptionForNetworkNormalization() = runBlocking {
        val timeoutClient = MirrorChyanClient(OkHttpClient.Builder().addInterceptor { _ ->
            throw SocketTimeoutException("timeout")
        }.build())
        val failure = runCatching { timeoutClient.latestArtifact(resource) }.exceptionOrNull()
        assertTrue(failure is IOException)
        assertTrue(UpdateManager.isNetworkFailure(failure!!))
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
