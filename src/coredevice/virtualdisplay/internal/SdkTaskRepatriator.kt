package com.azurpilot.ghio.coredevice.virtualdisplay.internal

import android.os.SystemClock
import android.view.Display
import com.azurpilot.ghio.AppDispatchers
import com.azurpilot.ghio.constant.DefaultDisplayConfig
import com.azurpilot.ghio.third.Ln
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch


/**
 * 拉回已跟踪的游戏任务；渠道授权期间由 [ChannelLoginHandoff] 保持主屏会话。
 *
 * Returns tracked game tasks to the virtual display while [ChannelLoginHandoff] keeps channel
 * authentication on the primary display.
 */
object SdkTaskRepatriator {

    /** 轮询周期 / Poll period */
    private const val POLL_INTERVAL_MS = 1000L

    /**
     * 同一任务搬回主屏次数上限：搬回后又被 ROM 重定向回来算一次对抗，超过即放手，
     * 避免与系统无限拉锯把弹页卡在两屏之间
     *
     * Cap on how often one task is moved back: each time the ROM redirects it to the
     * primary display again counts as one round of pushback; past the cap we let go to
     * avoid an endless tug-of-war that leaves the popup stranded between displays.
     */
    private const val MAX_MOVES_PER_TASK = 3
    private const val LOGIN_POLL_INTERVAL_MS = 200L

    private val scope = CoroutineScope(SupervisorJob() + AppDispatchers.IO.limitedParallelism(1))
    private var job: Job? = null

    /** 单个显示器的轮询记录。 / Polling state for one display. */
    private class Watch(val displayId: Int) {
        var primed = false
        var target: String? = null
        var observedGame = false
        val gameTasks = mutableSetOf<Int>()
        val seen = mutableMapOf<Int, String?>()
        val attempts = mutableMapOf<Int, Int>()
        val settledTicks = mutableMapOf<Int, Int>()
    }

    /**
     * 开始盯防（虚拟屏建好即调）；重复调用先停旧循环
     *
     * Starts watching (called once the virtual display is up); a repeated call stops the old loop first.
     */
    fun start() {
        stop()
        Ln.i("SdkTaskRepatriator: start")
        job = scope.launch {
            var watch = Watch(DefaultDisplayConfig.DISPLAY_NONE)
            var nextDriftPoll = 0L
            while (isActive) {
                val displayId = VirtualDisplayManager.getDisplayId()
                if (displayId != watch.displayId) {
                    watch = Watch(displayId)
                    nextDriftPoll = 0L
                }
                val watchLogin = ChannelLoginHandoff.watches(ActivityUtils.lastLaunchedPackage)
                if (displayId != DefaultDisplayConfig.DISPLAY_NONE) {
                    runCatching {
                        val now = SystemClock.uptimeMillis()
                        if (!ActivityUtils.isExitRequested(displayId) &&
                            !ChannelLoginHandoff.reconcile(displayId) && now >= nextDriftPoll
                        ) {
                            nextDriftPoll = now + POLL_INTERVAL_MS
                            tick(watch)
                        }
                    }.onFailure {
                        Ln.w("SdkTaskRepatriator: tick failed: ${it.message}")
                    }
                }
                delay(if (watchLogin) LOGIN_POLL_INTERVAL_MS else POLL_INTERVAL_MS)
            }
        }
    }

    /** 停止轮询并清空会话目标。 / Stops polling and clears the session target. */
    fun stop() {
        job?.cancel()
        job = null
        ActivityUtils.lastLaunchedPackage = null
        ChannelLoginHandoff.reset()
    }

    private fun tick(watch: Watch) {
        val tasks = ActivityUtils.snapshotRunningTasks() ?: return
        val onPrimary = tasks.filter { it.displayId == Display.DEFAULT_DISPLAY }
        val target = ActivityUtils.lastLaunchedPackage
        if (target != watch.target) {
            watch.target = target
            watch.observedGame = false
            watch.gameTasks.clear()
            watch.attempts.clear()
            watch.settledTicks.clear()
        }
        val onVirtual = if (target == null) emptyList() else tasks.filter {
            it.displayId == watch.displayId && (it.topPackage == target || it.basePackage == target)
        }
        if (onVirtual.isNotEmpty()) watch.observedGame = true
        val runningIds = tasks.mapTo(mutableSetOf()) { it.taskId }
        watch.gameTasks.retainAll(runningIds)
        watch.attempts.keys.retainAll(runningIds)
        onVirtual.mapTo(watch.gameTasks) { it.taskId }
        val onVirtualIds = onVirtual.mapTo(mutableSetOf()) { it.taskId }
        watch.settledTicks.keys.retainAll(onVirtualIds)
        // 持续稳定后恢复预算，允许稍后出现的登录页再次拉回同一个任务。
        for (id in onVirtualIds) {
            if (id !in watch.attempts) continue
            val ticks = watch.settledTicks.getOrDefault(id, 0) + 1
            if (ticks >= 5) {
                watch.attempts.remove(id)
                watch.settledTicks.remove(id)
            } else {
                watch.settledTicks[id] = ticks
            }
        }

        if (!watch.primed) {
            onPrimary.forEach { watch.seen[it.taskId] = it.topPackage }
            watch.primed = true
            return
        }

        watch.seen.keys.retainAll(onPrimary.mapTo(mutableSetOf()) { it.taskId })
        for (task in onPrimary) {
            val pkg = task.topPackage
            val previous = watch.seen.put(task.taskId, pkg)
            if (pkg == null || target == null || pkg != target) continue
            val attempts = watch.attempts.getOrDefault(task.taskId, 0)
            if (attempts >= MAX_MOVES_PER_TASK) continue

            val appeared = pkg != previous || attempts > 0
            // 登录可能重建游戏任务，虚拟屏空时也要接回已确认会话里的同包新任务。
            if (task.taskId !in watch.gameTasks && !(watch.observedGame && appeared)) continue

            synchronized(displayLifecycleLock) {
                if (VirtualDisplayManager.getDisplayId() != watch.displayId ||
                    ActivityUtils.lastLaunchedPackage != target ||
                    ActivityUtils.isExitRequested(watch.displayId) ||
                    ChannelLoginHandoff.isPending(target, watch.displayId)
                ) return
                val stillOnPrimary = ActivityUtils.snapshotRunningTasks()?.any {
                    it.taskId == task.taskId && it.displayId == Display.DEFAULT_DISPLAY &&
                        it.topActivity == task.topActivity
                } == true
                if (!stillOnPrimary) continue
                watch.attempts[task.taskId] = attempts + 1
                Ln.w(
                    "SdkTaskRepatriator: moving $pkg (id=${task.taskId}) to display ${watch.displayId} " +
                        "(attempt ${attempts + 1}/$MAX_MOVES_PER_TASK)"
                )
                if (!ActivityUtils.moveTaskById(task.taskId, watch.displayId)) {
                    Ln.e("SdkTaskRepatriator: failed to move task ${task.taskId} ($pkg) to display ${watch.displayId}")
                }
            }
        }
    }
}
