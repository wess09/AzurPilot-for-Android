package com.azurpilot.ghio.core.keepalive

import android.content.Context
import android.graphics.Color
import android.graphics.PixelFormat
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.view.Gravity
import android.view.View
import android.view.WindowManager
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import timber.log.Timber

/**
 * 1px 透明悬浮窗活动信号，具备悬浮窗权限时在主线程挂载不可触摸透明视图。
 *
 * Best-effort 1x1 transparent overlay signal attached on the main thread when overlay permission holds.
 */
class KeepAlivePixelOverlay(private val context: Context) {
    private val windowManager = context.getSystemService(Context.WINDOW_SERVICE) as WindowManager
    private val mainHandler = Handler(Looper.getMainLooper())
    private var pixelView: View? = null
    private val _isAttached = MutableStateFlow(false)
    val isAttached: StateFlow<Boolean> = _isAttached.asStateFlow()

    fun canDrawOverlays(): Boolean = Settings.canDrawOverlays(context)

    fun attach(): Boolean {
        if (!canDrawOverlays()) return false
        if (_isAttached.value && pixelView != null) return true
        runOnMainThread {
            if (pixelView != null) return@runOnMainThread
            try {
                val view = View(context).apply { setBackgroundColor(Color.TRANSPARENT) }
                val windowType = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
                } else {
                    @Suppress("DEPRECATION")
                    WindowManager.LayoutParams.TYPE_SYSTEM_ALERT
                }
                val flags = WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
                    WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE or
                    WindowManager.LayoutParams.FLAG_NOT_TOUCH_MODAL or
                    WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS or
                    WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN
                val params = WindowManager.LayoutParams(1, 1, windowType, flags, PixelFormat.TRANSPARENT).apply {
                    gravity = Gravity.START or Gravity.TOP
                    alpha = 0.0f
                }
                windowManager.addView(view, params)
                pixelView = view
                _isAttached.value = true
                Timber.d("KeepAlivePixelOverlay attached")
            } catch (e: Exception) {
                Timber.e(e, "KeepAlivePixelOverlay attach failed")
                detachInternal()
            }
        }
        return true
    }

    fun detach() = runOnMainThread { detachInternal() }

    private fun detachInternal() {
        val view = pixelView
        pixelView = null
        _isAttached.value = false
        if (view != null) {
            runCatching { windowManager.removeView(view) }
                .onFailure { Timber.w(it, "KeepAlivePixelOverlay removeView failed") }
        }
    }

    private fun runOnMainThread(action: () -> Unit) {
        if (Looper.myLooper() == Looper.getMainLooper()) action()
        else mainHandler.post(action)
    }
}
