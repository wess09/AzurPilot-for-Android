package com.azurpilot.ghio.core.overlay.border

import android.content.Context
import android.graphics.PixelFormat
import android.provider.Settings
import android.view.WindowManager
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.withContext
import timber.log.Timber

/**
 * 系统运行边框悬浮窗管理器：全屏覆盖且完全透传触摸事件，用于标识自动化运行状态。
 *
 * Manages the full-screen untouchable edge border overlay window via WindowManager.
 */
class BorderOverlayManager(private val context: Context) {
    private val windowManager = context.getSystemService(Context.WINDOW_SERVICE) as WindowManager
    private var overlayView: BorderOverlayView? = null
    private var currentStyle: BorderStyle = BorderStyle()
    private val _isShowing = MutableStateFlow(false)
    val isShowing: StateFlow<Boolean> = _isShowing.asStateFlow()

    suspend fun show(style: BorderStyle = BorderStyle()) {
        if (!Settings.canDrawOverlays(context)) return
        if (overlayView != null) {
            if (currentStyle == style) return
            hide()
        }
        currentStyle = style
        runCatching {
            val view = BorderOverlayView(context, style)
            withContext(Dispatchers.Main) { windowManager.addView(view, createLayoutParams()) }
            overlayView = view
            _isShowing.value = true
        }.onFailure {
            Timber.e(it, "Failed to mount border overlay")
            overlayView = null
            _isShowing.value = false
        }
    }

    suspend fun hide() {
        val view = overlayView ?: return
        overlayView = null
        _isShowing.value = false
        runCatching { withContext(Dispatchers.Main) { windowManager.removeView(view) } }
            .onFailure { Timber.w(it, "Failed to remove border overlay") }
    }

    private fun createLayoutParams() = WindowManager.LayoutParams(
        WindowManager.LayoutParams.MATCH_PARENT,
        WindowManager.LayoutParams.MATCH_PARENT,
        WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY,
        WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
            WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE or
            WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN or
            WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS or
            WindowManager.LayoutParams.FLAG_NOT_TOUCH_MODAL,
        PixelFormat.TRANSLUCENT,
    ).apply {
        layoutInDisplayCutoutMode = WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_SHORT_EDGES
    }
}
