package com.azurpilot.ghio.coredevice.virtualdisplay.internal

import android.hardware.display.VirtualDisplay
import android.os.SystemClock
import android.view.MotionEvent
import com.azurpilot.ghio.coredevice.bridge.InputControlUtils
import com.azurpilot.ghio.coredevice.bridge.NativeBridgeLib
import org.json.JSONObject
import java.util.UUID
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit
import kotlin.concurrent.withLock

/** One virtual display per process. All ownership changes share the legacy injector monitor. */
internal object BridgeTouch {
    private class Press(
        val owner: Any, val id: UUID, val screen: VirtualDisplay, val start: Long,
        var x: Int, var y: Int, var last: Long = start
    ) {
        fun remaining(now: Long) = minOf(last + 5000, start + 30000) - now

        fun inject(action: Int, atX: Int = x, atY: Int = y) = runCatching {
            val target = screen.display
            target.isValid && target.displayId == VirtualDisplayManager.getDisplayId() &&
                InputControlUtils.bridgeEvent(target.displayId, start, action, atX, atY)
        }.getOrDefault(false)
    }

    private var active: Press? = null
    private val ended = linkedMapOf<UUID, Long>()
    private val timer = Executors.newSingleThreadScheduledExecutor { task ->
        Thread(task, "bridge-touch-timeout").apply { isDaemon = true }
    }

    private fun ok(state: String) = JSONObject().put("ok", true).put("state", state)
    private fun error(code: String, message: String) =
        JSONObject().put("ok", false).put("code", code).put("error", message)
    private fun invalid() = error("INVALID_ARGUMENT", "Invalid touch request")
    private fun unavailable() = error("DISPLAY_UNAVAILABLE", "Virtual display unavailable")
    private fun occupied() = error("TOUCH_BUSY", "Touch already in progress")

    fun available(): Boolean = synchronized(InputControlUtils) {
        VirtualDisplayManager.touchDisplay() != null &&
            VirtualDisplayManager.getConfig().let { it.width == 1280 && it.height == 720 } &&
            NativeBridgeLib.LOADED &&
            NativeBridgeLib.getFrameCount() > 0 && InputControlUtils.supportsBridgeTouch()
    }

    private fun finish(press: Press, cancel: Boolean) {
        if (cancel) press.inject(MotionEvent.ACTION_CANCEL)
        active = null
        InputControlUtils.bridgePressed = false
        ended[press.id] = SystemClock.uptimeMillis()
    }

    fun cancel(owner: Any? = null) = synchronized(InputControlUtils) {
        active?.let { if (owner == null || owner === it.owner) finish(it, true) }
        Unit
    }

    private fun watch(press: Press) {
        if (active !== press) return
        val delay = press.remaining(SystemClock.uptimeMillis())
        if (delay <= 0) finish(press, true)
        else timer.schedule({ synchronized(InputControlUtils) { watch(press) } }, delay, TimeUnit.MILLISECONDS)
    }

    private fun current(): Press? {
        active?.let { if (it.remaining(SystemClock.uptimeMillis()) <= 0) finish(it, true) }
        return active
    }

    fun busy(): JSONObject? = synchronized(InputControlUtils) {
        if (current() != null) occupied() else null
    }

    fun handle(owner: Any, request: JSONObject, live: () -> Boolean): JSONObject {
        val requestId = request.opt("id")
        if (requestId !is Int && requestId !is Long) return invalid()
        val raw = request.opt("gesture_id") as? String ?: return invalid()
        val id = runCatching { UUID.fromString(raw) }.getOrNull() ?: return invalid()
        if (!id.toString().equals(raw, ignoreCase = true)) return invalid()
        val action = when (request.opt("action")) {
            "down" -> MotionEvent.ACTION_DOWN
            "move" -> MotionEvent.ACTION_MOVE
            "up" -> MotionEvent.ACTION_UP
            "cancel" -> MotionEvent.ACTION_CANCEL
            else -> return invalid()
        }
        val x = request.opt("x") as? Int
        val y = request.opt("y") as? Int
        if (action == MotionEvent.ACTION_DOWN || action == MotionEvent.ACTION_MOVE) {
            if (x == null || x !in 0..1279 || y == null || y !in 0..719) return invalid()
        }

        // Only down competes with the entire legacy swipe. The watchdog and releases never wait for frames.
        if (action == MotionEvent.ACTION_DOWN) return BridgeServer.DEVICE_LOCK.withLock {
            synchronized(InputControlUtils) {
                val now = SystemClock.uptimeMillis()
                val old = current()
                if (!live()) return unavailable()
                if (old != null) return if (old.owner === owner && old.id == id) ok("pressed") else occupied()
                while (ended.isNotEmpty() && now - ended.values.first() >= 60000) ended.remove(ended.keys.first())
                if (id in ended) return error("GESTURE_ENDED", "Gesture already ended")
                if (InputControlUtils.legacyPressed()) return occupied()
                val screen = VirtualDisplayManager.touchDisplay() ?: return unavailable()
                if (!available()) return unavailable()
                val press = Press(owner, id, screen, SystemClock.uptimeMillis(), x!!, y!!)
                if (!press.inject(action)) return failed(press)
                active = press
                InputControlUtils.bridgePressed = true
                watch(press)
                ok("pressed")
            }
        }
        return synchronized(InputControlUtils) {
            val press = current() ?: return if (action == MotionEvent.ACTION_CANCEL) ok("idle")
                else error("NO_ACTIVE_TOUCH", "No active touch on this display")
            if (press.owner !== owner || press.id != id)
                return error("GESTURE_MISMATCH", "Gesture or connection does not match")
            if (!live() || VirtualDisplayManager.touchDisplay() !== press.screen) {
                finish(press, true)
                return unavailable()
            }
            if (action == MotionEvent.ACTION_MOVE) {
                val now = SystemClock.uptimeMillis()
                if (!press.inject(action, x!!, y!!)) return failed(press)
                press.x = x
                press.y = y
                press.last = now
                ok("pressed")
            } else {
                if (!press.inject(action)) return failed(press)
                finish(press, false)
                ok("idle")
            }
        }
    }

    private fun failed(press: Press): JSONObject {
        finish(press, true)
        return error("INJECT_FAILED", "Touch injection failed")
    }
}
