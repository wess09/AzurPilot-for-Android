package com.azurpilot.ghio.device

import android.os.Bundle
import android.os.ParcelFileDescriptor
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.azurpilot.ghio.core.Core
import kotlinx.coroutines.*
import kotlinx.coroutines.flow.first
import kotlinx.serialization.json.JsonPrimitive
import org.junit.Assume.assumeTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.koin.core.context.GlobalContext

/** Opt-in game probe. No input injection, persisted display changes or runner commands. */
@RunWith(AndroidJUnit4::class)
class PreviewWindowFrameRateDeviceTest {
    @Test fun compareGameAndPreview(): Unit = runBlocking(Dispatchers.IO) {
        val args = InstrumentationRegistry.getArguments()
        val game = args.getString("gamePackage").orEmpty()
        assumeTrue(game.isNotBlank() && android.os.Build.VERSION.SDK_INT >= 34)
        val instrumentation = InstrumentationRegistry.getInstrumentation()
        val pkg = instrumentation.targetContext.packageName
        fun shell(command: String) = ParcelFileDescriptor.AutoCloseInputStream(
            instrumentation.uiAutomation.executeShellCommand(command)
        ).bufferedReader().use { it.readText() }
        shell("am start -W -n $pkg/.MainActivity")
        val core = GlobalContext.get().get<Core>()
        withTimeout(15000) { core.view.first { it["loaded"] == JsonPrimitive(true) } }
        val device = core.device
        check(!device.state.value.ready) { "Requires an idle device" }
        val rate = args.getString("testHz")?.toFloat() ?: 0f
        fun report(phase: String) {
            val dump = shell("dumpsys display")
            val layers = shell("dumpsys SurfaceFlinger --list").lines()
            instrumentation.sendStatus(2, Bundle().apply {
                putString("phase", phase)
                putString("physical", dump.lineSequence().firstOrNull { "mActiveRenderFrameRate=" in it })
                putString("virtual", dump.lineSequence().firstOrNull { "mRequestedRefreshRate=" in it })
                for (name in listOf(game, pkg)) {
                    val layer = layers.firstOrNull { "SurfaceView[$name/" in it && "(BLAST)" in it }
                        ?.removePrefix("RequestedLayerState{")?.substringBefore(" parentId=") ?: continue
                    if ('\'' in layer) continue
                    val pipes = instrumentation.uiAutomation.executeShellCommandRw("sh")
                    ParcelFileDescriptor.AutoCloseOutputStream(pipes[1]).bufferedWriter().use {
                        it.write("dumpsys SurfaceFlinger --latency '$layer'\n")
                    }
                    val stamps = ParcelFileDescriptor.AutoCloseInputStream(pipes[0]).bufferedReader()
                        .use { it.readText() }.lineSequence()
                        .mapNotNull { it.split('\t').getOrNull(1)?.toLongOrNull() }
                        .filter { it in 1 until Long.MAX_VALUE }.distinct().sorted().toList()
                    if (stamps.size > 1) putDouble(name, (stamps.size - 1) * 1e9 / (stamps.last() - stamps.first()))
                }
            })
        }
        try {
            core.submit("startDevice").await()
            device.configureDisplay(1280, 720, 0, rate)
            delay(4000)
            report("empty")
            device.launchGame(game)
            delay(80000)
            report("game")
            shell("am start -n $pkg/.MainActivity -a com.azurpilot.ghio.action.SHORTCUT --es com.azurpilot.ghio.extra.SHORTCUT_ID screen")
            delay(10000)
            report("preview")
        } finally {
            core.submit("stopDevice").await()
        }
    }
}
