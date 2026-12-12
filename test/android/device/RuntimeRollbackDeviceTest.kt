package com.azurpilot.ghio.device

import android.os.ParcelFileDescriptor
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.azurpilot.ghio.core.Core
import com.azurpilot.ghio.core.manage.RuntimeInstaller
import java.util.UUID
import kotlinx.coroutines.*
import kotlinx.coroutines.flow.first
import kotlinx.serialization.json.*
import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith
import org.koin.core.context.GlobalContext

/** Uses the same host command as the Runtime page, then switches back. */
@RunWith(AndroidJUnit4::class)
class RuntimeRollbackDeviceTest {
    @Test fun previousRuntimeRoundTripPreservesInstanceConfig(): Unit = runBlocking(Dispatchers.IO) {
        val instrumentation = InstrumentationRegistry.getInstrumentation()
        val context = instrumentation.targetContext
        ParcelFileDescriptor.AutoCloseInputStream(instrumentation.uiAutomation.executeShellCommand(
            "am start -W -n ${context.packageName}/com.azurpilot.ghio.MainActivity"
        )).use { it.readBytes() }
        val core = GlobalContext.get().get<Core>()
        val installer = GlobalContext.get().get<RuntimeInstaller>()
        withTimeout(15_000) { core.view.first { it["loaded"] == JsonPrimitive(true) } }
        assertTrue("A previous runtime is required for this test", installer.hasPrevious)
        val wasRunning = core.view.value["runtime"] == JsonPrimitive("running")
        core.submit("stopRuntime").await()
        val config = context.filesDir.resolve("azurpilot/config/ap.json")
        val before = config.readBytes()
        val name = ".rollback-test-${UUID.randomUUID()}"
        installer.current.resolve(name).writeText("original")
        suspend fun switch() {
            val revision = core.view.value.getValue("runtimeSwitchRevision").jsonPrimitive.long
            core.submit("rollbackRuntime", buildJsonObject {
                put("version", installer.previousVersion())
                put("revision", revision)
            }).await()
            withTimeout(5000) { core.view.first { it["runtimeSwitchRevision"]?.jsonPrimitive?.long == revision + 1 } }
        }
        try {
            switch()
            assertFalse(installer.current.resolve(name).exists())
            assertTrue(context.filesDir.resolve("runtime/previous/$name").isFile)
            assertArrayEquals(before, config.readBytes())
        } finally {
            if (context.filesDir.resolve("runtime/previous/$name").isFile) switch()
            installer.current.resolve(name).delete()
            assertArrayEquals(before, config.readBytes())
            if (wasRunning) core.submit("startRuntime").await()
        }
    }
}
