package com.azurpilot.ghio.core.config

import android.content.Context
import android.graphics.Typeface
import com.azurpilot.ghio.R

/**
 * 原生界面复用 Flutter 随包提供的 MiSans 字体。
 * Native surfaces reuse the MiSans font bundled with Flutter.
 */
object AppTypeface {
    fun miSans(context: Context): Typeface = runCatching {
        // APK 内的路径与 Flutter FontManifest 使用相同的 URI 编码。
        Typeface.createFromAsset(context.assets, "flutter_assets/assets/fonts/MiSans/MiSans/MiSans%20VF.ttf")
    }.getOrElse { context.resources.getFont(R.font.oobe_misans) }
}
