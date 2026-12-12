package com.azurpilot.ghio.core.overlay.screensaver

import android.annotation.SuppressLint
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Path
import android.graphics.PixelFormat
import android.graphics.drawable.GradientDrawable
import android.os.BatteryManager
import android.os.Build
import android.provider.Settings
import android.text.TextUtils
import android.view.Gravity
import android.view.MotionEvent
import android.view.View
import android.view.WindowManager
import android.view.animation.DecelerateInterpolator
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.TextView
import com.azurpilot.ghio.R
import com.azurpilot.ghio.core.config.AppTypeface
import com.azurpilot.ghio.core.manage.HostSnapshotReader
import java.lang.ref.WeakReference
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import kotlinx.coroutines.withTimeoutOrNull
import kotlinx.serialization.json.JsonObject
import timber.log.Timber

/**
 * 息屏运行悬浮遮罩管理器：AMOLED 纯黑省电蒙层 + 最低可控亮度 + 每 30 秒防烧屏漂移 + 丝滑滑动解锁。
 *
 * Manages the AMOLED-black screensaver overlay with dim brightness, 30s burn-in drift,
 * and a custom slide-to-unlock pill. Falls back to rendering directly inside
 * [ScreenSaverActivity] when overlay permission is not granted.
 */
class ScreenSaverOverlayManager(
    private val context: Context,
    private val viewFlow: StateFlow<JsonObject>,
    private val brightnessFlow: Flow<Float>,
    private val autoShowFlow: Flow<Boolean>,
) {
    private val windowManager = context.getSystemService(Context.WINDOW_SERVICE) as WindowManager
    private val scope = CoroutineScope(Dispatchers.Main + SupervisorJob())
    private var rootOverlay: FrameLayout? = null
    private var windowOverlayMounted: Boolean = false
    private var contentContainer: LinearLayout? = null
    private var clockView: TextView? = null
    private var dateView: TextView? = null
    private var taskDot: View? = null
    private var taskStateLabel: TextView? = null
    private var taskNameLabel: TextView? = null
    private var immersiveHost = WeakReference<ScreenSaverActivity>(null)
    private var hostReady: CompletableDeferred<Boolean>? = null
    private var loopJob: Job? = null
    private var observeJob: Job? = null
    private var drift = ScreenSaverDrift()
    private var brightness: Float = 0.08f
    private var autoEnabled: Boolean = false
    private var previousRunnerAlive: Boolean = false

    private val _isShowing = MutableStateFlow(false)
    val isShowing: StateFlow<Boolean> = _isShowing.asStateFlow()

    fun currentBrightness(): Float = brightness

    fun setup() {
        if (observeJob != null) return
        observeJob = scope.launch {
            launch {
                brightnessFlow.collect { next ->
                    brightness = next.coerceIn(0.01f, 0.5f)
                    updateWindowBrightness()
                }
            }
            launch {
                autoShowFlow.collect { autoEnabled = it }
            }
            launch {
                viewFlow.collect { snapshot ->
                    val mode = HostSnapshotReader.deviceMode(snapshot)
                    val runnerAlive = HostSnapshotReader.isRunnerRunning(snapshot)
                    if (autoEnabled && mode == "VIRTUAL_DISPLAY" && runnerAlive && !previousRunnerAlive) {
                        show()
                    }
                    if (!runnerAlive && _isShowing.value && autoEnabled) {
                        hide()
                    }
                    previousRunnerAlive = runnerAlive
                    refreshContent(snapshot)
                }
            }
        }
    }

    fun show(): Boolean {
        if (_isShowing.value || rootOverlay != null) return true
        val canOverlay = Settings.canDrawOverlays(context)
        val overlay = buildOverlayView()
        rootOverlay = overlay
        _isShowing.value = true

        val ready = CompletableDeferred<Boolean>()
        hostReady = ready
        scope.launch {
            val launchOk = runCatching {
                context.startActivity(
                    Intent(context, ScreenSaverActivity::class.java).addFlags(
                        Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP,
                    ),
                )
            }.onFailure {
                Timber.w(it, "ScreenSaver host Activity launch failed")
                ready.complete(false)
            }.isSuccess

            if (canOverlay) {
                if (launchOk) {
                    withTimeoutOrNull(450L) { ready.await() }
                }
                mountSystemOverlay(overlay)
            } else if (!launchOk) {
                hide()
            }
        }
        return true
    }

    fun hide() {
        loopJob?.cancel()
        loopJob = null
        val view = rootOverlay
        val mounted = windowOverlayMounted
        rootOverlay = null
        windowOverlayMounted = false
        clearViewRefs()
        _isShowing.value = false
        if (mounted && view != null) {
            runCatching { windowManager.removeView(view) }
        }
        immersiveHost.get()?.let { if (!it.isFinishing) it.finish() }
        immersiveHost = WeakReference(null)
    }

    /**
     * 由 [ScreenSaverActivity] 在 onCreate 调用。
     * 若未授予悬浮窗权限，则直接返回构建好的息屏视图供 Activity 承载；否则仅注册宿主。
     */
    internal fun attachHost(activity: ScreenSaverActivity): View? {
        immersiveHost = WeakReference(activity)
        val canOverlay = Settings.canDrawOverlays(context)
        if (!canOverlay) {
            val view = rootOverlay ?: buildOverlayView().also { rootOverlay = it }
            _isShowing.value = true
            startContentLoop()
            hostReady?.complete(true)
            return view
        }
        hostReady?.complete(true)
        return null
    }

    internal fun onHostDestroyed(activity: ScreenSaverActivity, hostingInWindow: Boolean) {
        if (immersiveHost.get() === activity) {
            immersiveHost = WeakReference(null)
            if (hostingInWindow && _isShowing.value) {
                loopJob?.cancel()
                loopJob = null
                rootOverlay = null
                windowOverlayMounted = false
                clearViewRefs()
                _isShowing.value = false
            }
        }
    }

    private fun mountSystemOverlay(overlay: FrameLayout) {
        if (windowOverlayMounted || rootOverlay !== overlay) return
        runCatching {
            windowManager.addView(overlay, createLayoutParams())
            windowOverlayMounted = true
            _isShowing.value = true
            startContentLoop()
        }.onFailure {
            Timber.e(it, "Failed to mount ScreenSaver overlay")
            hide()
        }
    }

    private fun startContentLoop() {
        drift = ScreenSaverDrift()
        refreshContent(viewFlow.value)
        loopJob?.cancel()
        loopJob = scope.launch {
            var ticks = 0
            while (isActive) {
                refreshClockAndBattery()
                if (ticks > 0 && ticks % 30 == 0) stepDrift()
                ticks++
                delay(1_000L)
            }
        }
    }

    private fun clearViewRefs() {
        contentContainer = null
        clockView = null
        dateView = null
        taskDot = null
        taskStateLabel = null
        taskNameLabel = null
    }

    @SuppressLint("ClickableViewAccessibility")
    private fun buildOverlayView(): FrameLayout {
        val dp = context.resources.displayMetrics.density
        fun px(v: Int) = (v * dp).toInt()
        fun pillBg(fill: Int, stroke: Int, radiusDp: Int = 999): GradientDrawable = GradientDrawable().apply {
            setColor(fill)
            cornerRadius = if (radiusDp >= 999) 999f else px(radiusDp).toFloat()
            setStroke(px(1), stroke)
        }

        val miSans = AppTypeface.miSans(context)
        val root = FrameLayout(context).apply {
            setBackgroundColor(Color.BLACK)
        }

        val container = LinearLayout(context).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER_HORIZONTAL
            setPadding(px(28), px(24), px(28), px(24))
        }

        // 1. AMOLED 大时钟与日期/电量行
        val clock = TextView(context).apply {
            typeface = miSans
            setTextColor(0xFFF1F5F9.toInt())
            textSize = 72f
            letterSpacing = -0.03f
            includeFontPadding = false
            gravity = Gravity.CENTER
        }
        val date = TextView(context).apply {
            typeface = miSans
            setTextColor(0xFF7C8BA1.toInt())
            textSize = 14f
            letterSpacing = 0.03f
            gravity = Gravity.CENTER
        }

        // 2. 当前任务状态卡片
        val taskCard = LinearLayout(context).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.START
            background = pillBg(0xFF0A0E15.toInt(), 0xFF1A2332.toInt(), radiusDp = 20)
            setPadding(px(18), px(14), px(18), px(14))
        }
        val taskHeader = LinearLayout(context).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
        }
        val tDot = View(context).apply {
            background = GradientDrawable().apply {
                shape = GradientDrawable.OVAL
                setColor(0xFF64748B.toInt())
            }
        }
        val tState = TextView(context).apply {
            typeface = miSans
            setTextColor(0xFF94A3B8.toInt())
            textSize = 12f
            maxLines = 1
        }
        taskHeader.addView(tDot, LinearLayout.LayoutParams(px(7), px(7)))
        taskHeader.addView(
            tState,
            LinearLayout.LayoutParams(LinearLayout.LayoutParams.WRAP_CONTENT, LinearLayout.LayoutParams.WRAP_CONTENT).apply {
                marginStart = px(8)
            },
        )
        val tName = TextView(context).apply {
            typeface = miSans
            setTextColor(0xFFE2E8F0.toInt())
            textSize = 15f
            maxLines = 1
            ellipsize = TextUtils.TruncateAt.END
        }
        taskCard.addView(taskHeader)
        taskCard.addView(
            tName,
            LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT).apply {
                topMargin = px(6)
            },
        )

        // 3. 自定义丝滑滑动解锁胶囊（矢量居中箭头，无文字基线偏移）
        val trackWidth = px(280)
        val trackHeight = px(56)
        val thumbSize = px(48)
        val thumbMargin = px(4)
        val maxTravel = (trackWidth - thumbSize - thumbMargin * 2).toFloat()

        val unlockTrack = FrameLayout(context).apply {
            background = pillBg(0xFF0B0F17.toInt(), 0xFF222D3F.toInt())
        }
        val hintText = TextView(context).apply {
            typeface = miSans
            text = context.getString(R.string.screensaver_swipe_to_unlock)
            setTextColor(0xFF7C8BA1.toInt())
            textSize = 13f
            letterSpacing = 0.03f
            gravity = Gravity.CENTER
            setPadding(px(28), 0, 0, 0)
        }
        val thumb = FrameLayout(context).apply {
            background = pillBg(0xFF172235.toInt(), 0xFF4F8DF5.toInt())
        }
        val chevronView = object : View(context) {
            private val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                color = 0xFF93C5FD.toInt()
                style = Paint.Style.STROKE
                strokeWidth = 2.2f * dp
                strokeCap = Paint.Cap.ROUND
                strokeJoin = Paint.Join.ROUND
            }
            private val path = Path()

            override fun onDraw(canvas: Canvas) {
                super.onDraw(canvas)
                val cx = width / 2f
                val cy = height / 2f
                val r = 4.5f * dp
                path.reset()
                path.moveTo(cx - r * 0.45f, cy - r)
                path.lineTo(cx + r * 0.65f, cy)
                path.lineTo(cx - r * 0.45f, cy + r)
                canvas.drawPath(path, paint)
            }
        }
        thumb.addView(chevronView, FrameLayout.LayoutParams(FrameLayout.LayoutParams.MATCH_PARENT, FrameLayout.LayoutParams.MATCH_PARENT))
        unlockTrack.addView(hintText, FrameLayout.LayoutParams(FrameLayout.LayoutParams.MATCH_PARENT, FrameLayout.LayoutParams.MATCH_PARENT))
        unlockTrack.addView(
            thumb,
            FrameLayout.LayoutParams(thumbSize, thumbSize, Gravity.START or Gravity.CENTER_VERTICAL).apply {
                marginStart = thumbMargin
            },
        )

        var downX = 0f
        var dragging = false
        unlockTrack.setOnTouchListener { _, event ->
            when (event.actionMasked) {
                MotionEvent.ACTION_DOWN -> {
                    if (event.x <= thumbSize + thumbMargin * 3) {
                        downX = event.rawX - thumb.translationX
                        dragging = true
                        true
                    } else {
                        false
                    }
                }
                MotionEvent.ACTION_MOVE -> {
                    if (!dragging) return@setOnTouchListener false
                    val tx = (event.rawX - downX).coerceIn(0f, maxTravel)
                    thumb.translationX = tx
                    val progress = if (maxTravel > 0f) tx / maxTravel else 0f
                    hintText.alpha = (1f - progress * 1.45f).coerceIn(0f, 1f)
                    true
                }
                MotionEvent.ACTION_UP, MotionEvent.ACTION_CANCEL -> {
                    if (!dragging) return@setOnTouchListener false
                    dragging = false
                    val progress = if (maxTravel > 0f) thumb.translationX / maxTravel else 0f
                    if (progress >= 0.78f) {
                        thumb.animate().translationX(maxTravel).setDuration(100L).withEndAction { hide() }.start()
                    } else {
                        thumb.animate().translationX(0f).setDuration(220L).setInterpolator(DecelerateInterpolator()).start()
                        hintText.animate().alpha(1f).setDuration(220L).start()
                    }
                    true
                }
                else -> false
            }
        }

        container.addView(clock)
        container.addView(
            date,
            LinearLayout.LayoutParams(LinearLayout.LayoutParams.WRAP_CONTENT, LinearLayout.LayoutParams.WRAP_CONTENT).apply {
                topMargin = px(8)
            },
        )
        container.addView(
            taskCard,
            LinearLayout.LayoutParams(px(280), LinearLayout.LayoutParams.WRAP_CONTENT).apply {
                topMargin = px(30)
                bottomMargin = px(40)
            },
        )
        container.addView(unlockTrack, LinearLayout.LayoutParams(trackWidth, trackHeight))

        root.addView(
            container,
            FrameLayout.LayoutParams(FrameLayout.LayoutParams.WRAP_CONTENT, FrameLayout.LayoutParams.WRAP_CONTENT, Gravity.CENTER),
        )
        root.setOnTouchListener { _, event ->
            if (event.actionMasked == MotionEvent.ACTION_DOWN) refreshClockAndBattery()
            false
        }

        contentContainer = container
        clockView = clock
        dateView = date
        taskDot = tDot
        taskStateLabel = tState
        taskNameLabel = tName
        return root
    }

    private fun refreshClockAndBattery() {
        val now = Date()
        clockView?.text = SimpleDateFormat("HH:mm", Locale.getDefault()).format(now)
        val dateStr = SimpleDateFormat("MM-dd EEEE", Locale.getDefault()).format(now)

        val batIntent = context.registerReceiver(null, IntentFilter(Intent.ACTION_BATTERY_CHANGED))
        val level = batIntent?.getIntExtra(BatteryManager.EXTRA_LEVEL, -1) ?: -1
        val scale = batIntent?.getIntExtra(BatteryManager.EXTRA_SCALE, 100)?.takeIf { it > 0 } ?: 100
        val statusInt = batIntent?.getIntExtra(BatteryManager.EXTRA_STATUS, -1) ?: -1
        val charging = statusInt == BatteryManager.BATTERY_STATUS_CHARGING || statusInt == BatteryManager.BATTERY_STATUS_FULL
        val pct = if (level >= 0) (level * 100 / scale) else 100
        val pctText = context.getString(R.string.screensaver_battery, pct)
        dateView?.text = if (charging) {
            "$dateStr · $pctText · ${context.getString(R.string.screensaver_charging)}"
        } else {
            "$dateStr · $pctText"
        }
    }

    private fun refreshContent(snapshot: JsonObject) {
        val running = HostSnapshotReader.isRunnerRunning(snapshot)
        val busy = HostSnapshotReader.bool(snapshot, "busy")
        val activeTask = HostSnapshotReader.currentTaskName(snapshot)

        val dotColor = when {
            running -> 0xFF34D399.toInt()
            busy -> 0xFFFBBF24.toInt()
            else -> 0xFF64748B.toInt()
        }
        val stateLabel = if (running) context.getString(R.string.screensaver_running) else context.getString(R.string.screensaver_idle)

        (taskDot?.background as? GradientDrawable)?.setColor(dotColor)
        taskStateLabel?.apply {
            text = stateLabel
            setTextColor(if (running) 0xFF6EE7B7.toInt() else 0xFF94A3B8.toInt())
        }
        taskNameLabel?.text = activeTask ?: context.getString(R.string.widget_task_idle)
    }

    private fun stepDrift() {
        val root = rootOverlay ?: return
        val box = contentContainer ?: return
        val maxOffset = ((root.height - box.height) / 2 - 40).coerceAtLeast(0)
        val stepPx = (18 * context.resources.displayMetrics.density).toInt()
        drift = drift.step(stepPx, maxOffset)
        box.animate().translationY(drift.y.toFloat()).setDuration(400L).start()
    }

    private fun updateWindowBrightness() {
        val view = rootOverlay ?: return
        val lp = view.layoutParams as? WindowManager.LayoutParams
        if (windowOverlayMounted && lp != null) {
            lp.screenBrightness = brightness
            runCatching { windowManager.updateViewLayout(view, lp) }
        }
        immersiveHost.get()?.let { host ->
            runCatching {
                host.window.attributes = host.window.attributes.apply { screenBrightness = brightness }
            }
        }
    }

    private fun createLayoutParams(): WindowManager.LayoutParams {
        @Suppress("DEPRECATION")
        val flags = WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
            WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN or
            WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS or
            WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON or
            WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED
        return WindowManager.LayoutParams(
            WindowManager.LayoutParams.MATCH_PARENT,
            WindowManager.LayoutParams.MATCH_PARENT,
            WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY,
            flags,
            PixelFormat.TRANSLUCENT,
        ).apply {
            gravity = Gravity.CENTER
            screenBrightness = brightness
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) setFitInsetsTypes(0)
            layoutInDisplayCutoutMode = WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_SHORT_EDGES
        }
    }
}
