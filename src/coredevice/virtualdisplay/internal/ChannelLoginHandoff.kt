package com.azurpilot.ghio.coredevice.virtualdisplay.internal

import android.os.SystemClock
import com.azurpilot.ghio.third.Ln

/**
 * 在主屏完成渠道会话验证或交互登录，SDK 窗口退出后接回游戏。
 *
 * Keeps channel authentication on the primary display and returns the game once the SDK closes.
 */
internal object ChannelLoginHandoff {
    const val BILIBILI = "com.bilibili.azurlane"
    private const val VIVO = "com.bilibili.blhx.vivo"
    private const val XIAOMI = "com.bilibili.blhx.mi"
    private val bilibiliActivities = setOf(
        "com.gsc.auto_login.AutoLoginActivity",
        "com.gsc.welcome.WelcomeActivity",
        "com.gsc.phone_login.PhoneLoginActivity",
        "com.gsc.account_login.AccountLoginActivity",
        "com.gsc.login_record.LoginRecordActivity",
    )
    private const val GAME_ACTIVITY = "com.manjuu.azurlane.MainActivity"
    private const val RETURN_DELAY_MS = 2_000L

    private var loginTaskId: Int? = null
    private var gameResumedAt: Long? = null
    private var sessionPackage: String? = null
    private var manual = false
    private var manualReturnRequested = false
    private var returnHost = false

    /** 仅为宿主发起的启动记录返回意图。 / Records host return only for a host-initiated launch. */
    fun requestHostReturn() {
        returnHost = true
    }

    fun watches(target: String?): Boolean = target == BILIBILI || target?.startsWith("com.bilibili.blhx.") == true

    fun reset() = synchronized(displayLifecycleLock) {
        loginTaskId = null
        gameResumedAt = null
        sessionPackage = null
        manual = false
        manualReturnRequested = false
        returnHost = false
    }

    fun isPending(target: String?, displayId: Int): Boolean = synchronized(displayLifecycleLock) {
        target != null && displayId > 0 && displayId == VirtualDisplayManager.getDisplayId() &&
            (sessionPackage == target || ActivityUtils.snapshotRunningTasks()?.any {
                it.isLogin(target)
            } == true)
    }

    /** 手动授权保留主屏任务，直到用户请求返回或识别到渠道页退出。 / Holds a manual login until return is requested or a recognized SDK flow closes. */
    fun startOnPrimary(target: String): Boolean {
        if (!ActivityUtils.openGameOnPrimary(target)) return false
        val shouldReturnHost = returnHost
        reset()
        returnHost = shouldReturnHost
        manual = true
        sessionPackage = target
        ActivityUtils.lastLaunchedPackage = target
        return true
    }

    fun returnToVirtual(displayId: Int): Boolean {
        val target = sessionPackage ?: return false
        val tasks = ActivityUtils.snapshotRunningTasks() ?: return false
        if (tasks.any { it.isLogin(target) }) return false
        val game = tasks.firstOrNull { it.topPackage == target && it.basePackage == target } ?: return false
        if (game.displayId == displayId) {
            if (returnHost) ActivityUtils.returnToHost()
            reset()
            return true
        }
        manualReturnRequested = ActivityUtils.moveTaskById(game.taskId, displayId)
        return manualReturnRequested
    }

    /**
     * 等待同一任务的游戏窗口在主屏回到前台，避免搬走进行中的验证码或其他授权窗口。
     *
     * Waits for the original game task to return to the foreground before moving it back,
     * allowing verification or other authorization windows to finish.
     */
    fun reconcile(displayId: Int): Boolean = synchronized(displayLifecycleLock) {
        val target = ActivityUtils.lastLaunchedPackage
        if (target == null || displayId != VirtualDisplayManager.getDisplayId()) {
            return@synchronized false
        }
        val tasks = ActivityUtils.snapshotRunningTasks() ?: return@synchronized sessionPackage == target
        val login = tasks.firstOrNull {
            it.isLogin(target)
        }
        if (login != null) {
            gameResumedAt = null
            sessionPackage = target
            manual = false
            if (loginTaskId != login.taskId) {
                Ln.i("Channel login on primary: $target/${login.topActivity?.shortClassName}, " +
                    "task=${login.taskId}, from display=${login.displayId}")
                loginTaskId = login.taskId
            }
            if (login.displayId == displayId) {
                // 2026-12 实测（小米 corot，logcat：Process is going to kill itself ←
                // UnityPlayerActivity.onDestroy）：登录组件与游戏 Activity 同任务，
                // moveRootTaskToDisplay 到主屏会因窗口配置变化（1280x720 横屏 → 1220x2712 竖屏）
                // 触发 MainActivity relaunch，Unity onDestroy 无条件 killProcess 自杀，
                // 整个进程连同登录窗一起销毁，登录永远无法完成。
                // 因此登录窗保留在虚拟屏内：宿主设备页可直接投影点按，自动化也能注入点击；
                // 登录结束后走下方 game.displayId == displayId 分支自然复位。
                Ln.i("Channel login window kept on virtual display: $target/${login.topActivity?.shortClassName}, task=${login.taskId}")
            }
            return@synchronized true
        }

        if (sessionPackage != target) return@synchronized false
        if (manual) {
            if (manualReturnRequested && tasks.any {
                it.displayId == displayId && it.topPackage == target && it.basePackage == target
            }) {
                if (returnHost) ActivityUtils.returnToHost()
                reset()
                return@synchronized false
            }
            return@synchronized true
        }
        val game = tasks.firstOrNull { it.taskId == loginTaskId && it.basePackage == target }
            ?: tasks.firstOrNull { it.basePackage == target && it.topPackage == target }
        if (game == null) {
            reset()
            return@synchronized false
        }
        if (game.displayId == displayId) {
            if (returnHost) ActivityUtils.returnToHost()
            reset()
            return@synchronized false
        }
        if (game.topPackage != target ||
            game.topActivity?.className != GAME_ACTIVITY ||
            tasks.firstOrNull { it.displayId == game.displayId }?.taskId != game.taskId
        ) {
            gameResumedAt = null
            return@synchronized true
        }
        val now = SystemClock.uptimeMillis()
        val since = gameResumedAt ?: now.also { gameResumedAt = it }
        if (now - since >= RETURN_DELAY_MS) {
            gameResumedAt = now
            Ln.i("Returning $target task ${game.taskId} after login window closed")
            ActivityUtils.moveTaskById(game.taskId, displayId)
        }
        true
    }

    private fun ActivityUtils.TaskOnDisplay.isLogin(target: String): Boolean {
        // 独立授权组件若位于游戏任务顶部，保持整个任务在主屏，避免切断系统授权回调。
        if (basePackage == target && topPackage != null && topPackage != target) return true
        if (topPackage != target) return false
        val name = topActivity?.className ?: return false
        if (watches(target) && name.startsWith("com.bsgamesdk.")) return true
        return when (target) {
            BILIBILI -> name in bilibiliActivities
            VIVO -> name.startsWith("com.vivo.") || name.startsWith("com.bbk.")
            XIAOMI -> name.startsWith("com.xiaomi.gamecenter.")
            else -> false
        }
    }
}
