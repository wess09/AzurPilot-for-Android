package com.azurpilot.ghio.device

import android.os.Bundle
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.azurpilot.ghio.core.Core
import com.azurpilot.ghio.core.manage.RuntimeInstaller
import com.azurpilot.ghio.core.runtime.RuntimePort
import com.azurpilot.ghio.core.runtime.RuntimeState
import com.azurpilot.ghio.coreml.ModelService
import java.io.File
import java.util.UUID
import kotlinx.coroutines.*
import kotlinx.coroutines.flow.first
import kotlinx.serialization.json.*
import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith
import org.koin.core.context.GlobalContext

/** 在真实 PRoot 中验证安装、WS 配置保存、停止和重启后的持久化。 / Verifies installation, WS configuration saves, shutdown, and restart persistence in real PRoot. */
@RunWith(AndroidJUnit4::class)
class RuntimeIntegrationTest {
    @Test fun installStartSaveRestartAndStop(): Unit = runBlocking {
        val instrumentation = InstrumentationRegistry.getInstrumentation()
        val context = instrumentation.targetContext
        android.os.ParcelFileDescriptor.AutoCloseInputStream(instrumentation.uiAutomation.executeShellCommand(
            "am start -W -n ${context.packageName}/com.azurpilot.ghio.MainActivity")).use { it.readBytes() }
        val core = GlobalContext.get().get<Core>()
        val installer = GlobalContext.get().get<RuntimeInstaller>()
        val runtime = GlobalContext.get().get<RuntimePort>()
        val name = "functional_" + UUID.randomUUID().toString().take(8)
        fun phase(value: String) = instrumentation.sendStatus(2, Bundle().apply { putString("phase", value) })
        suspend fun command(method: String, args: JsonObject = JsonObject(emptyMap())) = core.submit(method,
            JsonObject(args + ("target" to core.view.value.getValue("target")))).await()
        suspend fun api(method: String, params: JsonObject = JsonObject(emptyMap())) = command("api", buildJsonObject { put("method", method); put("params", params) })
        suspend fun connected() = withTimeout(45_000) { core.view.first { it["connection"] == JsonPrimitive("connected") } }
        try {
            withTimeout(15_000) { core.view.first { it["loaded"] == JsonPrimitive(true) } }
            phase("installing")
            if (!installer.installed) {
                val archive = File(context.cacheDir, "runtime-test.tar.xz")
                check(archive.isFile) { "Push the clean runtime into cache/runtime-test.tar.xz first" }
                withTimeout(180_000) { installer.install("functional-core-v1") { archive.inputStream() } }
            }
            phase("starting")
            withTimeout(120_000) { command("startRuntime") }
            connected()
            assertEquals(RuntimeState.Ready, runtime.state.value)
            assertTrue(api("system.ping").jsonObject.getValue("pong").jsonPrimitive.boolean)
            assertTrue(api("schema.get", buildJsonObject { put("language", "zh-CN") }).jsonObject.containsKey("args"))
            phase("saving configuration")
            api("instances.create", buildJsonObject { put("name", name) })
            val config = api("config.get", buildJsonObject { put("instance", name) }).jsonObject
            val old = config.getValue("values").jsonObject.getValue("Alas").jsonObject.getValue("Emulator").jsonObject.getValue("Serial")
            api("config.patch", buildJsonObject {
                put("instance", name); put("revision", config.getValue("revision"))
                put("changes", buildJsonArray { add(buildJsonObject { put("path", "Alas.Emulator.Serial"); put("value", "azurpilot_android") }) })
            })
            phase("AP Python OCR to Android MNN")
            withContext(Dispatchers.IO) {
                val output = guestClient(context, "from PIL import Image, ImageDraw, ImageFont; import numpy as np; " +
                    "from module.ocr.al_ocr import AlOcr; from module.config.config import AzurLaneConfig; " +
                    "image=Image.new('RGB',(320,48),'white'); ImageDraw.Draw(image).text((4,2),'AzurPilot123',fill='black',font=ImageFont.load_default(size=30)); " +
                    "text=AlOcr(name='azur_lane',config=AzurLaneConfig('$name')).ocr(np.asarray(image)); print('OCR_RESULT='+text); assert '123' in text", GlobalContext.get().get<ModelService>())
                assertTrue(output.contains("OCR_RESULT="))
            }
            phase("stopping")
            command("stopRuntime")
            assertEquals(RuntimeState.Stopped, runtime.state.value)
            phase("restarting")
            withTimeout(120_000) { command("startRuntime") }; connected()
            val saved = api("config.get", buildJsonObject { put("instance", name) }).jsonObject
            assertEquals("azurpilot_android", saved.getValue("values").jsonObject.getValue("Alas").jsonObject.getValue("Emulator").jsonObject.getValue("Serial").jsonPrimitive.content)
            api("instances.delete", buildJsonObject { put("instance", name); put("revision", saved.getValue("revision")) })
            phase("verified")
        } finally { withContext(NonCancellable) { runCatching { command("stopRuntime") } } }
    }
}
