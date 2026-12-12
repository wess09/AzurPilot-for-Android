package com.azurpilot.ghio.core.overlay.screensaver

import android.graphics.Color
import android.os.Build
import android.os.Bundle
import android.view.View
import android.view.WindowManager
import androidx.activity.ComponentActivity
import androidx.activity.OnBackPressedCallback
import androidx.core.view.WindowCompat
import androidx.core.view.WindowInsetsCompat
import androidx.core.view.WindowInsetsControllerCompat
import org.koin.android.ext.android.inject

/**
 * 息屏运行沉浸全黑宿主 Activity：用于隐藏系统状态栏与导航栏，防止导航键常亮烧屏；
 * 当未授予悬浮窗权限时，直接在自身窗口内渲染息屏界面，确保从应用内随时可进入。
 *
 * Immersive black host Activity hiding system bars underneath the screensaver overlay,
 * or rendering the screensaver directly in-window when overlay permission is absent.
 */
class ScreenSaverActivity : ComponentActivity() {
    private val manager: ScreenSaverOverlayManager by inject()
    private var hostingInWindow: Boolean = false

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        window.setSoftInputMode(WindowManager.LayoutParams.SOFT_INPUT_STATE_ALWAYS_HIDDEN)
        window.attributes = window.attributes.apply {
            screenBrightness = manager.currentBrightness()
            layoutInDisplayCutoutMode = WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_SHORT_EDGES
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            window.isNavigationBarContrastEnforced = false
            window.isStatusBarContrastEnforced = false
        }

        val embeddedView = manager.attachHost(this)
        if (embeddedView != null) {
            hostingInWindow = true
            setContentView(embeddedView)
        } else {
            hostingInWindow = false
            setContentView(View(this).apply { setBackgroundColor(Color.BLACK) })
        }

        WindowCompat.setDecorFitsSystemWindows(window, false)
        onBackPressedDispatcher.addCallback(this, object : OnBackPressedCallback(true) {
            override fun handleOnBackPressed() = Unit
        })
        hideSystemBars()
    }

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (hasFocus) hideSystemBars()
    }

    override fun onDestroy() {
        super.onDestroy()
        manager.onHostDestroyed(this, hostingInWindow)
    }

    private fun hideSystemBars() {
        WindowCompat.getInsetsController(window, window.decorView).apply {
            systemBarsBehavior = WindowInsetsControllerCompat.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE
            hide(WindowInsetsCompat.Type.systemBars() or WindowInsetsCompat.Type.ime())
        }
    }
}
