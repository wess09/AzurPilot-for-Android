package com.azurpilot.ghio.coredevice.accessibility

import android.accessibilityservice.AccessibilityService
import android.content.Context
import android.content.Intent
import android.provider.Settings
import android.view.KeyEvent
import android.view.accessibility.AccessibilityEvent
import com.azurpilot.ghio.BuildConfig
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.asStateFlow
import timber.log.Timber
import java.util.concurrent.atomic.AtomicReference
import kotlin.math.abs

/**
 * 系统无障碍能力宿主：提供主屏截图与手势、音量组合键召唤及连接状态事件（通过回调解耦保活/悬浮窗）。
 *
 * Provides authorized accessibility capabilities: primary-display bridge actions, simultaneous
 * volume-key combo interception, and lifecycle callbacks decoupled from keepalive/overlay layers.
 */
class AccessibilityHelperService : AccessibilityService() {
    private var volumeUpPressTime = 0L
    private var volumeDownPressTime = 0L
    private var triggered = false

    override fun onServiceConnected() {
        connectedService = this
        connected.value = true
        onConnectedCallback.get()?.invoke(this)
        Timber.d("Accessibility service connected")
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent?) = Unit
    override fun onInterrupt() = Unit

    override fun onKeyEvent(event: KeyEvent?): Boolean {
        if (event == null || onVolumeUpDownPressed.get() == null) return super.onKeyEvent(event)
        when (event.keyCode) {
            KeyEvent.KEYCODE_VOLUME_UP -> when (event.action) {
                KeyEvent.ACTION_DOWN -> if (recordAndCheck { volumeUpPressTime = it }) return true
                KeyEvent.ACTION_UP -> reset { volumeUpPressTime = 0L }
            }
            KeyEvent.KEYCODE_VOLUME_DOWN -> when (event.action) {
                KeyEvent.ACTION_DOWN -> if (recordAndCheck { volumeDownPressTime = it }) return true
                KeyEvent.ACTION_UP -> reset { volumeDownPressTime = 0L }
            }
        }
        return super.onKeyEvent(event)
    }

    private inline fun recordAndCheck(record: (Long) -> Unit): Boolean {
        record(System.currentTimeMillis())
        if (triggered) return true
        if (volumeUpPressTime <= 0L || volumeDownPressTime <= 0L) return false
        if (abs(volumeUpPressTime - volumeDownPressTime) >= SIMULTANEOUS_PRESS_THRESHOLD_MS) return false
        Timber.d("Volume up/down combo triggered")
        triggered = true
        onVolumeUpDownPressed.get()?.invoke()
        return true
    }

    private inline fun reset(clear: () -> Unit) {
        clear()
        triggered = false
    }

    override fun onUnbind(intent: Intent?): Boolean {
        disconnect()
        return super.onUnbind(intent)
    }

    override fun onDestroy() {
        disconnect()
        super.onDestroy()
    }

    private fun disconnect() {
        if (connectedService !== this) return
        connectedService = null
        connected.value = false
        onDisconnectedCallback.get()?.invoke()
        Timber.d("Accessibility service disconnected")
    }

    companion object {
        private const val SIMULTANEOUS_PRESS_THRESHOLD_MS = 300L
        val SERVICE_ID = BuildConfig.APPLICATION_ID + "/" + AccessibilityHelperService::class.java.name
        val onVolumeUpDownPressed = AtomicReference<(() -> Unit)?>()
        val onConnectedCallback = AtomicReference<((AccessibilityHelperService) -> Unit)?>()
        val onDisconnectedCallback = AtomicReference<(() -> Unit)?>()
        @Volatile internal var connectedService: AccessibilityHelperService? = null
            private set
        private val connected = MutableStateFlow(false)
        val isConnected = connected.asStateFlow()

        /** 检查系统设置中无障碍服务是否已开启。 / Checks system settings for enabled state. */
        fun isServiceEnabled(context: Context): Boolean {
            val enabledServices = Settings.Secure.getString(
                context.contentResolver,
                Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES,
            ) ?: return false
            return enabledServices.contains(SERVICE_ID)
        }
    }
}
