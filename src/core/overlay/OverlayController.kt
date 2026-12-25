package com.azurpilot.ghio.core.overlay

import android.content.Context
import android.os.PowerManager
import android.provider.Settings
import com.azurpilot.ghio.core.manage.HostSnapshotReader
import com.azurpilot.ghio.core.overlay.border.BorderOverlayManager
import com.azurpilot.ghio.core.overlay.screensaver.ScreenSaverOverlayManager
import com.azurpilot.ghio.ui.FlutterOverlayHost
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.launch
import kotlinx.serialization.json.JsonObject
import timber.log.Timber

/**
 * 悬浮球与快捷操作面板总控：
 * 悬浮窗 UI 由独立透明 Flutter 引擎（[FlutterOverlayHost]）渲染，
 * 本类负责同步 Core 状态、主屏无障碍避让、亮屏锁、边框提示与音量组合键召唤。
 *
 * Overlay coordinator: delegates the floating ball & expandable panel UI to [FlutterOverlayHost],
 * while managing primary-display accessibility hiding, screen wake lock, border overlay sync,
 * and volume-key summon.
 */
class OverlayController(
    private val context: Context,
    private val viewFlow: StateFlow<JsonObject>,
    private val borderManager: BorderOverlayManager,
    private val screenSaverManager: ScreenSaverOverlayManager,
    private val onCommand: (String, JsonObject, (Throwable?) -> Unit) -> Unit,
) {
    private val scope = CoroutineScope(Dispatchers.Main + SupervisorJob())
    private var observeJob: Job? = null
    private var primaryScreenLock: PowerManager.WakeLock? = null

    private val flutterOverlay by lazy {
        FlutterOverlayHost(
            context = context,
            onCommand = onCommand,
            onOpenScreenSaver = { screenSaverManager.show() },
        )
    }

    fun setup() {
        if (observeJob != null) return
        screenSaverManager.setup()
        observeJob = scope.launch {
            viewFlow.collect { snapshot ->
                val devMode = HostSnapshotReader.deviceMode(snapshot)
                val isPrimaryCapture = devMode == "ACCESSIBILITY" && HostSnapshotReader.isDeviceReady(snapshot)
                val floatEnabled = HostSnapshotReader.bool(snapshot, "floatingBallEnabled")
                val borderEnabled = HostSnapshotReader.bool(snapshot, "borderOverlayEnabled")
                val running = HostSnapshotReader.isRunnerRunning(snapshot)
                val canDraw = Settings.canDrawOverlays(context)

                keepPrimaryScreenOn(isPrimaryCapture && running)

                flutterOverlay.updateSnapshot(snapshot)

                if (isPrimaryCapture) {
                    flutterOverlay.hideAll()
                } else if (floatEnabled && canDraw) {
                    flutterOverlay.setBallVisible(true)
                } else {
                    flutterOverlay.setBallVisible(false)
                }

                if (borderEnabled && running && canDraw && !isPrimaryCapture) {
                    borderManager.show()
                } else {
                    borderManager.hide()
                }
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
            flutterOverlay.togglePanel()
        }
    }
}
