package com.azurpilot.ghio.coreml

import android.content.Context
import fi.iki.elonen.NanoHTTPD
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.security.MessageDigest
import kotlinx.serialization.json.*

/**
 * 实现 KServe V2 的 FP32 单输入推理接口，绑定回环且要求会话令牌。
 * Implements KServe V2 single-input FP32 inference on loopback with a session token.
 */
internal class InferenceHttpServer(context: Context, private val token: String) : NanoHTTPD("127.0.0.1", 22302) {
    private val engine = MnnEngine(context)
    override fun serve(session: IHTTPSession): Response {
        if (!MessageDigest.isEqual(token.toByteArray(), session.headers["x-azurpilot-token"].orEmpty().toByteArray())) {
            return json(Response.Status.UNAUTHORIZED, buildJsonObject { put("error", "Unauthorized") })
        }
        return try {
            val path = session.uri.trim('/').split('/')
            when {
                session.method == Method.GET && session.uri in setOf("/v2/health/live", "/v2/health/ready") ->
                    json(Response.Status.OK, buildJsonObject {})
                session.method == Method.GET && session.uri == "/v2" -> json(Response.Status.OK,
                    buildJsonObject { put("name", "AzurPilot CoreML"); put("version", "1"); put("extensions", buildJsonArray { add("binary_tensor_data") }) })
                session.method == Method.GET && session.uri == "/status" -> json(Response.Status.OK, engine.status())
                session.method == Method.POST && session.uri == "/configure" -> configure(session)
                session.method == Method.POST && session.uri == "/diagnostic/sample" -> sampleTest(session)
                path.size >= 3 && path[0] == "v2" && path[1] == "models" -> {
                    val hash = path[2]
                    val spec = engine.describe(hash)
                    if (session.method == Method.POST && path.size == 4 && path[3] == "infer") infer(session, hash, spec)
                    else if (session.method == Method.GET && path.size == 3) json(Response.Status.OK, buildJsonObject {
                        put("name", hash); put("platform", "mnn"); put("versions", buildJsonArray { add("1") })
                        for (key in listOf("inputs", "outputs")) put(key, buildJsonArray {
                            for (entry in spec.getValue(key).jsonArray) add(buildJsonObject {
                                put("name", entry.jsonObject.getValue("name")); put("datatype", "FP32")
                                put("shape", JsonArray(entry.jsonObject.getValue("shape").jsonArray.map {
                                    JsonPrimitive(it.jsonPrimitive.longOrNull ?: -1L)
                                }))
                            })
                        })
                    })
                    else if (session.method == Method.GET && path.last() == "ready") {
                        check(spec["mnn"] is JsonObject) { "Model conversion is unavailable" }
                        json(Response.Status.OK, buildJsonObject {})
                    } else json(Response.Status.NOT_FOUND, buildJsonObject { put("error", "Unknown inference endpoint") })
                }
                else -> json(Response.Status.NOT_FOUND, buildJsonObject { put("error", "Unknown inference endpoint") })
            }
        } catch (error: Exception) {
            json(Response.Status.BAD_REQUEST, buildJsonObject { put("error", error.message ?: "Inference failed") })
        } catch (error: LinkageError) {
            json(Response.Status.INTERNAL_ERROR, buildJsonObject { put("error", "MNN native library is unavailable") })
        }
    }

    private fun readBody(session: IHTTPSession, maxBytes: Int = 64 * 1024 * 1024): ByteArray {
        val size = session.headers["content-length"]?.toIntOrNull() ?: error("Content-Length required")
        require(size in 1..maxBytes)
        val bytes = ByteArray(size)
        var offset = 0
        while (offset < size) {
            val count = session.inputStream.read(bytes, offset, size - offset)
            check(count > 0) { "Truncated request body" }
            offset += count
        }
        return bytes
    }

    private fun configure(session: IHTTPSession): Response {
        val body = Json.parseToJsonElement(String(readBody(session, 16 * 1024), Charsets.UTF_8)).jsonObject
        val current = engine.status()
        val threads = body["threads"]?.jsonPrimitive?.intOrNull ?: current.getValue("threads").jsonPrimitive.int
        val precision = body["precision"]?.jsonPrimitive?.contentOrNull ?: current.getValue("precision").jsonPrimitive.content
        val power = body["power"]?.jsonPrimitive?.contentOrNull ?: current.getValue("power").jsonPrimitive.content
        return json(Response.Status.OK, engine.configure(threads, precision, power))
    }

    private fun sampleTest(session: IHTTPSession): Response {
        val size = session.headers["content-length"]?.toIntOrNull() ?: 0
        val hash = if (size > 0) {
            Json.parseToJsonElement(String(readBody(session, 16 * 1024), Charsets.UTF_8))
                .jsonObject["model"]?.jsonPrimitive?.contentOrNull
        } else null
        return json(Response.Status.OK, engine.testSample(hash))
    }

    private fun infer(session: IHTTPSession, hash: String, spec: JsonObject): Response {
        val bytes = readBody(session)
        val size = bytes.size
        val headerSize = session.headers["inference-header-content-length"]?.toIntOrNull() ?: size
        require(headerSize in 1..size)
        val request = Json.parseToJsonElement(String(bytes, 0, headerSize, Charsets.UTF_8)).jsonObject
        val input = request.getValue("inputs").jsonArray.single().jsonObject
        require(input.getValue("datatype").jsonPrimitive.content == "FP32")
        require(input.getValue("name") == spec.getValue("inputs").jsonArray.single().jsonObject.getValue("name"))
        val shape = input.getValue("shape").jsonArray.map { it.jsonPrimitive.long }.toLongArray()
        require(shape.size == 4 && shape.all { it in 1..4096 })
        val count = shape.fold(1L, Long::times)
        require(count in 1..16 * 1024 * 1024)
        val values = if (headerSize < size) {
            require((size - headerSize).toLong() == count * 4L)
            require(input["parameters"]?.jsonObject?.get("binary_data_size")?.jsonPrimitive?.long == count * 4L)
            FloatArray(count.toInt()).also {
                ByteBuffer.wrap(bytes, headerSize, size - headerSize).order(ByteOrder.LITTLE_ENDIAN).asFloatBuffer().get(it)
            }
        } else input.getValue("data").jsonArray.map { it.jsonPrimitive.float }.toFloatArray()
        val result = engine.run(hash, shape, values)
        val binary = request["parameters"]?.jsonObject?.get("binary_data_output")?.jsonPrimitive?.booleanOrNull == true
        val response = buildJsonObject {
            put("model_name", hash); put("model_version", "1")
            request["id"]?.let { put("id", it) }
            put("outputs", buildJsonArray { add(buildJsonObject {
                put("name", spec.getValue("outputs").jsonArray.single().jsonObject.getValue("name"))
                put("datatype", "FP32"); put("shape", JsonArray(result.shape.map(::JsonPrimitive)))
                if (binary) put("parameters", buildJsonObject { put("binary_data_size", result.values.size * 4) })
                else put("data", JsonArray(result.values.map(::JsonPrimitive)))
            }) })
        }.toString().toByteArray()
        if (!binary) return newFixedLengthResponse(Response.Status.OK, "application/json", response.inputStream(), response.size.toLong())
        val payload = ByteArray(response.size + result.values.size * 4)
        response.copyInto(payload)
        ByteBuffer.wrap(payload, response.size, result.values.size * 4).order(ByteOrder.LITTLE_ENDIAN).asFloatBuffer().put(result.values)
        return newFixedLengthResponse(Response.Status.OK, "application/octet-stream", payload.inputStream(), payload.size.toLong()).also {
            it.addHeader("Inference-Header-Content-Length", response.size.toString())
        }
    }
    private fun json(status: Response.Status, value: JsonObject) = newFixedLengthResponse(status, "application/json", value.toString())
    override fun stop() { super.stop(); engine.close() }
}
