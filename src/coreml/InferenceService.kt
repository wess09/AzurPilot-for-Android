package com.azurpilot.ghio.coreml

import android.app.Service
import android.content.Intent
import android.os.Binder
import android.os.IBinder

/** 隔离原生推理崩溃；Binder 只管理生命周期，张量走标准 HTTP。 / Isolates native crashes; Binder owns lifecycle while tensors use standard HTTP. */
class InferenceService : Service() {
    private var server: InferenceHttpServer? = null
    private val binder = Binder()
    override fun onBind(intent: Intent): IBinder? {
        val token = intent.getStringExtra("token") ?: return null
        if (server == null) server = InferenceHttpServer(this, token).also { it.start(90_000, true) }
        return binder
    }
    override fun onDestroy() { server?.stop(); server = null; super.onDestroy() }
}
