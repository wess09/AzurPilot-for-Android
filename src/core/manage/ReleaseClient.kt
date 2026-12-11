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


/** 按数字段比较应用版本；正式版高于同版本预发布。 */
internal fun appVersionNewer(candidate: String, installed: String): Boolean {
    fun parts(raw: String) = raw.trim().removePrefix("v").substringBefore('+').split('-', limit = 2)
    val next = parts(candidate)
    val old = parts(installed)
    val a = next[0].split('.').map { it.toLongOrNull() ?: return false }
    val b = old[0].split('.').map { it.toLongOrNull() ?: return false }
    for (i in 0 until maxOf(a.size, b.size)) {
        val comparison = (a.getOrElse(i) { 0L }).compareTo(b.getOrElse(i) { 0L })
        if (comparison != 0) return comparison > 0
    }
    if (next.size != old.size) return next.size == 1
    if (next.size == 1) return false
    val ap = next[1].split('.')
    val bp = old[1].split('.')
    for (i in 0 until minOf(ap.size, bp.size)) {
        val an = ap[i].toLongOrNull()
        val bn = bp[i].toLongOrNull()
        val comparison = when {
            an != null && bn != null -> an.compareTo(bn)
            an != null -> -1
            bn != null -> 1
            else -> ap[i].compareTo(bp[i])
        }
        if (comparison != 0) return comparison > 0
    }
    return ap.size > bp.size
}
