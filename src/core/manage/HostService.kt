package com.azurpilot.ghio.core.manage

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.os.IBinder
import android.os.PowerManager
import com.azurpilot.ghio.MainActivity
import com.azurpilot.ghio.R
import com.azurpilot.ghio.core.Core
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.launch
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.asStateFlow
import org.koin.android.ext.android.inject

/** Runtime 的前台存活边界，不执行 AP 任务或设备业务。 / Foreground lifetime boundary without AP task or device business logic. */
class HostService : Service() {
    private val core: Core by inject()
    private val scope: CoroutineScope by inject()
    private var wakeLock: PowerManager.WakeLock? = null
    override fun onCreate() {
        super.onCreate()
        getSystemService(NotificationManager::class.java).createNotificationChannel(
            NotificationChannel("runtime", "AzurPilot 运行环境", NotificationManager.IMPORTANCE_LOW))
        val open = PendingIntent.getActivity(this, 0, Intent(this, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE)
        val stop = PendingIntent.getService(this, 1, Intent(this, javaClass).setAction("stop"), PendingIntent.FLAG_IMMUTABLE)
        startForeground(1, Notification.Builder(this, "runtime").setSmallIcon(R.drawable.ic_notification)
            .setContentTitle("AzurPilot").setContentText("正在管理本机运行环境").setOngoing(true)
            .setContentIntent(open).addAction(Notification.Action.Builder(null, "停止运行环境", stop).build()).build())
        wakeLock = getSystemService(PowerManager::class.java).newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "$packageName:runtime").apply { acquire() }
        active.value = true
    }
    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == "stop") scope.launch {
            runCatching { core.submit("stopRuntime").await() }
            stopSelf()
        }
        return START_NOT_STICKY
    }
    override fun onBind(intent: Intent?): IBinder? = null
    override fun onDestroy() {
        active.value = false
        wakeLock?.release(); wakeLock = null
        super.onDestroy()
    }
    companion object {
        private val active = MutableStateFlow(false)
        val running = active.asStateFlow()
        fun start(context: Context) { context.startForegroundService(Intent(context, HostService::class.java)) }
        fun stop(context: Context) { context.stopService(Intent(context, HostService::class.java)) }
    }
}
