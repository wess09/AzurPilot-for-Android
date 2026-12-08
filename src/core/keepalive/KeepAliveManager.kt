package com.azurpilot.ghio.core.keepalive

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.os.Build
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.put
import timber.log.Timber

/**
 * 多重后台保活总控：协调静音音频、1px 浮窗、WakeLock、双进程互拉、Alarm 与 JobScheduler，并暴露状态快照。
 *
 * Multi-mechanism background persistence coordinator integrating silent audio, 1px overlay,
 * WakeLock, dual-process services, alarms, and JobScheduler.
 */
class KeepAliveManager(
    private val context: Context,
    private val enabledFlow: Flow<Boolean>,
    private val isEnabledNow: () -> Boolean,
    private val scope: CoroutineScope,
    private val onScreenOff: (() -> Unit)? = null,
) {
    private val audioPlayer = KeepAliveAudioPlayer()
    private val pixelOverlay = KeepAlivePixelOverlay(context)
    private val wakeLock = KeepAliveWakeLock(context)
    private val alarmScheduler = KeepAliveAlarmScheduler(context)
    private val jobScheduler = KeepAliveJobScheduler(context)
    private var heartbeatJob: Job? = null
    private var dynamicReceiver: BroadcastReceiver? = null
    @Volatile private var started = false
    private val _isAccessibilityConnected = MutableStateFlow(false)

    val isAudioPlaying: StateFlow<Boolean> = audioPlayer.isPlaying
    val isPixelOverlayAttached: StateFlow<Boolean> = pixelOverlay.isAttached
    val isWakeLockHeld: StateFlow<Boolean> = wakeLock.isHeld
    val isAccessibilityConnected: StateFlow<Boolean> = _isAccessibilityConnected.asStateFlow()

    init {
        instance = this
    }

    fun start() {
        if (started) return
        started = true
        registerScreenReceiver()
        scope.launch {
            enabledFlow.distinctUntilChanged().collect { enabled ->
                if (enabled) enableAll() else disableAll()
            }
        }
    }

    private fun enableAll() {
        audioPlayer.start()
        pixelOverlay.attach()
        wakeLock.acquire()
        KeepAliveStickyService.start(context)
        KeepAliveLocalService.start(context)
        KeepAliveDaemonService.start(context)
        jobScheduler.schedule()
        scheduleNextAlarm()
        startHeartbeat()
        Timber.i("KeepAliveManager enabled all subsystems")
    }

    private fun disableAll() {
        stopHeartbeat()
        alarmScheduler.cancel()
        jobScheduler.cancel()
        KeepAliveDaemonService.stop(context)
        KeepAliveLocalService.stop(context)
        KeepAliveStickyService.stop(context)
        wakeLock.release()
        audioPlayer.stop()
        pixelOverlay.detach()
        Timber.i("KeepAliveManager disabled all subsystems")
    }

    private fun startHeartbeat() {
        if (heartbeatJob?.isActive == true) return
        heartbeatJob = scope.launch(Dispatchers.Default) {
            while (isActive) {
                delay(30_000L)
                if (isEnabledNow()) onKeepAlivePing()
            }
        }
    }

    private fun stopHeartbeat() {
        heartbeatJob?.cancel()
        heartbeatJob = null
    }

    private fun registerScreenReceiver() {
        if (dynamicReceiver != null) return
        val receiver = object : BroadcastReceiver() {
            override fun onReceive(context: Context, intent: Intent?) {
                if (intent?.action == Intent.ACTION_SCREEN_OFF) onScreenOff?.invoke()
                if (isEnabledNow()) onKeepAlivePing()
            }
        }
        val filter = IntentFilter().apply {
            addAction(Intent.ACTION_SCREEN_ON)
            addAction(Intent.ACTION_SCREEN_OFF)
            addAction(Intent.ACTION_USER_PRESENT)
        }
        runCatching {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                context.registerReceiver(receiver, filter, Context.RECEIVER_NOT_EXPORTED)
            } else {
                @Suppress("UnspecifiedRegisterReceiverFlag")
                context.registerReceiver(receiver, filter)
            }
            dynamicReceiver = receiver
        }.onFailure { Timber.w(it, "Failed to register screen receiver") }
    }

    fun scheduleNextAlarm(delayMs: Long = KeepAliveAlarmScheduler.DEFAULT_INTERVAL_MS) {
        if (isEnabledNow()) alarmScheduler.scheduleNext(delayMs)
    }

    fun onKeepAlivePing() {
        if (!isEnabledNow()) return
        audioPlayer.ensurePlaying()
        if (!pixelOverlay.isAttached.value && pixelOverlay.canDrawOverlays()) pixelOverlay.attach()
        if (!wakeLock.isHeld.value) wakeLock.acquire()
        KeepAliveStickyService.start(context)
        KeepAliveLocalService.start(context)
        KeepAliveDaemonService.start(context)
    }

    fun onAccessibilityConnected() {
        _isAccessibilityConnected.value = true
        onKeepAlivePing()
    }

    fun onAccessibilityDisconnected() {
        _isAccessibilityConnected.value = false
    }

    fun statusJson(): JsonObject = buildJsonObject {
        put("enabled", isEnabledNow())
        put("audioPlaying", isAudioPlaying.value)
        put("pixelOverlayAttached", isPixelOverlayAttached.value)
        put("canDrawOverlays", pixelOverlay.canDrawOverlays())
        put("wakeLockHeld", isWakeLockHeld.value)
        put("accessibilityConnected", isAccessibilityConnected.value)
    }

    companion object {
        @Volatile
        private var instance: KeepAliveManager? = null
        fun getInstance(): KeepAliveManager? = instance
    }
}
