package com.azurpilot.ghio.device

import android.os.Bundle
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.azurpilot.ghio.core.Core
import com.azurpilot.ghio.core.manage.*
import kotlinx.coroutines.*
import kotlinx.coroutines.flow.first
import kotlinx.serialization.json.*
import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith
import org.koin.core.context.GlobalContext

/** 真机验证直接检查与正常安装入口，不输出 CDK 或下载地址。 / Verifies direct checks and the normal installer without exposing credentials. */
@RunWith(AndroidJUnit4::class)
class UpdateDeliveryDeviceTest {
    @Test fun diagnoseAndOptionallyInstall(): Unit = runBlocking {
        val registry = InstrumentationRegistry.getInstrumentation()
        val core = GlobalContext.get().get<Core>()
        withTimeout(15_000) { core.view.first { it["loaded"] == JsonPrimitive(true) } }
        val config = GlobalContext.get().get<HostPreferences>().state.value
        val updates = GlobalContext.get().get<UpdateManager>()
        fun report(name: String, value: String) = registry.sendStatus(2, Bundle().apply { putString(name, value) })
        val resource = MirrorChyanResource.runtime(android.os.Build.SUPPORTED_ABIS.first())
        val public = MirrorChyanClient().latest(resource)
        assertNotNull(public.artifact)
        report("publicLatest", public.artifact!!.version)
        withTimeout(20_000) { core.submit("checkUpdates").await() }
        assertEquals(public.artifact!!.version, updates.state.value.runtimeCheck.latestVersion)
        report("productionCheck", "passed")
        if (config.mirrorChyanEnabled && config.mirrorChyanCdk.isNotBlank()) {
            val signed = MirrorChyanClient().latest(resource, config.mirrorChyanCdk)
            assertNotNull(signed.artifact)
            assertEquals(public.artifact!!.version, signed.artifact!!.version)
            assertTrue(signed.artifact!!.size > 0)
            report("directDownloadMetadata", "verified")
        }
        if (InstrumentationRegistry.getArguments().getString("install") == "true") {
            val monitor = launch {
                while (isActive) {
                    delay(10_000)
                    report("downloadedBytes", updates.downloadProgress.value.downloaded.toString())
                    report("phase", updates.state.value.phase.orEmpty())
                }
            }
            try {
                withTimeout(25 * 60_000L) { core.submit("installRuntime").await() }
                report("runtimeInstalled", core.view.value["installed"].toString())
                assertTrue(GlobalContext.get().get<RuntimeInstaller>().installed)
                assertEquals(MirrorChyanNotice.USED, updates.state.value.mirrorNotice)
            } finally { monitor.cancelAndJoin() }
        }
    }
}
