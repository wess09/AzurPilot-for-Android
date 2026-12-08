package com.azurpilot.ghio.coreml

import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.ServiceConnection
import android.os.IBinder
import android.os.Looper
import android.util.Base64
import java.net.HttpURLConnection
import java.net.URL
import java.security.SecureRandom
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import kotlinx.serialization.json.*

/**
 * CoreML 的进程生命周期入口，不依赖 Core、设备权限或业务设置。
 * CoreML process lifecycle entry, independent of Core, device permissions, and business settings.
 */
class ModelService(private val context: Context) {
    val token: String = Base64.encodeToString(ByteArray(32).also { SecureRandom().nextBytes(it) }, Base64.NO_WRAP or Base64.URL_SAFE)
    val address: String = "http://127.0.0.1:22302"
    @Volatile private var worker: IBinder? = null
    private var connection: ServiceConnection? = null
    private var ready: CountDownLatch? = null
    private val lock = Any()

    /** 仅在 IO 线程启动；并发请求共享一次绑定。 / Starts off-main, sharing one bind across concurrent requests. */
    fun start() {
        check(Looper.myLooper() != Looper.getMainLooper()) { "Model binding must run off-main" }
        val signal = synchronized(lock) {
            if (worker?.isBinderAlive == true) return
            if (ready?.count == 0L) release()
            ready ?: CountDownLatch(1).also { latch ->
                ready = latch
                val next = object : ServiceConnection {
                    override fun onServiceConnected(name: ComponentName, service: IBinder) {
                        synchronized(lock) { if (connection === this) { worker = service; latch.countDown() } }
                    }
                    override fun onServiceDisconnected(name: ComponentName) { synchronized(lock) { if (connection === this) release() } }
                    override fun onBindingDied(name: ComponentName) { synchronized(lock) { if (connection === this) release() } }
                    override fun onNullBinding(name: ComponentName) { synchronized(lock) { if (connection === this) release() } }
                }
                connection = next
                check(context.bindService(Intent(context, InferenceService::class.java).putExtra("token", token), next, Context.BIND_AUTO_CREATE)) {
                    connection = null; ready = null
                    "Could not bind CoreML"
                }
            }
        }
        if (!signal.await(15, TimeUnit.SECONDS) || worker?.isBinderAlive != true) {
            synchronized(lock) { if (ready === signal) release() }
            error("CoreML startup failed")
        }
    }
    /** 真实服务状态。 / Actual service status. */
    fun status(): JsonObject = request("/status")
    /** 经标准 HTTP 执行一次模型推理，返回有限值检查。 / Runs inference through standard HTTP and checks finite outputs. */
    fun test(hash: String): JsonObject {
        val model = status().getValue("models").jsonArray.map { it.jsonObject }
            .single { it.getValue("sha256").jsonPrimitive.content == hash }
        val shape = model.getValue("mnn").jsonObject.getValue("input_shape").jsonArray
        val count = shape.fold(1) { n, item -> Math.multiplyExact(n, item.jsonPrimitive.int) }
        val body = buildJsonObject {
            put("inputs", buildJsonArray { add(buildJsonObject {
                put("name", model.getValue("inputs").jsonArray.single().jsonObject.getValue("name"))
                put("datatype", "FP32"); put("shape", shape)
                put("data", JsonArray(List(count) { JsonPrimitive(0f) }))
            }) })
        }
        val started = System.nanoTime()
        val output = request("/v2/models/$hash/infer", body).getValue("outputs").jsonArray.single().jsonObject
        return buildJsonObject {
            put("model", hash); put("backend", "mnn_cpu"); put("shape", output.getValue("shape"))
            put("finite", output.getValue("data").jsonArray.all { it.jsonPrimitive.float.isFinite() })
            put("elapsed_ms", (System.nanoTime() - started) / 1_000_000.0)
        }
    }
    /** 配置 MNN 线程、精度与功耗策略；配置下发至隔离工作进程。 / Configures MNN runtime policy in the worker process. */
    fun configure(threads: Int, precision: String, power: String): JsonObject = request(
        "/configure",
        buildJsonObject { put("threads", threads); put("precision", precision); put("power", power) },
    )
    /** 使用随包真实截图片段验证 OCR 推理。 / Runs real inference against the bundled OCR sample image. */
    fun testSample(hash: String? = null): JsonObject = request(
        "/diagnostic/sample",
        buildJsonObject { hash?.let { put("model", it) } },
    )
    private fun request(path: String, body: JsonObject? = null): JsonObject {
        var lastError: java.io.IOException? = null
        repeat(2) { attempt ->
            start()
            val client = URL(address + path).openConnection() as HttpURLConnection
            try {
                client.setRequestProperty("X-AzurPilot-Token", token)
                client.connectTimeout = 3000; client.readTimeout = 90_000
                if (body != null) {
                    client.requestMethod = "POST"; client.doOutput = true
                    client.setRequestProperty("Content-Type", "application/json")
                    val bytes = body.toString().toByteArray()
                    client.setFixedLengthStreamingMode(bytes.size)
                    client.outputStream.use { it.write(bytes) }
                }
                check(client.responseCode == 200) { "CoreML HTTP ${client.responseCode}" }
                return client.inputStream.bufferedReader().use { Json.parseToJsonElement(it.readText()).jsonObject }
            } catch (io: java.io.IOException) {
                lastError = io
                if (attempt == 0) synchronized(lock) { release() } else throw io
            } finally {
                client.disconnect()
            }
        }
        throw lastError!!
    }
    private fun release() {
        val old = connection
        val signal = ready
        connection = null; ready = null; worker = null
        signal?.countDown()
        old?.let { runCatching { context.unbindService(it) } }
    }
    /** 由 Core.Manage 决定停止时机。 / Core.Manage decides when to stop. */
    fun stop() = synchronized(lock) { release() }
}
