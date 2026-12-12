package com.azurpilot.ghio.device

import android.animation.ArgbEvaluator
import android.animation.ObjectAnimator
import android.animation.ValueAnimator
import android.app.Activity
import android.graphics.Color
import android.os.Bundle
import android.view.View

/** Framework-driven continuous animation, with no input injection. */
class FrameRateFixtureActivity : Activity() {
    private var animation: ObjectAnimator? = null
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        window.addFlags(android.view.WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        val view = View(this)
        setContentView(view)
        val animator = ObjectAnimator.ofInt(view, "backgroundColor", Color.RED, Color.BLUE)
        animator.setEvaluator(ArgbEvaluator())
        animator.duration = 1000
        animator.repeatCount = ValueAnimator.INFINITE
        animator.repeatMode = ValueAnimator.REVERSE
        animation = animator
        animator.start()
    }
    override fun onDestroy() {
        animation?.cancel()
        super.onDestroy()
    }
}
