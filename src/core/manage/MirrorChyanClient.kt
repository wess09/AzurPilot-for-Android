package com.azurpilot.ghio.core.manage

import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import kotlinx.serialization.SerializationException
import kotlinx.serialization.json.Json
import okhttp3.HttpUrl
import okhttp3.HttpUrl.Companion.toHttpUrl
import okhttp3.HttpUrl.Companion.toHttpUrlOrNull
import okhttp3.OkHttpClient
import okhttp3.Request
import java.io.IOException
import java.util.concurrent.TimeUnit

/**
 * Mirror 酱资源定义。 / Official MirrorChyan resource identifiers.
 */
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

/** 对外状态枚举，不泄露 CDK、签名 URL 或原始响应详情。 / Safe user-facing acceleration outcome. */
enum class MirrorChyanNotice {
    USED, NOT_SYNCED, UNAVAILABLE, FAILED, EXPIRED, INVALID, QUOTA, WRONG_RESOURCE, BLOCKED, TEST_KEY;

    internal companion object {
        fun fromCode(code: Int) = when (code) {
            7001 -> EXPIRED
            7002 -> INVALID
            7003 -> QUOTA
            7004 -> WRONG_RESOURCE
            7005 -> BLOCKED
            8001 -> UNAVAILABLE
            8009 -> TEST_KEY
            else -> FAILED
        }
    }
}

/** Runtime 兼容已发布的原版本名，也接受与清单归档 SHA-256 对应的新上传版本名。 / Runtime accepts legacy names and hash-suffixed names matching the manifest archive. */
internal fun MirrorChyanResource.matchesVersion(candidate: String?, expected: String, checksum: String): Boolean =
    if (os == "android") {
        candidate?.removePrefix("v") == expected.removePrefix("v")
    } else {
        candidate == expected || candidate == "$expected-${checksum.take(16).lowercase()}"
    }

@Serializable
private data class MirrorChyanResponse(val code: Int, val data: MirrorChyanPayload? = null)

@Serializable
private data class MirrorChyanPayload(
    @SerialName("version_name") val version: String? = null,
    private val url: String? = null,
    private val sha256: String? = null,
    private val filesize: Long? = null,
    @SerialName("update_type") private val updateType: String? = null,
) {
    fun matchingUrl(resource: MirrorChyanResource, version: String, size: Long, checksum: String): HttpUrl? =
        url?.toHttpUrlOrNull()?.takeIf {
            it.isHttps && it.username.isEmpty() && it.password.isEmpty() &&
                updateType == "full" && resource.matchesVersion(this.version, version, checksum) &&
                filesize == size && sha256.equals(checksum, ignoreCase = true)
        }
}

/**
 * Mirror 酱高速下载链路协商器：仅当目标版本、大小与 SHA-256 同官方清单严格匹配时才返回临时加速 URL，
 * 失败或过期时返回 null 交由调用方回退到 CNB / GitHub / GHProxy 源。
 *
 * MirrorChyan download URL resolver: verifies exact version, size, and SHA-256 against the
 * trusted release manifest before yielding a short-lived HTTPS download URL.
 */
class MirrorChyanClient(
    private val http: OkHttpClient = OkHttpClient.Builder()
        .callTimeout(5, TimeUnit.SECONDS)
        .followRedirects(false)
        .build(),
    private val endpoint: String = "https://mirrorchyan.com/api/resources",
) {
    private val json = Json { ignoreUnknownKeys = true }

    data class Resolution(val url: String? = null, val notice: MirrorChyanNotice)

    /** 查询指定资源的可用高速下载链接。 / Resolves a validated MirrorChyan download URL or fallback notice. */
    suspend fun resolve(
        resource: MirrorChyanResource,
        cdk: String,
        expectedVersion: String,
        expectedSize: Long,
        expectedSha256: String,
    ): Resolution = withContext(Dispatchers.IO) {
        val trimmed = cdk.trim()
        if (trimmed.isEmpty()) return@withContext Resolution(notice = MirrorChyanNotice.INVALID)
        val latest = fetch(resource, null)
        if (latest.code != 0) return@withContext Resolution(notice = MirrorChyanNotice.fromCode(latest.code))
        if (!resource.matchesVersion(latest.data?.version, expectedVersion, expectedSha256)) {
            return@withContext Resolution(notice = MirrorChyanNotice.NOT_SYNCED)
        }
        val signed = fetch(resource, trimmed)
        if (signed.code != 0) return@withContext Resolution(notice = MirrorChyanNotice.fromCode(signed.code))
        val url = signed.data?.matchingUrl(resource, expectedVersion, expectedSize, expectedSha256)
            ?: return@withContext Resolution(notice = MirrorChyanNotice.NOT_SYNCED)
        Resolution(url = url.toString(), notice = MirrorChyanNotice.USED)
    }

    private fun fetch(resource: MirrorChyanResource, cdk: String?): MirrorChyanResponse {
        val url = endpoint.toHttpUrl().newBuilder()
            .addPathSegment(resource.rid)
            .addPathSegment("latest")
            .apply {
                resource.os?.let { addQueryParameter("os", it) }
                resource.arch?.let { addQueryParameter("arch", it) }
                cdk?.let { addQueryParameter("cdk", it) }
                addQueryParameter("channel", "stable")
            }
            .build()
        val request = Request.Builder().url(url).header("User-Agent", "AzurPilotAndroid").build()
        return try {
            http.newCall(request).execute().use { response ->
                val body = response.body.string()
                if (!response.isSuccessful || body.isEmpty()) MirrorChyanResponse(code = -1)
                else json.decodeFromString(MirrorChyanResponse.serializer(), body)
            }
        } catch (_: IOException) {
            MirrorChyanResponse(code = -1)
        } catch (_: SerializationException) {
            MirrorChyanResponse(code = -1)
        }
    }
}
