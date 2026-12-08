package com.azurpilot.ghio.core.widget

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import com.azurpilot.ghio.core.Core
import com.azurpilot.ghio.core.manage.HostService
import com.azurpilot.ghio.core.manage.HostSnapshotReader
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.launch
import kotlinx.coroutines.withTimeoutOrNull
import org.koin.core.context.GlobalContext
import timber.log.Timber

/**
 * 处理桌面小组件一键启停与刷新动作广播；在用户点击豁免窗口内拉起前台服务后驱动 Core。
 *
 * Broadcast receiver handling AppWidget toggle/refresh clicks with Android 12+ FGS exemption.
 */
class AzurPilotWidgetActionReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent?) {
        when (intent?.action) {
            ACTION_TOGGLE_RUNNER -> handleToggle(context)
            ACTION_REFRESH -> AzurPilotWidgetUpdater.forceRefresh(context)
        }
    }

    private fun handleToggle(context: Context) {
        val koin = GlobalContext.getOrNull() ?: run {
            AzurPilotWidgetUpdater.updateAll(context)
            return
        }
        val core = runCatching { koin.get<Core>() }.getOrNull() ?: run {
            AzurPilotWidgetUpdater.updateAll(context)
            return
        }
        val scope = runCatching { koin.get<CoroutineScope>() }.getOrNull()
            ?: CoroutineScope(SupervisorJob() + Dispatchers.Main)
        val snap = core.view.value
        val running = HostSnapshotReader.isRunnerRunning(snap)

        if (running) {
            scope.launch {
                runCatching { core.submit("stopRunner").await() }
                    .onFailure { Timber.w(it, "Widget stopRunner failed") }
                AzurPilotWidgetUpdater.forceRefresh(context)
            }
            return
        }

        if (HostSnapshotReader.bool(snap, "local")) {
            runCatching { HostService.start(context) }
        }
        scope.launch {
            runCatching {
                val cur = core.view.value
                if (HostSnapshotReader.bool(cur, "local") &&
                    HostSnapshotReader.bool(cur, "installed") &&
                    HostSnapshotReader.str(cur, "runtime") == "stopped"
                ) {
                    core.submit("startRuntime").await()
                }
                withTimeoutOrNull(30_000L) {
                    core.view.first { HostSnapshotReader.str(it, "connection") == "connected" }
                }
                if (HostSnapshotReader.str(core.view.value, "instance") != null) {
                    core.submit("startRunner").await()
                }
            }.onFailure { Timber.w(it, "Widget startRunner failed") }
            AzurPilotWidgetUpdater.forceRefresh(context)
        }
    }

    companion object {
        const val ACTION_TOGGLE_RUNNER = "com.azurpilot.ghio.action.WIDGET_TOGGLE_RUNNER"
        const val ACTION_REFRESH = "com.azurpilot.ghio.action.WIDGET_REFRESH"
    }
}
