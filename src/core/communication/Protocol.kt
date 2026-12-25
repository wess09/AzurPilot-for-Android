package com.azurpilot.ghio.core.communication

import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject

/**
 * 一个 AP 连接目标；本机与远程使用同一协议，凭据不得写入日志或状态快照。
 * An AP connection target. Local and remote share one protocol; credentials stay out of logs and snapshots.
 */
class Endpoint(val id: String, val url: String, internal val password: String? = null, val local: Boolean = false,
               private val resolver: (suspend (Set<String>) -> ConnectionRoute)? = null) {
    init {
        require(id.isNotBlank())
        val uri = java.net.URI(url)
        require(uri.rawUserInfo == null && uri.rawFragment == null && uri.rawQuery == null)
        require(uri.path.endsWith("/api/v1/ws"))
        if (local) {
            require(uri.scheme in setOf("ws", "wss") && uri.host in setOf("127.0.0.1", "localhost", "[::1]", "::1"))
        } else {
            require(uri.scheme == "wss" && !uri.host.isNullOrBlank())
        }
    }
    override fun toString(): String = "Endpoint(id=$id, local=$local)"
    internal suspend fun resolve(excluded: Set<String> = emptySet()): ConnectionRoute =
        resolver?.invoke(excluded) ?: ConnectionRoute(url)
}

/** 单次 WebSocket 会话使用的路径，P2P 路径结束时释放本地转发。 / A WebSocket route that releases its P2P proxy when the session ends. */
class ConnectionRoute internal constructor(
    val url: String,
    internal val retryKey: String? = null,
    internal val bypassProxy: Boolean = false,
    internal val transport: String? = null,
    internal val probeTransport: (suspend () -> String)? = null,
    private val release: () -> Unit = {},
) : AutoCloseable {
    init {
        val uri = java.net.URI(url)
        require(uri.scheme in setOf("ws", "wss") && uri.host != null && uri.rawUserInfo == null &&
            uri.rawQuery == null && uri.rawFragment == null && uri.path.endsWith("/api/v1/ws"))
    }

    override fun close() = release()
}

/** 连接状态不承载 AP 业务状态。 / Connection state contains no AP business state. */
sealed interface ConnectionState {
    data object Disconnected : ConnectionState
    data class Connecting(val target: String, val attempt: Int) : ConnectionState
    data class Connected(val target: String, val transport: String? = null) : ConnectionState {
        // Route changes do not start a new WebSocket session or reload AP data.
        internal val currentTransport = kotlinx.coroutines.flow.MutableStateFlow(transport)
    }
    data class AuthenticationRequired(val target: String) : ConnectionState
    data class Failed(val target: String, val code: String, val message: String) : ConnectionState
}

/** AP 返回的失败保持原始错误码。 / AP failures preserve their original error code. */
class ApiException(val code: String, override val message: String) : Exception(message)

/** 标准事件原样传递；丢帧提示由调用方触发重新读取。 / Standard event payload; callers reload snapshots when a gap is reported. */
data class ApiEvent(val target: String, val topic: String, val sequence: Long?, val data: JsonElement, val resync: Boolean)

/** 全连接只有一个订阅所有者，切换实例时整体更新。 / One subscription owner per connection, replaced on instance changes. */
data class Subscription(val instance: String? = null, val topics: Set<String> = emptySet())

/** 通讯端口只处理协议，不触碰 Runtime、ML、设备或业务设置。 / Protocol-only port without runtime, ML, device, or business-setting ownership. */
interface CommunicationPort {
    val state: kotlinx.coroutines.flow.StateFlow<ConnectionState>
    val events: kotlinx.coroutines.flow.SharedFlow<ApiEvent>
    suspend fun connect(endpoint: Endpoint)
    suspend fun disconnect()
    suspend fun request(method: String, params: JsonObject = JsonObject(emptyMap())): JsonElement
    suspend fun subscribe(subscription: Subscription)
}
