package com.azurpilot.ghio.core.overlay.border

import androidx.core.graphics.toColorInt

/**
 * 运行边框的样式参数；渐变首尾同色以保证色环闭合。
 *
 * Style parameters for the running border gradient ring.
 */
data class BorderStyle(
    val widthDp: Float = 2f,
    val colors: IntArray = DEFAULT_RAINBOW_COLORS,
    val animationDurationMs: Long = 3000L,
) {
    override fun equals(other: Any?): Boolean {
        if (this === other) return true
        if (javaClass != other?.javaClass) return false
        other as BorderStyle
        return widthDp == other.widthDp &&
            colors.contentEquals(other.colors) &&
            animationDurationMs == other.animationDurationMs
    }

    override fun hashCode(): Int {
        var result = widthDp.hashCode()
        result = 31 * result + colors.contentHashCode()
        result = 31 * result + animationDurationMs.hashCode()
        return result
    }

    companion object {
        val DEFAULT_RAINBOW_COLORS = intArrayOf(
            "#FF0000".toColorInt(),
            "#FF7F00".toColorInt(),
            "#FFFF00".toColorInt(),
            "#00FF00".toColorInt(),
            "#00FFFF".toColorInt(),
            "#0000FF".toColorInt(),
            "#8B00FF".toColorInt(),
            "#FF0000".toColorInt(),
        )
    }
}
