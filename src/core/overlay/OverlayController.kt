package com.azurpilot.ghio.core.overlay

import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.graphics.PixelFormat
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.os.PowerManager
import android.provider.Settings
import android.view.Gravity
import android.view.MotionEvent
import android.view.View
import android.view.ViewConfiguration
import android.view.WindowManager
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.TextView
import com.azurpilot.ghio.MainActivity
import com.azurpilot.ghio.R
import com.azurpilot.ghio.core.config.AppTypeface
import com.azurpilot.ghio.core.manage.HostSnapshotReader
import com.azurpilot.ghio.core.overlay.border.BorderOverlayManager
import com.azurpilot.ghio.core.overlay.screensaver.ScreenSaverOverlayManager
import kotlin.math.abs
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.launch
import kotlinx.serialization.json.JsonObject
import timber.log.Timber

/**
 * 悬浮球与快捷操作面板总控（使用原生 WindowManager，无第三方浮窗框架依赖）。
 *
 * 在主屏（无障碍截图）模式下自动收起悬浮控件，避免遮挡或污染 OCR 截图；
 * 同时挂载边框跑马灯观察逻辑并响应音量键组合召唤。
 *
 * Native WindowManager controller for the draggable floating ball, expandable control panel,
 * border overlay sync, and volume-key summon toggle. Automatically hides during primary-display
 * accessibility mode so capture stays clean.
 */
class OverlayController(
    private val context: Context,
    private val viewFlow: StateFlow<JsonObject>,
    private val borderManager: BorderOverlayManager,
    private val screenSaverManager: ScreenSaverOverlayManager,
    private val onCommand: (String, Map<String, Any?>) -> Unit,
) {
    private val windowManager = context.getSystemService(Context.WINDOW_SERVICE) as WindowManager
    private val scope = CoroutineScope(Dispatchers.Main + SupervisorJob())
    private var observeJob: Job? = null
    private var ballView: View? = null
    private var ballParams: WindowManager.LayoutParams? = null
    private var ballIcon: ImageView? = null
    private var panelView: View? = null
    private var panelStatusText: TextView? = null
    private var panelRunnerBtn: TextView? = null
    private var panelRuntimeBtn: TextView? = null
    private var panelLockBtn: TextView? = null
    private var isPanelLocked = false
    private var savedBallX: Int? = null
    private var savedBallY: Int? = null
    private var latestSnapshot: JsonObject = JsonObject(emptyMap())
    private var primaryScreenLock: PowerManager.WakeLock? = null

    fun setup() {
        if (observeJob != null) return
        screenSaverManager.setup()
        observeJob = scope.launch {
            viewFlow.collect { snapshot ->
                latestSnapshot = snapshot
                val devMode = HostSnapshotReader.deviceMode(snapshot)
                val isPrimaryCapture = devMode == "ACCESSIBILITY" && HostSnapshotReader.isDeviceReady(snapshot)
                val floatEnabled = HostSnapshotReader.bool(snapshot, "floatingBallEnabled")
                val borderEnabled = HostSnapshotReader.bool(snapshot, "borderOverlayEnabled")
                val running = HostSnapshotReader.isRunnerRunning(snapshot)

                keepPrimaryScreenOn(isPrimaryCapture && running)

                if (isPrimaryCapture) {
                    hideBall()
                    hidePanel()
                } else if (floatEnabled && Settings.canDrawOverlays(context)) {
                    showBall(running)
                } else {
                    hideBall()
                    hidePanel()
                }

                if (borderEnabled && running && Settings.canDrawOverlays(context)) {
                    borderManager.show()
                } else {
                    borderManager.hide()
                }

                updateBallAppearance(running)
                updatePanelContent(snapshot)
            }
        }
    }

    /**
     * 主屏（无障碍截图）模式下 Runner 运行期间持有 SCREEN_DIM_WAKE_LOCK，保持主屏亮屏；
     * 游戏拥有前台窗口，Activity 的 KEEP_SCREEN_ON 无法保证任务等待期间不熄屏。条件不满足时释放。
     * Holds SCREEN_DIM_WAKE_LOCK while the runner is active in primary-display mode, because the
     * game owns the foreground window and cannot be relied on to keep the screen lit while waiting.
     */
    @Suppress("DEPRECATION")
    private fun keepPrimaryScreenOn(needed: Boolean) {
        if (!needed) {
            primaryScreenLock?.let { if (it.isHeld) it.release() }
            primaryScreenLock = null
            return
        }
        if (primaryScreenLock?.isHeld == true) return
        val power = context.getSystemService(PowerManager::class.java)
        if (!power.isInteractive) return
        primaryScreenLock = runCatching {
            power.newWakeLock(PowerManager.SCREEN_DIM_WAKE_LOCK, "${context.packageName}:primary").apply { acquire() }
        }.onFailure { Timber.w(it, "Could not keep the primary display on") }.getOrNull()
    }

    /** 音量+/- 组合键召唤：若息屏黑幕开着则先退出息屏，否则切换操作面板显隐。 / Volume-combo action. */
    fun onVolumeComboPressed() {
        scope.launch {
            if (screenSaverManager.isShowing.value) {
                screenSaverManager.hide()
                return@launch
            }
            if (!Settings.canDrawOverlays(context)) return@launch
            if (panelView != null) hidePanel() else showPanel()
        }
    }

    private fun showBall(running: Boolean) {
        if (ballView != null) return
        val dp = context.resources.displayMetrics.density
        val sizePx = (44 * dp).toInt()
        val bg = GradientDrawable().apply {
            shape = GradientDrawable.OVAL
            setColor(if (running) 0xE62E7D32.toInt() else 0xE64A5E8C.toInt())
            setStroke((1.5f * dp).toInt(), 0x55FFFFFF)
        }
        val icon = ImageView(context).apply {
            setImageResource(if (running) R.drawable.ic_widget_stop else R.drawable.ic_widget_play)
            setColorFilter(Color.WHITE)
            setPadding((11 * dp).toInt(), (11 * dp).toInt(), (11 * dp).toInt(), (11 * dp).toInt())
            background = bg
        }
        val lp = WindowManager.LayoutParams(
            sizePx,
            sizePx,
            WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY,
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN,
            PixelFormat.TRANSLUCENT,
        ).apply {
            gravity = Gravity.TOP or Gravity.START
            x = savedBallX ?: 0
            y = savedBallY ?: (220 * dp).toInt()
        }

        val touchSlop = ViewConfiguration.get(context).scaledTouchSlop
        var startX = 0; var startY = 0
        var downRawX = 0f; var downRawY = 0f
        var dragging = false
        icon.setOnTouchListener { _, event ->
            when (event.actionMasked) {
                MotionEvent.ACTION_DOWN -> {
                    startX = lp.x; startY = lp.y
                    downRawX = event.rawX; downRawY = event.rawY
                    dragging = false
                    true
                }
                MotionEvent.ACTION_MOVE -> {
                    if (isPanelLocked) return@setOnTouchListener true
                    val dx = (event.rawX - downRawX).toInt()
                    val dy = (event.rawY - downRawY).toInt()
                    if (!dragging && (abs(dx) > touchSlop || abs(dy) > touchSlop)) dragging = true
                    if (dragging) {
                        lp.x = startX + dx
                        lp.y = startY + dy
                        runCatching { windowManager.updateViewLayout(icon, lp) }
                    }
                    true
                }
                MotionEvent.ACTION_UP, MotionEvent.ACTION_CANCEL -> {
                    if (!dragging && event.actionMasked == MotionEvent.ACTION_UP) {
                        if (panelView == null) showPanel() else hidePanel()
                    } else {
                        val metrics = context.resources.displayMetrics
                        val screenW = metrics.widthPixels
                        val screenH = metrics.heightPixels
                        lp.x = if (lp.x + sizePx / 2 >= screenW / 2) screenW - sizePx else 0
                        lp.y = lp.y.coerceIn((24 * dp).toInt(), (screenH - sizePx - (24 * dp).toInt()).coerceAtLeast((24 * dp).toInt()))
                        savedBallX = lp.x
                        savedBallY = lp.y
                        runCatching { windowManager.updateViewLayout(icon, lp) }
                    }
                    true
                }
                else -> false
            }
        }
        runCatching {
            windowManager.addView(icon, lp)
            ballView = icon
            ballIcon = icon
            ballParams = lp
        }.onFailure { Timber.w(it, "OverlayController showBall failed") }
    }

    private fun hideBall() {
        val view = ballView ?: return
        ballView = null
        ballIcon = null
        ballParams = null
        runCatching { windowManager.removeView(view) }
    }

    private fun updateBallAppearance(running: Boolean) {
        val icon = ballIcon ?: return
        icon.setImageResource(if (running) R.drawable.ic_widget_stop else R.drawable.ic_widget_play)
        (icon.background as? GradientDrawable)?.setColor(if (running) 0xE62E7D32.toInt() else 0xE64A5E8C.toInt())
    }

    private fun showPanel() {
        if (panelView != null || !Settings.canDrawOverlays(context)) return
        val dp = context.resources.displayMetrics.density
        fun px(v: Int) = (v * dp).toInt()
        val isDark = (context.resources.configuration.uiMode and android.content.res.Configuration.UI_MODE_NIGHT_MASK) ==
            android.content.res.Configuration.UI_MODE_NIGHT_YES
        val cardBg = if (isDark) 0xFA1B1D24.toInt() else 0xFAFFFFFF.toInt()
        val toneBg = if (isDark) 0xFF282C37.toInt() else 0xFFF1F3F8.toInt()
        val strokeColor = if (isDark) 0x26FFFFFF else 0x18000000
        val titleColor = if (isDark) 0xFFF2F4F8.toInt() else 0xFF191B23.toInt()
        val subColor = if (isDark) 0xFFAAB2C2.toInt() else 0xFF5D6475.toInt()
        val primaryBlue = 0xFF146BFF.toInt()

        val card = LinearLayout(context).apply {
            orientation = LinearLayout.VERTICAL
            background = GradientDrawable().apply {
                setColor(cardBg)
                cornerRadius = px(28).toFloat()
                setStroke(px(1), strokeColor)
            }
            elevation = px(12).toFloat()
            setPadding(px(20), px(18), px(20), px(18))
        }

        val headerRow = LinearLayout(context).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
        }
        val miSans = AppTypeface.miSans(context)
        val title = TextView(context).apply {
            text = "AzurPilot"
            setTextColor(titleColor)
            textSize = 16f
            typeface = Typeface.create(miSans, Typeface.BOLD)
            layoutParams = LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f)
        }
        val closeBtn = TextView(context).apply {
            typeface = miSans
            text = context.getString(R.string.common_close)
            setTextColor(primaryBlue)
            textSize = 13f
            setPadding(px(10), px(6), px(6), px(6))
            setOnClickListener { hidePanel() }
        }
        headerRow.addView(title)
        headerRow.addView(closeBtn)

        val statusTv = TextView(context).apply {
            typeface = miSans
            setTextColor(subColor)
            textSize = 12.5f
        }

        fun pillButton(label: String, bgColor: Int, fgColor: Int, onClick: () -> Unit): TextView = TextView(context).apply {
            typeface = miSans
            text = label
            setTextColor(fgColor)
            textSize = 13f
            gravity = Gravity.CENTER
            background = GradientDrawable().apply {
                setColor(bgColor)
                cornerRadius = px(999).toFloat()
            }
            setPadding(px(14), px(11), px(14), px(11))
            setOnClickListener { onClick() }
        }

        val runnerBtn = pillButton("", primaryBlue, Color.WHITE) {
            val running = HostSnapshotReader.isRunnerRunning(latestSnapshot)
            onCommand(if (running) "stopRunner" else "startRunner", emptyMap())
        }
        val rowActions = LinearLayout(context).apply {
            orientation = LinearLayout.HORIZONTAL
            addView(runnerBtn, LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT))
        }

        val saverBtn = pillButton(context.getString(R.string.screensaver_title), toneBg, titleColor) {
            hidePanel()
            screenSaverManager.show()
        }
        val lockBtn = pillButton(context.getString(R.string.overlay_lock), toneBg, titleColor) {
            isPanelLocked = !isPanelLocked
            updatePanelContent(latestSnapshot)
        }
        val appBtn = pillButton(context.getString(R.string.overlay_back_to_app), toneBg, titleColor) {
            hidePanel()
            context.startActivity(
                Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP),
            )
        }
        val rowTools = LinearLayout(context).apply {
            orientation = LinearLayout.HORIZONTAL
            addView(saverBtn, LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f).apply { marginEnd = px(6) })
            addView(lockBtn, LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f).apply { marginEnd = px(6) })
            addView(appBtn, LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f))
        }

        card.addView(headerRow)
        card.addView(statusTv, LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT).apply { topMargin = px(8); bottomMargin = px(12) })
        card.addView(rowActions, LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT).apply { bottomMargin = px(8) })
        card.addView(rowTools)

        val lp = WindowManager.LayoutParams(
            px(292),
            WindowManager.LayoutParams.WRAP_CONTENT,
            WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY,
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE,
            PixelFormat.TRANSLUCENT,
        ).apply {
            gravity = Gravity.CENTER
        }
        runCatching {
            windowManager.addView(card, lp)
            panelView = card
            panelStatusText = statusTv
            panelRunnerBtn = runnerBtn
            panelLockBtn = lockBtn
            updatePanelContent(latestSnapshot)
        }.onFailure { Timber.w(it, "OverlayController showPanel failed") }
    }

    private fun hidePanel() {
        val view = panelView ?: return
        panelView = null
        panelStatusText = null
        panelRunnerBtn = null
        panelRuntimeBtn = null
        panelLockBtn = null
        runCatching { windowManager.removeView(view) }
    }

    private fun updatePanelContent(snapshot: JsonObject) {
        val statusTv = panelStatusText ?: return
        val running = HostSnapshotReader.isRunnerRunning(snapshot)
        statusTv.text = if (running) "调度器运行中" else "调度器已就绪"
        panelRunnerBtn?.text = context.getString(if (running) R.string.overlay_azurpilot_stop else R.string.overlay_azurpilot_start)
        panelLockBtn?.text = context.getString(if (isPanelLocked) R.string.overlay_unlock else R.string.overlay_lock)
    }
}
