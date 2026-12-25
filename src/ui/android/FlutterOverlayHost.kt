package com.azurpilot.ghio.ui

import android.animation.Animator
import android.animation.AnimatorListenerAdapter
import android.animation.ValueAnimator
import android.content.Context
import android.content.Intent
import android.content.res.Configuration
import android.graphics.Matrix
import android.graphics.PixelFormat
import android.graphics.SurfaceTexture
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.view.ContextThemeWrapper
import android.view.Gravity
import android.view.MotionEvent
import android.view.TextureView
import android.view.ViewConfiguration
import android.view.WindowManager
import android.view.animation.OvershootInterpolator
import android.widget.FrameLayout
import com.azurpilot.ghio.MainActivity
import com.azurpilot.ghio.R
import com.azurpilot.ghio.core.manage.HostSnapshotReader
import io.flutter.FlutterInjector
import io.flutter.embedding.android.FlutterTextureView
import io.flutter.embedding.android.FlutterView
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import kotlin.math.abs
import kotlin.math.roundToInt
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.booleanOrNull
import kotlinx.serialization.json.buildJsonArray
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.longOrNull
import kotlinx.serialization.json.put
import timber.log.Timber

/**
 * 基于独立透明 FlutterEngine + FlutterTextureView 的系统级悬浮窗宿主。
 *
 * - 收起态：紧凑 68dp 透明悬浮球窗口，采用原生 rawX/rawY 零抖动拖拽 + 过冲弹簧吸边动画，
 *   球体视觉、呼吸光环、按压弹跳与状态切换全部由 Flutter 渲染。
 * - 展开态：切换为全屏透明窗口，Flutter 从悬浮球当前坐标以弹簧形变动画展开毛玻璃控制面板，
 *   收起动画完成后再缩回紧凑悬浮球窗口，避免任何突兀闪烁或触摸拦截残留。
 *
 * System overlay host backed by a dedicated transparent FlutterEngine + FlutterTextureView.
 * Uses native raw-coordinate dragging with spring edge-snapping in ball mode, and expands to a
 * full-screen transparent window so Flutter can animate a smooth spring morph from the ball anchor.
 */
class FlutterOverlayHost(
    private val context: Context,
    private val onCommand: (String, JsonObject, (Throwable?) -> Unit) -> Unit,
    private val onOpenScreenSaver: () -> Unit,
) {
    companion object {
        private const val CHANNEL_NAME = "azurpilot/overlay"
        private const val ENTRYPOINT_NAME = "overlayMain"
        private const val BALL_WINDOW_DP = 68f
        private const val EDGE_TUCK_DP = 4f
        private const val VERTICAL_MARGIN_DP = 32f
        private const val MAX_LOG_ENTRIES = 24
        private const val COLLAPSE_SAFETY_TIMEOUT_MS = 450L
    }

    private val windowManager = context.getSystemService(Context.WINDOW_SERVICE) as WindowManager
    private val mainHandler = Handler(Looper.getMainLooper())
    private val themedContext = ContextThemeWrapper(context.applicationContext, R.style.Theme_AzurPilotApp)

    private var engine: FlutterEngine? = null
    private var channel: MethodChannel? = null
    private var container: OverlayTouchContainer? = null
    private var flutterView: FlutterView? = null
    private var windowLayoutParams: WindowManager.LayoutParams? = null
    private var snapAnimator: ValueAnimator? = null

    private var attached = false
    private var flutterReady = false
    private var ballEnabled = false
    private var isExpanded = false
    private var isLocked = false
    private var isDragging = false
    private var dockSide = "right"
    private var savedBallX: Int? = null
    private var savedBallY: Int? = null
    private var latestSnapshot: JsonObject = JsonObject(emptyMap())
    private var lastSentPayload: String? = null
    private var collapseFallbackRunnable: Runnable? = null

    val isPanelOpen: Boolean
        get() = isExpanded

    fun updateSnapshot(snapshot: JsonObject) {
        latestSnapshot = snapshot
        if (attached) {
            pushState(force = false)
        }
    }

    fun setBallVisible(visible: Boolean) {
        ballEnabled = visible
        if (visible) {
            if (!Settings.canDrawOverlays(context)) {
                teardown()
                return
            }
            ensureAttached(startExpanded = isExpanded)
            pushState(force = false)
        } else {
            if (!isExpanded) {
                teardown()
            } else {
                // 面板因外部条件（例如关闭开关或切入主屏无障碍模式）需要立即隐藏。
                isExpanded = false
                teardown()
            }
        }
    }

    fun togglePanel() {
        if (!Settings.canDrawOverlays(context)) return
        if (isExpanded) {
            requestCollapse()
        } else {
            expandPanel()
        }
    }

    fun hideAll() {
        ballEnabled = false
        isExpanded = false
        teardown()
    }

    private fun ensureAttached(startExpanded: Boolean) {
        if (attached) return
        if (!Settings.canDrawOverlays(context)) return

        val loader = FlutterInjector.instance().flutterLoader()
        loader.startInitialization(context.applicationContext)
        loader.ensureInitializationComplete(context.applicationContext, null)

        val newEngine = FlutterEngine(context.applicationContext).also { eng ->
            val ch = MethodChannel(eng.dartExecutor.binaryMessenger, CHANNEL_NAME)
            ch.setMethodCallHandler(::handleMethodCall)
            channel = ch
            eng.dartExecutor.executeDartEntrypoint(
                DartExecutor.DartEntrypoint(loader.findAppBundlePath(), ENTRYPOINT_NAME),
            )
            eng.lifecycleChannel.appIsResumed()
        }

        val textureView = FlutterTextureView(themedContext).apply {
            isOpaque = false
        }
        // A TextureView scales its previous buffer to the new bounds until the
        // renderer submits a replacement. Keep that stale buffer off-screen.
        val delegate = checkNotNull(textureView.surfaceTextureListener)
        textureView.surfaceTextureListener = object : TextureView.SurfaceTextureListener by delegate {
            private var previousFrame: Long? = null

            override fun onSurfaceTextureSizeChanged(surface: SurfaceTexture, width: Int, height: Int) {
                // Size changes can trigger an update callback without a new buffer.
                previousFrame = surface.timestamp
                textureView.setTransform(Matrix().apply { setTranslate(width.toFloat(), height.toFloat()) })
                delegate.onSurfaceTextureSizeChanged(surface, width, height)
            }

            override fun onSurfaceTextureUpdated(surface: SurfaceTexture) {
                delegate.onSurfaceTextureUpdated(surface)
                val previous = previousFrame ?: return
                if (surface.timestamp == previous) return
                previousFrame = null
                textureView.setTransform(null)
            }
        }
        val fView = FlutterView(themedContext, textureView).apply {
            attachToFlutterEngine(newEngine)
            setBackgroundColor(android.graphics.Color.TRANSPARENT)
        }

        val hostContainer = OverlayTouchContainer(themedContext).apply {
            setBackgroundColor(android.graphics.Color.TRANSPARENT)
            addView(
                fView,
                FrameLayout.LayoutParams(
                    FrameLayout.LayoutParams.MATCH_PARENT,
                    FrameLayout.LayoutParams.MATCH_PARENT,
                ),
            )
        }

        val lp = if (startExpanded) createPanelLayoutParams() else createBallLayoutParams()
        val added = runCatching {
            windowManager.addView(hostContainer, lp)
        }.onFailure {
            Timber.w(it, "FlutterOverlayHost addView failed")
        }.isSuccess

        if (!added) {
            runCatching { fView.detachFromFlutterEngine() }
            runCatching { newEngine.destroy() }
            channel?.setMethodCallHandler(null)
            channel = null
            return
        }

        engine = newEngine
        flutterView = fView
        container = hostContainer
        windowLayoutParams = lp
        attached = true
        flutterReady = false
        lastSentPayload = null
    }

    private fun teardown() {
        cancelCollapseFallback()
        snapAnimator?.cancel()
        snapAnimator = null
        isDragging = false
        flutterReady = false
        lastSentPayload = null

        val view = container
        container = null
        windowLayoutParams = null
        if (view != null && attached) {
            runCatching { windowManager.removeViewImmediate(view) }
                .onFailure { runCatching { windowManager.removeView(view) } }
        }
        attached = false

        val fView = flutterView
        flutterView = null
        if (fView != null) {
            runCatching { fView.detachFromFlutterEngine() }
        }

        channel?.setMethodCallHandler(null)
        channel = null

        val eng = engine
        engine = null
        if (eng != null) {
            runCatching { eng.lifecycleChannel.appIsPaused() }
            runCatching { eng.destroy() }
        }
    }

    private fun expandPanel() {
        if (!Settings.canDrawOverlays(context)) return
        cancelCollapseFallback()
        snapAnimator?.cancel()
        snapAnimator = null
        isDragging = false
        isExpanded = true

        if (!attached) {
            ensureAttached(startExpanded = true)
        } else {
            val lp = createPanelLayoutParams()
            windowLayoutParams = lp
            container?.let { view ->
                runCatching { windowManager.updateViewLayout(view, lp) }
                    .onFailure { Timber.w(it, "Failed to expand overlay window") }
            }
        }
        pushState(force = true)
    }

    private fun requestCollapse() {
        if (!isExpanded) return
        isExpanded = false
        pushState(force = true)
        scheduleCollapseFallback()
    }

    private fun finishCollapse() {
        cancelCollapseFallback()
        if (isExpanded) return
        if (!ballEnabled || !Settings.canDrawOverlays(context)) {
            teardown()
            return
        }
        val lp = createBallLayoutParams()
        windowLayoutParams = lp
        container?.let { view ->
            runCatching { windowManager.updateViewLayout(view, lp) }
                .onFailure { Timber.w(it, "Failed to shrink overlay window to ball") }
        }
        pushState(force = true)
    }

    private fun scheduleCollapseFallback() {
        cancelCollapseFallback()
        val task = Runnable { finishCollapse() }
        collapseFallbackRunnable = task
        mainHandler.postDelayed(task, COLLAPSE_SAFETY_TIMEOUT_MS)
    }

    private fun cancelCollapseFallback() {
        collapseFallbackRunnable?.let { mainHandler.removeCallbacks(it) }
        collapseFallbackRunnable = null
    }

    private fun handleMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "overlay.ready" -> {
                flutterReady = true
                pushState(force = true)
                result.success(true)
            }
            "overlay.expand" -> {
                expandPanel()
                result.success(true)
            }
            "overlay.collapse" -> {
                requestCollapse()
                result.success(true)
            }
            "overlay.onCollapsed" -> {
                finishCollapse()
                result.success(true)
            }
            "overlay.toggleRunner" -> {
                val (method, args) = HostSnapshotReader.runnerToggle(latestSnapshot)
                onCommand(method, args) { failure ->
                    if (failure == null) result.success(true)
                    else result.error("RUNNER_FAILED", failure.message, null)
                }
            }
            "overlay.toggleLock" -> {
                isLocked = !isLocked
                pushState(force = true)
                result.success(isLocked)
            }
            "overlay.openScreenSaver" -> {
                requestCollapse()
                mainHandler.postDelayed({ onOpenScreenSaver() }, 180L)
                result.success(true)
            }
            "overlay.openApp" -> {
                requestCollapse()
                runCatching {
                    context.startActivity(
                        Intent(context, MainActivity::class.java)
                            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP),
                    )
                }.onFailure { Timber.w(it, "Failed to open MainActivity from overlay") }
                result.success(true)
            }
            else -> result.notImplemented()
        }
    }

    private fun pushState(force: Boolean) {
        if (!attached || !flutterReady) return
        val payload = buildOverlayPayload().toString()
        if (!force && payload == lastSentPayload) return
        lastSentPayload = payload
        runCatching {
            channel?.invokeMethod("overlay.state", payload)
        }.onFailure { Timber.w(it, "Failed to push overlay state") }
    }

    private fun buildOverlayPayload(): JsonObject {
        val snapshot = latestSnapshot
        val metrics = context.resources.displayMetrics
        val dp = metrics.density.coerceAtLeast(1f)
        val ballPx = (BALL_WINDOW_DP * dp).roundToInt()
        val (bx, by) = resolvedBallPosition(ballPx)
        val centerXdp = (bx + ballPx / 2f) / dp
        val centerYdp = (by + ballPx / 2f) / dp

        val overview = HostSnapshotReader.overview(snapshot)
        val running = HostSnapshotReader.isRunnerRunning(snapshot)
        val currentTask = HostSnapshotReader.currentTaskName(snapshot)
        val instance = HostSnapshotReader.str(snapshot, "instance")
        val runtime = HostSnapshotReader.str(snapshot, "runtime") ?: "stopped"
        val connection = HostSnapshotReader.str(snapshot, "connection") ?: "disconnected"
        val busy = HostSnapshotReader.bool(snapshot, "busy")
        val theme = HostSnapshotReader.str(snapshot, "theme") ?: "system"
        val localeTag = HostSnapshotReader.str(snapshot, "localeTag") ?: "system"
        val pureBlack = HostSnapshotReader.bool(snapshot, "pureBlack")
        val customAccentArgb = (snapshot["customAccentArgb"] as? JsonPrimitive)?.longOrNull ?: 0L
        val statusRaw = HostSnapshotReader.str(overview, "status") ?: if (running) "running" else "idle"

        val logsObj = (snapshot["topics"] as? JsonObject)?.get("logs") as? JsonObject
        val rawEntries = logsObj?.get("entries") as? JsonArray
        val recentLogs = buildJsonArray {
            if (rawEntries != null && rawEntries.isNotEmpty()) {
                val startIdx = (rawEntries.size - MAX_LOG_ENTRIES).coerceAtLeast(0)
                for (i in startIdx until rawEntries.size) {
                    val item = rawEntries[i]
                    if (item is JsonObject) {
                        val level = (item["level"] as? JsonPrimitive)?.contentOrNull ?: "INFO"
                        val text = (item["text"] as? JsonPrimitive)?.contentOrNull
                            ?: (item["message"] as? JsonPrimitive)?.contentOrNull
                            ?: ""
                        if (text.isNotBlank()) {
                            add(
                                buildJsonObject {
                                    put("level", level)
                                    put("text", text)
                                },
                            )
                        }
                    } else if (item is JsonPrimitive && item.content.isNotBlank()) {
                        add(
                            buildJsonObject {
                                put("level", "INFO")
                                put("text", item.content)
                            },
                        )
                    }
                }
            }
        }

        return buildJsonObject {
            put("expanded", isExpanded)
            put("ballVisible", ballEnabled)
            put("locked", isLocked)
            put("dragging", isDragging)
            put("dockSide", dockSide)
            put("ballCenterX", centerXdp.toDouble())
            put("ballCenterY", centerYdp.toDouble())
            put("screenWidth", (metrics.widthPixels / dp).toDouble())
            put("screenHeight", (metrics.heightPixels / dp).toDouble())
            put("running", running)
            put("status", statusRaw)
            put("runtime", runtime)
            put("connection", connection)
            put("local", HostSnapshotReader.bool(snapshot, "local"))
            put("busy", busy)
            if (instance != null) put("instance", instance)
            if (currentTask != null) put("currentTask", currentTask)
            put("theme", theme)
            put("localeTag", localeTag)
            put("pureBlack", pureBlack)
            put("customAccentArgb", customAccentArgb)
            put("logs", recentLogs)
        }
    }

    private fun resolvedBallPosition(ballPx: Int): Pair<Int, Int> {
        val metrics = context.resources.displayMetrics
        val dp = metrics.density.coerceAtLeast(1f)
        val screenW = metrics.widthPixels
        val screenH = metrics.heightPixels
        val tuckPx = (EDGE_TUCK_DP * dp).roundToInt()
        val marginY = (VERTICAL_MARGIN_DP * dp).roundToInt()
        val maxY = (screenH - ballPx - marginY).coerceAtLeast(marginY)

        val defaultX = screenW - ballPx + tuckPx
        val defaultY = (screenH * 0.28f).roundToInt().coerceIn(marginY, maxY)
        val rawX = savedBallX ?: defaultX
        val rawY = savedBallY ?: defaultY

        val clampedX = if (rawX + ballPx / 2 >= screenW / 2) {
            dockSide = "right"
            screenW - ballPx + tuckPx
        } else {
            dockSide = "left"
            -tuckPx
        }
        val clampedY = rawY.coerceIn(marginY, maxY)
        savedBallX = clampedX
        savedBallY = clampedY
        return clampedX to clampedY
    }

    private fun createBallLayoutParams(): WindowManager.LayoutParams {
        val dp = context.resources.displayMetrics.density.coerceAtLeast(1f)
        val ballPx = (BALL_WINDOW_DP * dp).roundToInt()
        val (bx, by) = resolvedBallPosition(ballPx)
        return WindowManager.LayoutParams(
            ballPx,
            ballPx,
            WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY,
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
                WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN or
                WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS,
            PixelFormat.TRANSLUCENT,
        ).apply {
            windowAnimations = 0
            gravity = Gravity.TOP or Gravity.START
            x = bx
            y = by
            layoutInDisplayCutoutMode = WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_SHORT_EDGES
        }
    }

    private fun createPanelLayoutParams(): WindowManager.LayoutParams {
        return WindowManager.LayoutParams(
            WindowManager.LayoutParams.MATCH_PARENT,
            WindowManager.LayoutParams.MATCH_PARENT,
            WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY,
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
                WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN,
            PixelFormat.TRANSLUCENT,
        ).apply {
            windowAnimations = 0
            gravity = Gravity.TOP or Gravity.START
            x = 0
            y = 0
            layoutInDisplayCutoutMode = WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_SHORT_EDGES
        }
    }

    private fun animateSnapToEdge(view: OverlayTouchContainer, lp: WindowManager.LayoutParams) {
        val metrics = context.resources.displayMetrics
        val dp = metrics.density.coerceAtLeast(1f)
        val screenW = metrics.widthPixels
        val screenH = metrics.heightPixels
        val ballPx = lp.width.coerceAtLeast((BALL_WINDOW_DP * dp).roundToInt())
        val tuckPx = (EDGE_TUCK_DP * dp).roundToInt()
        val marginY = (VERTICAL_MARGIN_DP * dp).roundToInt()
        val maxY = (screenH - ballPx - marginY).coerceAtLeast(marginY)

        val snapRight = lp.x + ballPx / 2 >= screenW / 2
        val targetX = if (snapRight) screenW - ballPx + tuckPx else -tuckPx
        val targetY = lp.y.coerceIn(marginY, maxY)
        val startX = lp.x
        val startY = lp.y

        dockSide = if (snapRight) "right" else "left"
        savedBallX = targetX
        savedBallY = targetY

        snapAnimator?.cancel()
        snapAnimator = ValueAnimator.ofFloat(0f, 1f).apply {
            duration = 320L
            interpolator = OvershootInterpolator(0.85f)
            addUpdateListener { anim ->
                if (isExpanded || !attached) {
                    anim.cancel()
                    return@addUpdateListener
                }
                val f = anim.animatedValue as Float
                lp.x = (startX + (targetX - startX) * f).roundToInt()
                lp.y = (startY + (targetY - startY) * f).roundToInt()
                runCatching { windowManager.updateViewLayout(view, lp) }
            }
            addListener(object : AnimatorListenerAdapter() {
                override fun onAnimationEnd(animation: Animator) {
                    pushState(force = true)
                }
            })
            start()
        }
    }

    /**
     * 悬浮球模式下的轻量触摸包装容器：仅负责原生 rawX/rawY 跟手拖拽与弹簧吸边，
     * 点击与全部面板交互直接透传给内部 FlutterView。
     */
    private inner class OverlayTouchContainer(ctx: Context) : FrameLayout(ctx) {
        private val touchSlop = ViewConfiguration.get(ctx).scaledTouchSlop
        private var startX = 0
        private var startY = 0
        private var downRawX = 0f
        private var downRawY = 0f
        private var dragging = false

        override fun onConfigurationChanged(newConfig: Configuration?) {
            super.onConfigurationChanged(newConfig)
            if (attached && !isExpanded) {
                val lp = createBallLayoutParams()
                windowLayoutParams = lp
                runCatching { windowManager.updateViewLayout(this, lp) }
                pushState(force = true)
            } else if (attached) {
                pushState(force = true)
            }
        }

        override fun dispatchTouchEvent(ev: MotionEvent): Boolean {
            if (isExpanded || collapseFallbackRunnable != null) {
                return super.dispatchTouchEvent(ev)
            }
            val lp = windowLayoutParams ?: return super.dispatchTouchEvent(ev)
            when (ev.actionMasked) {
                MotionEvent.ACTION_DOWN -> {
                    snapAnimator?.cancel()
                    startX = lp.x
                    startY = lp.y
                    downRawX = ev.rawX
                    downRawY = ev.rawY
                    dragging = false
                    return super.dispatchTouchEvent(ev)
                }
                MotionEvent.ACTION_MOVE -> {
                    if (isLocked) return super.dispatchTouchEvent(ev)
                    val dx = (ev.rawX - downRawX).roundToInt()
                    val dy = (ev.rawY - downRawY).roundToInt()
                    if (!dragging && (abs(dx) > touchSlop || abs(dy) > touchSlop)) {
                        dragging = true
                        isDragging = true
                        val cancelEvent = MotionEvent.obtain(ev).apply {
                            action = MotionEvent.ACTION_CANCEL
                        }
                        super.dispatchTouchEvent(cancelEvent)
                        cancelEvent.recycle()
                        pushState(force = true)
                    }
                    if (dragging) {
                        val metrics = resources.displayMetrics
                        val dp = metrics.density.coerceAtLeast(1f)
                        val ballPx = lp.width.coerceAtLeast((BALL_WINDOW_DP * dp).roundToInt())
                        val tuckPx = (EDGE_TUCK_DP * dp).roundToInt()
                        lp.x = (startX + dx).coerceIn(-tuckPx, metrics.widthPixels - ballPx + tuckPx)
                        lp.y = (startY + dy).coerceIn(0, (metrics.heightPixels - ballPx).coerceAtLeast(0))
                        runCatching { windowManager.updateViewLayout(this, lp) }
                        return true
                    }
                    return super.dispatchTouchEvent(ev)
                }
                MotionEvent.ACTION_UP, MotionEvent.ACTION_CANCEL -> {
                    if (dragging) {
                        dragging = false
                        isDragging = false
                        pushState(force = true)
                        animateSnapToEdge(this, lp)
                        return true
                    }
                    return super.dispatchTouchEvent(ev)
                }
                else -> return super.dispatchTouchEvent(ev)
            }
        }
    }
}
