package com.azurpilot.ghio.coredevice.privileged

import android.content.Context
import android.os.IBinder
import com.azurpilot.ghio.RemoteService
import com.azurpilot.ghio.domain.RemoteBackend
import kotlinx.coroutines.*
import kotlinx.coroutines.flow.*
import timber.log.Timber

/**
 * 单一 Binder 连接拥有者；换代连接、死亡回调和超时都按连接身份收敛。
 * Sole Binder owner, matching connection generations across callbacks, death notifications, and timeouts.
 */
object RemoteServiceManager {
    private sealed interface State {
        data object Idle : State
        data object Connecting : State
        data class Connected(val service: RemoteService) : State
        data class Failed(val cause: Throwable) : State
    }
    private val lock = Any()
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    private val state = MutableStateFlow<State>(State.Idle)
    private val connectors = mapOf(RemoteBackend.SHIZUKU to ShizukuRemoteServiceConnector, RemoteBackend.ROOT to RootRemoteServiceConnector)
    private var generation = 0L
    private var backend: RemoteBackend? = null
    private var binder: IBinder? = null
    private var death: IBinder.DeathRecipient? = null
    private var timeout: Job? = null

    /** 初始化原生连接材料，不请求权限、不绑定服务。 / Initializes native connection inputs without granting permissions or binding. */
    fun initialize(context: Context, backendProvider: () -> RemoteBackend) {
        ServiceBootLogger.init()
        EmbeddedAdbServiceConnector.initialize(context)
        EmbeddedAdbManager.initialize(context, true)
        ShizukuManager.initSui(context.packageName)
        RemoteAccessCoordinator.initialize(backendProvider)
        RootRemoteServiceConnector.initialize(context)
    }

    fun bind() = synchronized(lock) {
        val selected = RemoteAccessCoordinator.refresh().configuredBackend
        if (backend == selected && (state.value is State.Connecting || serviceOrNull() != null)) return@synchronized
        clear()
        if (!RemoteAccessCoordinator.isGranted(selected)) {
            state.value = State.Failed(IllegalStateException("${selected.display} 尚未授权")); return@synchronized
        }
        backend = selected
        val attempt = generation
        state.value = State.Connecting
        connectors.getValue(selected).connect(object : RemoteServiceConnectorBackend.Callbacks {
            override fun onConnected(backend: RemoteBackend, binder: IBinder) = synchronized(lock) {
                if (attempt != generation || selected != this@RemoteServiceManager.backend) return@synchronized
                try {
                    check(binder.isBinderAlive)
                    val recipient = IBinder.DeathRecipient { fail(attempt, IllegalStateException("设备进程已退出")) }
                    binder.linkToDeath(recipient, 0)
                    this@RemoteServiceManager.binder = binder; death = recipient
                    timeout?.cancel(); timeout = null
                    val service = RemoteService.Stub.asInterface(binder)
                    runCatching { SharedFrameHost.start(service) }
                        .onFailure { Timber.w(it, "SharedFrameHost start failed") }
                    state.value = State.Connected(service)
                    // su 拉起特权进程这一步本身就会让 `su` 落到 libsu 的缓存里，
                    // 也就是授权态已经变了；这里补一次刷新，把新状态推给界面。
                    // Bringing up the privileged process is what caches the su
                    // shell, so the grant just changed; re-read it for the UI.
                    runCatching { RemoteAccessCoordinator.refresh() }
                        .onFailure { Timber.w(it, "grant refresh failed") }
                } catch (failure: Exception) { fail(attempt, failure) }
            }
            override fun onDisconnected(backend: RemoteBackend) { fail(attempt, IllegalStateException("设备连接已断开")) }
            override fun onError(backend: RemoteBackend, throwable: Throwable) { fail(attempt, throwable) }
        })
        timeout = scope.launch {
            delay(30_000)
            synchronized(lock) { if (attempt == generation && state.value == State.Connecting) fail(attempt, IllegalStateException("设备连接超时")) }
        }
    }

    private fun fail(attempt: Long, cause: Throwable) = synchronized(lock) {
        if (attempt != generation) return@synchronized
        clear(); state.value = State.Failed(cause)
    }
    private fun clear() {
        generation++
        timeout?.cancel(); timeout = null
        val oldBinder = binder; val oldDeath = death; val oldBackend = backend
        binder = null; death = null; backend = null
        if (oldBinder != null && oldDeath != null) runCatching { oldBinder.unlinkToDeath(oldDeath, 0) }
        SharedFrameHost.stop()
        if (oldBackend != null) runCatching { connectors.getValue(oldBackend).disconnect(oldBinder) }
    }
    fun unbind() = synchronized(lock) { clear(); state.value = State.Idle }
    fun serviceOrNull(): RemoteService? = (state.value as? State.Connected)?.service?.takeIf { it.asBinder().isBinderAlive }

    /** 请求者只等待当前连接；任何失败都原样返回上层。 / Waits for the current connection and propagates failures to its owner. */
    suspend fun getInstance(timeoutMs: Long = 35_000): RemoteService {
        bind()
        return withTimeout(timeoutMs) {
            when (val result = state.first { it is State.Connected || it is State.Failed }) {
                is State.Connected -> result.service
                is State.Failed -> throw result.cause
                else -> error("Invalid device connection state")
            }
        }
    }
}
