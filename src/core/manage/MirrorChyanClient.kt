package com.azurpilot.ghio.core.manage

import com.azurpilot.ghio.core.communication.ApiException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.serialization.SerializationException
import kotlinx.serialization.json.*
import okhttp3.CacheControl
import okhttp3.HttpUrl.Companion.toHttpUrl
import okhttp3.HttpUrl.Companion.toHttpUrlOrNull
import okhttp3.OkHttpClient
import okhttp3.Request
import timber.log.Timber
import java.io.IOException
import java.util.concurrent.TimeUnit

/** 镜像酱资源标识：应用安装包与运行环境包各分架构。 */
enum class MirrorChyanResource(internal val rid: String, internal val os: String?, internal val arch: String?) {
    UPDATE_ARM64("AzurPilotAndroidUpdate", "android", "arm64"),
    UPDATE_X86_64("AzurPilotAndroidUpdate", "android", "x86_64"),
    UPDATE_UNIVERSAL("AzurPilotAndroidUpdate", "android", null),
    RUNTIME_ARM64("AzurPilotAndroidRootfs", null, "arm64"),
    RUNTIME_X86_64("AzurPilotAndroidRootfs", null, "x86_64");

    internal companion object {
        fun updateApk(abi: String?) = when (abi) {
            "arm64-v8a" -> UPDATE_ARM64
            "x86_64" -> UPDATE_X86_64
            else -> UPDATE_UNIVERSAL
        }

        fun runtime(abi: String) = if (abi == "x86_64") RUNTIME_X86_64 else RUNTIME_ARM64
    }
}

private data class MirrorChyanPayload(
    val version: String? = null,
    private val url: String? = null,
    private val sha256: String? = null,
    private val filesize: Long? = null,
    private val updateType: String? = null,
) {
    fun fullArtifact(): Artifact {
        val link = url?.toHttpUrlOrNull()
        if (link == null || !link.isHttps || link.username.isNotEmpty() || link.password.isNotEmpty()) {
            throw ApiException("MIRRORCHYAN_INVALID_PAYLOAD", "Mirror酱未返回有效下载链接")
        }
        if (updateType != "full" || version.isNullOrBlank() || filesize == null || filesize <= 0 ||
            sha256 == null || !sha256.matches(Regex("[a-fA-F0-9]{64}"))) {
            throw ApiException("MIRRORCHYAN_INVALID_PAYLOAD", "Mirror酱未返回完整的安装包校验信息")
        }
        return Artifact(version, link.toString(), sha256, filesize)
    }
}

/** 检查版本不携带 CDK，下载时用一次带 CDK 的请求取得整包信息。 */
class MirrorChyanClient(
    private val http: OkHttpClient = OkHttpClient.Builder()
        .callTimeout(5, TimeUnit.SECONDS)
        .followRedirects(false)
        .build(),
    private val endpoint: String = "https://mirrorchyan.com/api/resources",
) {
    private val json = Json { ignoreUnknownKeys = true }

    suspend fun downloadArtifact(resource: MirrorChyanResource, cdk: String): Artifact = withContext(Dispatchers.IO) {
        if (cdk.isBlank()) throw ApiException("MIRRORCHYAN_CDK_REQUIRED", "请先设置 Mirror酱 CDK")
        val payload = fetch(resource, cdk.trim())
        payload.fullArtifact()
    }

    /** 无兑换码查版本；失败直接报告，不转用其他更新检查渠道。 */
    suspend fun latestArtifact(resource: MirrorChyanResource): Artifact = withContext(Dispatchers.IO) {
        val payload = fetch(resource, null)
        val version = payload.version?.takeIf { it.isNotBlank() }
            ?: throw ApiException("MIRRORCHYAN_INVALID_PAYLOAD", "Mirror酱未返回有效版本号")
        Artifact(version, "", "", 0)
    }

    private fun fetch(resource: MirrorChyanResource, cdk: String?): MirrorChyanPayload {
        val url = endpoint.toHttpUrl().newBuilder()
            .addPathSegment(resource.rid)
            .addPathSegment("latest")
            .apply {
                resource.os?.let { addQueryParameter("os", it) }
                resource.arch?.let { addQueryParameter("arch", it) }
                cdk?.let { addQueryParameter("cdk", it) }
                addQueryParameter("channel", CHANNEL)
                addQueryParameter("user_agent", USER_AGENT)
            }
            .build()
        val request = Request.Builder().url(url).cacheControl(CacheControl.FORCE_NETWORK).header("User-Agent", USER_AGENT).build()
        http.newCall(request).execute().use { response ->
            val httpStatus = response.code
            val body = response.body.string()
            val root = try {
                json.parseToJsonElement(body).jsonObject
            } catch (error: Exception) {
                if (error is SerializationException || error is IllegalArgumentException) {
                    Timber.w("MirrorChyan non-JSON response: rid=%s os=%s arch=%s channel=%s http=%d",
                        resource.rid, resource.os, resource.arch, CHANNEL, httpStatus)
                    throw IOException("Mirror酱返回非 JSON 响应（HTTP $httpStatus）", error)
                }
                throw error
            }
            val code = root["code"]?.jsonPrimitive?.intOrNull
            val msg = (root["msg"] as? JsonPrimitive)?.contentOrNull?.trim().orEmpty()
            if (code == null) {
                Timber.w("MirrorChyan missing code: rid=%s os=%s arch=%s channel=%s http=%d",
                    resource.rid, resource.os, resource.arch, CHANNEL, httpStatus)
                throw IOException("Mirror酱响应缺少业务状态码（HTTP $httpStatus）")
            }
            if (code != 0) {
                Timber.w("MirrorChyan API error: rid=%s os=%s arch=%s channel=%s http=%d code=%d",
                    resource.rid, resource.os, resource.arch, CHANNEL, httpStatus, code)
                throw ApiException("MIRRORCHYAN_$code", formatErrorMessage(httpStatus, code, msg))
            }
            if (!response.isSuccessful) {
                Timber.w("MirrorChyan HTTP error with code=0: rid=%s os=%s arch=%s channel=%s http=%d",
                    resource.rid, resource.os, resource.arch, CHANNEL, httpStatus)
                throw IOException("Mirror酱 HTTP 请求失败（HTTP $httpStatus）")
            }
            val data = root["data"] as? JsonObject
                ?: throw ApiException("MIRRORCHYAN_INVALID_PAYLOAD", "Mirror酱响应缺少 data 字段")
            fun field(name: String) = (data[name] as? JsonPrimitive)?.contentOrNull
            return MirrorChyanPayload(
                field("version_name"),
                field("url"),
                field("sha256"),
                field("filesize")?.toLongOrNull(),
                field("update_type"),
            )
        }
    }

    internal companion object {
        private const val CHANNEL = "stable"
        private const val USER_AGENT = "AzurPilotAndroid"

        private val ERROR_MESSAGES = mapOf(
            1001 to "Mirror酱请求参数不正确（1001）",
            7001 to "Mirror酱 CDK 已过期，请更换或续费 CDK（7001）",
            7002 to "Mirror酱 CDK 无效，请检查输入并重新填写（7002）",
            7003 to "Mirror酱 CDK 今日下载次数已达上限，请明日再试（7003）",
            7004 to "Mirror酱 CDK 类型与当前资源不匹配，请使用适用于本应用的 CDK（7004）",
            7005 to "Mirror酱 CDK 已被封禁，请联系 Mirror酱用户售后（7005）",
            8001 to "当前平台或通道暂无可用更新（8001）",
            8002 to "Mirror酱系统参数错误（8002）",
            8003 to "Mirror酱架构参数错误（8003）",
            8004 to "Mirror酱更新通道参数错误（8004）",
            8009 to "流程测试 CDK 不支持实际下载，请使用正式 CDK（8009）",
        )

        fun formatErrorMessage(httpStatus: Int, code: Int, msg: String): String {
            ERROR_MESSAGES[code]?.let { return it }
            if (code == 1) {
                return if (msg.isNotEmpty()) msg else "Mirror酱请求失败（1）"
            }
            val detail = if (msg.isNotEmpty()) ", $msg" else ""
            return if (code < 0) {
                "Mirror酱服务端异常（HTTP $httpStatus, code=$code$detail）"
            } else {
                "Mirror酱接口错误（HTTP $httpStatus, code=$code$detail）"
            }
        }
    }
}
