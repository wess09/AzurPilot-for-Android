package com.azurpilot.ghio.coredevice

import android.accessibilityservice.AccessibilityService
import android.accessibilityservice.GestureDescription
import android.content.Context
import android.graphics.Bitmap
import android.graphics.Path
import android.os.Build
import android.os.Bundle
import android.os.Process
import android.view.Display
import android.view.Surface
import android.view.accessibility.AccessibilityNodeInfo
import com.azurpilot.ghio.BuildConfig
import com.azurpilot.ghio.constant.AppPaths
import com.azurpilot.ghio.constant.DefaultDisplayConfig
import com.azurpilot.ghio.coredevice.accessibility.AccessibilityHelperService
import com.azurpilot.ghio.coredevice.privileged.RemoteAccessCoordinator
import com.azurpilot.ghio.coredevice.privileged.RemoteServiceManager
import com.azurpilot.ghio.domain.RemoteBackend
import java.io.BufferedInputStream
import java.io.ByteArrayOutputStream
import java.net.InetSocketAddress
import java.net.Socket
import kotlinx.coroutines.*
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.suspendCancellableCoroutine
import org.json.JSONObject
import kotlin.coroutines.resume
import kotlin.coroutines.resumeWithException

/** 只定义设备能力及其当前状态。 / Defines device capabilities and current state only. */
enum class DeviceMode { VIRTUAL_DISPLAY, ACCESSIBILITY }
/** 设备状态不引用 AP 实例或任务。 / Device state does not refer to AP instances or tasks. */
data class DeviceState(
    val mode: DeviceMode? = null,
    val ready: Boolean = false,
    val displayId: Int? = null,
    val width: Int = DefaultDisplayConfig.WIDTH,
    val height: Int = DefaultDisplayConfig.HEIGHT,
    val dpi: Int = 0,
    val refreshRate: Float = 0f,
    val loginOnPrimary: Boolean = false,
)

/** 手动启动游戏的结果。 / Result of starting a game manually. */
enum class GameLaunchStatus { OPENED, PRIMARY_LOGIN, DISPATCHED }

/**
 * 设备层唯一控制入口；上层决定何时启动，底层只操作屏幕、输入与截图。
 * Sole device-control entry. The host owns lifecycle policy; this layer owns displays, input, and capture.
 */
class DeviceController(private val context: Context, private val scope: CoroutineScope) {
    private val mutex = Mutex()
    private val _state = MutableStateFlow(DeviceState())
    val state = _state.asStateFlow()
    @Volatile private var backend = RemoteBackend.SHIZUKU
    private var heartbeat: Job? = null
    private val primaryBridge = com.azurpilot.ghio.coredevice.accessibility.PrimaryDisplayBridge {
        state.value.mode == DeviceMode.ACCESSIBILITY && state.value.ready
    }
    @Volatile private var vdWidth = DefaultDisplayConfig.WIDTH
    @Volatile private var vdHeight = DefaultDisplayConfig.HEIGHT
    @Volatile private var vdDpi = 0
    @Volatile private var vdRefreshRate = 0f
    private val primaryTouchLock = Any()
    private val primaryTouchPoints = ArrayList<Pair<Float, Float>>()
    private var primaryTouchDownMs = 0L

    init {
        RemoteServiceManager.initialize(context) { backend }
        // Python 在虚拟屏模式也会先 ping 此通道；监听器随宿主存活，模式只控制操作权限。
        // Python probes this socket in virtual-display mode too; keep mode discovery available.
        primaryBridge.start()
        scope.launch {
            AccessibilityHelperService.isConnected.collect { connected ->
                if (!connected && state.value.mode == DeviceMode.ACCESSIBILITY) _state.value = DeviceState(DeviceMode.ACCESSIBILITY)
            }
        }
    }

    /** 宿主负责授权；设备层只选择已授权连接的执行后端。 / The host owns grants; the device selects its execution backend. */
    fun selectBackend(selected: RemoteBackend) { backend = selected }

    suspend fun start(mode: DeviceMode) = mutex.withLock {
        primaryBridge.start()
        check(primaryBridge.isRunning) { "设备模式查询通道初始化失败" }
        if (state.value.ready && state.value.mode == mode) return@withLock
        stopSafely()
        stopInternal()
        when (mode) {
            DeviceMode.ACCESSIBILITY -> {
                check(Build.VERSION.SDK_INT >= 30) { "主屏截图需要 Android 11 或更高版本" }
                check(AccessibilityHelperService.connectedService != null) { "请先开启无障碍服务" }
                _state.value = DeviceState(
                    mode = mode,
                    ready = true,
                    displayId = Display.DEFAULT_DISPLAY,
                    width = DefaultDisplayConfig.WIDTH,
                    height = DefaultDisplayConfig.HEIGHT,
                    dpi = 0,
                    refreshRate = 0f,
                )
            }
            DeviceMode.VIRTUAL_DISPLAY -> withContext(Dispatchers.IO) {
                check(RemoteAccessCoordinator.isGranted(backend)) { "请先授权 Shizuku、内置 ADB 或 Root" }
                val service = RemoteServiceManager.getInstance()
                check(service.setup(context.filesDir.absolutePath, AppPaths.DEBUG_DIR.absolutePath, BuildConfig.DEBUG))
                service.configureVirtualDisplay(vdWidth, vdHeight, vdDpi, vdRefreshRate)
                val display = service.startVirtualDisplay()
                check(display != DefaultDisplayConfig.DISPLAY_NONE) { "无法创建虚拟屏" }
                _state.value = DeviceState(mode, true, display, vdWidth, vdHeight, vdDpi, vdRefreshRate)
                heartbeat = scope.launch(Dispatchers.IO) {
                    while (isActive) {
                        try {
                            service.heartbeat(Process.myPid())
                            val loginOnPrimary = service.isGameLoginOnPrimary()
                            _state.update { current ->
                                if (current.mode == mode && current.ready) current.copy(loginOnPrimary = loginOnPrimary)
                                else current
                            }
                        }
                        catch (_: Exception) { _state.value = DeviceState(mode); break }
                        delay(2000)
                    }
                }
            }
        }
    }

    suspend fun stop(force: Boolean = false) = mutex.withLock {
        if (!force) stopSafely()
        stopInternal()
    }

    private suspend fun stopSafely() {
        if (state.value.mode != DeviceMode.VIRTUAL_DISPLAY || !state.value.ready) return
        withContext(Dispatchers.IO) {
            val service = RemoteServiceManager.serviceOrNull() ?: return@withContext
            if (!service.stopVirtualDisplaySafely()) {
                bridge(JSONObject().put("method", "app_exit"))
                check(service.stopVirtualDisplaySafely()) { "游戏尚未完成关闭，请稍后重试；卡死时可选择强制结束" }
            }
        }
    }
    private suspend fun stopInternal() {
        heartbeat?.cancelAndJoin(); heartbeat = null
        synchronized(primaryTouchLock) { primaryTouchPoints.clear(); primaryTouchDownMs = 0L }
        if (state.value.mode == DeviceMode.VIRTUAL_DISPLAY) withContext(Dispatchers.IO) {
            RemoteServiceManager.serviceOrNull()?.stopVirtualDisplay()
        }
        _state.value = DeviceState()
    }

    /** 配置虚拟屏分辨率、DPI 与刷新率；虚拟屏已就绪时立即重建生效。 / Configures virtual display geometry and refresh rate; applies immediately when running. */
    suspend fun configureDisplay(width: Int, height: Int, dpi: Int = 0, refreshRate: Float = 0f) = mutex.withLock {
        require(width > 0 && height > 0) { "无效的分辨率：${width}x${height}" }
        require(dpi == 0 || dpi in 72..960) { "无效的 DPI：$dpi" }
        require(refreshRate.isFinite() && refreshRate >= 0f) { "无效的刷新率：$refreshRate" }
        if (state.value.mode == DeviceMode.VIRTUAL_DISPLAY && state.value.ready) {
            val display = withContext(Dispatchers.IO) {
                RemoteServiceManager.getInstance().configureVirtualDisplay(width, height, dpi, refreshRate)
            }
            if (display == DefaultDisplayConfig.DISPLAY_NONE) {
                _state.value = DeviceState(DeviceMode.VIRTUAL_DISPLAY)
                error("无法应用虚拟屏设置，请重新启动虚拟屏")
            }
            _state.value = DeviceState(DeviceMode.VIRTUAL_DISPLAY, true, display, width, height, dpi, refreshRate)
        }
        vdWidth = width
        vdHeight = height
        vdDpi = dpi
        vdRefreshRate = refreshRate
    }

    suspend fun touchDown(x: Int, y: Int) {
        if (state.value.mode == DeviceMode.ACCESSIBILITY) {
            synchronized(primaryTouchLock) {
                primaryTouchPoints.clear()
                primaryTouchPoints += x.toFloat() to y.toFloat()
                primaryTouchDownMs = android.os.SystemClock.uptimeMillis()
            }
            return
        }
        withContext(Dispatchers.IO) { RemoteServiceManager.serviceOrNull()?.touchDown(x, y) }
    }

    suspend fun touchMove(x: Int, y: Int) {
        if (state.value.mode == DeviceMode.ACCESSIBILITY) {
            synchronized(primaryTouchLock) {
                val last = primaryTouchPoints.lastOrNull()
                if (last != null && primaryTouchPoints.size < 128 &&
                    (kotlin.math.abs(last.first - x) >= 2f || kotlin.math.abs(last.second - y) >= 2f)
                ) {
                    primaryTouchPoints += x.toFloat() to y.toFloat()
                }
            }
            return
        }
        withContext(Dispatchers.IO) { RemoteServiceManager.serviceOrNull()?.touchMove(x, y) }
    }

    suspend fun touchUp(x: Int, y: Int) {
        if (state.value.mode == DeviceMode.ACCESSIBILITY) {
            val (points, duration) = synchronized(primaryTouchLock) {
                if (primaryTouchPoints.isEmpty()) return@synchronized null to 0L
                val pts = ArrayList(primaryTouchPoints).apply { add(x.toFloat() to y.toFloat()) }
                val elapsed = (android.os.SystemClock.uptimeMillis() - primaryTouchDownMs).coerceIn(30L, 10_000L)
                primaryTouchPoints.clear()
                primaryTouchDownMs = 0L
                pts to elapsed
            }
            if (points != null) {
                val path = Path().apply {
                    moveTo(points.first().first, points.first().second)
                    for (i in 1 until points.size) lineTo(points[i].first, points[i].second)
                }
                dispatchPrimaryPath(path, duration)
            }
            return
        }
        withContext(Dispatchers.IO) { RemoteServiceManager.serviceOrNull()?.touchUp(x, y) }
    }

    suspend fun setDisplayPower(on: Boolean) = withContext(Dispatchers.IO) {
        RemoteServiceManager.getInstance().setDisplayPower(on)
    }

    suspend fun lockAndSleep(): Int = withContext(Dispatchers.IO) {
        RemoteServiceManager.getInstance().lockAndSleep()
    }

    suspend fun unlock(credential: String? = null): Int = withContext(Dispatchers.IO) {
        RemoteServiceManager.getInstance().unlock(credential.orEmpty())
    }

    suspend fun isScreenOn(): Boolean = withContext(Dispatchers.IO) {
        RemoteServiceManager.getInstance().isScreenOn()
    }

    suspend fun stopTargetApp(): Boolean = mutex.withLock {
        withContext(Dispatchers.IO) { RemoteServiceManager.getInstance().stopTargetApp() }
    }

    /** 结束游戏窗口并等待生命周期收尾。 / Finishes the game window and waits for lifecycle completion. */
    suspend fun requestGameExit(): Boolean = mutex.withLock {
        check(state.value.mode == DeviceMode.VIRTUAL_DISPLAY && state.value.ready) { "虚拟屏未就绪" }
        withContext(Dispatchers.IO) {
            bridge(JSONObject().put("method", "app_exit")).first.getBoolean("closed")
        }
    }

    /** 返回特权进程可见的可启动游戏包。 / Returns launchable game packages visible to the privileged process. */
    suspend fun installedGamePackages(): List<String> = withContext(Dispatchers.IO) {
        val packages = bridge(JSONObject().put("method", "app_list")).first.getJSONArray("packages")
        List(packages.length()) { packages.getString(it) }
    }

    /** 在虚拟屏打开游戏。 / Opens the game on the virtual display. */
    suspend fun launchGame(packageName: String?, primaryLogin: Boolean = false, returnToVirtual: Boolean = false): GameLaunchStatus {
        val current = state.value
        val displayId = current.displayId
        check(current.mode == DeviceMode.VIRTUAL_DISPLAY && current.ready && displayId != null) { "虚拟屏未就绪" }
        return withContext(Dispatchers.IO) {
            val (response, _) = bridge(JSONObject().put("method", "app_start")
                .put("package", packageName ?: "auto").put("force_stop", false)
                .put("displayId", displayId).put("wait_for_display", true)
                .put("manual_launch", true)
                .put("primary_login", primaryLogin).put("return_to_virtual", returnToVirtual), readTimeoutMs = 30_000)
            check(response.optInt("displayId") == displayId) { "虚拟屏已重建，请重试" }
            when {
                response.optBoolean("loginOnPrimary") -> {
                    _state.update { current ->
                        if (current.displayId == displayId) current.copy(loginOnPrimary = true) else current
                    }
                    GameLaunchStatus.PRIMARY_LOGIN
                }
                response.optBoolean("verified") -> GameLaunchStatus.OPENED
                else -> GameLaunchStatus.DISPATCHED
            }
        }
    }

    suspend fun grantPermissions(
        packageName: String = context.packageName,
        permissions: Int = com.azurpilot.ghio.constant.PrivilegedGrant.ALL,
    ): Int = withContext(Dispatchers.IO) {
        val uid = runCatching {
            @Suppress("DEPRECATION")
            context.packageManager.getPackageInfo(packageName, 0).applicationInfo?.uid
        }.getOrNull() ?: android.os.Process.myUid()
        RemoteServiceManager.getInstance().grantPermissions(packageName, uid, permissions)
    }

    fun startAdbPairingNotification() {
        check(android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.R) { "系统无线调试配对需要 Android 11+" }
        context.startForegroundService(
            android.content.Intent(context, com.azurpilot.ghio.coredevice.privileged.AdbPairingService::class.java)
        )
    }

    /** Flutter 只持有显示 Surface，设备层不绘制 GUI。 / Flutter owns its display surface; the device layer draws no GUI. */
    suspend fun setPreviewSurface(surface: Surface?) = mutex.withLock {
        withContext(Dispatchers.IO) {
            if (surface == null) {
                if (state.value.mode == DeviceMode.VIRTUAL_DISPLAY) {
                    RemoteServiceManager.serviceOrNull()?.setMonitorSurface(null)
                }
            } else {
                check(state.value.mode == DeviceMode.VIRTUAL_DISPLAY && state.value.ready) { "虚拟屏未就绪" }
                RemoteServiceManager.getInstance().setMonitorSurface(surface)
            }
        }
    }

    suspend fun click(x: Int, y: Int) {
        require(x >= 0 && y >= 0)
        check(state.value.ready)
        if (state.value.mode == DeviceMode.ACCESSIBILITY) gesture(x, y, x, y, 50)
        else withContext(Dispatchers.IO) {
            val service = RemoteServiceManager.getInstance()
            val current = state.value
            require(x < current.width && y < current.height)
            service.touchDown(x, y)
            try { delay(50) } finally { service.touchUp(x, y) }
        }
    }
    suspend fun swipe(x1: Int, y1: Int, x2: Int, y2: Int, duration: Long) {
        check(state.value.ready); require(duration in 1..60_000)
        if (state.value.mode == DeviceMode.ACCESSIBILITY) gesture(x1, y1, x2, y2, duration)
        else withContext(Dispatchers.IO) {
            val response = bridge(JSONObject().put("method", "swipe").put("x1", x1).put("y1", y1)
                .put("x2", x2).put("y2", y2).put("duration", duration))
            check(response.first.optBoolean("ok"))
        }
    }
    suspend fun input(text: String) {
        require(text.length in 1..65536); check(state.value.ready)
        if (state.value.mode == DeviceMode.ACCESSIBILITY) withContext(Dispatchers.Main) {
            val focused = requireNotNull(primary().rootInActiveWindow?.findFocus(AccessibilityNodeInfo.FOCUS_INPUT)) { "没有可输入的文本框" }
            check(focused.performAction(AccessibilityNodeInfo.ACTION_SET_TEXT, Bundle().apply {
                putCharSequence(AccessibilityNodeInfo.ACTION_ARGUMENT_SET_TEXT_CHARSEQUENCE, text)
            }))
        } else withContext(Dispatchers.IO) {
            check(bridge(JSONObject().put("method", "input_text").put("text", text)).first.optBoolean("ok"))
        }
    }

    suspend fun screenshot(): ByteArray = withContext(Dispatchers.IO) {
        check(state.value.ready)
        val bitmap = if (state.value.mode == DeviceMode.ACCESSIBILITY) capturePrimary() else {
            val (metadata, bytes) = bridge(JSONObject().put("method", "screencap"))
            val width = metadata.getInt("width"); val height = metadata.getInt("height")
            require(width.toLong() * height * 3 == bytes.size.toLong())
            val pixels = IntArray(width * height) { index ->
                val offset = index * 3
                (255 shl 24) or ((bytes[offset + 2].toInt() and 255) shl 16) or
                    ((bytes[offset + 1].toInt() and 255) shl 8) or (bytes[offset].toInt() and 255)
            }
            Bitmap.createBitmap(pixels, width, height, Bitmap.Config.ARGB_8888)
        }
        try { ByteArrayOutputStream().use { check(bitmap.compress(Bitmap.CompressFormat.PNG, 100, it)); it.toByteArray() } }
        finally { bitmap.recycle() }
    }
    private fun primary() = requireNotNull(AccessibilityHelperService.connectedService) { "无障碍服务未连接" }
    private suspend fun capturePrimary(): Bitmap = withContext(Dispatchers.Main) {
        check(Build.VERSION.SDK_INT >= 30)
        suspendCancellableCoroutine { continuation ->
            primary().takeScreenshot(Display.DEFAULT_DISPLAY, context.mainExecutor, object : AccessibilityService.TakeScreenshotCallback {
                override fun onSuccess(result: AccessibilityService.ScreenshotResult) {
                    val hardware = result.hardwareBuffer
                    try {
                        val source = requireNotNull(Bitmap.wrapHardwareBuffer(hardware, result.colorSpace))
                        val bitmap = try { requireNotNull(source.copy(Bitmap.Config.ARGB_8888, false)) } finally { source.recycle() }
                        if (continuation.isActive) continuation.resume(bitmap) else bitmap.recycle()
                    } catch (failure: Exception) { if (continuation.isActive) continuation.resumeWithException(failure) }
                    finally { hardware.close() }
                }
                override fun onFailure(code: Int) { if (continuation.isActive) continuation.resumeWithException(IllegalStateException("主屏截图失败：$code")) }
            })
        }
    }
    private suspend fun gesture(x1: Int, y1: Int, x2: Int, y2: Int, duration: Long) {
        val path = Path().apply { moveTo(x1.toFloat(), y1.toFloat()); lineTo(x2.toFloat(), y2.toFloat()) }
        dispatchPrimaryPath(path, duration)
    }

    private suspend fun dispatchPrimaryPath(path: Path, duration: Long) = withContext(Dispatchers.Main) {
        suspendCancellableCoroutine<Unit> { continuation ->
            val gesture = GestureDescription.Builder().addStroke(GestureDescription.StrokeDescription(path, 0, duration)).build()
            val accepted = primary().dispatchGesture(gesture, object : AccessibilityService.GestureResultCallback() {
                override fun onCompleted(description: GestureDescription) { if (continuation.isActive) continuation.resume(Unit) }
                override fun onCancelled(description: GestureDescription) { if (continuation.isActive) continuation.resumeWithException(IllegalStateException("手势被系统取消")) }
            }, null)
            if (!accepted && continuation.isActive) continuation.resumeWithException(IllegalStateException("系统拒绝手势"))
        }
    }
    private fun bridge(request: JSONObject, readTimeoutMs: Int = 15_000): Pair<JSONObject, ByteArray> {
        Socket().use { socket ->
            socket.connect(InetSocketAddress("127.0.0.1", 22301), 3000)
            socket.soTimeout = readTimeoutMs
            socket.getOutputStream().write((request.put("id", 1).toString() + "\n").toByteArray())
            val input = BufferedInputStream(socket.getInputStream())
            val header = ByteArrayOutputStream()
            while (true) {
                val next = input.read(); check(next >= 0) { "设备桥已断开" }; if (next == 10) break
                require(header.size() < 65536); header.write(next)
            }
            val response = JSONObject(header.toString(Charsets.UTF_8.name()))
            check(response.optBoolean("ok")) { response.optString("error", "设备操作失败") }
            val length = response.optInt("length", 0); require(length in 0..64 * 1024 * 1024)
            val bytes = ByteArray(length); var offset = 0
            while (offset < length) { val read = input.read(bytes, offset, length - offset); check(read > 0); offset += read }
            return response to bytes
        }
    }
}
