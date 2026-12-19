package com.azurpilot.ghio.device

import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.azurpilot.ghio.BuildConfig
import com.azurpilot.ghio.core.communication.PairingClient
import com.azurpilot.ghio.remoteaccess.EasyTierPeer
import com.azurpilot.ghio.core.communication.ConnectionState
import com.azurpilot.ghio.core.communication.WebSocketClient
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.first
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withTimeout
import okhttp3.OkHttpClient
import org.junit.Assert.assertEquals
import org.junit.Assume.assumeTrue
import org.junit.Test
import org.junit.runner.RunWith

/** Opt-in test. Only the local registration API uses adb reverse, never the data path. */
@RunWith(AndroidJUnit4::class)
class EasyTierDeviceTest {
    @Test fun mobileToDesktop(): Unit = runBlocking {
        val args = InstrumentationRegistry.getArguments()
        assumeTrue(args.containsKey("etToken"))
        val device = args.getString("etDevice")!!
        val token = args.getString("etToken")!!
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val http = OkHttpClient.Builder().addInterceptor { chain ->
            val request = chain.request()
            val url = request.url
            if (url.host == "registry.test") {
                chain.proceed(request.newBuilder().url(url.newBuilder()
                    .scheme("http").host("127.0.0.1").port(18882).build()).build())
            } else chain.proceed(request)
        }.build()
        val client = PairingClient(http, "https://registry.test", easyTierOnly = BuildConfig.EASYTIER_ONLY,
            openPeer = EasyTierPeer(context)::connect,
            tunnelTimeoutMs = 2000)
        val endpoint = client.endpoint("test", "wss://registry.test/d/$device/api/v1/ws", token, false)
        val socket = WebSocketClient(this, http)
        try {
            val duration = args.getString("etSeconds")?.toInt() ?: 0
            // Include the registry answer, multi-round UDP punching and authenticated handshake.
            withTimeout(160000L + duration * 1000L) {
                socket.connect(endpoint)
                val result = socket.state.first { it !is ConnectionState.Connecting }
                assertEquals(ConnectionState.Connected("test", "EasyTier P2P"), result)
                repeat(3 + duration) { i ->
                    if (i >= 3) delay(1000)
                    assertEquals("true", socket.request("system.ping").jsonObject["pong"]?.jsonPrimitive?.content)
                }
            }
        } finally {
            socket.disconnect()
        }
    }
}
