package com.azurpilot.ghio.coreml

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import java.io.File
import java.security.MessageDigest
import kotlinx.serialization.json.*

/**
 * 负责校验、缓存和推理 MNN 模型，拒绝未注册的权重；最多保留两个会话。
 * Verifies, caches, and runs registered MNN models, retaining at most two sessions.
 */
class MnnEngine(private val context: Context) : AutoCloseable {
    private val models = context.assets.open("ocr/manifest.json").bufferedReader().use {
        Json.parseToJsonElement(it.readText()).jsonObject.getValue("models").jsonArray
            .associate { row -> row.jsonObject.let { it.getValue("sha256").jsonPrimitive.content to it } }
    }
    private val sessions = LinkedHashMap<String, Long>(4, .75f, true)
    private val directory = File(context.noBackupFilesDir, "mnn-models").apply { mkdirs() }
    private var configuredThreads: Int = 0
    private var precisionMode: String = "normal"
    private var powerMode: String = "normal"
    private var callCount: Long = 0L
    private var errorCount: Long = 0L
    private var totalLatencyMs: Double = 0.0
    private var lastLatencyMs: Double? = null
    private var lastModelHash: String? = null
    private var lastShape: List<Long>? = null
    private var lastSource: String? = null

    private fun effectiveThreads(): Int =
        if (configuredThreads in 1..16) configuredThreads
        else Runtime.getRuntime().availableProcessors().coerceIn(2, 4)

    private fun precisionCode(): Int = when (precisionMode) {
        "high" -> 1
        "low" -> 2
        else -> 0
    }

    private fun powerCode(): Int = when (powerMode) {
        "high" -> 1
        "low" -> 2
        else -> 0
    }

    /** 调整 MNN 运行时线程与精度/功耗策略；参数变化时重建会话。 / Updates MNN runtime options, closing stale sessions. */
    @Synchronized
    fun configure(threads: Int = configuredThreads, precision: String = precisionMode, power: String = powerMode): JsonObject {
        require(threads in 0..16) { "Invalid thread count: $threads" }
        require(precision in setOf("normal", "high", "low")) { "Invalid precision mode: $precision" }
        require(power in setOf("normal", "high", "low")) { "Invalid power mode: $power" }
        if (threads != configuredThreads || precision != precisionMode || power != powerMode) {
            close()
            configuredThreads = threads
            precisionMode = precision
            powerMode = power
        }
        return status()
    }

    /** 返回上游模型身份与 IO 契约。 / Returns upstream model identity and IO contract. */
    fun describe(hash: String): JsonObject = models[hash] ?: error("Unknown model: $hash")

    /** 按原始 NCHW 输入运行，不修改业务阈值或 OCR 后处理。 / Runs original NCHW tensors without business postprocessing. */
    @Synchronized
    fun run(hash: String, shape: LongArray, values: FloatArray, source: String = "ap"): Output {
        require(source in setOf("ap", "diagnostic"))
        require(shape.size == 4 && shape.all { it in 1..4096 })
        require(shape.fold(1L, Long::times) == values.size.toLong())
        require(values.all(Float::isFinite))
        val started = System.nanoTime()
        try {
            val conversion = describe(hash)["mnn"]?.jsonObject ?: error("MNN conversion missing for model $hash")
            val handle = sessions[hash] ?: MnnNative.createWithConfig(
                materialize(conversion).absolutePath,
                effectiveThreads(),
                precisionCode(),
                powerCode(),
                0,
            ).also {
                check(it != 0L) { "MNN session creation failed" }
                sessions[hash] = it
                while (sessions.size > 2) {
                    val oldest = sessions.entries.first()
                    MnnNative.close(oldest.value)
                    sessions.remove(oldest.key)
                }
            }
            val output = MnnNative.run(handle, shape.map(Long::toInt).toIntArray(), values)
            val dimensions = MnnNative.shape(handle).map(Int::toLong).toLongArray()
            check(dimensions.fold(1L, Long::times) == output.size.toLong()) { "MNN output shape mismatch" }
            check(output.all(Float::isFinite)) { "MNN produced non-finite values" }
            val elapsedMs = (System.nanoTime() - started) / 1_000_000.0
            callCount++
            totalLatencyMs += elapsedMs
            lastLatencyMs = elapsedMs
            lastModelHash = hash
            lastShape = shape.toList()
            lastSource = source
            return Output(dimensions, output, "mnn_cpu")
        } catch (t: Throwable) {
            errorCount++
            throw t
        }
    }

    /** 暴露真实引擎与可用模型，不把未实现的后端标为可用。 / Reports actual engine and available models. */
    @Synchronized
    fun status(): JsonObject = buildJsonObject {
        put("api_version", 1)
        put("model_format_version", 2)
        put("runtime", "mnn")
        put("cpu_runtime", "mnn")
        put("mnn_version", runCatching { MnnNative.version() }.getOrDefault("unknown"))
        put("worker_process_isolated", true)
        put("worker_pid", android.os.Process.myPid())
        put("models", JsonArray(models.values.toList()))
        put("weights_available", weightsAvailable())
        put("active_sessions", sessions.size)
        put("backend", "cpu")
        put("threads", configuredThreads)
        put("effective_threads", effectiveThreads())
        put("precision", precisionMode)
        put("power", powerMode)
        put("call_count", callCount)
        put("error_count", errorCount)
        put("avg_latency_ms", if (callCount > 0) totalLatencyMs / callCount else 0.0)
        lastLatencyMs?.let { put("last_latency_ms", it) }
        lastModelHash?.let { put("last_model_hash", it) }
        lastShape?.let { shape -> put("last_shape", JsonArray(shape.map(::JsonPrimitive))) }
        lastSource?.let { put("last_source", it) }
        put("has_sample_image", hasSampleImage())
    }

    private fun hasSampleImage(): Boolean = runCatching {
        context.assets.open("ocr/test/sample.png").close()
        true
    }.getOrDefault(false)

    /** 实测一张固定尺寸图，供接口与设备联调。 / Measures one fixed input through the real engine. */
    @Synchronized
    fun test(hash: String): JsonObject {
        val shape = describe(hash).getValue("mnn").jsonObject.getValue("input_shape").jsonArray
            .map { it.jsonPrimitive.long }.toLongArray()
        val started = System.nanoTime()
        val output = run(hash, shape, FloatArray(shape.fold(1L, Long::times).toInt()), "diagnostic")
        return buildJsonObject {
            put("model", hash)
            put("backend", output.backend)
            put("elapsed_ms", (System.nanoTime() - started) / 1_000_000.0)
            put("shape", JsonArray(output.shape.map(::JsonPrimitive)))
            put("finite", output.values.all(Float::isFinite))
        }
    }

    /** 使用内置真实游戏截图片段校验模型推理。 / Validates real inference using the bundled OCR test image. */
    @Synchronized
    fun testSample(requestedHash: String? = null): JsonObject {
        val hash = requestedHash?.takeIf { it.isNotBlank() }
            ?: models.entries.firstOrNull { (_, spec) ->
                spec["mnn"]?.jsonObject?.get("asset")?.jsonPrimitive?.contentOrNull?.endsWith("tiny_rec.mnn") == true
            }?.key
            ?: models.keys.first()
        val shape = describe(hash).getValue("mnn").jsonObject.getValue("input_shape").jsonArray
            .map { it.jsonPrimitive.long }.toLongArray()
        require(shape.size == 4 && shape[0] == 1L && shape[1] == 3L) { "Sample test expects NCHW 3-channel input" }
        val targetH = shape[2].toInt()
        val targetW = shape[3].toInt()
        val decoded = context.assets.open("ocr/test/sample.png").use { BitmapFactory.decodeStream(it) }
            ?: error("Cannot decode ocr/test/sample.png")
        val scaled = if (decoded.width == targetW && decoded.height == targetH) decoded else {
            Bitmap.createScaledBitmap(decoded, targetW, targetH, true).also { decoded.recycle() }
        }
        val pixels = IntArray(targetW * targetH)
        try {
            scaled.getPixels(pixels, 0, targetW, 0, 0, targetW, targetH)
        } finally {
            scaled.recycle()
        }
        val plane = targetW * targetH
        val tensor = FloatArray(3 * plane)
        for (i in 0 until plane) {
            val px = pixels[i]
            tensor[i] = (((px shr 16) and 0xFF) / 127.5f) - 1.0f
            tensor[plane + i] = (((px shr 8) and 0xFF) / 127.5f) - 1.0f
            tensor[2 * plane + i] = ((px and 0xFF) / 127.5f) - 1.0f
        }
        val started = System.nanoTime()
        val output = run(hash, shape, tensor, "diagnostic")
        return buildJsonObject {
            put("model", hash)
            put("backend", output.backend)
            put("elapsed_ms", (System.nanoTime() - started) / 1_000_000.0)
            put("shape", JsonArray(output.shape.map(::JsonPrimitive)))
            put("finite", output.values.all(Float::isFinite))
            put("non_zero", output.values.any { it != 0f })
        }
    }

    private fun materialize(spec: JsonObject): File {
        val hash = spec.getValue("sha256").jsonPrimitive.content
        require(hash.matches(Regex("[a-f0-9]{64}")))
        val target = File(directory, "$hash.mnn")
        fun digest(file: File) = file.inputStream().use { input ->
            val digest = MessageDigest.getInstance("SHA-256")
            val buffer = ByteArray(65536)
            while (true) { val count = input.read(buffer); if (count < 0) break; digest.update(buffer, 0, count) }
            digest.digest().joinToString("") { "%02x".format(it) }
        }
        if (target.isFile && digest(target) == hash) return target
        val temporary = File(directory, "$hash.partial")
        try {
            // 纯净 APK 不内置权重：模型由 RuntimeManager 在安装 Runtime 时按 manifest
            // 的 sha256 复制进本目录（哈希即文件名）；两处都没有说明 Runtime 未就绪。
            // Pure APKs ship no weights: RuntimeManager copies manifest-verified models
            // into this directory at install time (hash as filename); missing in both
            // places means the runtime is not ready yet.
            val asset = spec.getValue("asset").jsonPrimitive.content
            val source = runCatching { context.assets.open("ocr/$asset") }.getOrNull()
                ?: throw IllegalStateException(
                    "OCR 模型未就绪：请安装或更新 Runtime（模型随 Runtime 分发，安装时复制到本机）" +
                        " / OCR weights unavailable: install or update the runtime first")
            source.use { input ->
                temporary.outputStream().use { input.copyTo(it) }
            }
            check(digest(temporary) == hash) { "MNN model checksum mismatch" }
            android.system.Os.rename(temporary.absolutePath, target.absolutePath)
        } finally { temporary.delete() }
        return target
    }

    /** 六个模型是否全部可解析（APK 资产或已复制进本目录的副本），供诊断与状态上报。 / Whether all six models resolve (APK assets or local copies), for diagnostics and status. */
    @Synchronized
    fun weightsAvailable(): Boolean = models.values.all { spec ->
        val conversion = spec.jsonObject.getValue("mnn").jsonObject
        val asset = conversion.getValue("asset").jsonPrimitive.content
        val hash = conversion.getValue("sha256").jsonPrimitive.content
        runCatching { context.assets.open("ocr/$asset") }.isSuccess ||
            File(directory, "$hash.mnn").isFile
    }

    /** 服务停止后释放所有原生资源。 / Releases native resources after the server stops. */
    @Synchronized override fun close() { sessions.values.forEach(MnnNative::close); sessions.clear() }

    /** 保留原始输出形状与数值。 / Preserves original output shape and values. */
    data class Output(val shape: LongArray, val values: FloatArray, val backend: String)
}
