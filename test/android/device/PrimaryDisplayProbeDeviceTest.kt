package com.azurpilot.ghio.device

import android.net.LocalSocket
import android.net.LocalSocketAddress
import androidx.test.ext.junit.runners.AndroidJUnit4
import com.azurpilot.ghio.BuildConfig
import com.azurpilot.ghio.coredevice.DeviceController
import kotlinx.coroutines.runBlocking
import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Assume.assumeFalse
import org.junit.Test
import org.junit.runner.RunWith
import org.koin.core.context.GlobalContext

/** 未启动主屏和停止设备后，Python 的模式探测仍须可用。 */
@RunWith(AndroidJUnit4::class)
class PrimaryDisplayProbeDeviceTest {
    @Test fun probeRemainsAvailableWithoutPrimaryDisplay(): Unit = runBlocking {
        val device = GlobalContext.get().get<DeviceController>()
        assumeFalse("Do not interrupt an active device", device.state.value.ready)
        fun ping(): JSONObject = LocalSocket().use { socket ->
            socket.soTimeout = 3000
            socket.connect(LocalSocketAddress("${BuildConfig.APPLICATION_ID}.primary.v1"))
            socket.outputStream.write("{\"method\":\"ping\"}\n".toByteArray())
            socket.outputStream.flush()
            JSONObject(socket.inputStream.bufferedReader().readLine())
        }
        val initial = ping()
        assertTrue(initial.getBoolean("ok"))
        assertFalse(initial.getBoolean("primary"))
        device.stop(force = true)
        val stopped = ping()
        assertTrue(stopped.getBoolean("ok"))
        assertFalse(stopped.getBoolean("primary"))
    }
}
