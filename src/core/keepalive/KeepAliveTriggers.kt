package com.azurpilot.ghio.core.keepalive

import android.app.AlarmManager
import android.app.PendingIntent
import android.app.job.JobInfo
import android.app.job.JobParameters
import android.app.job.JobScheduler
import android.app.job.JobService
import android.companion.CompanionDeviceService
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.SystemClock
import androidx.annotation.RequiresApi
import timber.log.Timber

/** 周期性精准闹钟调度器，维持 5 分钟级别自检心跳。 / Exact-alarm scheduler for 5-minute keep-alive pings. */
class KeepAliveAlarmScheduler(private val context: Context) {
    private val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager

    private fun pendingIntent(): PendingIntent = PendingIntent.getBroadcast(
        context,
        REQUEST_CODE,
        Intent(context, KeepAliveAlarmReceiver::class.java),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
    )

    fun scheduleNext(delayMs: Long = DEFAULT_INTERVAL_MS) {
        val triggerAt = SystemClock.elapsedRealtime() + delayMs
        val intent = pendingIntent()
        runCatching {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                alarmManager.setExactAndAllowWhileIdle(AlarmManager.ELAPSED_REALTIME_WAKEUP, triggerAt, intent)
            } else {
                alarmManager.setExact(AlarmManager.ELAPSED_REALTIME_WAKEUP, triggerAt, intent)
            }
        }.onFailure {
            runCatching { alarmManager.set(AlarmManager.ELAPSED_REALTIME_WAKEUP, triggerAt, intent) }
        }
    }

    fun cancel() {
        runCatching { alarmManager.cancel(pendingIntent()) }
            .onFailure { Timber.w(it, "KeepAliveAlarmScheduler cancel failed") }
    }

    companion object {
        private const val REQUEST_CODE = 8848
        const val DEFAULT_INTERVAL_MS = 5 * 60 * 1000L
    }
}

/** 精准闹钟广播接收器：收到广播后执行保活自检并排期下一轮。 / Alarm receiver triggering self-check and rescheduling. */
class KeepAliveAlarmReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent?) {
        val manager = KeepAliveManager.getInstance() ?: return
        manager.onKeepAlivePing()
        manager.scheduleNextAlarm()
    }
}

/** 系统级 15 分钟周期 JobScheduler 调度器（支持开机持久化）。 / Periodic system job scheduler (persisted). */
class KeepAliveJobScheduler(private val context: Context) {
    private val jobScheduler = context.getSystemService(Context.JOB_SCHEDULER_SERVICE) as JobScheduler
    private val componentName = ComponentName(context, KeepAliveJobService::class.java)

    fun schedule() {
        runCatching {
            val builder = JobInfo.Builder(JOB_ID, componentName)
                .setPeriodic(15 * 60 * 1000L)
                .setPersisted(true)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                builder.setRequiresBatteryNotLow(false)
                builder.setRequiresCharging(false)
            }
            jobScheduler.schedule(builder.build())
        }.onFailure { Timber.e(it, "KeepAliveJobScheduler schedule failed") }
    }

    fun cancel() {
        runCatching { jobScheduler.cancel(JOB_ID) }
            .onFailure { Timber.w(it, "KeepAliveJobScheduler cancel failed") }
    }

    companion object {
        private const val JOB_ID = 9527
    }
}

/** JobScheduler 回调服务，到点后唤醒进程并检查保活组件。 / JobService callback refreshing keep-alive subsystems. */
class KeepAliveJobService : JobService() {
    override fun onStartJob(params: JobParameters?): Boolean {
        KeepAliveManager.getInstance()?.onKeepAlivePing()
        return false
    }

    override fun onStopJob(params: JobParameters?): Boolean = true
}

/** 伴侣设备系统回调服务（Android 12+），关联设备出现时顺带触发自检。 / Companion device callback service. */
@RequiresApi(Build.VERSION_CODES.S)
class KeepAliveCompanionService : CompanionDeviceService() {
    override fun onCreate() {
        super.onCreate()
        KeepAliveManager.getInstance()?.onKeepAlivePing()
    }

    @Deprecated("Deprecated in Java")
    override fun onDeviceAppeared(address: String) {
        KeepAliveManager.getInstance()?.onKeepAlivePing()
    }

    @Deprecated("Deprecated in Java")
    override fun onDeviceDisappeared(address: String) = Unit
}

/** 开机、解锁、电源插拔系统广播接收器：负责唤醒并重启粘性服务。 / System boot/unlock/power broadcast receiver. */
class KeepAliveBroadcastReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent?) {
        if (intent?.action == null) return
        val manager = KeepAliveManager.getInstance()
        if (manager != null) manager.onKeepAlivePing()
        else KeepAliveStickyService.start(context)
    }
}
