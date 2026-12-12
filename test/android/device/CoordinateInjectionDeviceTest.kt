package com.azurpilot.ghio.device

import android.content.*
import android.os.Process
import androidx.core.content.ContextCompat
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.azurpilot.ghio.coredevice.privileged.RemoteServiceManager
import com.azurpilot.ghio.coredevice.privileged.RemoteAccessCoordinator
import com.azurpilot.ghio.domain.RemoteBackend
import java.net.Socket
import kotlinx.coroutines.*
import kotlinx.coroutines.channels.Channel
import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith

@RunWith(AndroidJUnit4::class)
class CoordinateInjectionDeviceTest {
    @Test fun coordinatesMatchAtGridPointsAndAfterDisplayRecreation(): Unit = runBlocking(Dispatchers.IO) {
        val instrumentation = InstrumentationRegistry.getInstrumentation()
        val context = instrumentation.targetContext
        val ready = Channel<Intent>(Channel.UNLIMITED)
        val touches = Channel<Intent>(Channel.UNLIMITED)
        val receiver = object : BroadcastReceiver() {
            override fun onReceive(context: Context, intent: Intent) {
                if (intent.action?.endsWith("READY") == true) ready.trySend(intent) else touches.trySend(intent)
            }
        }
        ContextCompat.registerReceiver(context, receiver, IntentFilter().apply {
            addAction("com.azurpilot.ghio.test.COORDINATE_READY")
            addAction("com.azurpilot.ghio.test.COORDINATE_TOUCH")
        }, ContextCompat.RECEIVER_EXPORTED)
        RemoteServiceManager.initialize(context) { RemoteBackend.ROOT }
        assertTrue(RemoteAccessCoordinator.request(RemoteBackend.ROOT))
        val remote = RemoteServiceManager.getInstance()
        val heartbeat = launch(Dispatchers.Default) { while (isActive) { remote.heartbeat(Process.myPid()); delay(1000) } }
        var lastPixels = byteArrayOf()
        fun request(payload: JSONObject): JSONObject = Socket("127.0.0.1", 22301).use { socket ->
            socket.soTimeout = 15_000
            socket.getOutputStream().write((payload.toString() + "\n").toByteArray())
            val input = socket.getInputStream()
            val header = java.io.ByteArrayOutputStream()
            while (true) { val next = input.read(); check(next >= 0); if (next == 10) break; header.write(next) }
            JSONObject(header.toString("UTF-8")).also {
                assertTrue(it.toString(), it.getBoolean("ok"))
                lastPixels = ByteArray(it.optInt("length", 0))
                var offset = 0
                while (offset < lastPixels.size) { val count = input.read(lastPixels, offset, lastPixels.size - offset); check(count > 0); offset += count }
            }
        }
        try {
            assertTrue(remote.setup(context.filesDir.path, context.filesDir.resolve("debug").path, true))
            for ((width, height) in listOf(1280 to 720, 1600 to 900, 1280 to 720)) {
                remote.stopVirtualDisplay()
                remote.setVirtualDisplayResolution(width, height, 160)
                assertTrue(remote.startVirtualDisplay() > 0)
                request(JSONObject().put("method", "app_start").put("package", "com.azurpilot.ghio.test")
                    .put("activity", "com.azurpilot.ghio.device.CoordinateFixtureActivity").put("force_stop", false))
                val bounds = withTimeout(15_000) { ready.receive() }
                val left = bounds.getIntExtra("left", 0); val top = bounds.getIntExtra("top", 0)
                val w = bounds.getIntExtra("width", 0); val h = bounds.getIntExtra("height", 0)
                assertTrue(w > 0 && h > 0)
                delay(500)
                val capture = request(JSONObject().put("method", "screencap"))
                val pixels = lastPixels
                assertEquals(width, capture.getInt("width")); assertEquals(height, capture.getInt("height"))
                for ((row, fy) in listOf(.1, .5, .9).withIndex()) for ((column, fx) in listOf(.02, .5, .98).withIndex()) {
                    val x = left + (w * fx).toInt(); val y = top + (h * fy).toInt()
                    val index = (y * width + x) * 3
                    assertEquals("Screenshot B", 200, pixels[index].toInt() and 255)
                    assertEquals("Screenshot G", 40 + row * 60, pixels[index + 1].toInt() and 255)
                    assertEquals("Screenshot R", 40 + column * 60, pixels[index + 2].toInt() and 255)
                    request(JSONObject().put("method", "click").put("x", x).put("y", y))
                    val event = withTimeout(5000) { touches.receive() }
                    assertEquals("$width x $height x", x.toDouble(), event.getFloatExtra("x", -1f).toDouble(), 1.0)
                    assertEquals("$width x $height y", y.toDouble(), event.getFloatExtra("y", -1f).toDouble(), 1.0)
                }
                instrumentation.sendStatus(2, android.os.Bundle().apply { putString("coordinate_grid", "${width}x${height}:9/9") })
            }
        } finally {
            heartbeat.cancelAndJoin()
            runCatching { remote.stopVirtualDisplay() }; runCatching { remote.destroy() }
            RemoteServiceManager.unbind()
            context.unregisterReceiver(receiver)
        }
    }
}
