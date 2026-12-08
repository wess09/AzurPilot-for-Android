package com.azurpilot.ghio.core.shortcut

import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow

/**
 * 桌面静态快捷方式契约与导航总线，对应 `res/xml/shortcuts.xml`。
 *
 * Launcher static-shortcut contract and pending navigation bus matching `res/xml/shortcuts.xml`.
 */
object ShortcutIntents {
    const val ACTION_SHORTCUT = "com.azurpilot.ghio.action.SHORTCUT"
    const val EXTRA_ID = "com.azurpilot.ghio.extra.SHORTCUT_ID"
    const val ID_TOGGLE_RUNNER = "toggle_runner"
    const val ID_SCREEN = "screen"
    const val ID_RUNNER_LOG = "runner_log"
}

class ShortcutRequests {
    private val pending = MutableStateFlow<String?>(null)
    val requests: StateFlow<String?> = pending.asStateFlow()

    fun post(destination: String) {
        pending.value = destination
    }

    fun consume(): String? {
        val current = pending.value
        pending.value = null
        return current
    }

    companion object {
        const val OPEN_SCREEN = "open_screen"
        const val OPEN_RUNNER_LOG = "open_runner_log"
    }
}
