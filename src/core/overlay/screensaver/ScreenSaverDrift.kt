package com.azurpilot.ghio.core.overlay.screensaver

/**
 * 屏保内容垂直渐进漂移计算器，按 30 秒间隔上下折返微移以减轻 OLED 烧屏。
 *
 * Pure vertical OLED burn-in drift calculator oscillating within available vertical bounds.
 */
internal data class ScreenSaverDrift(
    val y: Int = 0,
    private val direction: Int = -1,
) {
    fun step(stepPx: Int, maxOffsetY: Int): ScreenSaverDrift {
        val boundY = maxOffsetY.coerceAtLeast(0)
        if (boundY == 0 || stepPx <= 0) return copy(y = 0)
        val clampedY = y.coerceIn(-boundY, boundY)
        val nextY = clampedY + direction * stepPx
        return if (nextY in -boundY..boundY) {
            copy(y = nextY)
        } else {
            val flipped = -direction
            copy(y = (clampedY + flipped * stepPx).coerceIn(-boundY, boundY), direction = flipped)
        }
    }
}
