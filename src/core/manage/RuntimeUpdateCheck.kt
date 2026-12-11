package com.azurpilot.ghio.core.manage

/**
 * 运行环境版本串 `avp2.<架构>.<序号>.<提交>.<镜像>`。
 * 只有第 3 段序号决定是否整包更新；其余两段仅作记录。
 */
data class RuntimeVersion(val abi: String, val seq: Long) {
    companion object {
        private val FORMAT = Regex("""avp2\.([\w-]+)\.(\d+)\.([0-9a-f]{6,40})\.([0-9a-f]{6,16})""")
        fun parse(raw: String?): RuntimeVersion? =
            raw?.trim()?.let(FORMAT::matchEntire)?.destructured?.let { (abi, seq, _, _) ->
                RuntimeVersion(abi, seq.toLong())
            }
    }
}

/** 一次检查的结论：清单读过、两边版本号摆出来。 */
data class RuntimeUpdateCheck(
    val checked: Boolean = false,
    val latestVersion: String? = null,
    val installedVersion: String? = null,
)

/** 序号落后或架构不符才更新；旧格式标记解析失败视为需要迁移；本地序号更高不回滚。 */
internal fun runtimeUpdateNeeded(installedVersion: String?, latestVersion: String?): Boolean {
    val latest = RuntimeVersion.parse(latestVersion) ?: return false
    val installed = RuntimeVersion.parse(installedVersion) ?: return true
    return installed.seq < latest.seq || installed.abi != latest.abi
}
