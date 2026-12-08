package com.azurpilot.ghio.core.widget

import android.content.Context
import android.content.Intent
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.glance.ColorFilter
import androidx.glance.GlanceId
import androidx.glance.GlanceModifier
import androidx.glance.GlanceTheme
import androidx.glance.Image
import androidx.glance.ImageProvider
import androidx.glance.action.actionStartActivity
import androidx.glance.action.clickable
import androidx.glance.appwidget.GlanceAppWidget
import androidx.glance.appwidget.GlanceAppWidgetReceiver
import androidx.glance.appwidget.action.actionSendBroadcast
import androidx.glance.appwidget.provideContent
import androidx.glance.background
import androidx.glance.layout.Alignment
import androidx.glance.layout.Box
import androidx.glance.layout.Column
import androidx.glance.layout.Row
import androidx.glance.layout.Spacer
import androidx.glance.layout.fillMaxSize
import androidx.glance.layout.padding
import androidx.glance.layout.size
import androidx.glance.layout.width
import androidx.glance.text.FontWeight
import androidx.glance.text.Text
import androidx.glance.text.TextStyle
import com.azurpilot.ghio.MainActivity
import com.azurpilot.ghio.R

/**
 * 2x1 极简快捷开关桌面小组件。 / 2x1 compact quick-toggle Glance AppWidget.
 */
class AzurPilotQuickWidget : GlanceAppWidget() {
    override suspend fun provideGlance(context: Context, id: GlanceId) {
        provideContent {
            GlanceTheme {
                val state = AzurPilotWidgetUpdater.currentState(context)
                val openApp = actionStartActivity<MainActivity>()
                val toggleAction = actionSendBroadcast(
                    Intent(context, AzurPilotWidgetActionReceiver::class.java)
                        .setAction(AzurPilotWidgetActionReceiver.ACTION_TOGGLE_RUNNER),
                )
                val buttonBg = when {
                    state.busy -> R.drawable.widget_btn_muted
                    state.runnerAlive -> R.drawable.widget_btn_error
                    else -> R.drawable.widget_btn_primary
                }
                val buttonIcon = when {
                    state.busy -> R.drawable.ic_widget_hourglass
                    state.runnerAlive -> R.drawable.ic_widget_stop
                    else -> R.drawable.ic_widget_play
                }
                val buttonTint = when {
                    state.busy -> GlanceTheme.colors.onSurfaceVariant
                    state.runnerAlive -> GlanceTheme.colors.onErrorContainer
                    else -> GlanceTheme.colors.onPrimary
                }

                Box(
                    modifier = GlanceModifier
                        .fillMaxSize()
                        .background(ImageProvider(R.drawable.widget_card_bg))
                        .clickable(openApp)
                        .padding(horizontal = 12.dp, vertical = 10.dp),
                ) {
                    Row(
                        modifier = GlanceModifier.fillMaxSize(),
                        verticalAlignment = Alignment.Vertical.CenterVertically,
                    ) {
                        Image(
                            provider = ImageProvider(R.mipmap.ic_launcher),
                            contentDescription = null,
                            modifier = GlanceModifier.size(28.dp),
                        )
                        Spacer(modifier = GlanceModifier.width(8.dp))
                        Column(modifier = GlanceModifier.defaultWeight()) {
                            Text(
                                text = state.config,
                                maxLines = 1,
                                style = TextStyle(
                                    color = GlanceTheme.colors.onSurface,
                                    fontWeight = FontWeight.Bold,
                                    fontSize = 13.sp,
                                ),
                            )
                            Text(
                                text = state.statusText.ifEmpty { context.getString(R.string.widget_status_idle) },
                                maxLines = 1,
                                style = TextStyle(color = GlanceTheme.colors.onSurfaceVariant, fontSize = 11.sp),
                            )
                        }
                        Spacer(modifier = GlanceModifier.width(8.dp))
                        Box(
                            modifier = GlanceModifier
                                .size(38.dp)
                                .background(ImageProvider(buttonBg))
                                .then(if (state.busy) GlanceModifier else GlanceModifier.clickable(toggleAction)),
                            contentAlignment = Alignment.Center,
                        ) {
                            Image(
                                provider = ImageProvider(buttonIcon),
                                contentDescription = null,
                                modifier = GlanceModifier.size(18.dp),
                                colorFilter = ColorFilter.tint(buttonTint),
                            )
                        }
                    }
                }
            }
        }
    }
}

class AzurPilotQuickWidgetReceiver : GlanceAppWidgetReceiver() {
    override val glanceAppWidget: GlanceAppWidget = AzurPilotQuickWidget()
}
