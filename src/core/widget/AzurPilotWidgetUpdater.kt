package com.azurpilot.ghio.core.widget

import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.os.Build
import androidx.glance.appwidget.updateAll
import com.azurpilot.ghio.core.Core
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch
import org.koin.core.context.GlobalContext
import timber.log.Timber

/**
 * 同步小组件 SharedPreferences 缓存并异步通知 Glance 刷新桌面小组件；支持请求系统固定小组件。
 *
 * Persists widget snapshots to SharedPreferences and refreshes all Glance widgets cleanly.
 */
object AzurPilotWidgetUpdater {
    private const val PREFS_NAME = "azurpilot_widget_cache"
    private const val KEY_RUNNER_ALIVE = "runner_alive"
    private const val KEY_BUSY = "busy"
    private const val KEY_CONFIG = "config"
    private const val KEY_STATUS_TEXT = "status_text"
    private const val KEY_STATUS_LEVEL = "status_level"
    private const val KEY_CURRENT_TASK = "current_task"

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    @Volatile private var cachedState: AzurPilotWidgetState? = null

    fun currentState(context: Context): AzurPilotWidgetState {
        cachedState?.let { return it }
        val sp = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val restored = AzurPilotWidgetState(
            runnerAlive = sp.getBoolean(KEY_RUNNER_ALIVE, false),
            busy = sp.getBoolean(KEY_BUSY, false),
            config = sp.getString(KEY_CONFIG, "ap") ?: "ap",
            statusText = sp.getString(KEY_STATUS_TEXT, "") ?: "",
            statusLevel = runCatching {
                WidgetStatusLevel.valueOf(sp.getString(KEY_STATUS_LEVEL, WidgetStatusLevel.INACTIVE.name)!!)
            }.getOrDefault(WidgetStatusLevel.INACTIVE),
            currentTask = sp.getString(KEY_CURRENT_TASK, null),
        )
        cachedState = restored
        return restored
    }

    fun updateAll(context: Context) {
        val core = runCatching { GlobalContext.getOrNull()?.get<Core>() }.getOrNull()
        val state = if (core != null) AzurPilotWidgetState.resolve(context, core.view.value) else currentState(context)
        if (state == cachedState && state.statusText.isNotEmpty()) return
        saveState(context, state)
        scope.launch {
            runCatching { AzurPilotControlWidget().updateAll(context) }
                .onFailure { Timber.w(it, "Failed to update AzurPilotControlWidget") }
            runCatching { AzurPilotQuickWidget().updateAll(context) }
                .onFailure { Timber.w(it, "Failed to update AzurPilotQuickWidget") }
        }
    }

    fun forceRefresh(context: Context) {
        cachedState = null
        updateAll(context)
    }

    fun pinWidget(context: Context, controlPanel: Boolean): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return false
        val manager = AppWidgetManager.getInstance(context)
        if (!manager.isRequestPinAppWidgetSupported) return false
        val providerClass = if (controlPanel) {
            AzurPilotControlWidgetReceiver::class.java
        } else {
            AzurPilotQuickWidgetReceiver::class.java
        }
        return manager.requestPinAppWidget(ComponentName(context, providerClass), null, null)
    }

    private fun saveState(context: Context, state: AzurPilotWidgetState) {
        cachedState = state
        context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE).edit()
            .putBoolean(KEY_RUNNER_ALIVE, state.runnerAlive)
            .putBoolean(KEY_BUSY, state.busy)
            .putString(KEY_CONFIG, state.config)
            .putString(KEY_STATUS_TEXT, state.statusText)
            .putString(KEY_STATUS_LEVEL, state.statusLevel.name)
            .putString(KEY_CURRENT_TASK, state.currentTask)
            .apply()
    }
}
