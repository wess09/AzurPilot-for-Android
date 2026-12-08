package com.azurpilot.ghio.core.overlay.screensaver

import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.graphics.Color
import android.graphics.PixelFormat
import android.graphics.drawable.GradientDrawable
import android.os.BatteryManager
import android.os.Build
import android.provider.Settings
import android.view.Gravity
import android.view.MotionEvent
import android.view.View
import android.view.WindowManager
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.SeekBar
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
 * 息屏运行悬浮遮罩管理器：全黑省电蒙层 + 最低可控亮度 + 每 30 秒垂直防烧屏漂移 + 滑动解锁。
 *
 * Manages the OLED-black screensaver overlay with dim brightness, 30s burn-in drift, and
 * slide-to-unlock gesture.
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
    private var contentContainer: LinearLayout? = null
    private var clockView: TextView? = null
    private var metaView: TextView? = null
    private var statusView: TextView? = null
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
        if (!Settings.canDrawOverlays(context)) {
            Timber.w("ScreenSaver: overlay permission missing")
            return false
        }
        if (rootOverlay != null) return true
        val overlay = buildOverlayView()
        val ready = CompletableDeferred<Boolean>()
        hostReady = ready
        scope.launch {
            runCatching {
                context.startActivity(
                    Intent(context, ScreenSaverActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
                )
            }.onFailure {
                Timber.w(it, "ScreenSaver host Activity launch failed")
                ready.complete(false)
            }
            val started = withTimeoutOrNull(3_000L) { ready.await() } ?: false
            if (!started) {
                Timber.w("ScreenSaver host did not attach within timeout; showing overlay directly")
            }
            mountOverlay(overlay)
        }
        return true
    }

    fun hide() {
        loopJob?.cancel()
        loopJob = null
        val view = rootOverlay
        rootOverlay = null
        contentContainer = null
        clockView = null
        metaView = null
        statusView = null
        _isShowing.value = false
        if (view != null) {
            runCatching { windowManager.removeView(view) }
        }
        immersiveHost.get()?.let { if (!it.isFinishing) it.finish() }
        immersiveHost = WeakReference(null)
    }

    internal fun attachHost(activity: ScreenSaverActivity): Boolean {
        if (!Settings.canDrawOverlays(context)) return false
        immersiveHost = WeakReference(activity)
        hostReady?.complete(true)
        return true
    }

    internal fun onHostStopped(activity: ScreenSaverActivity) {
        if (immersiveHost.get() === activity && _isShowing.value) {
            // Host backgrounded by user or system; keep overlay consistent by hiding if user left via home
        }
    }

    private fun mountOverlay(overlay: FrameLayout) {
        if (rootOverlay != null) return
        runCatching {
            windowManager.addView(overlay, createLayoutParams())
            rootOverlay = overlay
            _isShowing.value = true
            drift = ScreenSaverDrift()
            refreshContent(viewFlow.value)
            loopJob = scope.launch {
                var ticks = 0
                while (isActive) {
                    refreshClockAndBattery()
                    if (ticks > 0 && ticks % 30 == 0) stepDrift()
                    ticks++
                    delay(1_000L)
                }
            }
        }.onFailure {
            Timber.e(it, "Failed to mount ScreenSaver overlay")
            hide()
        }
    }

    private fun buildOverlayView(): FrameLayout {
        val dp = context.resources.displayMetrics.density
        fun px(v: Int) = (v * dp).toInt()

        val root = FrameLayout(context).apply {
            setBackgroundColor(Color.BLACK)
        }
        val box = LinearLayout(context).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER_HORIZONTAL
            setPadding(px(28), px(28), px(28), px(28))
        }
        val miSans = AppTypeface.miSans(context)
        val clock = TextView(context).apply {
            typeface = miSans
            setTextColor(Color.WHITE)
            textSize = 48f
            gravity = Gravity.CENTER
        }
        val meta = TextView(context).apply {
            typeface = miSans
            setTextColor(0xFFB9C3D4.toInt())
            textSize = 14f
            gravity = Gravity.CENTER
        }
        val status = TextView(context).apply {
            typeface = miSans
            setTextColor(0xFFACC9FF.toInt())
            textSize = 16f
            gravity = Gravity.CENTER
        }
        val pill = GradientDrawable().apply {
            setColor(0xFF1A1E28.toInt())
            cornerRadius = 999f
            setStroke(px(1), 0xFF394256.toInt())
        }
        val sliderContainer = LinearLayout(context).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER
            background = pill
            setPadding(px(20), px(12), px(20), px(12))
        }
        val hint = TextView(context).apply {
            typeface = miSans
            text = context.getString(R.string.screensaver_swipe_to_unlock)
            setTextColor(0xFFD8DEEA.toInt())
            textSize = 12f
            gravity = Gravity.CENTER
        }
        val seekBar = SeekBar(context).apply {
            max = 100
            progress = 0
            setOnSeekBarChangeListener(object : SeekBar.OnSeekBarChangeListener {
                override fun onProgressChanged(sb: SeekBar?, p: Int, fromUser: Boolean) {
                    if (fromUser && p >= 88) hide()
                }
                override fun onStartTrackingTouch(sb: SeekBar?) = Unit
                override fun onStopTrackingTouch(sb: SeekBar?) {
                    if ((sb?.progress ?: 0) < 88) sb?.progress = 0
                }
            })
        }
        sliderContainer.addView(hint)
        sliderContainer.addView(seekBar, LinearLayout.LayoutParams(px(260), LinearLayout.LayoutParams.WRAP_CONTENT))

        box.addView(clock)
        box.addView(meta, LinearLayout.LayoutParams(LinearLayout.LayoutParams.WRAP_CONTENT, LinearLayout.LayoutParams.WRAP_CONTENT).apply { topMargin = px(6) })
        box.addView(status, LinearLayout.LayoutParams(LinearLayout.LayoutParams.WRAP_CONTENT, LinearLayout.LayoutParams.WRAP_CONTENT).apply { topMargin = px(18); bottomMargin = px(28) })
        box.addView(sliderContainer)

        root.addView(box, FrameLayout.LayoutParams(FrameLayout.LayoutParams.WRAP_CONTENT, FrameLayout.LayoutParams.WRAP_CONTENT, Gravity.CENTER))
        root.setOnTouchListener { _, event ->
            if (event.actionMasked == MotionEvent.ACTION_DOWN) refreshClockAndBattery()
            false
        }
        contentContainer = box
        clockView = clock
        metaView = meta
        statusView = status
        return root
    }

    private fun refreshClockAndBattery() {
        clockView?.text = SimpleDateFormat("HH:mm", Locale.getDefault()).format(Date())
        val batIntent = context.registerReceiver(null, IntentFilter(Intent.ACTION_BATTERY_CHANGED))
        val level = batIntent?.getIntExtra(BatteryManager.EXTRA_LEVEL, -1) ?: -1
        val scale = batIntent?.getIntExtra(BatteryManager.EXTRA_SCALE, 100)?.takeIf { it > 0 } ?: 100
        val statusInt = batIntent?.getIntExtra(BatteryManager.EXTRA_STATUS, -1) ?: -1
        val charging = statusInt == BatteryManager.BATTERY_STATUS_CHARGING || statusInt == BatteryManager.BATTERY_STATUS_FULL
        val pct = if (level >= 0) (level * 100 / scale) else 100
        val dateStr = SimpleDateFormat("MM-dd E", Locale.getDefault()).format(Date())
        metaView?.text = if (charging) {
            "$dateStr · ${context.getString(R.string.screensaver_battery, pct)} · ${context.getString(R.string.screensaver_charging)}"
        } else {
            "$dateStr · ${context.getString(R.string.screensaver_battery, pct)}"
        }
    }

    private fun refreshContent(snapshot: JsonObject) {
        val running = HostSnapshotReader.isRunnerRunning(snapshot)
        val activeTask = HostSnapshotReader.currentTaskName(snapshot)
        val stateLabel = if (running) context.getString(R.string.screensaver_running) else context.getString(R.string.screensaver_idle)
        val instanceName = HostSnapshotReader.str(snapshot, "instance")
            ?: HostSnapshotReader.str(snapshot, "name")
            ?: "AzurPilot"
        statusView?.text = if (activeTask != null) "$instanceName · $stateLabel ($activeTask)" else "$instanceName · $stateLabel"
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
        val lp = view.layoutParams as? WindowManager.LayoutParams ?: return
        lp.screenBrightness = brightness
        runCatching { windowManager.updateViewLayout(view, lp) }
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
