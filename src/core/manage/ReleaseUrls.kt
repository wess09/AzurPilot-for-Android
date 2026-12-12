package com.azurpilot.ghio.core.manage

/**
 * 解析固定 Release 的 GitHub、Cloudflare CDN 与自定义代理前缀。
 *
 * Resolves GitHub, Cloudflare CDN, and custom mirror prefixes for release downloads
 * and guest git hot updates.
 */
object ReleaseUrls {
    const val BASE = "https://github.com/wess09/AzurPilot-for-Android/releases/download/azurpilot-android-latest/"
    const val INDEX = "${BASE}latest.json"
    const val CDN_BASE = "https://cdn-afa.azurpilot.com/"
    const val CDN_INDEX = "${CDN_BASE}latest-b2.json"
    const val CDN = "cdn"
    const val DIRECT = "direct"
    const val CUSTOM = "custom"

    /** 规范化自定义前缀；无效输入回落直连。 / Normalizes custom mirror prefix; invalid drops to direct. */
    fun normalizeCustom(raw: String): String =
        raw.trim()
            .let { if (it.isEmpty() || it.endsWith("/")) it else "$it/" }
            .takeIf { it.startsWith("https://") || it.startsWith("http://") }
            ?: ""

    /** 计算 GitHub 代理前缀；`direct` 与 `cdn` 返回空串，兼容域名简称与完整前缀。 / Computes GitHub proxy prefix (empty for direct/cdn), accepting both short hosts and URL prefixes. */
    fun mirrorPrefix(id: String, customRaw: String): String = when (id) {
        DIRECT, CDN -> ""
        CUSTOM -> normalizeCustom(customRaw)
        else -> ""
    }

    /** 返回有效源标识：`cdn`、代理前缀或空串（直连 GitHub）。 / Effective channel identifier. */
    fun source(id: String, customRaw: String): String =
        if (id == CDN) CDN else mirrorPrefix(id, customRaw)

    fun isReleaseUrl(url: String): Boolean = url.startsWith(BASE)

    /** 返回 `latest.json` 地址。 / Returns the `latest.json` URL for the selected channel. */
    fun indexUrl(id: String, customRaw: String): String =
        if (id == CDN) CDN_INDEX else selected(INDEX, source(id, customRaw))

    /** 按渠道重写固定发布包或清单 URL。 / Rewrites a fixed release URL for the chosen channel. */
    fun selected(url: String, source: String): String {
        if (!isReleaseUrl(url)) return url
        val filename = url.removePrefix(BASE)
        return when (source) {
            CDN -> url // CDN 清单里的地址本就是绝对地址 / CDN manifest URLs are already absolute
            "" -> "$BASE$filename"
            else -> "$source$BASE$filename"
        }
    }
}
