package com.azurpilot.ghio.core.manage

import kotlinx.serialization.json.*

/** 发布包的版本与校验材料。 */
data class Artifact(val version: String, val url: String, val sha256: String, val size: Long)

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

/** 发布清单只保留结构定义；读取由更新流水线自己完成。 */

