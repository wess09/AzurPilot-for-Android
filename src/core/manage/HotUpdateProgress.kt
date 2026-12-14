package com.azurpilot.ghio.core.manage

import kotlinx.serialization.json.*

internal class HotUpdateProgress(initial: JsonObject) {
    private fun JsonObject.text(key: String) = (get(key) as? JsonPrimitive)
        ?.takeIf { it.isString }?.contentOrNull?.trim()?.takeIf { it.isNotEmpty() }

    private val before = initial.text("localHead")
    private val target = initial.text("upstreamHead")

    init {
        check(before != null || target != null) { "无法确认热更新前后的版本" }
    }

    fun completed(status: JsonObject): Boolean {
        status.text("error")?.let { error(it) }
        if (status["busy"] != JsonPrimitive(false)) return false
        val head = status.text("localHead") ?: error("运行环境未返回已安装版本")
        // A mirror may advance between checking and fetching. The installed manifest is authoritative.
        check(head == target || (before != null && head != before)) { "热更新已结束，但本地版本未改变，请检查更新日志" }
        return true
    }
}
