package com.azurpilot.ghio.core.widget

import android.content.Context
import com.azurpilot.ghio.R
import com.azurpilot.ghio.core.manage.HostSnapshotReader
import kotlinx.serialization.json.JsonObject

enum class WidgetStatusLevel { OK, INACTIVE, WARNING, ERROR }

/**
 * 桌面小组件的只读渲染快照，结合 `Core.view` 与本地 SharedPreferences 缓存解析。
 *
 * Immutable rendering snapshot for Glance AppWidgets, derived from `Core.view` or persisted cache.
 */
data class AzurPilotWidgetState(
    val runnerAlive: Boolean = false,
    val busy: Boolean = false,
    val config: String = "ap",
    val statusText: String = "",
    val statusLevel: WidgetStatusLevel = WidgetStatusLevel.INACTIVE,
    val currentTask: String? = null,
) {
    companion object {
        fun resolve(context: Context, snapshot: JsonObject?): AzurPilotWidgetState {
            if (snapshot == null || snapshot.isEmpty()) {
                return AzurPilotWidgetState(
                    statusText = context.getString(R.string.widget_status_idle),
                    statusLevel = WidgetStatusLevel.INACTIVE,
                )
            }
            val instance = HostSnapshotReader.str(snapshot, "instance")
                ?: HostSnapshotReader.str(snapshot, "name")
                ?: "ap"
            val runtimeState = HostSnapshotReader.str(snapshot, "runtime") ?: "stopped"
            val connectionState = HostSnapshotReader.str(snapshot, "connection") ?: "disconnected"
            val runtimeError = HostSnapshotReader.str(snapshot, "runtimeError")
            val busy = HostSnapshotReader.bool(snapshot, "busy")
            val running = HostSnapshotReader.isRunnerRunning(snapshot)
            val currentTask = HostSnapshotReader.currentTaskName(snapshot)

            val (statusText, statusLevel) = when {
                runtimeError != null -> context.getString(R.string.widget_status_error) to WidgetStatusLevel.ERROR
                running -> context.getString(R.string.widget_status_running_no_pid) to WidgetStatusLevel.OK
                busy || runtimeState == "starting" || connectionState == "connecting" ->
                    context.getString(R.string.widget_status_preparing) to WidgetStatusLevel.WARNING
                else -> context.getString(R.string.widget_status_idle) to WidgetStatusLevel.INACTIVE
            }

            return AzurPilotWidgetState(
                runnerAlive = running,
                busy = busy || runtimeState == "starting",
                config = instance,
                statusText = statusText,
                statusLevel = statusLevel,
                currentTask = currentTask,
            )
        }
    }
}
