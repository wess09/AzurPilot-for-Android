package com.azurpilot.ghio.core.manage

import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.booleanOrNull
import kotlinx.serialization.json.contentOrNull

/**
 * 共享只读 `Core.view` JSON 快照解析辅助，消除悬浮窗、屏保与桌面小组件中的重复字段读取。
 *
 * Shared safe readers for `Core.view` snapshots used across overlays, screensaver, and widgets.
 */
internal object HostSnapshotReader {
    fun str(obj: JsonObject?, key: String): String? =
        (obj?.get(key) as? JsonPrimitive)?.contentOrNull

    fun bool(obj: JsonObject?, key: String): Boolean =
        (obj?.get(key) as? JsonPrimitive)?.booleanOrNull == true

    fun overview(snapshot: JsonObject?): JsonObject? =
        (snapshot?.get("topics") as? JsonObject)?.get("overview") as? JsonObject

    fun isRunnerRunning(snapshot: JsonObject?): Boolean =
        str(overview(snapshot), "status") == "running"

    // Resolve action and destination from one snapshot, including for local sessions.
    fun runnerToggle(snapshot: JsonObject): Pair<String, JsonObject> {
        val method = if (isRunnerRunning(snapshot)) "stopRunner" else "startRunner"
        val args = JsonObject(snapshot.filterKeys { it == "target" || it == "instance" })
        return method to args
    }

    fun currentTaskName(snapshot: JsonObject?): String? {
        val tasks = overview(snapshot)?.get("tasks") as? JsonArray ?: return null
        val first = tasks.firstOrNull() as? JsonObject ?: return null
        return str(first, "title") ?: str(first, "name")
    }

    fun deviceObj(snapshot: JsonObject?): JsonObject? =
        snapshot?.get("device") as? JsonObject

    fun deviceMode(snapshot: JsonObject?): String? =
        str(deviceObj(snapshot), "mode")

    fun isDeviceReady(snapshot: JsonObject?): Boolean =
        bool(deviceObj(snapshot), "ready")
}
