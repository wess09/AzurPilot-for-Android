package com.azurpilot.ghio.device

import android.app.Activity
import android.os.Bundle
import android.content.Intent
import android.graphics.Color
import android.widget.Button
import android.widget.EditText
import android.widget.LinearLayout

/** 仅测试 APK 的输入目标，不进入产品 GUI。 / Input target in the test APK only, excluded from the product GUI. */
class DeviceFixtureActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        window.addFlags(android.view.WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        val field = EditText(this).apply { setSingleLine(); hint = "Functional test input" }
        val button = Button(this).apply { text = "Verify input and touch" }
        val layout = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setBackgroundColor(Color.rgb(35, 75, 110))
            addView(field, LinearLayout.LayoutParams(-1, 160)); addView(button, LinearLayout.LayoutParams(-1, 160))
        }
        setContentView(layout)
        field.requestFocus()
        button.setOnClickListener {
            sendBroadcast(Intent("com.azurpilot.ghio.test.DEVICE_RESULT").setPackage("com.azurpilot.ghio").putExtra("text", field.text.toString()))
            finish()
        }
        button.post {
            val location = IntArray(2); button.getLocationOnScreen(location)
            sendBroadcast(Intent("com.azurpilot.ghio.test.DEVICE_READY").setPackage("com.azurpilot.ghio")
                .putExtra("x", location[0] + button.width / 2).putExtra("y", location[1] + button.height / 2))
        }
    }
}
