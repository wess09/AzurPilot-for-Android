package com.azurpilot.ghio.core.manage

import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.serialization.json.*
import okhttp3.OkHttpClient
import okhttp3.Request

/** 发布包的版本与校验材料。 / Version and verification material for a published artifact. */
data class Artifact(val version: String, val url: String, val sha256: String, val size: Long, val mirrorChyan: Boolean = false)

/** 两个正式发布源使用相同清单与校验值。 / Both release sources share manifests and verification values. */
enum class ReleaseSource(val base: String) {
    CNB("https://cnb.cool/azurpilot/AzurPilot-for-Android/-/releases/download/azurpilot-android-latest/"),
    GITHUB("https://github.com/wess09/AzurPilot-for-Android/releases/download/azurpilot-android-latest/");

    fun artifactUrl(url: String): String {
        val original = entries.firstOrNull { url.startsWith(it.base) } ?: return url
        return base + url.removePrefix(original.base)
    }
}

/** 严格读取 CI 当前发布的按架构清单，不把其他 ABI 的包交给安装器。 / Reads the current CI per-ABI schema without substituting packages for other architectures. */
data class ReleaseCatalog(val versionCode: Long, val runtime: Artifact, val app: Artifact) {
    companion object {
        fun parse(manifest: JsonObject, abi: String, source: ReleaseSource): ReleaseCatalog {
            fun artifact(value: JsonObject, version: String) = Artifact(version,
                source.artifactUrl(value.getValue("url").jsonPrimitive.content),
                value.getValue("sha256").jsonPrimitive.content, value.getValue("size").jsonPrimitive.long)
            val runtime = manifest.getValue("runtimes").jsonObject[abi]?.jsonObject
                ?: error("发布清单没有 $abi 运行环境")
            val app = manifest.getValue("updateApks").jsonObject[abi]?.jsonObject
                ?: error("发布清单没有 $abi 应用更新包")
            return ReleaseCatalog(manifest.getValue("versionCode").jsonPrimitive.long,
                artifact(runtime, runtime.getValue("version").jsonPrimitive.content),
                artifact(app, manifest.getValue("versionName").jsonPrimitive.content))
        }
    }
}

/** 首次部署和更新共用正式发布清单。 / First deployment and updates use the same release manifest. */
class ReleaseClient(
    private val client: OkHttpClient = OkHttpClient(),
    private val index: (ReleaseSource) -> String = { it.base + "latest.json" },
) {
    suspend fun read(source: ReleaseSource, abi: String): ReleaseCatalog = withContext(Dispatchers.IO) {
        client.newCall(Request.Builder().url(index(source)).build()).execute().use { response ->
            check(response.isSuccessful) { "发布清单读取失败：HTTP ${response.code}" }
            ReleaseCatalog.parse(Json.parseToJsonElement(response.body.string()).jsonObject, abi, source)
        }
    }
}
