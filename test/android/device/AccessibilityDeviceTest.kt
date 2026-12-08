package com.azurpilot.ghio.device

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.app.UiAutomation
import android.graphics.BitmapFactory
import android.os.ParcelFileDescriptor
import androidx.core.content.ContextCompat
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.azurpilot.ghio.coredevice.DeviceController
import com.azurpilot.ghio.coredevice.DeviceMode
import com.azurpilot.ghio.coredevice.accessibility.AccessibilityHelperService
import kotlinx.coroutines.*
import kotlinx.coroutines.flow.first
import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith
import org.koin.core.context.GlobalContext

/** 验证真实主屏截图、中文输入和无障碍手势，结束后还原权限。 / Verifies actual main-display capture, Chinese input, and gestures, restoring permissions afterwards. */
@RunWith(AndroidJUnit4::class)
class AccessibilityDeviceTest {
    @Test fun screenshotInputAndTouch(): Unit = runBlocking {
        val instrumentation = InstrumentationRegistry.getInstrumentation()
        val context = instrumentation.targetContext
        fun shell(command: String): String = ParcelFileDescriptor.AutoCloseInputStream(instrumentation.getUiAutomation(
            UiAutomation.FLAG_DONT_SUPPRESS_ACCESSIBILITY_SERVICES).executeShellCommand(command)).bufferedReader().use { it.readText().trim() }
        shell("am start -W -n ${context.packageName}/com.azurpilot.ghio.MainActivity")
        shell("input keyevent KEYCODE_WAKEUP")
        shell("wm dismiss-keyguard")
        val oldServices = shell("settings get secure enabled_accessibility_services").trim('\'')
        val oldEnabled = shell("settings get secure accessibility_enabled")
        val component = "${context.packageName}/${AccessibilityHelperService::class.java.name}"
        val services = (oldServices.takeUnless { it == "null" || it.isBlank() }?.split(':').orEmpty() + component).distinct().joinToString(":")
        val ready = CompletableDeferred<Pair<Int, Int>>()
        val received = CompletableDeferred<String>()
        val receiver = object : BroadcastReceiver() {
            override fun onReceive(context: Context, intent: Intent) {
                if (intent.action?.endsWith("DEVICE_READY") == true) ready.complete(intent.getIntExtra("x", 0) to intent.getIntExtra("y", 0))
                else received.complete(intent.getStringExtra("text").orEmpty())
            }
        }
        ContextCompat.registerReceiver(context, receiver, IntentFilter().apply {
            addAction("com.azurpilot.ghio.test.DEVICE_READY"); addAction("com.azurpilot.ghio.test.DEVICE_RESULT")
        }, ContextCompat.RECEIVER_EXPORTED)
        val device = GlobalContext.get().get<DeviceController>()
        try {
            val otherServices = oldServices.takeUnless { it == "null" }?.split(':').orEmpty().filter { it != component }.joinToString(":")
            if (otherServices.isEmpty()) shell("settings delete secure enabled_accessibility_services") else shell("settings put secure enabled_accessibility_services $otherServices")
            shell("settings put secure accessibility_enabled 0")
            delay(300)
            shell("settings put secure enabled_accessibility_services $services")
            shell("settings put secure accessibility_enabled 1")
            instrumentation.sendStatus(2, android.os.Bundle().apply { putString("phase", "binding accessibility") })
            withTimeout(15_000) { AccessibilityHelperService.isConnected.first { it } }
            device.start(DeviceMode.ACCESSIBILITY)
            instrumentation.sendStatus(2, android.os.Bundle().apply { putString("phase", "starting input fixture") })
            shell("am start -W --display 0 -n com.azurpilot.ghio.test/com.azurpilot.ghio.device.DeviceFixtureActivity")
            val point = withTimeout(15_000) { ready.await() }
            delay(800)
            val png = device.screenshot()
            val image = requireNotNull(BitmapFactory.decodeByteArray(png, 0, png.size))
            try {
                assertTrue(image.width > 0 && image.height > 0)
                val pixels = IntArray(image.width * image.height)
                image.getPixels(pixels, 0, image.width, 0, 0, image.width, image.height)
                assertTrue("Screenshot ${image.width}x${image.height} does not contain the fixture; colors=${pixels.toSet().size}",
                    pixels.count { it == android.graphics.Color.rgb(35, 75, 110) } > 100)
            }
            finally { image.recycle() }
            device.input("AzurPilot 输入 123")
            device.click(point.first, point.second)
            assertEquals("AzurPilot 输入 123", withTimeout(10_000) { received.await() })
        } finally {
            device.stop()
            context.unregisterReceiver(receiver)
            if (oldServices == "null") shell("settings delete secure enabled_accessibility_services") else shell("settings put secure enabled_accessibility_services $oldServices")
            if (oldEnabled == "null") shell("settings delete secure accessibility_enabled") else shell("settings put secure accessibility_enabled $oldEnabled")
        }
    }
}
