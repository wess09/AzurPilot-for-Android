package com.azurpilot.ghio.core.communication

import java.util.concurrent.CopyOnWriteArrayList
import java.util.concurrent.TimeUnit
import kotlinx.coroutines.*
import kotlinx.coroutines.flow.first
import kotlinx.serialization.json.*
import mockwebserver3.MockResponse
import mockwebserver3.MockWebServer
import okhttp3.OkHttpClient
import okhttp3.Response
import okhttp3.WebSocket
import okhttp3.WebSocketListener
import okhttp3.tls.HandshakeCertificates
import okhttp3.tls.HeldCertificate
import kotlin.test.*

/**
 * 用真实 WebSocket 对端验证协议、鉴权、切换目标及请求取消。
 * Verifies envelopes, authentication, target switching, and cancellation against a real WebSocket peer.
 */
class WebSocketClientTest {
    private class Peer(private val password: String? = null) : WebSocketListener() {
        @Volatile var revoked = false
        @Volatile var deletedInstance: String? = null
        val calls = CopyOnWriteArrayList<JsonObject>()
        @Volatile var socket: WebSocket? = null
        override fun onOpen(webSocket: WebSocket, response: Response) {
            socket = webSocket
            event("session", buildJsonObject { put("authRequired", password != null) })
        }
        override fun onMessage(webSocket: WebSocket, text: String) {
            val call = Json.parseToJsonElement(text).jsonObject
            calls += call
            val method = call.getValue("method").jsonPrimitive.content
            val params = call.getValue("params").jsonObject
            if (method == "hold") return
            val missing = method == "events.subscribe" &&
                deletedInstance != null && params["instance"]?.jsonPrimitive?.content == deletedInstance
            val accepted = !missing && !revoked && (method != "auth.login" || params["password"]?.jsonPrimitive?.content == password)
            webSocket.send(buildJsonObject {
                put("v", 1); put("type", "response"); put("id", call.getValue("id")); put("ok", accepted)
                if (!accepted) put("error", buildJsonObject {
                    put("code", if (missing) "NOT_FOUND" else "UNAUTHORIZED")
                    put("message", if (missing) "Instance deleted" else "Invalid credentials")
                })
                else put("result", when (method) {
                    "array" -> buildJsonArray { add("one"); add("two") }
                    "echo" -> params
                    else -> buildJsonObject {}
                })
            }.toString())
        }
        fun event(topic: String, data: JsonElement, seq: Long? = null) {
            socket!!.send(buildJsonObject {
                put("v", 1); put("type", "event"); put("topic", topic); put("data", data)
                seq?.let { put("seq", it) }
            }.toString())
        }
    }
    private class Fixture(
        password: String? = null,
        private val certificate: HeldCertificate = HeldCertificate.Builder().commonName("localhost").addSubjectAlternativeName("localhost").build(),
    ) : AutoCloseable {
        private val serverTls = HandshakeCertificates.Builder().heldCertificate(certificate).build()
        private val clientTls = HandshakeCertificates.Builder().addTrustedCertificate(certificate.certificate).build()
        val peer = Peer(password)
        val server = MockWebServer().apply { useHttps(serverTls.sslSocketFactory()); enqueue(MockResponse.Builder().webSocketUpgrade(peer).build()); start() }
        val http = OkHttpClient.Builder().sslSocketFactory(clientTls.sslSocketFactory(), clientTls.trustManager)
            .connectTimeout(5, TimeUnit.SECONDS).readTimeout(0, TimeUnit.MILLISECONDS)
            .pingInterval(20, TimeUnit.SECONDS).retryOnConnectionFailure(false).build()
        val scope = CoroutineScope(SupervisorJob() + Dispatchers.Default)
        val client = WebSocketClient(scope, http, requestTimeoutMs = 500, handshakeTimeoutMs = 1500, retryDelayMs = 10)
        fun trust(other: Fixture) = this
        val cert: HeldCertificate get() = certificate
        fun endpoint(password: String? = null, id: String = "test") = Endpoint(id,
            server.url("/api/v1/ws").toString().replaceFirst("https://", "wss://"), password)
        suspend fun connect(password: String? = null) {
            client.connect(endpoint(password))
            withTimeout(3000) { client.state.first { it is ConnectionState.Connected } }
        }
        override fun close() { runBlocking { client.disconnect() }; scope.cancel(); server.close(); http.connectionPool.evictAll(); http.dispatcher.executorService.shutdown() }
    }

    @Test fun preservesArrayResponsesAndCorrelatesConcurrentRequests(): Unit = runBlocking {
        Fixture().use { fixture ->
            fixture.connect()
            assertEquals(buildJsonArray { add("one"); add("two") }, fixture.client.request("array"))
            coroutineScope {
                (1..20).map { index -> async {
                    val params = buildJsonObject { put("index", index) }
                    assertEquals(params, fixture.client.request("echo", params))
                } }.awaitAll()
            }
        }
    }

    @Test fun authenticatesBeforeSubscribingAndNeverPrintsCredentials(): Unit = runBlocking {
        Fixture("secret").use { fixture ->
            fixture.client.subscribe(Subscription("ap", setOf("overview", "logs")))
            fixture.connect("secret")
            assertEquals(listOf("auth.login", "events.subscribe"), fixture.peer.calls.map { it.getValue("method").jsonPrimitive.content })
            assertFalse(fixture.endpoint("secret").toString().contains("secret"))
            assertEquals(JsonPrimitive("ap"), fixture.peer.calls.last().getValue("params").jsonObject["instance"])
        }
    }

    @Test fun requestsAuthenticationWithoutRepeatedLoginAttempts(): Unit = runBlocking {
        Fixture("secret").use { fixture ->
            fixture.client.connect(fixture.endpoint())
            withTimeout(3000) { fixture.client.state.first { it is ConnectionState.AuthenticationRequired } }
            assertTrue(fixture.peer.calls.isEmpty())
        }
    }

    @Test fun connectsWhenRememberedInstanceWasDeleted(): Unit = runBlocking {
        Fixture().use { fixture ->
            fixture.peer.deletedInstance = "deleted"
            fixture.client.subscribe(Subscription("deleted", setOf("instances", "overview")))
            fixture.connect()
            val subscriptions = fixture.peer.calls.map { it.getValue("params").jsonObject }
            assertEquals(2, subscriptions.size)
            assertEquals(JsonPrimitive("deleted"), subscriptions.first()["instance"])
            assertNull(subscriptions.last()["instance"])
            assertEquals(buildJsonArray { add("instances") }, subscriptions.last()["topics"])
        }
    }

    @Test fun disconnectFailsPendingRequestsAndAllowsCleanReconnect(): Unit = runBlocking {
        Fixture().use { fixture ->
            fixture.connect()
            val pending = async { runCatching { fixture.client.request("hold") } }
            withTimeout(3000) { while (fixture.peer.calls.none { it["method"] == JsonPrimitive("hold") }) delay(5) }
            fixture.client.disconnect()
            assertIs<ApiException>(pending.await().exceptionOrNull())
            assertEquals(ConnectionState.Disconnected, fixture.client.state.value)
            assertFailsWith<ApiException> { fixture.client.request("echo") }
        }
    }

    @Test fun requestTimeoutDoesNotPoisonFollowingRequests(): Unit = runBlocking {
        Fixture().use { fixture ->
            fixture.connect()
            val failure = assertFailsWith<ApiException> { fixture.client.request("hold") }
            assertEquals("TIMEOUT", failure.code)
            assertEquals(JsonObject(emptyMap()), fixture.client.request("echo"))
        }
    }

    @Test fun reportsSequenceGapsAndRejectsDuplicateEvents(): Unit = runBlocking {
        Fixture().use { fixture ->
            fixture.connect()
            val received = CopyOnWriteArrayList<ApiEvent>()
            val collector = launch(start = CoroutineStart.UNDISPATCHED) { fixture.client.events.collect { received += it } }
            fixture.peer.event("logs", JsonNull, 1)
            fixture.peer.event("logs", JsonNull, 1)
            fixture.peer.event("logs", JsonNull, 3)
            withTimeout(3000) { while (received.size < 2) delay(5) }
            assertEquals(listOf(1L, 3L), received.map { it.sequence })
            assertTrue(received.last().resync)
            collector.cancelAndJoin()
        }
    }

    @Test fun heartbeatDetectsRevocationWithoutRetryingTheRevokedCredential(): Unit = runBlocking {
        Fixture("paired-token").use { fixture ->
            val client = WebSocketClient(fixture.scope, fixture.http, requestTimeoutMs = 500, handshakeTimeoutMs = 1500, retryDelayMs = 10, heartbeatIntervalMs = 30)
            try {
                client.connect(fixture.endpoint("paired-token"))
                withTimeout(3000) { client.state.first { it is ConnectionState.Connected } }
                fixture.peer.revoked = true
                withTimeout(3000) { client.state.first { it is ConnectionState.AuthenticationRequired } }
                delay(100)
                assertEquals(1, fixture.peer.calls.count { it["method"] == JsonPrimitive("auth.login") })
                assertTrue(fixture.peer.calls.any { it["method"] == JsonPrimitive("system.ping") })
                assertEquals(1, fixture.server.requestCount)
            } finally { client.disconnect() }
        }
    }

    @Test fun transportFailureResolvesTheNewTunnelAndRestoresTheSubscription(): Unit = runBlocking {
        Fixture("token").use { first -> Fixture("token", first.cert).use { second ->
            var resolutions = 0
            val endpoint = Endpoint("stable", first.endpoint().url, "token", false) {
                if (++resolutions == 1) ConnectionRoute(first.endpoint().url, retryKey = "direct")
                else {
                    assertEquals(setOf("direct"), it)
                    ConnectionRoute(second.endpoint().url)
                }
            }
            first.client.subscribe(Subscription("ap", setOf("logs")))
            first.client.connect(endpoint)
            withTimeout(3000) { first.client.state.first { it is ConnectionState.Connected } }
            first.peer.socket!!.close(1001, "tunnel changed")
            withTimeout(3000) { while (second.peer.calls.none { it["method"] == JsonPrimitive("events.subscribe") }) delay(5) }
            assertEquals(2, resolutions)
            assertEquals(listOf("auth.login", "events.subscribe"), second.peer.calls.map { it.getValue("method").jsonPrimitive.content })
            assertEquals(JsonPrimitive("ap"), second.peer.calls.last().getValue("params").jsonObject["instance"])
        } }
    }

    @Test fun localSessionIgnoresUnreachableProxy(): Unit = runBlocking {
        Fixture().use { fixture ->
            val blocked = java.net.Proxy(java.net.Proxy.Type.HTTP, java.net.InetSocketAddress("127.0.0.1", 1))
            val http = fixture.http.newBuilder().proxy(blocked).build()
            val client = WebSocketClient(fixture.scope, http, retryDelayMs = 50)
            try {
                client.connect(Endpoint("local", fixture.endpoint().url, local = true))
                withTimeout(3000) { client.state.first { it is ConnectionState.Connected } }
                assertEquals(buildJsonObject {}, client.request("system.ping"))
            } finally {
                client.disconnect()
            }
        }
    }

    @Test fun rejectsNonLocalPlaintextWebSocket() {
        assertFailsWith<IllegalArgumentException> {
            Endpoint("lan", "ws://192.168.1.4:22267/api/v1/ws", null, local = false)
        }
        val loopback = Endpoint("local", "ws://127.0.0.1:25548/api/v1/ws", null, local = true)
        assertTrue(loopback.local)
    }

    @Test fun requestTimeoutThrowsApiExceptionInsteadOfCancellation(): Unit = runBlocking {
        Fixture().use { fixture ->
            val client = WebSocketClient(fixture.scope, fixture.http, requestTimeoutMs = 80, handshakeTimeoutMs = 1500, retryDelayMs = 50, heartbeatIntervalMs = 5_000)
            try {
                client.connect(fixture.endpoint())
                withTimeout(3000) { client.state.first { it is ConnectionState.Connected } }
                val failure = assertFailsWith<ApiException> {
                    client.request("hold")
                }
                assertEquals("TIMEOUT", failure.code)
            } finally {
                client.disconnect()
            }
        }
    }
}
