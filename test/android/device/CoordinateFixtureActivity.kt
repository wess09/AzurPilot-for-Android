package com.azurpilot.ghio.device

import android.app.Activity
import android.content.Intent
import android.graphics.Color
import android.os.Bundle
import android.view.MotionEvent
import android.view.View
import android.widget.FrameLayout

/** Receives protocol-injected touches in the test APK, never in the game. */
class CoordinateFixtureActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        window.addFlags(android.view.WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        val view = object : FrameLayout(this) {
            private var received = 0
            override fun onTouchEvent(event: MotionEvent?): Boolean {
                if (event == null) return false
                if (event.actionMasked == MotionEvent.ACTION_UP) {
                    val origin = IntArray(2); getLocationOnScreen(origin)
                    sendBroadcast(Intent("com.azurpilot.ghio.test.COORDINATE_TOUCH")
                        .setPackage("com.azurpilot.ghio")
                        .putExtra("x", event.x + origin[0]).putExtra("y", event.y + origin[1]))
                    received++
                    if (received == 9) post { finish() }
                }
                return true
            }
        }
        view.setBackgroundColor(Color.rgb(35, 75, 110))
        setContentView(view)
        view.post {
            val xs = floatArrayOf(.02f, .5f, .98f)
            val ys = floatArrayOf(.1f, .5f, .9f)
            for (row in 0..2) for (column in 0..2) {
                val marker = View(this)
                marker.setBackgroundColor(Color.rgb(40 + column * 60, 40 + row * 60, 200))
                val params = FrameLayout.LayoutParams(12, 12)
                params.leftMargin = (view.width * xs[column]).toInt() - 6
                params.topMargin = (view.height * ys[row]).toInt() - 6
                view.addView(marker, params)
            }
            val origin = IntArray(2); view.getLocationOnScreen(origin)
            sendBroadcast(Intent("com.azurpilot.ghio.test.COORDINATE_READY")
                .setPackage("com.azurpilot.ghio")
                .putExtra("left", origin[0]).putExtra("top", origin[1])
                .putExtra("width", view.width).putExtra("height", view.height))
        }
    }
}
