package com.azurpilot.ghio.device

import android.app.UiAutomation
import android.content.*
import android.os.ParcelFileDescriptor
import android.os.Process
import android.os.SystemClock
import androidx.core.content.ContextCompat
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.azurpilot.ghio.RemoteService
import com.azurpilot.ghio.coredevice.root.RootServiceBootstrapRegistry
import com.azurpilot.ghio.coredevice.privileged.SharedFrameHost
import com.azurpilot.ghio.coredevice.privileged.RemoteServiceManager
import com.azurpilot.ghio.coredevice.privileged.RemoteAccessCoordinator
import com.azurpilot.ghio.domain.RemoteBackend
import java.io.BufferedInputStream
import java.io.ByteArrayOutputStream
import java.net.Socket
import java.util.UUID
import kotlinx.coroutines.*
import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith

/** 通过与内置 ADB 相同的 shell 入口测试真实 Binder、虚拟屏、协议截图与输入。 / Tests the real Binder, display, wire capture, and input through the embedded-ADB shell entry. */
@RunWith(AndroidJUnit4::class)
class VirtualDisplayDeviceTest {
    @Test fun captureUnicodeInputSwipeAndClick(): Unit = runBlocking(Dispatchers.IO) {
        val instrumentation = InstrumentationRegistry.getInstrumentation()
        val context = instrumentation.targetContext
        val automation = instrumentation.getUiAutomation(UiAutomation.FLAG_DONT_SUPPRESS_ACCESSIBILITY_SERVICES)
        fun shell(command: String) = ParcelFileDescriptor.AutoCloseInputStream(automation.executeShellCommand(command)).bufferedReader().use { it.readText() }
        val token = UUID.randomUUID().toString()
        val binder = RootServiceBootstrapRegistry.register(token)
        val ready = CompletableDeferred<Pair<Int, Int>>()
        val result = CompletableDeferred<String>()
        val receiver = object : BroadcastReceiver() {
            override fun onReceive(context: Context, intent: Intent) {
                if (intent.action?.endsWith("DEVICE_READY") == true) ready.complete(intent.getIntExtra("x", 0) to intent.getIntExtra("y", 0))
                else result.complete(intent.getStringExtra("text").orEmpty())
            }
        }
        ContextCompat.registerReceiver(context, receiver, IntentFilter().apply {
            addAction("com.azurpilot.ghio.test.DEVICE_READY"); addAction("com.azurpilot.ghio.test.DEVICE_RESULT")
        }, ContextCompat.RECEIVER_EXPORTED)
        var service: RemoteService? = null
        var heartbeat: Job? = null
        val production = InstrumentationRegistry.getArguments().getString("productionBackend") == "root"
        try {
            if (production) {
                RemoteServiceManager.initialize(context) { RemoteBackend.ROOT }
                assertTrue(RemoteAccessCoordinator.request(RemoteBackend.ROOT))
                service = RemoteServiceManager.getInstance()
            } else {
            shell("${context.applicationInfo.nativeLibraryDir}/liblauncher.so --apk=${context.applicationInfo.sourceDir} " +
                "--process-name=${context.packageName}:device_test --starter-class=com.azurpilot.ghio.coredevice.root.ShellServiceStarter " +
                "--token=$token --package=${context.packageName} --class=com.azurpilot.ghio.coredevice.virtualdisplay.RemoteServiceImpl --uid=${Process.myUid()} --daemonize")
            service = RemoteService.Stub.asInterface(withTimeout(20_000) { binder.await() })
            }
            val remote = service
            assertEquals(if (production) 0 else 2000, remote.processUid())
            heartbeat = launch { while (isActive) { remote.heartbeat(Process.myPid()); delay(1000) } }
            assertTrue(remote.setup(context.filesDir.path, context.filesDir.resolve("debug").path, true))
            remote.setVirtualDisplayResolution(1280, 720, 160)
            val display = remote.startVirtualDisplay()
            assertTrue(display > 0)
            if (!production) SharedFrameHost.start(remote)
            if (InstrumentationRegistry.getArguments().getString("sharedCaptureOnly") == "true") {
                check(context.filesDir.resolve("runtime/current/.host-installation").isFile)
                val overlay = context.filesDir.resolve("azurpilot/overlays/android_capture.py")
                overlay.parentFile!!.mkdirs()
                context.assets.open("overlays/android_capture.py").use { input ->
                    overlay.outputStream().use { input.copyTo(it) }
                }
                val launchFixture = launch(Dispatchers.Default) {
                    delay(7000)
                    request(JSONObject().put("method", "app_start").put("package", "com.azurpilot.ghio.test").put("activity", "com.azurpilot.ghio.device.DeviceFixtureActivity").put("force_stop", false))
                }
                val recovery = guestClient(context, """
                    from android_capture import SharedFrameClient, SharedFrameNotReady
                    c = SharedFrameClient()
                    try:
                        c.capture()
                        raise AssertionError('empty display unexpectedly had a frame')
                    except SharedFrameNotReady:
                        pass
                    connection = c.sock
                    assert connection is not None and c.mapping is not None
                    for attempt in range(5):
                        try:
                            frame = c.capture()
                            break
                        except SharedFrameNotReady:
                            pass
                    else:
                        raise AssertionError('first frame never arrived')
                    assert c.sock is connection, 'empty frame disconnected healthy channel'
                    assert frame.shape == (720,1280,3)
                    assert c.last_metadata['transport'] == 'shared_memory'
                    c.close()
                    print('SHARED_FIRST_FRAME_RECOVERY_VERIFIED')
                """.trimIndent())
                assertTrue(recovery.contains("SHARED_FIRST_FRAME_RECOVERY_VERIFIED"))
                launchFixture.join()
            } else {
            request(JSONObject().put("method", "app_start").put("package", "com.azurpilot.ghio.test").put("activity", "com.azurpilot.ghio.device.DeviceFixtureActivity").put("force_stop", false))
            }
            val point = withTimeout(15_000) { ready.await() }
            delay(1000)
            val (frame, pixels) = request(JSONObject().put("method", "screencap"))
            assertEquals(1280, frame.getInt("width")); assertEquals(720, frame.getInt("height"))
            assertEquals(1280 * 720 * 3, pixels.size)
            val middle = ((720 / 2) * 1280 + 1280 / 2) * 3
            assertEquals(110, pixels[middle].toInt() and 255)
            assertEquals(75, pixels[middle + 1].toInt() and 255)
            assertEquals(35, pixels[middle + 2].toInt() and 255)
            if (context.filesDir.resolve("runtime/current/.host-installation").isFile) {
                val sharedOutput = guestClient(context, "from android_capture import SharedFrameClient; " +
                    "client=SharedFrameClient(); frame=client.capture(); " +
                    "assert frame.shape==(720,1280,3); assert list(frame[360,640])==[35,75,110]; " +
                    "assert client.last_metadata['transport']=='shared_memory'; " +
                    "client.close(); print('SHARED_CAPTURE_VERIFIED')")
                assertTrue(sharedOutput.contains("SHARED_CAPTURE_VERIFIED"))
                val output = guestClient(context, "from module.device.method.azurpilot_android import AzurPilotAndroid; " +
                    "frame=AzurPilotAndroid().screenshot_azurpilot_android(); assert frame.shape==(720,1280,3); " +
                    "assert list(frame[360,640])==[35,75,110]; print('AP_CAPTURE_VERIFIED')")
                assertTrue(output.contains("AP_CAPTURE_VERIFIED"))
            }
            if (InstrumentationRegistry.getArguments().getString("sharedCaptureOnly") == "true") return@runBlocking
            request(JSONObject().put("method", "input_text").put("text", "AzurPilot 虚拟屏 123"))
            val started = SystemClock.elapsedRealtime()
            request(JSONObject().put("method", "swipe").put("x1", 500).put("y1", 500).put("x2", 600).put("y2", 500).put("duration", 400))
            assertTrue(SystemClock.elapsedRealtime() - started >= 300)
            val clickStarted = SystemClock.elapsedRealtimeNanos()
            request(JSONObject().put("method", "click").put("x", point.first).put("y", point.second))
            instrumentation.sendStatus(2, android.os.Bundle().apply {
                putDouble("bridge_click_roundtrip_ms", (SystemClock.elapsedRealtimeNanos() - clickStarted) / 1_000_000.0)
            })
            assertEquals("AzurPilot 虚拟屏 123", withTimeout(10_000) { result.await() })
        } finally {
            SharedFrameHost.stop()
            if (production) RemoteServiceManager.unbind()
            heartbeat?.cancelAndJoin()
            runCatching { service?.stopVirtualDisplay() }; runCatching { service?.destroy() }
            context.unregisterReceiver(receiver)
            RootServiceBootstrapRegistry.unregister(token)
        }
    }
    private fun request(payload: JSONObject): Pair<JSONObject, ByteArray> = Socket("127.0.0.1", 22301).use { socket ->
        socket.soTimeout = 15_000
        socket.getOutputStream().write((payload.put("id", 1).toString() + "\n").toByteArray())
        val input = BufferedInputStream(socket.getInputStream()); val line = ByteArrayOutputStream()
        while (true) { val next = input.read(); check(next >= 0); if (next == 10) break; line.write(next) }
        val response = JSONObject(line.toString("UTF-8")); check(response.getBoolean("ok")) { response.optString("error") }
        val bytes = ByteArray(response.optInt("length", 0)); var offset = 0
        while (offset < bytes.size) { val count = input.read(bytes, offset, bytes.size - offset); check(count > 0); offset += count }
        response to bytes
    }
}
