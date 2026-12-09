package com.azurpilot.ghio.core.manage

import android.app.ActivityManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import com.azurpilot.ghio.MainActivity
import com.azurpilot.ghio.R
import timber.log.Timber

/**
 * 新版本提醒的通知栏出口：应用在前台时交给应用内弹窗，只有退到后台才占用通知栏。
 * Notification channel for release reminders. The in-app dialog covers the
 * foreground case, so the notification bar is only used in the background.
 */
class UpdateNotifier(private val context: Context) {
    private val manager = context.getSystemService(NotificationManager::class.java)

    /**
     * 发出新版本通知并返回是否真的送达；调用方据此记录已提醒版本。
     * Posts the release notification and reports whether it was delivered, so the
     * caller only records the version when the user could actually see it.
     */
    fun announce(version: String): Boolean {
        // 用户关掉通知或系统没授权时静默跳过，应用内弹窗仍是唯一入口。
        // Stay silent when notifications are off; the in-app dialog remains the entry point.
        val enabled = manager.areNotificationsEnabled()
        val foreground = inForeground()
        if (!enabled || foreground) {
            // 跳过原因必须留痕：否则「没收到通知」只能靠猜是权限、前台判定还是网络。
            // Record why it was skipped; otherwise a missing notification is pure guesswork.
            Timber.d("skip update notification: version=%s enabled=%s foreground=%s", version, enabled, foreground)
            return false
        }
        manager.createNotificationChannel(
            NotificationChannel(
                CHANNEL,
                context.getString(R.string.update_notification_channel),
                NotificationManager.IMPORTANCE_DEFAULT,
            ),
        )
        val open = PendingIntent.getActivity(
            context, 0, Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        val notification = Notification.Builder(context, CHANNEL)
            .setSmallIcon(R.drawable.ic_notification)
            .setContentTitle(context.getString(R.string.update_notification_title))
            .setContentText(context.getString(R.string.update_notification_body, version))
            .setContentIntent(open)
            .setAutoCancel(true)
            .build()
        val posted = runCatching { manager.notify(ID, notification) }.isSuccess
        Timber.d("update notification: version=%s posted=%s", version, posted)
        return posted
    }

    /** 用户忽略版本或已开始安装时撤回提醒。 / Withdraws the reminder once handled. */
    fun cancel() = manager.cancel(ID)

    // getMyMemoryState 直接读本进程的当前 importance，比枚举 runningAppProcesses 更可靠：
    // 后者在多显示器或长驻前台服务下会返回过期状态。
    // getMyMemoryState reports this process's own importance, which stays accurate where
    // enumerating runningAppProcesses returns stale state.
    private fun inForeground(): Boolean = runCatching {
        val info = ActivityManager.RunningAppProcessInfo()
        ActivityManager.getMyMemoryState(info)
        info.importance == ActivityManager.RunningAppProcessInfo.IMPORTANCE_FOREGROUND
    }.getOrDefault(false)

    companion object {
        const val CHANNEL = "updates"
        private const val ID = 2
    }
}
