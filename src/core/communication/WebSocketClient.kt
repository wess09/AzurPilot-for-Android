package com.azurpilot.ghio.core.communication

import java.net.Proxy
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicLong
import kotlinx.coroutines.*
import kotlinx.coroutines.channels.BufferOverflow
import kotlinx.coroutines.flow.*
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.serialization.json.*
import okhttp3.*

/**
 * 从协议信封重新实现 AP WebSocket 会话，负责鉴权、请求关联、订阅和断线重连。
 * Implements AP envelopes, authentication, request correlation, subscriptions, and reconnection.
 * 每次连接拥有独立的等待队列，旧目标的响应不能完成新目标的请求。
 * Every connection owns its pending requests; an old target cannot satisfy a new target's request.
 */
class WebSocketClient(
    private val scope: CoroutineScope,
    private val client: OkHttpClient = OkHttpClient.Builder()
        .connectTimeout(5, TimeUnit.SECONDS).readTimeout(0, TimeUnit.MILLISECONDS)
        .pingInterval(20, TimeUnit.SECONDS).retryOnConnectionFailure(false).build(),
    private val requestTimeoutMs: Long = 45_000,
    private val handshakeTimeoutMs: Long = 15_000,
    private val retryDelayMs: Long = 1_000,
    private val heartbeatIntervalMs: Long = 15_000,
) : CommunicationPort {
    private val remoteClient = client.newBuilder().followRedirects(false).followSslRedirects(false).build()
    private val directClient = remoteClient.newBuilder().proxy(Proxy.NO_PROXY).build()
    private val mutex = Mutex()
    private val subscriptionMutex = Mutex()
    private val generation = AtomicLong()
    private val ids = AtomicLong()
    private val _state = MutableStateFlow<ConnectionState>(ConnectionState.Disconnected)
    override val state = _state.asStateFlow()
    private val _events = MutableSharedFlow<ApiEvent>(extraBufferCapacity = 128, onBufferOverflow = BufferOverflow.DROP_OLDEST)
    override val events = _events.asSharedFlow()
    @Volatile private var active: Session? = null
    @Volatile private var desiredSubscription = Subscription()
    private var supervisor: Job? = null

    private class Session(val generation: Long, val endpoint: Endpoint) {
        val ready = CompletableDeferred<Unit>()
        val ended = CompletableDeferred<Throwable?>()
        val pending = ConcurrentHashMap<String, CompletableDeferred<JsonElement>>()
        var sequence: Long? = null
        @Volatile var socket: WebSocket? = null
        @Volatile var authorized = false
        @Volatile var authStarted = false
        var subscription: Subscription? = null
        fun finish(cause: Throwable?) {
            val failure = cause ?: ApiException("DISCONNECTED", "AP connection closed")
            ready.completeExceptionally(failure)
            pending.values.forEach { it.completeExceptionally(failure) }
            pending.clear()
            ended.complete(cause)
        }
    }

    /** 切换目标会先终止旧会话及所有在途请求。 / Switching targets ends the old session and all pending requests first. */
    override suspend fun connect(endpoint: Endpoint) = mutex.withLock {
        closeCurrent()
        val epoch = generation.incrementAndGet()
        _state.value = ConnectionState.Connecting(endpoint.id, 0)
        supervisor = scope.launch(Dispatchers.IO) {
            var attempt = 0
            val failedRoutes = mutableMapOf<String, Long>()
            while (isActive && generation.get() == epoch) {
                _state.value = ConnectionState.Connecting(endpoint.id, attempt)
                val session = Session(epoch, endpoint)
                active = session
                var route: ConnectionRoute? = null
                try {
                    val now = System.nanoTime()
                    failedRoutes.entries.removeAll { now - it.value >= TimeUnit.SECONDS.toNanos(90) }
                    val selected = endpoint.resolve(failedRoutes.keys)
                    route = selected
                    ensureActive()
                    // Loopback must work with a broken system proxy or an offline PAC server.
                    val transport = if (endpoint.local || selected.bypassProxy) directClient else remoteClient
                    val socket = transport.newWebSocket(Request.Builder().url(selected.url).build(), listener(session))
                    session.socket = socket
                    try {
                        withTimeout(handshakeTimeoutMs) { session.ready.await() }
                        subscriptionMutex.withLock {
                            try {
                                applySubscription(session, desiredSubscription)
                            } catch (failure: ApiException) {
                                if (failure.code != "NOT_FOUND" || desiredSubscription.instance == null) throw failure
                                // 旧实例可能在断线期间被删除，先恢复实例列表订阅，再由 Core 重新选择。
                                desiredSubscription = Subscription(topics = setOf("instances"))
                                applySubscription(session, desiredSubscription)
                            }
                        }
                        if (!current(session)) break
                        val connected = ConnectionState.Connected(endpoint.id, selected.transport)
                        _state.value = connected
                        attempt = 0
                        // AP 在业务请求时检查配对是否撤销，WebSocket 控制帧不能代替此检查。
                        coroutineScope {
                            selected.probeTransport?.let { probe ->
                                launch {
                                    while (isActive) {
                                        connected.currentTransport.value = probe()
                                        delay(2_000)
                                    }
                                }
                            }
                            val heartbeat = launch {
                                while (isActive) {
                                    delay(heartbeatIntervalMs)
                                    try { call(session, "system.ping", JsonObject(emptyMap())) }
                                    catch (failure: ApiException) {
                                        if (failure.code == "TIMEOUT") session.finish(ApiException("HEARTBEAT_TIMEOUT", "AP 心跳超时"))
                                        else session.finish(failure)
                                        break
                                    }
                                    catch (failure: Exception) { session.finish(failure); break }
                                }
                            }
                            try { throw session.ended.await() ?: ApiException("DISCONNECTED", "AP connection closed") }
                            finally { heartbeat.cancel() }
                        }
                    } finally {
                        socket.cancel()
                        session.finish(ApiException("DISCONNECTED", "AP connection ended"))
                    }
                } catch (cancelled: CancellationException) {
                    if (cancelled is TimeoutCancellationException && current(session)) {
                        route?.retryKey?.let { failedRoutes[it] = System.nanoTime() }
                        _state.value = ConnectionState.Failed(endpoint.id, "TIMEOUT", "AP handshake timed out")
                    } else throw cancelled
                } catch (failure: Exception) {
                    if (!current(session)) break
                    if (failure is ApiException && failure.code in setOf("AUTH_REQUIRED", "UNAUTHORIZED", "INVALID_PASSWORD")) {
                        _state.value = ConnectionState.AuthenticationRequired(endpoint.id)
                        break
                    }
                    route?.retryKey?.let { failedRoutes[it] = System.nanoTime() }
                    _state.value = ConnectionState.Failed(endpoint.id,
                        (failure as? ApiException)?.code ?: "CONNECTION_FAILED", (failure as? ApiException)?.message ?: "无法连接 AP，请检查网络或远程设备")
                } finally {
                    route?.close()
                    if (active === session) active = null
                }
                attempt++
                delay((retryDelayMs * (1L shl attempt.coerceAtMost(5))).coerceAtMost(30_000))
            }
        }
    }

    override suspend fun disconnect() = mutex.withLock {
        generation.incrementAndGet()
        closeCurrent()
        desiredSubscription = Subscription()
        _state.value = ConnectionState.Disconnected
    }

    private suspend fun closeCurrent() {
        active?.let { it.finish(ApiException("TARGET_CHANGED", "AP target changed")); it.socket?.cancel() }
        supervisor?.cancelAndJoin()
        supervisor = null
        active = null
    }

    private fun current(session: Session) = active === session && generation.get() == session.generation

    private fun listener(session: Session) = object : WebSocketListener() {
        override fun onMessage(webSocket: WebSocket, text: String) {
            if (!current(session)) return
            // OkHttp 可能在 newWebSocket 返回前派发首条消息。
            session.socket = webSocket
            val envelope = runCatching { Json.parseToJsonElement(text).jsonObject }.getOrNull() ?: return
            if (envelope["v"]?.jsonPrimitive?.intOrNull != 1) return
            when (envelope["type"]?.jsonPrimitive?.content) {
                "response" -> {
                    val id = envelope["id"]?.jsonPrimitive?.content ?: return
                    val pending = session.pending.remove(id) ?: return
                    if (envelope["ok"]?.jsonPrimitive?.booleanOrNull == true) {
                        pending.complete(envelope["result"] ?: JsonNull)
                    } else {
                        val error = envelope["error"] as? JsonObject
                        val failure = ApiException(error?.get("code")?.jsonPrimitive?.content ?: "API_ERROR",
                            error?.get("message")?.jsonPrimitive?.content ?: "AP request failed")
                        pending.completeExceptionally(failure)
                        if (session.authorized && failure.code in setOf("AUTH_REQUIRED", "UNAUTHORIZED", "INVALID_PASSWORD")) session.finish(failure)
                    }
                }
                "event" -> {
                    val topic = envelope["topic"]?.jsonPrimitive?.content ?: return
                    val data = envelope["data"] ?: JsonNull
                    val sequence = envelope["seq"]?.jsonPrimitive?.longOrNull
                    val previous = session.sequence
                    if (sequence != null && previous != null && sequence <= previous) return
                    if (sequence != null) session.sequence = sequence
                    if (topic == "session") {
                        if ((data as? JsonObject)?.get("authRequired")?.jsonPrimitive?.booleanOrNull == true) {
                            authenticate(session)
                        } else {
                            session.authorized = true
                            session.ready.complete(Unit)
                        }
                    } else {
                        _events.tryEmit(ApiEvent(session.endpoint.id, topic, sequence, data,
                            sequence != null && previous != null && sequence > previous + 1))
                    }
                }
            }
        }
        override fun onClosing(webSocket: WebSocket, code: Int, reason: String) { webSocket.close(code, null) }
        override fun onClosed(webSocket: WebSocket, code: Int, reason: String) { session.finish(null) }
        override fun onFailure(webSocket: WebSocket, t: Throwable, response: Response?) { session.finish(t) }
    }

    private fun authenticate(session: Session) {
        if (session.authStarted) return
        session.authStarted = true
        val password = session.endpoint.password
        if (password.isNullOrEmpty()) {
            session.finish(ApiException("AUTH_REQUIRED", "AP requires authentication"))
            return
        }
        scope.launch {
            try {
                call(session, "auth.login", buildJsonObject { put("password", password) })
                if (current(session)) { session.authorized = true; session.ready.complete(Unit) }
            } catch (failure: Exception) {
                session.finish(failure)
            }
        }
    }

    override suspend fun request(method: String, params: JsonObject): JsonElement {
        require(method !in setOf("auth.login", "events.subscribe")) { "Session operations belong to Communication" }
        val session = active ?: throw ApiException("OFFLINE", "AP is not connected")
        if (!session.authorized || !current(session)) throw ApiException("OFFLINE", "AP is not connected")
        return call(session, method, params)
    }

    private suspend fun call(session: Session, method: String, params: JsonObject): JsonElement {
        if (!current(session)) throw ApiException("TARGET_CHANGED", "AP target changed")
        val id = ids.incrementAndGet().toString()
        val response = CompletableDeferred<JsonElement>()
        session.pending[id] = response
        try {
            val message = buildJsonObject { put("v", 1); put("type", "request"); put("id", id); put("method", method); put("params", params) }
            if (session.socket?.send(message.toString()) != true) throw ApiException("OFFLINE", "AP is not connected")
            return try {
                withTimeout(requestTimeoutMs) { response.await() }
            } catch (timeout: TimeoutCancellationException) {
                currentCoroutineContext().ensureActive()
                throw ApiException("TIMEOUT", "AP 请求超时 (${requestTimeoutMs}ms)")
            }
        } finally { session.pending.remove(id) }
    }

    /** 每次整体替换订阅，重连只恢复最新一次实例选择。 / Replaces subscriptions and restores only the latest selection after reconnect. */
    override suspend fun subscribe(subscription: Subscription): Unit = subscriptionMutex.withLock {
        require(subscription.topics.all { it in setOf("instances", "overview", "logs", "preview", "statistics", "session") })
        desiredSubscription = subscription
        active?.takeIf { it.authorized && current(it) && it.subscription != subscription }?.let { applySubscription(it, subscription) }
        Unit
    }
    private suspend fun applySubscription(session: Session, subscription: Subscription) {
        call(session, "events.subscribe", buildJsonObject {
            subscription.instance?.let { put("instance", it) }
            put("topics", JsonArray(subscription.topics.sorted().map(::JsonPrimitive)))
        })
        if (current(session)) session.subscription = subscription
    }
}
