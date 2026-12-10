package com.azurpilot.ghio.core.manage

/**
 * 解析 avp2 版本串 `avp2.<abi>.<序号>.<commit>.<image>`。
 *
 * 只有第三段序号决定是否整包更新；commit/image 两段仅作记录，
 * 热更后的真实提交由 WS API 的 localHead 提供。
 *
 * Parses the avp2 version string. Only the third segment (sequence number)
 * decides a full-runtime update; commit/image are informational, and the
 * hot-updated commit comes from the WS API's localHead.
 */
data class RuntimeVersion(val abi: String, val seq: Long, val commit: String, val image: String) {
    companion object {
        private val FORMAT = Regex("""avp2\.([\w-]+)\.(\d+)\.([0-9a-f]{6,40})\.([0-9a-f]{6,16})""")
        fun parse(raw: String?): RuntimeVersion? =
            raw?.trim()?.let(FORMAT::matchEntire)?.destructured?.let { (abi, seq, commit, image) ->
                RuntimeVersion(abi, seq.toLong(), commit, image)
            }
    }
}

/**
 * 对比已安装与最新 Runtime 版本：序号落后才提示整包更新，纯源码差异交给热更新。
 *
 * Compares installed vs latest runtime: a lower sequence number means a full
 * rootfs update; source-only differences go through the hot-update channel.
 */
data class RuntimeUpdateCheck(
    val checking: Boolean = false,
    val checked: Boolean = false,
    val latestVersion: String? = null,
    val error: String? = null,
    val installedVersion: String? = null,
) {
    /** 序号落后（或旧格式标记解析失败）时需要整包更新。 / True when the installed sequence lags behind or the legacy marker is unparseable. */
    val available: Boolean
        get() = checked && error == null && runtimeUpdateNeeded(installedVersion, latestVersion)
}

/** 序号相等或更高时不更新，防止本地自建包被线上回滚。 / Equal or higher local sequence blocks a downgrade to the published build. */
internal fun runtimeUpdateNeeded(installedVersion: String?, latestVersion: String?): Boolean {
    val latest = RuntimeVersion.parse(latestVersion) ?: return false
    val installed = RuntimeVersion.parse(installedVersion) ?: return true
    return installed.seq < latest.seq || installed.abi != latest.abi
}
