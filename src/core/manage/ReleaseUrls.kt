package com.azurpilot.ghio.core.manage

/**
 * 解析固定 Release 的 GitHub、CNB 与 GHProxy 代理镜像源。
 *
 * Resolves GitHub, CNB, built-in GHProxy mirrors, and custom mirror prefixes for release downloads
 * and guest git hot updates.
 */
object ReleaseUrls {
    const val BASE = "https://github.com/wess09/AzurPilot-for-Android/releases/download/azurpilot-android-latest/"
    const val INDEX = "${BASE}latest.json"
    const val CNB_BASE = "https://cnb.cool/azurpilot/AzurPilot-for-Android/-/releases/download/azurpilot-android-latest/"
    const val CNB = "cnb"
    const val DIRECT = "direct"
    const val CUSTOM = "custom"

    /** 内置常用代理镜像前缀列表。 / Snapshot list of built-in GHProxy mirror prefixes. */
    val MIRRORS: List<String> = listOf(
        "https://ghproxy.net/",
        "https://gh-proxy.com/",
        "https://ghfast.top/",
        "https://gh.ddlc.top/",
        "https://gh-proxy.net/",
    )

    /** 规范化自定义前缀；无效输入回落直连。 / Normalizes custom mirror prefix; invalid drops to direct. */
    fun normalizeCustom(raw: String): String =
        raw.trim()
            .let { if (it.isEmpty() || it.endsWith("/")) it else "$it/" }
            .takeIf { it.startsWith("https://") || it.startsWith("http://") }
            ?: ""

    /** 计算 GitHub 代理前缀；`direct` 与 `cnb` 返回空串，兼容域名简称与完整前缀。 / Computes GitHub proxy prefix (empty for direct/cnb), accepting both short hosts and URL prefixes. */
    fun mirrorPrefix(id: String, customRaw: String): String = when (id) {
        DIRECT, CNB -> ""
        CUSTOM -> normalizeCustom(customRaw)
        else -> if (id in MIRRORS) id else MIRRORS.firstOrNull { mirrorLabel(it) == id.trim().trimEnd('/') } ?: ""
    }

    /** 返回有效源标识：`cnb`、代理前缀或空串（直连 GitHub）。 / Effective channel identifier. */
    fun source(id: String, customRaw: String): String =
        if (id == CNB) CNB else mirrorPrefix(id, customRaw)

    fun isReleaseUrl(url: String): Boolean = url.startsWith(BASE) || url.startsWith(CNB_BASE)

    /** 返回前端缓存下载基址（供旧版本兼容）。 / Returns legacy frontend distribution archive base URL. */
    fun distributionBase(id: String, customRaw: String): String = selected(BASE, source(id, customRaw))

    /** 返回 `latest.json` 地址。 / Returns the `latest.json` URL for the selected channel. */
    fun indexUrl(id: String, customRaw: String): String = selected(INDEX, source(id, customRaw))

    /** 按渠道重写固定发布包或清单 URL。 / Rewrites a fixed release URL for the chosen channel. */
    fun selected(url: String, source: String): String {
        if (!isReleaseUrl(url)) return url
        val filename = url.removePrefix(BASE).removePrefix(CNB_BASE)
        return when (source) {
            CNB -> "$CNB_BASE$filename"
            "" -> "$BASE$filename"
            else -> "$source$BASE$filename"
        }
    }

    /** 展示镜像短域名。 / Extracts display host label from mirror prefix URL. */
    fun mirrorLabel(prefix: String): String =
        prefix.removePrefix("https://").removePrefix("http://").trimEnd('/')
}
