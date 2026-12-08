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
import androidx.glance.layout.fillMaxWidth
import androidx.glance.layout.height
import androidx.glance.layout.padding
import androidx.glance.layout.size
import androidx.glance.layout.width
import androidx.glance.text.FontWeight
import androidx.glance.text.Text
import androidx.glance.text.TextStyle
import com.azurpilot.ghio.MainActivity
import com.azurpilot.ghio.R

/**
 * 4x2 全功能桌面控制面板小组件，使用 Glance + MD3 与 drawable 圆角以兼容 API 30 桌面。
 *
 * 4x2 full-featured Glance AppWidget control panel displaying instance status and quick toggle.
 */
class AzurPilotControlWidget : GlanceAppWidget() {
    override suspend fun provideGlance(context: Context, id: GlanceId) {
        provideContent {
            GlanceTheme {
                val state = AzurPilotWidgetUpdater.currentState(context)
                val openApp = actionStartActivity<MainActivity>()
                val toggleAction = actionSendBroadcast(
                    Intent(context, AzurPilotWidgetActionReceiver::class.java)
                        .setAction(AzurPilotWidgetActionReceiver.ACTION_TOGGLE_RUNNER),
                )
                val refreshAction = actionSendBroadcast(
                    Intent(context, AzurPilotWidgetActionReceiver::class.java)
                        .setAction(AzurPilotWidgetActionReceiver.ACTION_REFRESH),
                )
                val dotDrawable = when (state.statusLevel) {
                    WidgetStatusLevel.OK -> R.drawable.ic_widget_dot_green
                    WidgetStatusLevel.WARNING -> R.drawable.ic_widget_dot_yellow
                    WidgetStatusLevel.ERROR -> R.drawable.ic_widget_dot_red
                    WidgetStatusLevel.INACTIVE -> R.drawable.ic_widget_dot_gray
                }
                val buttonBg = when {
                    state.busy -> R.drawable.widget_btn_muted
                    state.runnerAlive -> R.drawable.widget_btn_error
                    else -> R.drawable.widget_btn_primary
                }
                val buttonTextColor = when {
                    state.busy -> GlanceTheme.colors.onSurfaceVariant
                    state.runnerAlive -> GlanceTheme.colors.onErrorContainer
                    else -> GlanceTheme.colors.onPrimary
                }
                val buttonIcon = when {
                    state.busy -> R.drawable.ic_widget_hourglass
                    state.runnerAlive -> R.drawable.ic_widget_stop
                    else -> R.drawable.ic_widget_play
                }
                val buttonLabel = when {
                    state.busy -> context.getString(R.string.widget_action_busy)
                    state.runnerAlive -> context.getString(R.string.widget_action_stop)
                    else -> context.getString(R.string.widget_action_start)
                }

                Box(
                    modifier = GlanceModifier
                        .fillMaxSize()
                        .background(ImageProvider(R.drawable.widget_card_bg))
                        .clickable(openApp)
                        .padding(14.dp),
                ) {
                    Column(
                        modifier = GlanceModifier.fillMaxSize(),
                        verticalAlignment = Alignment.Vertical.CenterVertically,
                    ) {
                        Row(
                            modifier = GlanceModifier.fillMaxWidth(),
                            verticalAlignment = Alignment.Vertical.CenterVertically,
                        ) {
                            Image(
                                provider = ImageProvider(R.mipmap.ic_launcher),
                                contentDescription = null,
                                modifier = GlanceModifier.size(24.dp),
                            )
                            Spacer(modifier = GlanceModifier.width(8.dp))
                            Text(
                                text = "AzurPilot",
                                style = TextStyle(
                                    color = GlanceTheme.colors.onSurface,
                                    fontWeight = FontWeight.Bold,
                                    fontSize = 15.sp,
                                ),
                            )
                            Spacer(modifier = GlanceModifier.width(8.dp))
                            Box(
                                modifier = GlanceModifier
                                    .background(ImageProvider(R.drawable.widget_pill_bg))
                                    .padding(horizontal = 8.dp, vertical = 2.dp),
                            ) {
                                Text(
                                    text = state.config,
                                    maxLines = 1,
                                    style = TextStyle(color = GlanceTheme.colors.onSecondaryContainer, fontSize = 11.sp),
                                )
                            }
                            Spacer(modifier = GlanceModifier.defaultWeight())
                            Image(
                                provider = ImageProvider(R.drawable.ic_widget_refresh),
                                contentDescription = context.getString(R.string.widget_refresh),
                                modifier = GlanceModifier.size(24.dp).clickable(refreshAction).padding(4.dp),
                                colorFilter = ColorFilter.tint(GlanceTheme.colors.onSurfaceVariant),
                            )
                        }

                        Spacer(modifier = GlanceModifier.height(8.dp))

                        Box(
                            modifier = GlanceModifier
                                .fillMaxWidth()
                                .background(ImageProvider(R.drawable.widget_inner_bg))
                                .padding(horizontal = 10.dp, vertical = 8.dp),
                        ) {
                            Column(modifier = GlanceModifier.fillMaxWidth()) {
                                Row(verticalAlignment = Alignment.Vertical.CenterVertically) {
                                    Image(
                                        provider = ImageProvider(dotDrawable),
                                        contentDescription = null,
                                        modifier = GlanceModifier.size(10.dp),
                                    )
                                    Spacer(modifier = GlanceModifier.width(6.dp))
                                    Text(
                                        text = state.statusText.ifEmpty { context.getString(R.string.widget_status_idle) },
                                        maxLines = 1,
                                        style = TextStyle(
                                            color = GlanceTheme.colors.onSurface,
                                            fontWeight = FontWeight.Medium,
                                            fontSize = 13.sp,
                                        ),
                                    )
                                }
                                Spacer(modifier = GlanceModifier.height(4.dp))
                                Row(verticalAlignment = Alignment.Vertical.CenterVertically) {
                                    Image(
                                        provider = ImageProvider(R.drawable.ic_widget_task),
                                        contentDescription = null,
                                        modifier = GlanceModifier.size(14.dp),
                                        colorFilter = ColorFilter.tint(GlanceTheme.colors.onSurfaceVariant),
                                    )
                                    Spacer(modifier = GlanceModifier.width(6.dp))
                                    Text(
                                        text = state.currentTask ?: context.getString(R.string.widget_task_idle),
                                        maxLines = 1,
                                        style = TextStyle(color = GlanceTheme.colors.onSurfaceVariant, fontSize = 12.sp),
                                    )
                                }
                            }
                        }

                        Spacer(modifier = GlanceModifier.height(8.dp))

                        Box(
                            modifier = GlanceModifier
                                .fillMaxWidth()
                                .height(38.dp)
                                .background(ImageProvider(buttonBg))
                                .then(if (state.busy) GlanceModifier else GlanceModifier.clickable(toggleAction)),
                            contentAlignment = Alignment.Center,
                        ) {
                            Row(verticalAlignment = Alignment.Vertical.CenterVertically) {
                                Image(
                                    provider = ImageProvider(buttonIcon),
                                    contentDescription = null,
                                    modifier = GlanceModifier.size(18.dp),
                                    colorFilter = ColorFilter.tint(buttonTextColor),
                                )
                                Spacer(modifier = GlanceModifier.width(6.dp))
                                Text(
                                    text = buttonLabel,
                                    style = TextStyle(
                                        color = buttonTextColor,
                                        fontWeight = FontWeight.Bold,
                                        fontSize = 13.sp,
                                    ),
                                )
                            }
                        }
                    }
                }
            }
        }
    }
}

class AzurPilotControlWidgetReceiver : GlanceAppWidgetReceiver() {
    override val glanceAppWidget: GlanceAppWidget = AzurPilotControlWidget()
}
