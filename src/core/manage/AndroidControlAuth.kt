package com.azurpilot.ghio.core.manage

import android.content.Context
import java.util.UUID

/**
 * 加载并持久化本机控制口令，用于 App 调用 runtime Android 控制接口的对端鉴权。
 *
 * Loads and persists the app-private control token passed as `AZURPILOT_ANDROID_TOKEN` and
 * `X-AzurPilot-Android-Token` for loopback calls to runtime Android control endpoints.
 */
object AndroidControlAuth {
    private const val PREFS = "azurpilot_android_control"
    private const val KEY = "token"

    /** 返回稳定口令；不存在时同步生成并落盘。 / Returns or synchronously creates the token. */
    @Synchronized
    fun get(context: Context): String {
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        prefs.getString(KEY, null)?.let { return it }
        return UUID.randomUUID().toString().also { prefs.edit().putString(KEY, it).commit() }
    }
}
