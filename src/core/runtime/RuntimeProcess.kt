package com.azurpilot.ghio.core.runtime

import java.io.File
import java.net.HttpURLConnection
import java.net.URI
import java.util.concurrent.TimeUnit
import kotlinx.coroutines.*
import kotlinx.coroutines.flow.*
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock

/** Runtime 仅暴露进程生命周期和健康状态。 / Runtime exposes process lifecycle and health only. */
sealed interface RuntimeState {
    data object Stopped : RuntimeState
    data class Starting(val attempt: Int) : RuntimeState
    data object Ready : RuntimeState
    data class Failed(val reason: String) : RuntimeState
}

/** 启动材料由 Manage 提供；Runtime 不负责安装、更新或设备准备。 / Manage supplies launch inputs; Runtime does not install, update, or prepare devices. */
class LaunchSpec(
    val command: List<String>, val directory: File, val environment: Map<String, String>,
    val health: URI, val log: File, val healthTimeoutMs: Long = 90_000,
) {
    init { require(command.isNotEmpty()); require(health.scheme in setOf("http", "https")); require(healthTimeoutMs > 0) }
    override fun toString() = "LaunchSpec(health=${health.host}, commandCount=${command.size})"
}

/** 设备和 ML 的启停由 Core 调用，不隐含在 Runtime 接口中。 / Core starts devices and ML explicitly, outside the runtime contract. */
interface RuntimePort {
    val state: StateFlow<RuntimeState>
    suspend fun start(spec: LaunchSpec)
    suspend fun stop()
}

/**
 * 管理唯一宿主进程；启动就绪必须通过健康检查，异常退出有界重试。
 * Owns one host process, requiring a health check before readiness and bounding crash retries.
 */
class RuntimeProcess(private val scope: CoroutineScope) : RuntimePort {
    private val mutex = Mutex()
    private val _state = MutableStateFlow<RuntimeState>(RuntimeState.Stopped)
    override val state = _state.asStateFlow()
    @Volatile private var process: Process? = null
    private var supervisor: Job? = null

    override suspend fun start(spec: LaunchSpec) {
        mutex.withLock {
            if (supervisor?.isActive == true) return@withLock
            require(spec.directory.isDirectory) { "Runtime is not installed" }
            _state.value = RuntimeState.Starting(0)
            supervisor = scope.launch(Dispatchers.IO) { supervise(spec) }
        }
        when (val result = state.first { it is RuntimeState.Ready || it is RuntimeState.Failed || it is RuntimeState.Stopped }) {
            is RuntimeState.Failed -> error(result.reason)
            RuntimeState.Stopped -> error("Runtime startup was stopped")
            else -> Unit
        }
    }

    private suspend fun supervise(spec: LaunchSpec) {
        var failures = 0
        while (currentCoroutineContext().isActive) {
            _state.value = RuntimeState.Starting(failures)
            var child: Process? = null
            var wasReady = false
            var readyAt = 0L
            try {
                spec.log.parentFile?.mkdirs()
                child = ProcessBuilder(spec.command).directory(spec.directory)
                    .redirectErrorStream(true).redirectOutput(ProcessBuilder.Redirect.appendTo(spec.log))
                    .apply { environment().remove("LD_PRELOAD"); environment().putAll(spec.environment) }.start()
                process = child
                awaitHealth(child, spec)
                _state.value = RuntimeState.Ready
                wasReady = true
                readyAt = System.currentTimeMillis()
                runInterruptible { child.waitFor() }
            } catch (_: TimeoutCancellationException) { /* 启动探活超时按启动失败重试。 */ }
            catch (cancelled: CancellationException) { throw cancelled }
            catch (_: Exception) { /* 具体启动输出只写入宿主日志，不泄露环境凭据。 */ }
            finally {
                child?.let { runCatching { it.outputStream.close() }; if (it.isAlive) it.destroy() }
                if (process === child) process = null
            }
            // 若本次已稳定运行超过 10 秒（包括热更 reload 重启），重置连续失败计数。
            if (wasReady && System.currentTimeMillis() - readyAt >= 10_000L) {
                failures = 0
            } else {
                failures++
                if (failures >= 3) {
                    _state.value = RuntimeState.Failed(if (wasReady) "Runtime exited repeatedly; inspect the runtime log" else "Runtime startup failed; inspect the runtime log")
                    return
                }
            }
            _state.value = RuntimeState.Starting(failures)
            delay(if (failures == 0) 500L else 1000L shl failures)
        }
    }

    private suspend fun awaitHealth(child: Process, spec: LaunchSpec) {
        withTimeout(spec.healthTimeoutMs) {
            while (child.isAlive) {
                val healthy = runCatching {
                    val connection = spec.health.toURL().openConnection(java.net.Proxy.NO_PROXY) as HttpURLConnection
                    try {
                        connection.instanceFollowRedirects = false
                        connection.connectTimeout = 750; connection.readTimeout = 750
                        connection.requestMethod = "GET"
                        connection.responseCode == 200
                    } finally { connection.disconnect() }
                }.getOrDefault(false)
                if (healthy) return@withTimeout
                delay(200)
            }
            error("Runtime exited before becoming ready")
        }
    }

    /** stdin EOF 让 Android 原生监督器回收进程组；最后才强制回收宿主。 / EOF asks the native supervisor to reap the process group before force-killing the host. */
    override suspend fun stop() = mutex.withLock {
        withContext(Dispatchers.IO) {
            process?.let { child ->
                runCatching { child.outputStream.close() }
                if (!child.waitFor(9, TimeUnit.SECONDS)) child.destroyForcibly()
            }
            supervisor?.cancelAndJoin()
            supervisor = null
            process = null
            _state.value = RuntimeState.Stopped
        }
    }
}
