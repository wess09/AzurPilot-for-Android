package com.azurpilot.ghio.device

import androidx.test.ext.junit.runners.AndroidJUnit4
import com.azurpilot.ghio.coreml.ModelService
import kotlinx.coroutines.*
import kotlinx.serialization.json.*
import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith
import org.koin.core.context.GlobalContext
import androidx.test.platform.app.InstrumentationRegistry
import java.io.File
import java.util.concurrent.TimeUnit

/** 在 Android 独立 ML 进程中实际执行全部随包模型。 / Executes every bundled model in Android's isolated ML process. */
@RunWith(AndroidJUnit4::class)
class CoreMLDeviceTest {
    @Test fun allBundledModelsRunThroughTheHttpProtocol() = runBlocking(Dispatchers.IO) {
        val models = GlobalContext.get().get<ModelService>()
        try {
            val status = models.status()
            assertEquals("mnn", status.getValue("runtime").jsonPrimitive.content)
            assertEquals("cpu", status.getValue("backend").jsonPrimitive.content)
            assertNotEquals(android.os.Process.myPid(), status.getValue("worker_pid").jsonPrimitive.int)
            val catalogue = status.getValue("models").jsonArray
            assertEquals(6, catalogue.size)
            for (entry in catalogue) {
                val result = models.test(entry.jsonObject.getValue("sha256").jsonPrimitive.content)
                assertTrue(result.getValue("finite").jsonPrimitive.boolean)
                assertEquals("mnn_cpu", result.getValue("backend").jsonPrimitive.content)
            }
        } finally { models.stop() }
    }

    @Test fun externalClientRoundTrip() = runBlocking(Dispatchers.IO) {
        val instrumentation = InstrumentationRegistry.getInstrumentation()
        if (InstrumentationRegistry.getArguments().getString("externalClient") != "true") return@runBlocking
        val models = GlobalContext.get().get<ModelService>()
        val descriptor = File(instrumentation.targetContext.noBackupFilesDir, "inference-test.json")
        val completed = File(instrumentation.targetContext.noBackupFilesDir, "inference-test.completed")
        completed.delete()
        try {
            models.status()
            descriptor.writeText(buildJsonObject { put("address", models.address); put("token", models.token) }.toString())
            withTimeout(TimeUnit.MINUTES.toMillis(3)) { while (!completed.isFile) delay(100) }
            assertEquals("passed", completed.readText())
        } finally { descriptor.delete(); completed.delete(); models.stop() }
    }
    @Test fun workerRestartsAfterProcessDeath(): Unit = runBlocking(Dispatchers.IO) {
        val models = GlobalContext.get().get<ModelService>()
        try {
            val previous = models.status().getValue("worker_pid").jsonPrimitive.int
            android.os.Process.killProcess(previous)
            delay(700)
            val current = models.status().getValue("worker_pid").jsonPrimitive.int
            assertNotEquals(previous, current)
            assertEquals("mnn", models.status().getValue("runtime").jsonPrimitive.content)
        } finally { models.stop() }
    }
}
