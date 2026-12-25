package com.azurpilot.ghio.core.communication

import java.io.IOException
import java.util.concurrent.CopyOnWriteArrayList
import java.util.concurrent.TimeUnit
import kotlinx.coroutines.*
import kotlinx.serialization.json.*
import mockwebserver3.MockResponse
import mockwebserver3.MockWebServer
import okhttp3.OkHttpClient
import okhttp3.tls.HandshakeCertificates
import okhttp3.tls.HeldCertificate
import kotlin.test.*

/** 验证配对注册、直连选择、P2P 和 Cloudflare 兜底。 / Exercises pairing, direct route selection, P2P, and Cloudflare fallback. */
class PairingClientTest {
    private val device = "device_0123456789abcdef"
    private val token = "a".repeat(43)
    private val payload = "azurpilot://pair?secret=" + "b".repeat(32)
    private class Fixture : AutoCloseable {
        private val certificate = HeldCertificate.Builder().commonName("localhost").addSubjectAlternativeName("localhost").build()
        private val serverTls = HandshakeCertificates.Builder().heldCertificate(certificate).build()
        private val clientTls = HandshakeCertificates.Builder().addTrustedCertificate(certificate.certificate).build()
        val registry = MockWebServer().apply { useHttps(serverTls.sslSocketFactory()); start() }
        val tunnel = MockWebServer().apply { useHttps(serverTls.sslSocketFactory()); start() }
        val directProbes = CopyOnWriteArrayList<String>()
        val http = OkHttpClient.Builder().sslSocketFactory(clientTls.sslSocketFactory(), clientTls.trustManager)
            .addInterceptor { chain ->
                val request = chain.request()
                if (!request.url.isHttps && request.url.host.contains(':')) {
                    directProbes.add(request.url.host)
                    chain.proceed(request.newBuilder().url(tunnel.url("/healthz")).build())
                } else chain.proceed(request)
            }.build()
        val base = registry.url("/").toString().trimEnd('/')
        val client = PairingClient(http, base, tunnelTimeoutMs = 2000, pollIntervalMs = 10)
        fun enqueue(server: MockWebServer, body: JsonObject, code: Int = 200) {
            server.enqueue(MockResponse.Builder().code(code).addHeader("Content-Type", "application/json").body(body.toString()).build())
        }
        override fun close() { registry.close(); tunnel.close(); http.connectionPool.evictAll(); http.dispatcher.executorService.shutdown() }
    }
    private fun record(address: String? = null, candidates: List<String> = emptyList(), p2p: Boolean = false) = buildJsonObject {
        put("device_id", device); address?.let { put("tunnel_url", it) }
        put("p2p", p2p)
        put("endpoints", buildJsonArray { candidates.forEach { url -> add(buildJsonObject { put("url", url) }) } })
    }
    private fun health(id: String = device) = buildJsonObject { put("status", "ok"); put("protocolVersion", 1); put("device_id", id) }
    private fun entry(base: String) = base.replaceFirst("https://", "wss://") + "/d/$device/api/v1/ws"

    @Test fun parallelPeersKeepOnlyTheFirstHealthyDevice(): Unit = runBlocking {
        Fixture().use { f ->
            MockWebServer().use { slow ->
                MockWebServer().use { ready ->
                    slow.start()
                    ready.start()
                    f.enqueue(f.registry, record(p2p = true))
                    slow.enqueue(MockResponse.Builder().headersDelay(8, TimeUnit.SECONDS).body("{}").build())
                    f.enqueue(ready, health())
                    val closed = CopyOnWriteArrayList<Int>()
                    val client = PairingClient(f.http, f.base, easyTierOnly = true, openPeer = { _, _ ->
                        listOf(slow.port, ready.port, -1).map { port ->
                            object : PeerTransport {
                                override val localUrl = "http://127.0.0.1:$port/"
                                override fun close() { closed.add(port) }
                            }
                        }
                    })
                    withTimeout(4000) {
                        client.endpoint("pc", entry(f.base), token, false).resolve().use { route ->
                            assertEquals("ws://127.0.0.1:${ready.port}/api/v1/ws", route.url)
                            assertEquals(listOf(slow.port, -1), closed.toList())
                        }
                    }
                    assertEquals(listOf(slow.port, -1, ready.port), closed.toList())
                }
            }
        }
    }

    @Test fun easyTierOnlyNeverProbesDirectOrTunnelEvenWhenPeerFails(): Unit = runBlocking {
        Fixture().use { f ->
            val direct = "http://[2606:4700::1234]:25548/"
            val activeTunnel = f.tunnel.url("/").toString()
            f.enqueue(f.tunnel, health())
            var attempts = 0
            val client = PairingClient(f.http, f.base, easyTierOnly = true, openPeer = { _, _ ->
                attempts++
                throw IOException("no peer")
            })
            val endpoint = client.endpoint("pc", entry(f.base), token, false)
            for (enabled in listOf(true, false)) {
                f.enqueue(f.registry, record(activeTunnel, listOf(direct), p2p = enabled))
                val error = assertFailsWith<ApiException> { endpoint.resolve(setOf("p2p")) }
                assertEquals(if (enabled) "EASYTIER_FAILED" else "EASYTIER_UNAVAILABLE", error.code)
            }
            assertEquals(1, attempts)
            assertTrue(f.directProbes.isEmpty())
            assertEquals(0, f.tunnel.requestCount)
            assertEquals(2, f.registry.requestCount)
        }
    }

    @Test fun prefersPublicIpv6BeforeP2pOrCloudflare(): Unit = runBlocking {
        Fixture().use { f ->
            val address = "http://[2606:4700::1234]:25548/"
            f.enqueue(f.registry, record(f.tunnel.url("/").toString(), listOf("http://[fd00::1234]/", address), p2p = true))
            f.enqueue(f.tunnel, health())
            val client = PairingClient(f.http, f.base, openPeer = { _, _ -> error("Direct should win") })
            val endpoint = client.endpoint("pc", entry(f.base), token, false)
            assertEquals("ws://[2606:4700::1234]:25548/api/v1/ws", endpoint.resolve().url)
            assertEquals(listOf("2606:4700::1234"), f.directProbes)
            assertEquals(1, f.registry.requestCount)
            assertNull(f.tunnel.takeRequest().headers["Authorization"])
        }
    }

    @Test fun rejectsMismatchedDirectProbeAndClosesP2pWithTheRoute(): Unit = runBlocking {
        Fixture().use { f ->
            MockWebServer().use { peer ->
                peer.start(java.net.InetAddress.getByName("127.0.0.1"), 0)
                val direct = "http://[2606:4700::1234]:25548/"
                val record = record(f.tunnel.url("/").toString(), listOf(direct), p2p = true)
                f.enqueue(f.registry, record)
                f.enqueue(f.tunnel, health("wrong_device_123456"))
                f.enqueue(f.registry, buildJsonObject { put("id", "signal-id") })
                f.enqueue(f.registry, buildJsonObject { put("answer", "answer-sdp") })
                f.enqueue(peer, health())
                var closed = false
                val client = PairingClient(f.http, f.base, openPeer = { _, signaling ->
                    assertEquals("answer-sdp", signaling.answer(signaling.offer("offer-sdp")))
                    listOf(object : PeerTransport {
                        override val localUrl = "http://127.0.0.1:${peer.port}/"
                        override fun close() { closed = true }
                    })
                })
                val endpoint = client.endpoint("pc", entry(f.base), token, false)
                endpoint.resolve().use { route ->
                    assertEquals("ws://127.0.0.1:${peer.port}/api/v1/ws", route.url)
                    assertFalse(closed)
                    assertEquals("EasyTier", route.transport)
                    val probe = requireNotNull(route.probeTransport)
                    for ((path, label) in listOf("relay" to "Relay", "direct" to "P2P", "relay" to "Relay", "unknown" to "EasyTier")) {
                        f.enqueue(peer, buildJsonObject { put("path", path) })
                        assertEquals(label, probe())
                    }
                    peer.enqueue(MockResponse(code = 404))
                    assertEquals("EasyTier", probe())
                }
                assertTrue(closed)
                assertEquals(listOf("/api/v1/devices/$device/resolve", "/api/v1/devices/$device/signal",
                    "/api/v1/devices/$device/signal/signal-id"), (1..3).map { f.registry.takeRequest().url.encodedPath })
                f.enqueue(f.registry, record)
                f.enqueue(f.tunnel, health())
                assertEquals(f.tunnel.url("/api/v1/ws").toString().replaceFirst("https://", "wss://"),
                    endpoint.resolve(setOf(direct, "p2p")).url)
            }
        }
    }

    @Test fun failedEasyTierUsesAlreadyRunningTunnel(): Unit = runBlocking {
        Fixture().use { f ->
            var attempted = false
            val client = PairingClient(f.http, f.base, openPeer = { credential, _ ->
                assertEquals(token, credential)
                attempted = true
                throw IOException("no direct peer")
            })
            f.enqueue(f.registry, record(f.tunnel.url("/").toString(), p2p = true))
            f.enqueue(f.tunnel, health())
            client.endpoint("pc", entry(f.base), token, false).resolve().use {
                assertEquals(f.tunnel.url("/api/v1/ws").toString().replaceFirst("https://", "wss://"), it.url)
            }
            assertTrue(attempted)
            assertEquals(1, f.registry.requestCount)
        }
    }

    @Test fun failedP2pWakesTheCloudflareTunnel(): Unit = runBlocking {
        Fixture().use { f ->
            val client = PairingClient(f.http, f.base, tunnelTimeoutMs = 2_000, pollIntervalMs = 10,
                openPeer = { _, _ -> throw IOException("P2P unreachable") })
            f.enqueue(f.registry, record(p2p = true))
            f.enqueue(f.registry, buildJsonObject {})
            f.enqueue(f.registry, record(f.tunnel.url("/").toString(), p2p = true))
            f.enqueue(f.tunnel, health())
            assertEquals(f.tunnel.url("/api/v1/ws").toString().replaceFirst("https://", "wss://"),
                client.endpoint("pc", entry(f.base), token, false).resolve().url)
            assertEquals(listOf("/api/v1/devices/$device/resolve", "/api/v1/devices/$device/fallback",
                "/api/v1/devices/$device/resolve"), (1..3).map { f.registry.takeRequest().url.encodedPath })
        }
    }

    @Test fun claimsOnlyTheStandardQrAndKeepsTheStableIdentity(): Unit = runBlocking {
        Fixture().use { f ->
            f.enqueue(f.registry, buildJsonObject { put("device_id", device); put("url", "${f.base}/d/$device/"); put("access_token", token); put("name", "PC") })
            val paired = f.client.claimQr(payload)
            assertEquals(entry(f.base), paired.entry); assertEquals("PC", paired.name)
            assertFalse(paired.toString().contains(token))
            val request = f.registry.takeRequest()
            assertEquals("/api/v1/pairings/claim", request.url.encodedPath)
            assertEquals("POST", request.method)
            assertEquals(buildJsonObject { put("scan_secret", "b".repeat(32)) }, Json.parseToJsonElement(request.body!!.utf8()))
            assertEquals("INVALID_QR", assertFailsWith<ApiException> { f.client.claimQr("https://evil.invalid/?secret=abc") }.code)
            assertEquals(1, f.registry.requestCount)
        }
    }

    @Test fun rejectsExpiredQrAndAnEntryOutsideTheRegistry(): Unit = runBlocking {
        Fixture().use { f ->
            f.enqueue(f.registry, buildJsonObject { put("error", token) }, 410)
            val expired = assertFailsWith<ApiException> { f.client.claimQr(payload) }
            assertEquals("PAIRING_UNAVAILABLE", expired.code); assertFalse(expired.message.contains(token))
            f.enqueue(f.registry, buildJsonObject { put("device_id", device); put("url", "https://evil.invalid/d/$device/"); put("access_token", token) })
            assertEquals("INVALID_RESPONSE", assertFailsWith<ApiException> { f.client.claimQr(payload) }.code)
        }
    }

    @Test fun wakesAColdTunnelAndChecksHealthWithoutSendingCredentials(): Unit = runBlocking {
        Fixture().use { f ->
            f.enqueue(f.registry, record())
            f.enqueue(f.registry, buildJsonObject { put("requested", true) })
            f.enqueue(f.registry, record(f.tunnel.url("/").toString()))
            f.enqueue(f.tunnel, health())
            val endpoint = f.client.endpoint("pc", entry(f.base), token, false)
            assertEquals(f.tunnel.url("/api/v1/ws").toString().replaceFirst("https://", "wss://"), endpoint.resolve().url)
            assertEquals(listOf("/api/v1/devices/$device/resolve", "/api/v1/devices/$device/fallback", "/api/v1/devices/$device/resolve"),
                (1..3).map { f.registry.takeRequest().url.encodedPath })
            val probe = f.tunnel.takeRequest()
            assertEquals("/healthz", probe.url.encodedPath)
            assertNull(probe.headers["Authorization"]); assertFalse(probe.toString().contains(token))
        }
    }

    @Test fun staleTunnelRequestsFallbackAndEveryReconnectResolvesAgain(): Unit = runBlocking {
        Fixture().use { f ->
            val address = f.tunnel.url("/").toString()
            f.enqueue(f.registry, record(address)); f.enqueue(f.tunnel, buildJsonObject {}, 503)
            f.enqueue(f.registry, buildJsonObject {})
            f.enqueue(f.registry, record(address)); f.enqueue(f.tunnel, health())
            f.enqueue(f.registry, record(address)); f.enqueue(f.tunnel, health())
            val endpoint = f.client.endpoint("pc", entry(f.base), token, false)
            endpoint.resolve(); endpoint.resolve()
            assertEquals(4, f.registry.requestCount); assertEquals(3, f.tunnel.requestCount)
            assertEquals("POST", (1..2).map { f.registry.takeRequest() }.last().method)
        }
    }

    @Test fun neverAuthenticatesToAMismatchedOrInsecureTunnel(): Unit = runBlocking {
        Fixture().use { f ->
            f.enqueue(f.registry, record(f.tunnel.url("/").toString())); f.enqueue(f.tunnel, health("another_device_123456"))
            assertEquals("IDENTITY_MISMATCH", assertFailsWith<ApiException> { f.client.endpoint("pc", entry(f.base), token, false).resolve() }.code)
            assertEquals(1, f.tunnel.requestCount)
            f.enqueue(f.registry, record("http://localhost/"))
            assertEquals("INVALID_TUNNEL", assertFailsWith<ApiException> { f.client.endpoint("pc", entry(f.base), token, false).resolve() }.code)
            assertEquals(1, f.tunnel.requestCount)
        }
    }

    @Test fun doesNotFollowClaimRedirectsOrLeakTheScanSecret(): Unit = runBlocking {
        Fixture().use { f ->
            f.registry.enqueue(MockResponse.Builder().code(307).addHeader("Location", f.tunnel.url("/steal")).build())
            assertEquals("HTTP_307", assertFailsWith<ApiException> { f.client.claimQr(payload) }.code)
            assertEquals(0, f.tunnel.requestCount)
        }
    }

    @Test fun cancellationInterruptsAnUnresponsiveRegistry(): Unit = runBlocking {
        Fixture().use { f ->
            f.registry.enqueue(MockResponse.Builder().headersDelay(2, TimeUnit.SECONDS).body("{}").build())
            val job = launch { f.client.endpoint("pc", entry(f.base), token, false).resolve() }
            withContext(Dispatchers.IO) { assertNotNull(f.registry.takeRequest(1, TimeUnit.SECONDS)) }
            withTimeout(500) { job.cancelAndJoin() }
            assertTrue(job.isCancelled)
        }
    }

    @Test fun rejectsNonCloudflareRemoteEndpointAndClearsLocalPassword(): Unit = runBlocking {
        Fixture().use { f ->
            assertFailsWith<IllegalArgumentException> {
                f.client.endpoint("lan", "ws://192.168.1.4:22267/api/v1/ws", "secret", false)
            }
            assertFailsWith<IllegalArgumentException> {
                f.client.endpoint("direct", "wss://192.168.1.4:22267/api/v1/ws", "secret", false)
            }
            val local = f.client.endpoint("local", "ws://127.0.0.1:25548/api/v1/ws", "ignored", true)
            assertTrue(local.local)
            assertNull(local.password)
        }
    }
}
