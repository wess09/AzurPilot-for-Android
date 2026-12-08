package com.azurpilot.ghio.core.keepalive

import android.content.Context
import android.os.PowerManager
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import timber.log.Timber

/**
 * 无限期 PARTIAL_WAKE_LOCK 管理器，在保活开启期间保持后台 CPU 活跃。
 *
 * Partial CPU wake lock holder keeping PRoot and automation active when screen turns off.
 */
class KeepAliveWakeLock(context: Context) {
    private val powerManager = context.getSystemService(Context.POWER_SERVICE) as PowerManager
    private val wakeLock = powerManager.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "AzurPilot:KeepAliveWakeLock").apply {
        setReferenceCounted(false)
    }
    private val _isHeld = MutableStateFlow(false)
    val isHeld: StateFlow<Boolean> = _isHeld.asStateFlow()

    @Synchronized
    fun acquire() {
        runCatching {
            if (!wakeLock.isHeld) {
                wakeLock.acquire()
                _isHeld.value = true
            }
        }.onFailure { Timber.e(it, "KeepAliveWakeLock acquire failed") }
    }

    @Synchronized
    fun release() {
        runCatching {
            if (wakeLock.isHeld) {
                wakeLock.release()
                _isHeld.value = false
            }
        }.onFailure { Timber.w(it, "KeepAliveWakeLock release failed") }
    }
}
