package com.azurpilot.ghio.device

import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.azurpilot.ghio.core.Core
import com.azurpilot.ghio.core.manage.HostPreferences
import kotlinx.coroutines.*
import kotlinx.coroutines.flow.first
import kotlinx.serialization.json.*
import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith
import org.koin.core.context.GlobalContext

/** 在设备 Keystore 中验证连接保存、切换、移除和凭据隔离。 / Verifies saved connections, switching, removal, and credential isolation with device Keystore. */
@RunWith(AndroidJUnit4::class)
class RemotePreferencesDeviceTest {
    @Test fun savedRemoteSurvivesLocalSwitchAndEncryptedReload(): Unit = runBlocking {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val core = GlobalContext.get().get<Core>()
        val preferences = GlobalContext.get().get<HostPreferences>()
        withTimeout(15_000) { core.view.first { it["loaded"] == JsonPrimitive(true) } }
        val original = preferences.state.value
        val entry = "ws://127.0.0.1:9/api/v1/ws"
        val credential = "functional-test-credential-never-in-the-view"
        try {
            core.submit("connect", buildJsonObject { put("url", entry); put("name", "测试连接"); put("password", credential) }).await()
            val saved = core.view.value.getValue("targets").jsonArray.first { it.jsonObject["entry"] == JsonPrimitive(entry) }.jsonObject
            val id = saved.getValue("id").jsonPrimitive.content
            assertFalse(core.view.value.toString().contains(credential))
            core.submit("connectLocal").await()
            assertTrue(core.view.value.getValue("local").jsonPrimitive.boolean)
            val reloaded = HostPreferences(context).apply { load() }
            assertTrue(reloaded.state.value.targets.any { it.id == id && it.entry == entry })
            assertFalse(context.noBackupFilesDir.resolve("host-configuration.enc").readBytes().toString(Charsets.ISO_8859_1).contains(credential))
            core.submit("connectSaved", buildJsonObject { put("id", id) }).await()
            assertFalse(core.view.value.getValue("local").jsonPrimitive.boolean)
            assertEquals(entry, preferences.state.value.endpoint)
            core.submit("forgetTarget", buildJsonObject { put("id", id) }).await()
            assertTrue(core.view.value.getValue("local").jsonPrimitive.boolean)
            assertFalse(HostPreferences(context).apply { load() }.state.value.targets.any { it.id == id })
        } finally {
            withContext(NonCancellable) {
                preferences.save(original)
                core.submit("reconnect").await()
            }
        }
    }
}
