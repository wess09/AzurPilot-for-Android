package com.azurpilot.ghio.core.manage

import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.serialization.SerializationException
import kotlinx.serialization.json.*
import okhttp3.CacheControl
import okhttp3.HttpUrl.Companion.toHttpUrl
import okhttp3.HttpUrl.Companion.toHttpUrlOrNull
import okhttp3.OkHttpClient
import okhttp3.Request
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
        check(link != null && link.isHttps && link.username.isEmpty() && link.password.isEmpty()) {
            "Mirror酱未返回有效下载链接"
        }
        check(updateType == "full" && !version.isNullOrBlank() && filesize != null && filesize > 0 &&
            sha256 != null && sha256.matches(Regex("[a-fA-F0-9]{64}"))) {
            "Mirror酱未返回完整的安装包校验信息"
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
        require(cdk.isNotBlank()) { "请先设置 Mirror酱 CDK" }
        val response = fetch(resource, cdk.trim())
        check(response.code == 0 && response.data != null) { "Mirror酱获取下载信息失败（${response.code}）" }
        response.data.fullArtifact()
    }

    /** 无兑换码查版本；失败直接报告，不转用其他更新检查渠道。 */
    suspend fun latestArtifact(resource: MirrorChyanResource): Artifact = withContext(Dispatchers.IO) {
        val response = fetch(resource, null)
        val version = response.data?.version?.takeIf { it.isNotBlank() }
        check(response.code == 0 && version != null) { "Mirror酱更新检查失败（${response.code}），请稍后重试" }
        Artifact(requireNotNull(version), "", "", 0)
    }

    private data class MirrorChyanResponse(val code: Int, val data: MirrorChyanPayload? = null)

    private fun fetch(resource: MirrorChyanResource, cdk: String?): MirrorChyanResponse {
        val url = endpoint.toHttpUrl().newBuilder()
            .addPathSegment(resource.rid)
            .addPathSegment("latest")
            .apply {
                resource.os?.let { addQueryParameter("os", it) }
                resource.arch?.let { addQueryParameter("arch", it) }
                cdk?.let { addQueryParameter("cdk", it) }
                addQueryParameter("channel", "stable")
                addQueryParameter("user_agent", "AzurPilotAndroid")
            }
            .build()
        val request = Request.Builder().url(url).cacheControl(CacheControl.FORCE_NETWORK).header("User-Agent", "AzurPilotAndroid").build()
        return try {
            http.newCall(request).execute().use { response ->
                val body = response.body.string()
                val root = json.parseToJsonElement(body).jsonObject
                val code = root["code"]?.jsonPrimitive?.intOrNull ?: -1
                if (code != 0 || !response.isSuccessful) MirrorChyanResponse(if (code == 0) -1 else code)
                else {
                    val data = root["data"] as? JsonObject
                    fun field(name: String) = (data?.get(name) as? JsonPrimitive)?.contentOrNull
                    MirrorChyanResponse(0, MirrorChyanPayload(field("version_name"), field("url"),
                        field("sha256"), field("filesize")?.toLongOrNull(), field("update_type")))
                }
            }
        } catch (_: IOException) {
            MirrorChyanResponse(code = -1)
        } catch (_: SerializationException) {
            MirrorChyanResponse(code = -1)
        } catch (_: IllegalArgumentException) {
            MirrorChyanResponse(code = -1)
        }
    }
}
