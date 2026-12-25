package com.azurpilot.ghio.core

import android.content.Context
import com.azurpilot.ghio.core.auth.AppLockManager
import com.azurpilot.ghio.core.communication.*
import com.azurpilot.ghio.core.config.AzurPilotConfigImport
import com.azurpilot.ghio.core.keepalive.KeepAliveManager
import com.azurpilot.ghio.core.log.*
import com.azurpilot.ghio.core.manage.*
import com.azurpilot.ghio.core.runtime.RuntimePort
import com.azurpilot.ghio.core.runtime.RuntimeState
import com.azurpilot.ghio.coredevice.DeviceController
import com.azurpilot.ghio.coredevice.DeviceMode
import com.azurpilot.ghio.coredevice.GameLaunchStatus
import com.azurpilot.ghio.coredevice.accessibility.AccessibilityHelperService
import com.azurpilot.ghio.coredevice.privileged.EmbeddedAdbManager
import com.azurpilot.ghio.coredevice.privileged.RemoteAccessCoordinator
import com.azurpilot.ghio.coreml.ModelService
import com.azurpilot.ghio.domain.RemoteBackend
import java.io.File
import java.io.IOException
import java.util.UUID
import okio.ByteString.Companion.toByteString
import kotlinx.coroutines.*
import kotlinx.coroutines.channels.BufferOverflow
import kotlinx.coroutines.FlowPreview
import kotlinx.coroutines.flow.*
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.serialization.json.*

/**
 * 全应用统一的更新检查间隔：宿主版本、运行环境与增量更新都按 10 分钟节拍检查。
 * Shared update-check cadence for host releases, the runtime, and incremental updates.
 */
private const val UPDATE_CHECK_INTERVAL_MS = 10 * 60_000L
private val SOURCE_KEYS = setOf("mirrorId", "value", "customMirror", "mirrorChyanEnabled", "mirrorChyanCdk")

/**
 * 唯一应用协调入口。GUI、设备与 ML 不能自行启动 Runtime 或修改 AP 配置。
 * Sole application coordinator. GUI, devices, and ML do not independently start runtimes or modify AP settings.
 */
class Core(
    private val context: Context,
    private val scope: CoroutineScope,
    private val communication: CommunicationPort,
    private val pairing: PairingClient,
    private val runtime: RuntimePort,
    private val manager: RuntimeManager,
    private val updates: UpdateManager,
    private val preferences: HostPreferences,
    val device: DeviceController,
    private val models: ModelService,
    private val devices: DeviceManager,
    private val logExport: LogExportService,
    private val logWriter: AppLogWriter,
    private val keepAlive: KeepAliveManager,
    val appLock: AppLockManager,
) {
    private val targetMutex = Mutex()
    private val operationMutex = Mutex()
    private val deviceAutoMutex = Mutex()
    private val _view = MutableStateFlow<JsonObject>(buildJsonObject { put("loaded", false) })
    val view = _view.asStateFlow()
    private val publishRequests = MutableSharedFlow<Unit>(
        extraBufferCapacity = 1,
        onBufferOverflow = BufferOverflow.DROP_OLDEST,
    )
    private var target = ""
    private var instance: String? = null
    private var instances = JsonArray(emptyList())
    private var topics = JsonObject(emptyMap())
    private var notice: String? = null
    private var pending = 0
    private var loaded = false
    private var autoStarting = false
    private var refreshedConnection: ConnectionState.Connected? = null
    private var switchingInstance = false
    private var hotUpdateStatus: JsonObject? = null
    private var hotUpdateError: String? = null
    private var hotUpdateBusy = false
    private var restartingForSource = false
    // 启动失败要留在状态里，只发通知的话界面会退回「未运行」而看不到原因。
    // A startup failure must stay in the published state; a notice alone would leave
    // the UI on "not running" with no visible reason.
    private var runtimeFailure: String? = null
    private var runtimeSwitchRevision = 0L

    /** 首启只加载宿主配置和连接目标，远程目标不会启动本机 Runtime、ML 或设备。 / Startup loads host settings and connects targets; remote targets never start local services. */
    @OptIn(FlowPreview::class)
    suspend fun start() {
        try {
            preferences.load()
            loaded = true
            val initial = preferences.state.value
            val normalized = if (!initial.local && !initial.endpoint.startsWith("wss://")) {
                initial.copy(endpoint = manager.localEndpoint, targetName = "本机", local = true, password = null)
            } else initial
            val savedBackend = runCatching { RemoteBackend.valueOf(normalized.privilege) }.getOrNull()
            savedBackend?.let(device::selectBackend)
            if (savedBackend == RemoteBackend.ROOT) {
                // 配置的后端是 Root 时先把 su 拉起：su 没有常驻状态回调，不主动拉一次
                // 首屏就会把已授权的设备显示成「待授权」。
                // Bring su up when Root is the configured backend: su has no
                // persistent state callback, so without this first screen
                // would report a granted device as pending.
                scope.launch { runCatching { devices.authorize(RemoteBackend.ROOT) } }
            }
            device.configureDisplay(normalized.vdWidth, normalized.vdHeight, normalized.vdDpi, normalized.vdFps)
            val willAutoStartLocal = normalized.local && manager.installer.installed
            autoStarting = willAutoStartLocal
            activate(normalized, persist = normalized != initial, connect = !willAutoStartLocal)
            if (willAutoStartLocal) {
                scope.launch {
                    try {
                        startLocalRuntime()
                    } catch (failure: Exception) {
                        notice = failure.message ?: "运行环境启动失败"
                    } finally {
                        autoStarting = false
                        publish()
                    }
                }
            }
        } catch (failure: Exception) { autoStarting = false; loaded = true; notice = failure.message ?: "宿主初始化失败"; publish() }
        scope.launch {
            combine(
                RemoteAccessCoordinator.state,
                EmbeddedAdbManager.status,
                AccessibilityHelperService.isConnected,
            ) { _, _, _ -> Unit }.collect {
                if (loaded && preferences.state.value.local && !device.state.value.ready) {
                    runCatching { ensureDeviceReady(autoRequestPrivilege = false) }
                }
            }
        }
        scope.launch { communication.state.collectLatest { state ->
            if (state !is ConnectionState.Connected) {
                refreshedConnection = null
            }
            publish()
            if (state is ConnectionState.Connected) {
                // The socket connects before the instance, overview and logs arrive.
                try {
                    refresh()
                } catch (failure: Exception) {
                    currentCoroutineContext().ensureActive()
                    notice = failure.message
                }
                refreshedConnection = state
                state.currentTransport.collect { publish() }
            }
        } }
        scope.launch { communication.events.collect { event ->
            if (event.target != target) return@collect
            val eventInstance = (event.data as? JsonObject)?.get("instance")?.jsonPrimitive?.contentOrNull
            if (eventInstance != null && eventInstance != instance) return@collect
            when (event.topic) {
                "instances" -> if (event.data is JsonArray) {
                    targetMutex.withLock {
                        if (event.target == target && updateInstances(event.data)) {
                            publish()
                            runCatching { subscribeInstance() }
                        }
                    }
                }
                "logs" -> {
                    val data = event.data as? JsonObject ?: return@collect
                    val before = (topics["logs"] as? JsonObject)?.get("entries") as? JsonArray ?: JsonArray(emptyList())
                    val incoming = data["entries"] as? JsonArray ?: JsonArray(emptyList())
                    val combined = if (data["reset"]?.jsonPrimitive?.booleanOrNull == true) incoming else JsonArray(
                        (before + incoming).distinctBy { (it as? JsonObject)?.get("id") ?: it }.takeLast(500))
                    topics = JsonObject(topics + ("logs" to JsonObject(data + ("entries" to combined))))
                }
                else -> topics = JsonObject(topics + (event.topic to event.data))
            }
            publish()
            if (event.resync) runCatching { refresh() }
        } }
        listOf<Flow<*>>(
            runtime.state,
            manager.installer.state,
            updates.state,
            updates.downloadProgress,
            device.state,
            preferences.state,
            com.azurpilot.ghio.coredevice.accessibility.AccessibilityHelperService.isConnected,
            com.azurpilot.ghio.coredevice.privileged.EmbeddedAdbManager.status,
            com.azurpilot.ghio.coredevice.privileged.RemoteAccessCoordinator.state,
            keepAlive.isAudioPlaying,
            keepAlive.isPixelOverlayAttached,
            keepAlive.isWakeLockHeld,
            keepAlive.isAccessibilityConnected,
            appLock.isUnlocked,
        ).forEach { source ->
            scope.launch { source.collect { publish() } }
        }
        // 单一节拍循环：满 10 分钟才联网检查；热更新只是检查后的一个分支。
        // 首轮不等待，抢不到操作锁就直接放弃这一拍，绝不排队。
        // One cadence loop: hit the network only when the 10-minute beat is due; hot
        // update is just a branch after the check. First pass runs early, and a busy
        // lock simply skips the beat instead of queueing.
        scope.launch {
            var lastCheck = 0L
            var firstPass = true
            while (currentCoroutineContext().isActive) {
                delay(if (firstPass) 5_000L else 30_000L)
                firstPass = false
                if (restartingForSource || !loaded || !preferences.state.value.local || !preferences.state.value.autoUpdateEnabled) continue
                val now = android.os.SystemClock.elapsedRealtime()
                if (lastCheck != 0L && now - lastCheck < UPDATE_CHECK_INTERVAL_MS) continue
                if (!operationMutex.tryLock()) continue
                try {
                    lastCheck = now
                    updates.check()
                    val config = preferences.state.value
                    if (pending == 0 && config.autoHotUpdateEnabled && canHotUpdate() &&
                        refreshedConnection != null && refreshedConnection === communication.state.value) {
                        runHotUpdate(apply = true, automatic = true)
                    }
                } catch (cancelled: CancellationException) {
                    throw cancelled
                } catch (failure: Exception) {
                    timber.log.Timber.d(failure, "自动更新检查未完成")
                } finally {
                    operationMutex.unlock()
                }
            }
        }
        scope.launch {
            // 突发状态只在采样点发布一次，避免下载/日志刷屏时重复构建整份 JSON。
            // Bursts collapse to one sampled snapshot instead of rebuilding the full JSON each time.
            publishRequests.sample(250).collect { publishNow() }
        }
        publishNow()
    }

    /** 命令属于应用协程，不会随着某个 Activity 的销毁中断安装或保存。 / Commands live in application scope, surviving Activity teardown during installation or saves. */
    fun submit(method: String, args: JsonObject = JsonObject(emptyMap())): Deferred<JsonElement> = scope.async {
        // 仅对连接/运行环境/调度器/设备/安装更新等独占生命周期命令标记 busy，
        // 避免普通 api、查询、输入或配置偏好命令把主页标记为忙碌并禁用调度器开关。
        val tracksBusy = (method == "setReleaseSource" && args.keys.any { it in SOURCE_KEYS }) || method in setOf(
            "connectLocal", "connectSaved", "forgetTarget", "pairQr", "reconnect",
            "selectInstance", "refresh",
            "installRuntime", "startRuntime", "stopRuntime", "rollbackRuntime",
            "startRunner", "stopRunner",
            "startDevice", "stopDevice",
            "updateRuntime", "updateApp", "hotUpdateApply",
            "activateAdb", "pairAdb",
        )
        if (tracksBusy) {
            pending++
            publish()
        }
        try { execute(method, args) }
        catch (failure: Exception) {
            val rpcMethod = args["method"]?.jsonPrimitive?.contentOrNull
            val transientStartup = method == "api" &&
                preferences.state.value.local &&
                runtime.state.value != RuntimeState.Ready &&
                failure.message?.contains("not connected", ignoreCase = true) == true
            val expectedEmptyReport = method == "api" &&
                rpcMethod == "meowfficer.scoreReport" &&
                (failure.message?.contains("NOT_FOUND", ignoreCase = true) == true ||
                    failure.message?.contains("尚未生成") == true)
            if (!transientStartup && !expectedEmptyReport && args["quiet"]?.jsonPrimitive?.booleanOrNull != true && method != "launchGame") notice = failure.message ?: "操作失败"
            throw failure
        }
        finally {
            if (tracksBusy) {
                pending--
                publish()
            }
        }
    }

    private suspend fun execute(method: String, args: JsonObject): JsonElement {
        fun string(name: String) = args.getValue(name).jsonPrimitive.content
        if (method in setOf("api", "selectInstance", "startRunner", "stopRunner", "setLanAccess")) {
            check(args["target"]?.jsonPrimitive?.content == target) { "连接目标已改变，请重新操作" }
        }
        when (method) {
            "api" -> {
                val rpc = string("method")
                if (preferences.state.value.local && rpc in setOf("scheduler.start", "tasks.run")) {
                    requireLocalPrivilegeConfigured()
                    check(!hotUpdateBusy) { "请等待热更新结束后再启动任务" }
                }
                return communication.request(rpc, (args["params"] as? JsonObject) ?: JsonObject(emptyMap()))
            }
            "connectLocal" -> activate(preferences.state.value.copy(endpoint = manager.localEndpoint, targetName = "本机", local = true, password = null))
            "connectSaved" -> {
                val old = preferences.state.value
                val saved = old.targets.firstOrNull { it.id == string("id") } ?: throw ApiException("TARGET_NOT_FOUND", "已保存的连接不存在")
                activate(old.copy(endpoint = saved.entry, targetName = saved.name, local = false, password = saved.password))
            }
            "forgetTarget" -> {
                val old = preferences.state.value
                val saved = old.targets.firstOrNull { it.id == string("id") } ?: throw ApiException("TARGET_NOT_FOUND", "已保存的连接不存在")
                val next = old.copy(targets = old.targets.filter { it.id != saved.id })
                if (!old.local && old.endpoint == saved.entry) activate(next.copy(endpoint = manager.localEndpoint, targetName = "本机", local = true, password = null))
                else preferences.save(next)
            }
            "pairQr" -> {
                val pair = pairing.claimQr(string("payload"))
                val old = preferences.state.value
                activate(old.copy(endpoint = pair.entry, targetName = pair.name, local = false, password = pair.credential))
            }
            "reconnect" -> activate(preferences.state.value)
            "selectInstance" -> selectInstance(string("name"))
            "refresh" -> refresh()
            "installRuntime" -> {
                operationMutex.withLock {
                    requireLocal()
                    updates.updateRuntime(serviceEnvironment(), reinstall = true)
                }
                if (manager.installer.installed) runCatching { startLocalRuntime() }
            }
            "startRuntime" -> startLocalRuntime()
            "rollbackRuntime" -> operationMutex.withLock {
                requireLocal()
                check(!hotUpdateBusy) { "请等待热更新结束后再切换 Runtime" }
                check(manager.installer.previousVersion() != null &&
                    args["version"]?.jsonPrimitive?.contentOrNull == manager.installer.previousVersion() &&
                    args["revision"]?.jsonPrimitive?.longOrNull == runtimeSwitchRevision) {
                    "上一版 Runtime 已改变，请刷新后重试"
                }
                communication.disconnect()
                try {
                    manager.switchToPrevious(serviceEnvironment())
                    runtimeSwitchRevision++
                    runtimeFailure = null
                    hotUpdateStatus = null
                    hotUpdateError = null
                } finally {
                    if (runtime.state.value == RuntimeState.Ready) {
                        communication.connect(Endpoint(target, manager.localEndpoint, local = true))
                    }
                    publish()
                }
            }
            "stopRuntime" -> operationMutex.withLock {
                if (preferences.state.value.local) communication.disconnect()
                manager.stop(); withContext(Dispatchers.IO) { models.stop() }
                // 主动停止后不再保留上一次的启动失败原因。
                // A deliberate stop clears the previous start failure.
                runtimeFailure = null
            }
            "startRunner", "stopRunner" -> {
                if (method == "startRunner" && preferences.state.value.local) {
                    requireLocalPrivilegeConfigured()
                    check(!hotUpdateBusy) { "请等待热更新结束后再启动任务" }
                }
                if (method == "startRunner" && preferences.state.value.local && runtime.state.value != RuntimeState.Ready && manager.installer.installed) {
                    startLocalRuntime()
                }
                if (method == "startRunner" && preferences.state.value.local && !device.state.value.ready) {
                    runCatching { ensureDeviceReady(autoRequestPrivilege = false) }
                }
                if (method == "startRunner" && preferences.state.value.local) {
                    check(device.state.value.ready) { "设备未就绪，请先完成授权" }
                }
                val selected = requireNotNull(instance) { "请先选择 AP 实例" }
                args["instance"]?.jsonPrimitive?.contentOrNull?.let {
                    check(it == selected && args["target"]?.jsonPrimitive?.content == target) {
                        "连接目标或实例已改变，请重新操作"
                    }
                }
                communication.request(if (method == "startRunner") "scheduler.start" else "scheduler.stop", buildJsonObject { put("instance", selected) })
            }
            "startDevice" -> {
                requireLocal()
                val mode = args["mode"]?.jsonPrimitive?.contentOrNull?.let(DeviceMode::valueOf)
                    ?: DeviceMode.valueOf(preferences.state.value.deviceMode)
                val old = preferences.state.value
                if (mode == DeviceMode.VIRTUAL_DISPLAY) {
                    ensureDeviceReady(mode, autoRequestPrivilege = true)
                    check(device.state.value.ready) { "请先授权 Shizuku、Root 或开启无线调试" }
                } else {
                    device.start(mode)
                }
                if (old.deviceMode != mode.name) preferences.save(old.copy(deviceMode = mode.name))
            }
            "stopDevice" -> {
                requireLocal()
                device.stop(force = args["force"]?.jsonPrimitive?.booleanOrNull == true)
            }
            "requestGameExit" -> {
                requireLocal()
                return JsonPrimitive(device.requestGameExit())
            }
            "launchGame" -> targetMutex.withLock {
                requireLocal()
                check(args["target"]?.jsonPrimitive?.content == target) { "连接目标已改变，请重新操作" }
                val overview = topics["overview"] as? JsonObject
                val configuredPackage = overview?.takeIf { it["instance"]?.jsonPrimitive?.contentOrNull == instance }
                    ?.get("emulator")?.let { it as? JsonObject }?.get("PackageName")?.jsonPrimitive?.contentOrNull
                    ?.takeUnless { it.isBlank() || it == "auto" }
                ensureDeviceReady(DeviceMode.VIRTUAL_DISPLAY)
                val selectedPackage = args["package"]?.jsonPrimitive?.contentOrNull
                val returning = args["returnToVirtual"]?.jsonPrimitive?.booleanOrNull == true
                var packageName = selectedPackage ?: configuredPackage
                if (!returning && (packageName == null || selectedPackage != null)) {
                    val packages = device.installedGamePackages().sorted()
                    if (selectedPackage != null) {
                        require(selectedPackage in packages) { "所选游戏未安装，请重新选择" }
                    } else if (packages.size > 1) {
                        return buildJsonObject { put("packages", JsonArray(packages.map(::JsonPrimitive))) }
                    } else {
                        packageName = packages.singleOrNull()
                    }
                }
                return when (device.launchGame(
                    packageName,
                    primaryLogin = args["primaryLogin"]?.jsonPrimitive?.booleanOrNull == true,
                    returnToVirtual = returning,
                )) {
                    GameLaunchStatus.OPENED -> JsonPrimitive(true)
                    GameLaunchStatus.DISPATCHED -> JsonPrimitive(false)
                    GameLaunchStatus.PRIMARY_LOGIN -> JsonPrimitive("loginOnPrimary")
                }
            }
            "setBackend" -> {
                val backend = RemoteBackend.valueOf(string("backend"))
                val old = preferences.state.value
                if (old.privilege != backend.name) preferences.save(old.copy(privilege = backend.name))
            }
            "requestPrivilege" -> {
                requireLocal()
                val backend = RemoteBackend.valueOf(string("backend"))
                devices.authorize(backend)
                val old = preferences.state.value
                if (old.privilege != backend.name) preferences.save(old.copy(privilege = backend.name))
            }
            "activateAdb" -> { requireLocal(); devices.activateAdb(args["port"]?.jsonPrimitive?.intOrNull) }
            "preparePcAdbScript" -> {
                requireLocal()
                val cmd = com.azurpilot.ghio.coredevice.privileged.EmbeddedAdbServiceConnector.preparePcStartScript()
                return buildJsonObject { put("command", cmd) }
            }
            "pairAdb" -> { requireLocal(); devices.pairAdb(args.getValue("port").jsonPrimitive.int, string("code")) }
            "startAdbPairingNotification" -> { requireLocal(); devices.startAdbPairingNotification() }
            "click" -> { requireLocal(); device.click(args.getValue("x").jsonPrimitive.int, args.getValue("y").jsonPrimitive.int) }
            "swipe" -> {
                requireLocal()
                device.swipe(
                    args.getValue("x1").jsonPrimitive.int,
                    args.getValue("y1").jsonPrimitive.int,
                    args.getValue("x2").jsonPrimitive.int,
                    args.getValue("y2").jsonPrimitive.int,
                    args["duration"]?.jsonPrimitive?.longOrNull ?: 300L,
                )
            }
            "touchDown" -> { requireLocal(); device.touchDown(args.getValue("x").jsonPrimitive.int, args.getValue("y").jsonPrimitive.int) }
            "touchMove" -> { requireLocal(); device.touchMove(args.getValue("x").jsonPrimitive.int, args.getValue("y").jsonPrimitive.int) }
            "touchUp" -> { requireLocal(); device.touchUp(args.getValue("x").jsonPrimitive.int, args.getValue("y").jsonPrimitive.int) }
            "inputText" -> { requireLocal(); device.input(string("text")) }
            "setDisplayConfig" -> {
                requireLocal()
                val old = preferences.state.value
                val width = args["width"]?.jsonPrimitive?.intOrNull ?: old.vdWidth
                val height = args["height"]?.jsonPrimitive?.intOrNull ?: old.vdHeight
                val dpi = args["dpi"]?.jsonPrimitive?.intOrNull ?: old.vdDpi
                val fps = args["fps"]?.jsonPrimitive?.floatOrNull ?: old.vdFps
                device.configureDisplay(width, height, dpi, fps)
                preferences.save(old.copy(vdWidth = width, vdHeight = height, vdDpi = dpi, vdFps = fps))
            }
            "setDisplayPower" -> { requireLocal(); device.setDisplayPower(args.getValue("on").jsonPrimitive.boolean) }
            "lockAndSleep" -> { requireLocal(); return JsonPrimitive(device.lockAndSleep()) }
            "unlockDisplay" -> {
                requireLocal()
                val pin = args["pin"]?.jsonPrimitive?.contentOrNull ?: preferences.state.value.unlockPin
                return JsonPrimitive(device.unlock(pin))
            }
            "setUnlockPin" -> {
                requireLocal()
                val pin = args["pin"]?.jsonPrimitive?.contentOrNull.orEmpty()
                require(pin.isEmpty() || pin.matches(Regex("[0-9]{4,16}"))) { "解锁 PIN 仅支持 4-16 位数字或留空" }
                preferences.save(preferences.state.value.copy(unlockPin = pin))
            }
            "stopTargetApp" -> {
                requireLocal()
                check(device.stopTargetApp()) { "未能关闭游戏，请确认游戏是否已启动" }
                device.stop(force = true)
            }
            "grantPermissions" -> {
                requireLocal()
                val perms = args["permissions"]?.jsonPrimitive?.intOrNull ?: com.azurpilot.ghio.constant.PrivilegedGrant.ALL
                return JsonPrimitive(device.grantPermissions(permissions = perms))
            }
            "modelStatus" -> {
                requireLocal()
                val cfg = preferences.state.value
                return withContext(Dispatchers.IO) {
                    models.configure(cfg.ocrThreads, cfg.ocrPrecision, cfg.ocrPower)
                    models.status()
                }
            }
            "testModel" -> { requireLocal(); return withContext(Dispatchers.IO) { models.test(string("hash")) } }
            "testSampleOcr" -> {
                requireLocal()
                val cfg = preferences.state.value
                return withContext(Dispatchers.IO) {
                    models.configure(cfg.ocrThreads, cfg.ocrPrecision, cfg.ocrPower)
                    models.testSample(args["hash"]?.jsonPrimitive?.contentOrNull)
                }
            }
            "ocrDiagnose" -> {
                requireLocal()
                val cfg = preferences.state.value
                val requested = args["requestedBackend"]?.jsonPrimitive?.contentOrNull
                    ?: if (cfg.ocrHardwareAccelerationRequested) "hardware" else "auto"
                return withContext(Dispatchers.IO) {
                    // 当前构建只有 MNN CPU；诊断必须如实报告回退，不能把偏好写成已生效。
                    // This build ships MNN CPU only; report fallback truthfully instead of pretending the preference took effect.
                    val sample = models.testSample(args["hash"]?.jsonPrimitive?.contentOrNull)
                    val active = sample["backend"]?.jsonPrimitive?.contentOrNull ?: "mnn_cpu"
                    val (status, reason) = when (requested) {
                        "htp" -> "skipped" to "htp_unsupported_in_build"
                        "hardware" -> "fallback" to "build_has_no_hardware_backend"
                        else -> "passed" to ""
                    }
                    buildJsonObject {
                        put("status", status)
                        if (reason.isNotEmpty()) put("reason", reason)
                        put("requestedBackend", requested)
                        put("activeBackend", active)
                        put("hardwareAvailable", false)
                        put("model", sample["model"]?.jsonPrimitive?.contentOrNull.orEmpty())
                        put("finite", sample["finite"]?.jsonPrimitive?.booleanOrNull ?: false)
                        put("nonZero", sample["non_zero"]?.jsonPrimitive?.booleanOrNull ?: false)
                        put("elapsedMs", sample["elapsed_ms"]?.jsonPrimitive?.doubleOrNull ?: 0.0)
                    }
                }
            }
            "setOcrConfig" -> {
                requireLocal()
                val old = preferences.state.value
                val threads = (args["threads"]?.jsonPrimitive?.intOrNull ?: old.ocrThreads).coerceIn(0, 16)
                val precision = args["precision"]?.jsonPrimitive?.contentOrNull ?: old.ocrPrecision
                val power = args["power"]?.jsonPrimitive?.contentOrNull ?: old.ocrPower
                val hardware = args["hardwareAcceleration"]?.jsonPrimitive?.booleanOrNull
                    ?: old.ocrHardwareAccelerationRequested
                require(precision in setOf("normal", "high", "low")) { "无效的推理精度：$precision" }
                require(power in setOf("normal", "high", "low")) { "无效的功耗模式：$power" }
                preferences.save(old.copy(
                    ocrThreads = threads,
                    ocrPrecision = precision,
                    ocrPower = power,
                    ocrHardwareAccelerationRequested = hardware,
                ))
                return withContext(Dispatchers.IO) { models.configure(threads, precision, power) }
            }
            "setLanAccess" -> {
                requireLocal()
                val enabled = args.getValue("enabled").jsonPrimitive.boolean
                preferences.update { it.copy(lanAccessEnabled = enabled) }
                return JsonPrimitive(preferences.state.value.lanAccessEnabled)
            }
            "setKeepAlive" -> {
                val enabled = args.getValue("enabled").jsonPrimitive.boolean
                preferences.save(preferences.state.value.copy(keepAliveEnabled = enabled))
            }
            "setAppLock" -> {
                val enabled = args.getValue("enabled").jsonPrimitive.boolean
                if (enabled) check(appLock.canAuthenticate(context)) { "请先在系统设置中配置锁屏密码或生物识别" }
                preferences.save(preferences.state.value.copy(appLockEnabled = enabled))
                if (!enabled) appLock.markUnlocked()
            }
            "listLogs" -> {
                val files = withContext(Dispatchers.IO) { logExport.listHostLogFiles() }
                return buildJsonArray {
                    files.forEach { file ->
                        add(buildJsonObject {
                            put("path", file.absolutePath)
                            put("name", file.name)
                            put("sizeBytes", file.length())
                            put("modifiedMs", file.lastModified())
                        })
                    }
                }
            }
            "readLogTail" -> {
                val path = string("path")
                val endOffset = args["endOffset"]?.jsonPrimitive?.longOrNull ?: Long.MAX_VALUE
                return withContext(Dispatchers.IO) {
                    val file = logExport.resolveSafeLogFile(path)
                    val chunk = LogTailReader.readChunk(file, endOffset)
                    buildJsonObject {
                        put("text", chunk.text)
                        put("fromOffset", chunk.fromOffset)
                        put("hasMore", chunk.hasMore)
                    }
                }
            }
            "exportLogs" -> {
                val kind = LogExportKind.valueOf(args["kind"]?.jsonPrimitive?.contentOrNull ?: "LAUNCHER")
                return buildJsonObject { put("shared", logExport.shareZip(kind)) }
            }
            "cleanLogs" -> {
                val removed = withContext(Dispatchers.IO) {
                    LogCleaner.clean(
                        roots = listOf(com.azurpilot.ghio.constant.AppPaths.LOG_DIR, com.azurpilot.ghio.constant.AppPaths.DEBUG_DIR, com.azurpilot.ghio.constant.AppPaths.AP_LOG_DIR),
                        activeLogFile = logWriter.activeFile(),
                    )
                }
                return buildJsonObject { put("removed", removed) }
            }
            "storageDiagnostics" -> return withContext(Dispatchers.IO) { AppStorageDiagnostics.measure(context) }
            "clearCaches" -> return withContext(Dispatchers.IO) { AppStorageDiagnostics.clearCaches(context) }
            "clearRollback" -> return withContext(Dispatchers.IO) { AppStorageDiagnostics.clearRollback(context) }
            "sanitizeConfigImport" -> {
                val content = string("content")
                val lang = args["language"]?.jsonPrimitive?.contentOrNull ?: "zh-CN"
                val schema = communication.request("schema.get", buildJsonObject { put("language", lang) }).jsonObject
                val schemaArgs = schema.getValue("args").jsonObject
                val result = AzurPilotConfigImport.sanitizeWithReport(
                    content = content,
                    schemaArgs = schemaArgs,
                    stripMobileUnsupported = preferences.state.value.local,
                )
                return buildJsonObject {
                    put("content", result.content)
                    put("removedUnsupported", result.removedUnsupportedCount)
                }
            }
            "importSanitizedConfig" -> {
                val name = string("name")
                val content = string("content")
                val parsed = runCatching { Json.parseToJsonElement(content) }.getOrNull()
                if (parsed !is JsonObject || parsed.isEmpty()) {
                    throw ApiException("INVALID_CONFIG", "配置文件无效：必须是合法的 JSON 对象")
                }
                val lang = args["language"]?.jsonPrimitive?.contentOrNull ?: "zh-CN"
                val schema = communication.request("schema.get", buildJsonObject { put("language", lang) }).jsonObject
                val cleaned = AzurPilotConfigImport.sanitizeContent(
                    content = content,
                    schemaArgs = schema.getValue("args").jsonObject,
                    stripMobileUnsupported = preferences.state.value.local,
                )
                return communication.request("instances.importConfig", buildJsonObject {
                    put("name", name)
                    put("content", cleaned)
                })
            }
            "patchSanitizedConfig" -> {
                val targetInstance = args["instance"]?.jsonPrimitive?.contentOrNull ?: instance
                    ?: throw ApiException("NO_INSTANCE", "请先选择 AP 实例")
                val content = string("content")
                val parsed = runCatching { Json.parseToJsonElement(content) }.getOrNull()
                if (parsed !is JsonObject || parsed.isEmpty()) {
                    throw ApiException("INVALID_CONFIG", "配置文件无效：必须是合法的 JSON 对象")
                }
                val lang = args["language"]?.jsonPrimitive?.contentOrNull ?: "zh-CN"
                val schema = communication.request("schema.get", buildJsonObject { put("language", lang) }).jsonObject
                var current = communication.request("config.get", buildJsonObject { put("instance", targetInstance) }).jsonObject
                var revision = current.getValue("revision").jsonPrimitive.content
                val plan = AzurPilotConfigImport.buildPatchPlan(
                    importedContent = content,
                    schemaArgs = schema.getValue("args").jsonObject,
                    currentValues = current["values"] as? JsonObject,
                    stripMobileUnsupported = preferences.state.value.local,
                )
                var applied = 0
                for (batch in plan.batches) {
                    val patched = communication.request("config.patch", buildJsonObject {
                        put("instance", targetInstance)
                        put("revision", revision)
                        put("changes", batch)
                    }).jsonObject
                    revision = patched["revision"]?.jsonPrimitive?.contentOrNull ?: revision
                    applied += batch.size
                }
                refresh()
                return buildJsonObject {
                    put("appliedChanges", applied)
                    put("batches", plan.batches.size)
                    put("removedUnsupported", plan.removedUnsupportedCount)
                }
            }
            "resetConfig" -> {
                val targetInstance = args["instance"]?.jsonPrimitive?.contentOrNull ?: instance
                    ?: throw ApiException("NO_INSTANCE", "请先选择 AP 实例")
                val lang = args["language"]?.jsonPrimitive?.contentOrNull ?: "zh-CN"
                val isLocal = preferences.state.value.local
                val schema = communication.request("schema.get", buildJsonObject { put("language", lang) }).jsonObject
                val schemaArgs = schema.getValue("args").jsonObject
                val current = communication.request("config.get", buildJsonObject { put("instance", targetInstance) }).jsonObject
                val currentValues = current["values"] as? JsonObject ?: JsonObject(emptyMap())
                var revision = current.getValue("revision").jsonPrimitive.content

                val mobileFixedKeys = setOf(
                    "Alas.Emulator.Serial",
                    "Alas.Emulator.ScreenshotMethod",
                    "Alas.Emulator.ControlMethod",
                )
                val changes = mutableListOf<Pair<String, JsonElement>>()
                for ((key, rawMeta) in schemaArgs) {
                    if (isLocal && key.startsWith("Alas.EmulatorInfo.")) continue
                    val targetVal: JsonElement? = if (isLocal && key in mobileFixedKeys) {
                        JsonPrimitive("azurpilot_android")
                    } else {
                        (rawMeta as? JsonObject)?.get("default")
                    }
                    if (targetVal != null && currentValues[key] != targetVal) {
                        changes += key to targetVal
                    }
                }

                var applied = 0
                for (chunk in changes.chunked(80)) {
                    val patch = JsonObject(chunk.toMap())
                    val patched = communication.request("config.patch", buildJsonObject {
                        put("instance", targetInstance)
                        put("revision", revision)
                        put("changes", patch)
                    }).jsonObject
                    revision = patched["revision"]?.jsonPrimitive?.contentOrNull ?: revision
                    applied += chunk.size
                }
                refresh()
                return buildJsonObject {
                    put("resetChanges", applied)
                }
            }
            "checkUpdates" -> {
                operationMutex.withLock { updates.check() }
                // 状态经采样节流后才到 GUI，这里直接回传刚查完的结果，避免调用方读到上一拍。
                // State reaches the GUI through a throttled publisher, so return the fresh verdict directly.
                val snapshot = updates.state.value
                return buildJsonObject {
                    put("checked", snapshot.runtimeCheck.checked)
                    put("runtime", snapshot.runtime?.version)
                    put("app", snapshot.app?.version)
                    put("error", snapshot.error.orEmpty())
                }
            }
            "updateRuntime" -> operationMutex.withLock { requireLocal(); updates.updateRuntime(serviceEnvironment()) }
            "cancelUpdateDownload" -> return JsonPrimitive(updates.cancelDownload())
            "updateApp" -> operationMutex.withLock { updates.updateApp() }
            "installPermission" -> updates.openInstallPermissionSettings()
            "hotUpdateStatus", "hotUpdateApply" -> return operationMutex.withLock {
                requireLocal()
                runHotUpdate(apply = method == "hotUpdateApply")
            }
            "setTheme" -> {
                val old = preferences.state.value
                preferences.save(old.copy(theme = string("value")))
            }
            "setUiPrefs" -> {
                val old = preferences.state.value
                val nextTheme = args["theme"]?.jsonPrimitive?.contentOrNull?.takeIf { it in setOf("system", "light", "dark") } ?: old.theme
                val nextLocale = args["localeTag"]?.jsonPrimitive?.contentOrNull?.takeIf {
                    it in setOf("system", "zh-CN", "en", "ja", "zh-TW")
                } ?: old.localeTag
                preferences.save(
                    old.copy(
                        theme = nextTheme,
                        localeTag = nextLocale,
                        oobeCompleted = args["oobeCompleted"]?.jsonPrimitive?.booleanOrNull ?: old.oobeCompleted,
                        communityNoticeAccepted = args["communityNoticeAccepted"]?.jsonPrimitive?.booleanOrNull ?: old.communityNoticeAccepted,
                        floatingBallEnabled = args["floatingBallEnabled"]?.jsonPrimitive?.booleanOrNull ?: old.floatingBallEnabled,
                        borderOverlayEnabled = args["borderOverlayEnabled"]?.jsonPrimitive?.booleanOrNull ?: old.borderOverlayEnabled,
                        screenSaverAuto = args["screenSaverAuto"]?.jsonPrimitive?.booleanOrNull ?: old.screenSaverAuto,
                        screenSaverBrightness = args["screenSaverBrightness"]?.jsonPrimitive?.floatOrNull?.coerceIn(0.01f, 0.5f)
                            ?: old.screenSaverBrightness,
                        useDynamicColor = args["useDynamicColor"]?.jsonPrimitive?.booleanOrNull ?: old.useDynamicColor,
                        customAccentArgb = args["customAccentArgb"]?.jsonPrimitive?.longOrNull ?: old.customAccentArgb,
                        pureBlack = args["pureBlack"]?.jsonPrimitive?.booleanOrNull ?: old.pureBlack,
                        liquidGlass = args["liquidGlass"]?.jsonPrimitive?.contentOrNull?.takeIf { it in setOf("none", "standard", "ultra") } ?: old.liquidGlass,
                        floatingBar = args["floatingBar"]?.jsonPrimitive?.booleanOrNull ?: old.floatingBar,
                        textScale = args["textScale"]?.jsonPrimitive?.floatOrNull?.let { if (it > 0f) it.coerceIn(0.8f, 1.4f) else 0f } ?: old.textScale,
                        hiddenResources = (args["hiddenResources"] as? JsonArray)
                            ?.mapNotNull { it.jsonPrimitive.contentOrNull } ?: old.hiddenResources,
                    ),
                )
            }
            "setReleaseSource" -> {
                val sourceChange = args.keys.any { it in SOURCE_KEYS }
                if (sourceChange) operationMutex.withLock { saveReleaseSource(args, allowRestart = true) }
                else saveReleaseSource(args, allowRestart = false)
            }
            "dismissNotice" -> notice = null
            else -> throw ApiException("UNKNOWN_COMMAND", "Unknown host command: $method")
        }
        return JsonNull
    }

    private suspend fun saveReleaseSource(args: JsonObject, allowRestart: Boolean) {
        if (restartingForSource) return
        val old = preferences.state.value
        preferences.update { current ->
            val mirrorId = args["mirrorId"]?.jsonPrimitive?.contentOrNull
                ?: args["value"]?.jsonPrimitive?.contentOrNull?.let { raw ->
                    if (raw == "CNB") ReleaseUrls.CDN else if (raw == "GITHUB") ReleaseUrls.DIRECT else raw
                }
                ?: current.mirrorId
            val sourceEnum = ReleaseSource.GITHUB
            current.copy(
                releaseSource = sourceEnum,
                mirrorId = mirrorId,
                customMirror = args["customMirror"]?.jsonPrimitive?.contentOrNull ?: current.customMirror,
                mirrorChyanEnabled = args["mirrorChyanEnabled"]?.jsonPrimitive?.booleanOrNull ?: current.mirrorChyanEnabled,
                mirrorChyanCdk = args["mirrorChyanCdk"]?.jsonPrimitive?.contentOrNull ?: current.mirrorChyanCdk,
                autoUpdateEnabled = args["autoUpdateEnabled"]?.jsonPrimitive?.booleanOrNull ?: current.autoUpdateEnabled,
                autoHotUpdateEnabled = args["autoHotUpdateEnabled"]?.jsonPrimitive?.booleanOrNull ?: current.autoHotUpdateEnabled,
                updateNotifyEnabled = args["updateNotifyEnabled"]?.jsonPrimitive?.booleanOrNull ?: current.updateNotifyEnabled,
            )
        }
        val saved = preferences.state.value
        if (allowRestart && old.needsSourceRestart(saved)) {
            restartingForSource = true
            try {
                // Stop the old guest before rewriting its deployment settings.
                if (saved.local) communication.disconnect()
                if (runtime.state.value != RuntimeState.Stopped) {
                    manager.stop()
                    withContext(Dispatchers.IO) { models.stop() }
                }
                manager.syncStoppedSource()
                SourceRestartActivity.restart(context)
            } catch (failure: Exception) {
                restartingForSource = false
                throw failure
            }
        } else if (!old.autoUpdateEnabled && saved.autoUpdateEnabled) {
            scope.launch { runCatching { updates.check() } }
        }
    }

    private fun requireLocal() = check(preferences.state.value.local) { "当前正在管理远程 AP，请先切回本机" }

    private fun canHotUpdate(): Boolean = loaded && preferences.state.value.local &&
        runtime.state.value == RuntimeState.Ready && !updates.state.value.busy

    /** 与运行环境安装、停止和整包更新共用操作锁，重启间隙继续等候。 / Shares the runtime operation lock and keeps polling through restart. */
    private suspend fun runHotUpdate(apply: Boolean, automatic: Boolean = false): JsonObject {
        check(canHotUpdate()) { "请先启动本机运行环境，并等待其他更新完成" }
        hotUpdateBusy = !automatic
        hotUpdateError = null
        publish()
        try {
            val connection = communication.state.value
            val initial = try {
                readHotUpdateStatus()
            } catch (timeout: TimeoutCancellationException) {
                // A request timeout must not cancel the periodic check coroutine.
                currentCoroutineContext().ensureActive()
                throw IOException("查询热更新版本超时", timeout)
            } catch (failure: ApiException) {
                if (failure.code == "TIMEOUT") throw IOException("查询热更新版本超时", failure)
                throw failure
            }
            if (!apply || initial["enabled"] != JsonPrimitive(true) || initial["available"] != JsonPrimitive(true) ||
                initial["requiresRuntimeUpdate"] == JsonPrimitive(true)) return initial
            if (automatic && (pending != 0 || !canHotUpdate() || connection !== communication.state.value ||
                    !preferences.state.value.autoUpdateEnabled || !preferences.state.value.autoHotUpdateEnabled ||
                    refreshedConnection == null || refreshedConnection !== communication.state.value ||
                    initial["busy"] == JsonPrimitive(true))) return initial
            val progress = HotUpdateProgress(initial)
            hotUpdateBusy = true
            publish()
            // Restart can interrupt the acknowledgement. Never replay apply.
            try {
                communication.request("updater.apply")
            } catch (failure: Exception) {
                requireTransientDisconnect(failure)
            }
            var localOnly = initial["supportsLocalStatus"] == JsonPrimitive(true)
            return withTimeoutOrNull(15 * 60_000L) {
                var done: JsonObject? = null
                while (done == null) {
                    delay(5_000L)
                    val status = try {
                        readHotUpdateStatus(localOnly)
                    } catch (failure: Exception) {
                        if (localOnly && failure is ApiException && failure.code == "INVALID_PARAMS") {
                            localOnly = false
                        } else requireTransientDisconnect(failure)
                        continue
                    }
                    if (progress.completed(status)) done = status
                }
                done
            } ?: error("热更新等待超时，请检查运行环境日志")
        } catch (cancelled: CancellationException) {
            throw cancelled
        } catch (failure: Exception) {
            val normalized = com.azurpilot.ghio.core.manage.UpdateManager.normalizeUpdateException(failure)
            if (hotUpdateError == null) {
                hotUpdateError = if (normalized is ApiException && normalized.code == com.azurpilot.ghio.core.manage.UpdateManager.NETWORK_ERROR_CODE) {
                    com.azurpilot.ghio.core.manage.UpdateManager.NETWORK_ERROR_CODE
                } else {
                    normalized.message ?: "热更新失败"
                }
            }
            throw normalized
        } finally {
            hotUpdateBusy = false
            publish()
        }
    }

    private suspend fun requireTransientDisconnect(failure: Exception) {
        currentCoroutineContext().ensureActive()
        if (failure is IOException || failure is TimeoutCancellationException) return
        if (failure is ApiException && failure.code in setOf("OFFLINE", "DISCONNECTED", "HEARTBEAT_TIMEOUT", "TIMEOUT")) return
        throw failure
    }

    /** 走 WebSocket `updater.status` 读取热更状态，并按宿主整包判断补充「需完整更新」。 */
    private suspend fun readHotUpdateStatus(localOnly: Boolean = false): JsonObject {
        val params = buildJsonObject { if (localOnly) put("localOnly", true) }
        val raw = communication.request("updater.status", params).jsonObject
        val requiresRuntime = updates.state.value.runtime != null
        val enriched = buildJsonObject {
            raw.forEach { (key, value) -> if (key != "enabled" && key != "requiresRuntimeUpdate") put(key, value) }
            put("enabled", true)
            put("requiresRuntimeUpdate", requiresRuntime)
        }
        check((enriched["busy"] as? JsonPrimitive)?.booleanOrNull != null) { "本机运行环境不支持热更新状态查询" }
        hotUpdateStatus = enriched
        publish()
        return enriched
    }

    private suspend fun startLocalRuntime() = operationMutex.withLock { startLocalRuntimeLocked() }

    /** 调用方必须已持有操作锁。 */
    private suspend fun startLocalRuntimeLocked() {
        requireLocal()
        if (runtime.state.value == RuntimeState.Ready) return
        withContext(Dispatchers.IO) { models.start() }
        try { manager.start(serviceEnvironment()) }
        catch (failure: Exception) {
            runtimeFailure = failure.message ?: "运行环境启动失败"
            withContext(Dispatchers.IO) { models.stop() }
            publish()
            throw failure
        }
        runtimeFailure = null
        communication.connect(Endpoint(target, manager.localEndpoint, local = true))
    }

    /**
     * 按当前或首选模式自动准备设备：优先使用已授权的提权后端启动 720p 虚拟屏，无需手动多步点击。
     * Automatically prepares the device by selecting a granted backend and starting the fixed 720p virtual display.
     */
    private suspend fun ensureDeviceReady(preferredMode: DeviceMode? = null, autoRequestPrivilege: Boolean = true) = deviceAutoMutex.withLock {
        val mode = preferredMode ?: runCatching { DeviceMode.valueOf(preferences.state.value.deviceMode) }
            .getOrDefault(DeviceMode.VIRTUAL_DISPLAY)
        if (device.state.value.ready && (preferredMode == null || device.state.value.mode == mode)) return@withLock
        when (mode) {
            DeviceMode.VIRTUAL_DISPLAY -> {
                val configured = runCatching { RemoteBackend.valueOf(preferences.state.value.privilege) }
                    .getOrDefault(RemoteBackend.SHIZUKU)
                var backend: RemoteBackend? = when {
                    RemoteAccessCoordinator.isGranted(configured) -> configured
                    RemoteAccessCoordinator.isGranted(RemoteBackend.SHIZUKU) || EmbeddedAdbManager.isReady -> RemoteBackend.SHIZUKU
                    RemoteAccessCoordinator.isGranted(RemoteBackend.ROOT) -> RemoteBackend.ROOT
                    else -> null
                }
                if (backend == null && autoRequestPrivilege) {
                    if (RemoteAccessCoordinator.isAvailable(RemoteBackend.SHIZUKU) &&
                        withContext(Dispatchers.Main) { RemoteAccessCoordinator.request(RemoteBackend.SHIZUKU) }
                    ) {
                        backend = RemoteBackend.SHIZUKU
                    } else if (RemoteAccessCoordinator.isAvailable(RemoteBackend.ROOT) &&
                        withContext(Dispatchers.Main) { RemoteAccessCoordinator.request(RemoteBackend.ROOT) }
                    ) {
                        backend = RemoteBackend.ROOT
                    } else if (EmbeddedAdbManager.activate()) {
                        backend = RemoteBackend.SHIZUKU
                    }
                }
                if (backend != null) {
                    device.selectBackend(backend)
                    val config = preferences.state.value
                    device.configureDisplay(config.vdWidth, config.vdHeight, config.vdDpi, config.vdFps)
                    device.start(DeviceMode.VIRTUAL_DISPLAY)
                }
            }
            DeviceMode.ACCESSIBILITY -> {
                if (AccessibilityHelperService.connectedService != null) {
                    device.start(DeviceMode.ACCESSIBILITY)
                }
            }
        }
    }

    /** 检查本机模式是否已配置可用的特权服务（Shizuku / 内置 ADB / Root / 无障碍）。 */
    private fun isLocalPrivilegeConfigured(refreshRemote: Boolean): Boolean {
        if (device.state.value.ready) return true
        val mode = runCatching { DeviceMode.valueOf(preferences.state.value.deviceMode) }
            .getOrDefault(DeviceMode.VIRTUAL_DISPLAY)
        return when (mode) {
            DeviceMode.VIRTUAL_DISPLAY -> {
                if (refreshRemote) RemoteAccessCoordinator.refresh()
                RemoteAccessCoordinator.isGranted(RemoteBackend.SHIZUKU) ||
                    EmbeddedAdbManager.isReady ||
                    RemoteAccessCoordinator.isGranted(RemoteBackend.ROOT)
            }
            DeviceMode.ACCESSIBILITY -> AccessibilityHelperService.isConnected.value
        }
    }

    /** 仅本机模式：未配置 Shizuku 等特权服务时禁止启动。 */
    private fun requireLocalPrivilegeConfigured() {
        if (!preferences.state.value.local) return
        check(isLocalPrivilegeConfigured(refreshRemote = true)) {
            "未配置 Shizuku、Root 或无障碍等特权服务，已禁止启动，请先在设置中完成授权"
        }
    }
    private fun serviceEnvironment() = mapOf(
        "AZURPILOT_INFERENCE_URL" to models.address,
        "AZURPILOT_INFERENCE_TOKEN" to models.token,
        "COLUMNS" to "80",
    )
    suspend fun openEmulator(name: String): Pair<String, JsonObject> {
        val saved = preferences.state.value
        val current = target
        check(!saved.local && instance == name)
        val credential = requireNotNull(saved.password)
        val key = credential.encodeToByteArray().toByteString().sha256()
        val nonce = UUID.randomUUID().toString().replace("-", "")
        val offer = "play:$nonce:$name"
        val response = communication.request("emulator.open", buildJsonObject {
            put("instance", name)
            put("nonce", nonce)
            put("proof", offer.encodeToByteArray().toByteString().hmacSha256(key).hex())
        }).jsonObject
        check(current == target && instance == name)
        val payload = response.getValue("payload").jsonPrimitive.content
        val root = "$offer:${payload.substringBefore(':')}".encodeToByteArray().toByteString().hmacSha256(key)
        check(payload.encodeToByteArray().toByteString().hmacSha256(root).hex() ==
            response.getValue("proof").jsonPrimitive.content)
        return root.hex() to response
    }

    private suspend fun activate(
        configuration: HostConfiguration,
        persist: Boolean = true,
        connect: Boolean = true,
    ) = targetMutex.withLock {
        val id = UUID.randomUUID().toString()
        val endpoint = pairing.endpoint(id, configuration.endpoint, configuration.password, configuration.local)
        communication.disconnect()
        target = id; instance = null; instances = JsonArray(emptyList()); topics = JsonObject(emptyMap()); notice = null
        if (persist) {
            val remembered = if (configuration.local) configuration else {
                val previous = configuration.targets.firstOrNull { it.entry == configuration.endpoint }
                val saved = SavedTarget(previous?.id ?: UUID.randomUUID().toString(), configuration.targetName, configuration.endpoint, configuration.password)
                configuration.copy(targets = configuration.targets.filter { it.entry != saved.entry } + saved)
            }
            preferences.save(remembered)
        }
        communication.subscribe(Subscription(topics = setOf("instances")))
        if (connect) communication.connect(endpoint)
        publish()
    }
    private suspend fun refresh() = targetMutex.withLock { refreshInstances() }

    private suspend fun refreshInstances() {
        val list = communication.request("instances.list") as? JsonArray ?: throw ApiException("INVALID_RESPONSE", "AP instances.list did not return an array")
        updateInstances(list)
        publish()
        subscribeInstance()
        instance?.let { name ->
            val overview = communication.request("overview.get", buildJsonObject { put("instance", name) })
            topics = JsonObject(topics + ("overview" to overview))
            val logs = communication.request("logs.get", buildJsonObject { put("instance", name); put("after", 0) })
            topics = JsonObject(topics + ("logs" to logs))
        }
        publish()
    }

    private fun instanceNames(list: JsonArray) = list.mapNotNull {
        (it as? JsonObject)?.get("name")?.jsonPrimitive?.contentOrNull
    }

    private fun updateInstances(list: JsonArray): Boolean {
        instances = list
        val names = instanceNames(list)
        if (instance in names) return false
        val selected = names.firstOrNull()
        if (instance == selected) return false
        instance = selected
        topics = JsonObject(emptyMap())
        return true
    }

    private suspend fun selectInstance(name: String) = targetMutex.withLock {
        if (name !in instanceNames(instances)) refreshInstances()
        require(name in instanceNames(instances)) { "该实例已删除，请选择其他实例" }
        switchingInstance = true
        instance = name; topics = JsonObject(emptyMap())
        publish()
        try {
            refreshInstances()
        } finally {
            switchingInstance = false
            publish()
        }
    }
    private suspend fun subscribeInstance() = communication.subscribe(Subscription(instance,
        if (instance == null) setOf("instances") else setOf("instances", "overview", "logs")))

    fun refreshOverlayPermission() {
        publish()
    }

    private fun publish() {
        publishRequests.tryEmit(Unit)
    }

    private fun publishNow() {
        val config = preferences.state.value
        val connection = communication.state.value
        val overviewLoading = switchingInstance ||
            (config.local && (autoStarting || runtime.state.value is RuntimeState.Starting)) ||
            connection is ConnectionState.Connecting ||
            (connection is ConnectionState.Connected && connection !== refreshedConnection)
        val next = buildJsonObject {
            put("overviewLoading", overviewLoading)
            put("loaded", loaded); put("target", target); put("name", config.targetName); put("local", config.local)
            put("theme", config.theme); put("busy", pending > 0); put("installed", manager.installer.installed)
            put("releaseSource", config.releaseSource.name)
            put("mirrorId", config.mirrorId)
            put("customMirror", config.customMirror)
            put("mirrorChyanEnabled", config.mirrorChyanEnabled)
            put("lanAccessEnabled", config.lanAccessEnabled)
            if (config.lanAccessEnabled) {
                resolveLanIpv4()?.let { ip ->
                    put("lanAccessUrl", "http://$ip:${manager.currentWebuiPort}")
                }
            }
            put("hasMirrorChyanCdk", config.mirrorChyanCdk.isNotBlank())
            put("autoUpdateEnabled", config.autoUpdateEnabled)
            put("autoHotUpdateEnabled", config.autoHotUpdateEnabled)
            put("updateNotifyEnabled", config.updateNotifyEnabled)
            manager.installer.installedVersion()?.let { put("runtimeVersion", it) }
            put("hasPreviousRuntime", manager.installer.hasPrevious)
            put("runtimeSwitchRevision", runtimeSwitchRevision)
            manager.installer.previousVersion()?.let { put("previousRuntimeVersion", it) }
            put("targets", buildJsonArray { config.targets.forEach { saved -> add(buildJsonObject {
                put("id", saved.id); put("name", saved.name); put("entry", saved.entry)
                put("active", !config.local && config.endpoint == saved.entry)
            }) } })
            (communication.state.value as? ConnectionState.Failed)?.let {
                put("connectionError", it.message); put("connectionErrorCode", it.code)
            }
            if (!config.local && connection is ConnectionState.Connected) {
                connection.currentTransport.value?.let { put("transport", it) }
            }
            put("connection", when (connection) {
                is ConnectionState.Connected -> "connected"; is ConnectionState.Connecting -> "connecting"
                is ConnectionState.AuthenticationRequired -> "authenticationRequired"; is ConnectionState.Failed -> "failed"; else -> "disconnected"
            })
            put("runtime", when (runtime.state.value) { RuntimeState.Ready -> "running"; is RuntimeState.Starting -> "starting"; is RuntimeState.Failed -> "failed"; else -> "stopped" })
            put("installation", manager.installer.state.value.javaClass.simpleName)
            (manager.installer.state.value as? com.azurpilot.ghio.core.manage.InstallationState.Extracting)?.let {
                put("extractionEntries", it.entries)
                put("extractionBytes", it.read)
                put("extractionTotal", it.total)
            }
            // 运行态自身的失败优先；还没进入运行态就失败时用启动失败原因兜底。
            // Prefer the runtime's own failure reason; fall back to a start-time failure.
            ((runtime.state.value as? RuntimeState.Failed)?.reason ?: runtimeFailure)
                ?.let { put("runtimeError", it) }
            instance?.let { put("instance", it) }; put("instances", instances); put("topics", topics)
            notice?.let { put("notice", it) }
            put("keepalive", keepAlive.statusJson())
            put("appLockEnabled", config.appLockEnabled)
            put("appLockSupported", appLock.canAuthenticate(context))
            put("appLockUnlocked", appLock.isUnlocked.value)
            put("ocrConfig", buildJsonObject {
                put("threads", config.ocrThreads)
                put("precision", config.ocrPrecision)
                put("power", config.ocrPower)
                put("hardwareAccelerationRequested", config.ocrHardwareAccelerationRequested)
            })
            put("localeTag", config.localeTag)
            put("oobeCompleted", config.oobeCompleted)
            put("communityNoticeAccepted", config.communityNoticeAccepted)
            put("floatingBallEnabled", config.floatingBallEnabled)
            put("borderOverlayEnabled", config.borderOverlayEnabled)
            put("screenSaverAuto", config.screenSaverAuto)
            put("screenSaverBrightness", config.screenSaverBrightness)
            put("useDynamicColor", config.useDynamicColor)
            put("customAccentArgb", config.customAccentArgb)
            put("pureBlack", config.pureBlack)
            put("liquidGlass", config.liquidGlass)
            put("floatingBar", config.floatingBar)
            put("textScale", config.textScale)
            put("hiddenResources", buildJsonArray { config.hiddenResources.forEach { add(it) } })
            put("canDrawOverlays", android.provider.Settings.canDrawOverlays(context))
            put("device", buildJsonObject {
                val dev = device.state.value
                put("ready", dev.ready)
                put("loginOnPrimary", dev.loginOnPrimary)
                dev.mode?.let { put("mode", it.name) }
                dev.displayId?.let { put("displayId", it) }
                put("width", dev.width); put("height", dev.height)
                put("dpi", dev.dpi); put("refreshRate", dev.refreshRate)
                put("savedMode", config.deviceMode)
                put("savedPrivilege", config.privilege)
                put("vdWidth", config.vdWidth); put("vdHeight", config.vdHeight)
                put("vdDpi", config.vdDpi); put("vdFps", config.vdFps)
                put("hasUnlockPin", config.unlockPin.isNotEmpty())
                put("embeddedAdbReady", com.azurpilot.ghio.coredevice.privileged.EmbeddedAdbManager.isReady)
                put("embeddedAdbStatus", EmbeddedAdbManager.status.value.name)
                put("wirelessPairingSupported", android.os.Build.VERSION.SDK_INT >= 30)
                put("accessibilityConnected", com.azurpilot.ghio.coredevice.accessibility.AccessibilityHelperService.isConnected.value)
                put("shizukuGranted", com.azurpilot.ghio.coredevice.privileged.RemoteAccessCoordinator.isGranted(RemoteBackend.SHIZUKU))
                put("rootGranted", com.azurpilot.ghio.coredevice.privileged.RemoteAccessCoordinator.isGranted(RemoteBackend.ROOT))
                put("privilegeConfigured", isLocalPrivilegeConfigured(refreshRemote = false))
            })
            put("updates", buildJsonObject {
                val up = updates.state.value
                put("busy", up.busy); up.error?.let { put("error", it) }
                up.phase?.let { put("phase", it) }
                up.app?.let { put("app", it.version) }; up.runtime?.let { put("runtime", it.version) }
                put("checked", up.runtimeCheck.checked)
                up.runtimeCheck.latestVersion?.let { put("latestRuntime", it) }
                up.runtimeCheck.installedVersion?.let { put("installedRuntime", it) }
                up.latestAppVersion?.let { put("latestApp", it) }
                put("currentApp", com.azurpilot.ghio.BuildConfig.VERSION_NAME)
                put("needsInstallPermission", up.needsInstallPermission)
                put("downloadedBytes", updates.downloadProgress.value.downloaded)
                updates.downloadProgress.value.total?.let { put("totalBytes", it) }
            })
            if (config.local) put("hotUpdate", buildJsonObject {
                hotUpdateStatus?.forEach { (key, value) -> put(key, value) }
                put("hostBusy", hotUpdateBusy)
                hotUpdateError?.let { put("error", it) }
            })
        }
        if (next == _view.value) return
        _view.value = next
        com.azurpilot.ghio.core.widget.AzurPilotWidgetUpdater.updateAll(context)
    }

    private fun resolveLanIpv4(): String? = runCatching {
        val interfaces = java.net.NetworkInterface.getNetworkInterfaces()?.toList().orEmpty()
        val candidates = interfaces.filter { it.isUp && !it.isLoopback && !it.isVirtual }
            .sortedByDescending { it.name.startsWith("wlan", ignoreCase = true) }
        for (iface in candidates) {
            for (addr in iface.inetAddresses.toList()) {
                if (!addr.isLoopbackAddress && addr is java.net.Inet4Address) {
                    val host = addr.hostAddress
                    if (!host.isNullOrBlank()) return@runCatching host
                }
            }
        }
        null
    }.getOrNull()
}
