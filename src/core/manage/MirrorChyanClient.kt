package com.azurpilot.ghio.core.manage

import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.serialization.SerializationException
import kotlinx.serialization.json.*
import okhttp3.HttpUrl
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

/** 运行环境版本名兼容旧命名与哈希后缀命名；应用包只看去掉 v 前缀后的版本号。 */
internal fun MirrorChyanResource.matchesVersion(candidate: String?, expected: String, checksum: String): Boolean =
    if (os == "android") {
        candidate?.removePrefix("v") == expected.removePrefix("v")
    } else {
        candidate == expected || candidate == "$expected-${checksum.take(16).lowercase()}"
    }

private data class MirrorChyanPayload(
    val version: String? = null,
    private val url: String? = null,
    private val sha256: String? = null,
    private val filesize: Long? = null,
    private val updateType: String? = null,
) {
    /** 链接必须满足：HTTPS、无内嵌凭据、整包、大小与摘要都和清单一致。 */
    fun matchingUrl(resource: MirrorChyanResource, version: String, size: Long, checksum: String): HttpUrl? =
        url?.toHttpUrlOrNull()?.takeIf {
            it.isHttps && it.username.isEmpty() && it.password.isEmpty() &&
                updateType == "full" && resource.matchesVersion(this.version, version, checksum) &&
                filesize == size && sha256.equals(checksum, ignoreCase = true)
        }
}

/**
 * 镜像酱只当加速直链用：给兑换码换指定版本的高速链接，任何失败都返回空，
 * 由发布清单直链兜底；不参与版本判断，也不对外暴露错误细节。
 */
class MirrorChyanClient(
    private val http: OkHttpClient = OkHttpClient.Builder()
        .callTimeout(5, TimeUnit.SECONDS)
        .followRedirects(false)
        .build(),
    private val endpoint: String = "https://mirrorchyan.com/api/resources",
) {
    private val json = Json { ignoreUnknownKeys = true }

    /** 换取指定版本的加速直链；任何一步失败都返回空。 */
    suspend fun resolveUrl(
        resource: MirrorChyanResource,
        cdk: String,
        expectedVersion: String,
        expectedSize: Long,
        expectedSha256: String,
    ): String? = withContext(Dispatchers.IO) {
        if (cdk.isBlank()) return@withContext null
        val latest = fetch(resource, null)
        if (latest.code != 0 || !resource.matchesVersion(latest.data?.version, expectedVersion, expectedSha256)) {
            return@withContext null
        }
        val signed = fetch(resource, cdk)
        if (signed.code != 0) return@withContext null
        signed.data?.matchingUrl(resource, expectedVersion, expectedSize, expectedSha256)?.toString()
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
        val request = Request.Builder().url(url).header("User-Agent", "AzurPilotAndroid").build()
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
