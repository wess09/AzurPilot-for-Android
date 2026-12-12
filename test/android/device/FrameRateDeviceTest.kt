package com.azurpilot.ghio.device

import android.graphics.PixelFormat
import android.media.ImageReader
import android.os.Handler
import android.os.HandlerThread
import android.os.Process
import android.os.SystemClock
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.azurpilot.ghio.coredevice.privileged.RemoteAccessCoordinator
import com.azurpilot.ghio.coredevice.privileged.RemoteServiceManager
import com.azurpilot.ghio.domain.RemoteBackend
import java.net.Socket
import java.util.concurrent.atomic.AtomicLong
import kotlinx.coroutines.*
import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith

@RunWith(AndroidJUnit4::class)
class FrameRateDeviceTest {
    @Test fun measureCaptureAndPreviewSeparately(): Unit = runBlocking(Dispatchers.IO) {
        val instrumentation = InstrumentationRegistry.getInstrumentation()
        val context = instrumentation.targetContext
        RemoteServiceManager.initialize(context) { RemoteBackend.ROOT }
        assertTrue(RemoteAccessCoordinator.request(RemoteBackend.ROOT))
        val remote = RemoteServiceManager.getInstance()
        val heartbeat = launch(Dispatchers.Default) { while (isActive) { remote.heartbeat(Process.myPid()); delay(1000) } }
        val thread = HandlerThread("preview-fps-test").apply { start() }
        val previews = AtomicLong()
        val reader = ImageReader.newInstance(1280, 720, PixelFormat.RGBX_8888, 3)
        reader.setOnImageAvailableListener({ source -> source.acquireLatestImage()?.use { previews.incrementAndGet() } }, Handler(thread.looper))
        fun request(payload: JSONObject): JSONObject = Socket("127.0.0.1", 22301).use { socket ->
            socket.soTimeout = 15_000
            socket.getOutputStream().write((payload.toString() + "\n").toByteArray())
            JSONObject(socket.getInputStream().bufferedReader().readLine()).also { assertTrue(it.toString(), it.getBoolean("ok")) }
        }
        fun captured(): Long = Regex("frames=(\\d+)").find(request(JSONObject().put("method", "ping")).getString("capture"))!!.groupValues[1].toLong()
        try {
            assertTrue(remote.setup(context.filesDir.path, context.filesDir.resolve("debug").path, true))
            remote.setVirtualDisplayResolution(1280, 720, 160)
            assertTrue(remote.startVirtualDisplay() > 0)
            remote.setMonitorSurface(reader.surface)
            request(JSONObject().put("method", "app_start").put("package", "com.azurpilot.ghio.test")
                .put("activity", "com.azurpilot.ghio.device.FrameRateFixtureActivity").put("force_stop", false))
            delay(2000)
            val beforeCapture = captured(); val beforePreview = previews.get()
            val started = SystemClock.elapsedRealtimeNanos()
            delay(5000)
            val afterCapture = captured()
            val seconds = (SystemClock.elapsedRealtimeNanos() - started) / 1_000_000_000.0
            val captureFps = (afterCapture - beforeCapture) / seconds
            val previewFps = (previews.get() - beforePreview) / seconds
            instrumentation.sendStatus(2, android.os.Bundle().apply {
                putDouble("capture_fps", captureFps); putDouble("preview_fps", previewFps)
            })
            assertTrue("The animation must produce frames", captureFps > 10)
            assertTrue("Preview must receive frames", previewFps > 0)
            if (InstrumentationRegistry.getArguments().getString("requireUncapped") == "true") {
                assertTrue("Preview should track capture rather than a fixed 30 FPS cap: $previewFps / $captureFps",
                    previewFps >= captureFps * .8)
            }
        } finally {
            runCatching { remote.setMonitorSurface(null) }
            reader.close(); thread.quitSafely()
            heartbeat.cancelAndJoin()
            runCatching { remote.stopVirtualDisplay() }; runCatching { remote.destroy() }
            RemoteServiceManager.unbind()
        }
    }
}
