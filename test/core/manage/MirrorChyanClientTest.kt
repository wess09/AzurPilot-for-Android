package com.azurpilot.ghio.core.manage

import kotlinx.coroutines.runBlocking
import mockwebserver3.MockResponse
import mockwebserver3.MockWebServer
import kotlin.test.*

/** 验证独立版本查询、业务错误及完整包材料校验。 / Verifies independent metadata checks, business errors, and full-package verification material. */
class MirrorChyanClientTest {
    @Test fun `checks latest without credentials or release catalogue`(): Unit = runBlocking {
        MockWebServer().use { server ->
            server.start()
            server.enqueue(MockResponse.Builder().body("""{"code":0,"data":{"version_name":"v1.3.330"}}""").build())
            val latest = MirrorChyanClient(endpoint = server.url("/api/resources").toString()).latest(MirrorChyanResource.UPDATE_ARM64)
            assertEquals("v1.3.330", latest.artifact?.version)
            assertEquals("", latest.artifact?.url)
            val request = server.takeRequest().url
            assertEquals("/api/resources/AzurPilotAndroidUpdate/latest", request.encodedPath)
            assertEquals("android", request.queryParameter("os"))
            assertEquals("arm64", request.queryParameter("arch"))
            assertEquals("AzurPilotAndroid", request.queryParameter("user_agent"))
            assertNull(request.queryParameter("cdk"))
            assertNull(request.queryParameter("current_version"))
        }
    }

    @Test fun `parses HTTP business errors and rejects unverified downloads`(): Unit = runBlocking {
        MockWebServer().use { server ->
            server.start()
            val client = MirrorChyanClient(endpoint = server.url("/api/resources").toString())
            server.enqueue(MockResponse.Builder().code(403).body("""{"code":7001}""").build())
            assertEquals(MirrorChyanNotice.EXPIRED, client.latest(MirrorChyanResource.RUNTIME_ARM64).notice)
            server.enqueue(MockResponse.Builder().body("""{"code":0,"data":{"version_name":"release","url":"https://example.invalid/file","filesize":20,"sha256":"invalid","update_type":"full"}}""").build())
            assertNull(client.latest(MirrorChyanResource.RUNTIME_ARM64, "test-only-key").artifact)
            server.enqueue(MockResponse.Builder().body("<html>offline</html>").build())
            assertEquals(MirrorChyanNotice.FAILED, client.latest(MirrorChyanResource.RUNTIME_ARM64).notice)
        }
    }

    @Test fun `accepts Mirror metadata without GitHub hash or size`(): Unit = runBlocking {
        MockWebServer().use { server ->
            server.start()
            val sha = "a".repeat(64)
            server.enqueue(MockResponse.Builder().body("""{"code":0,"data":{"version_name":"release","url":"https://example.invalid/file","filesize":20,"sha256":"$sha","update_type":"full"}}""").build())
            val artifact = MirrorChyanClient(endpoint = server.url("/").toString()).latest(MirrorChyanResource.RUNTIME_ARM64, "test-only-key").artifact
            assertEquals(sha, artifact?.sha256)
            assertEquals(20L, artifact?.size)
            assertTrue(artifact?.mirrorChyan == true)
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
