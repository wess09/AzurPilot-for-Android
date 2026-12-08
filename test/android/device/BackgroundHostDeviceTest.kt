package com.azurpilot.ghio.device

import android.os.ParcelFileDescriptor
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.azurpilot.ghio.core.manage.HostService
import kotlinx.coroutines.*
import kotlinx.coroutines.flow.first
import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith

/** 在设备后台验证运行服务持有并释放 CPU 唤醒锁。 / Verifies foreground runtime CPU wake-lock ownership and release on a device. */
@RunWith(AndroidJUnit4::class)
class BackgroundHostDeviceTest {
    @Test fun backgroundServiceOwnsAndReleasesRuntimeWakeLock(): Unit = runBlocking {
        val instrumentation = InstrumentationRegistry.getInstrumentation()
        val context = instrumentation.targetContext
        fun shell(command: String) = ParcelFileDescriptor.AutoCloseInputStream(instrumentation.uiAutomation.executeShellCommand(command))
            .bufferedReader().use { it.readText() }
        shell("am start -W -n ${context.packageName}/com.azurpilot.ghio.MainActivity")
        val alreadyRunning = HostService.running.value
        try {
            HostService.start(context)
            withTimeout(10_000) { HostService.running.first { it } }
            shell("input keyevent KEYCODE_HOME")
            delay(1500)
            assertTrue(HostService.running.value)
            assertTrue("Runtime must own a partial wake lock in the background", shell("dumpsys power").lineSequence()
                .any { it.contains("${context.packageName}:runtime") && it.contains("PARTIAL_WAKE_LOCK") })
        } finally {
            if (!alreadyRunning) {
                HostService.stop(context)
                withTimeout(10_000) { HostService.running.first { !it } }
                assertFalse(shell("dumpsys power").lineSequence().any { it.contains("${context.packageName}:runtime") && it.contains("PARTIAL_WAKE_LOCK") })
            }
            shell("am start -W -n ${context.packageName}/com.azurpilot.ghio.MainActivity")
        }
    }
}
