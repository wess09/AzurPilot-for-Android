package com.azurpilot.ghio.remote.internal

import android.Manifest
import android.content.ComponentName
import android.content.Intent
import android.os.SystemClock
import android.util.Base64
import com.azurpilot.ghio.BuildConfig
import com.azurpilot.ghio.bridge.InputControlUtils
import com.azurpilot.ghio.bridge.NativeBridgeLib
import com.azurpilot.ghio.constant.PhoneMaaGuard
import com.azurpilot.ghio.third.FakeContext
import com.azurpilot.ghio.third.Ln
import com.azurpilot.ghio.third.wrappers.ServiceManager
import org.json.JSONArray
import org.json.JSONObject
import java.io.FileOutputStream
import java.security.MessageDigest
import java.security.SecureRandom
import kotlin.concurrent.withLock

/**
 * 在既有设备锁内交接一次外部任务；等待 Maa 时不持锁、不新增调度器或队列。
 * 只有 App 接收器转发的随机令牌匹配且真实排空的终态才能重新取得设备。
 *
 * Hands one external run over under the existing device lock, without a scheduler or queue.
 * No lock is held while waiting for Maa. Reacquisition requires an authenticated drained
 * terminal result relayed by the app receiver. A crash leaves a secret-free blocking sentinel.
 */
object PhoneMaaHandoff {
    /** 跨应用的固定结果 action。 / Fixed cross-app terminal-result action. */
    const val RESULT_ACTION = "org.maafw.phone_maa.RESULT"
    private const val ENTRY = "com.aliothmoon.maafw.external.ExternalRunActivity"
    private const val MAX_REQUEST_BYTES = 32 * 1024
    private val RUN_ID = Regex("[A-Za-z0-9._:-]{1,128}")
    private val PACKAGE = Regex("[A-Za-z][A-Za-z0-9_]*(\\.[A-Za-z][A-Za-z0-9_]*)+")
    private var stopCapture: (() -> Unit)? = null
    private var startCapture: (() -> Int)? = null
    private var current: Run? = null
    private var last: Run? = null
    @Volatile private var blocked = PhoneMaaGuard.isBlocked()

    private class Run(val id: String) {
        var stage = "releasing"
        var apReleased = false
        var attempted = false
        var launched = false
        var drained = false
        var terminal = false
        var success = false
        var error = ""
        var code: String? = null
        var hostKey: String? = null
        var hostUid = -1
        var nonce = ""
    }

    /** 由 RemoteService 构造期提供现有 VD 生命周期入口。 / Installs existing VD lifecycle hooks. */
    fun configure(stop: () -> Unit, start: () -> Int) {
        stopCapture = stop
        startCapture = start
    }

    /** 无锁只读闸门；所有迁移仍由 DEVICE_LOCK 串行。 / Read-only gate; DEVICE_LOCK owns transitions. */
    fun blocksAp(): Boolean = blocked

    /** 返回不含密钥的 UI 状态。 / Returns secret-free state for the app snapshot. */
    fun summary(): JSONObject = BridgeServer.DEVICE_LOCK.withLock {
        JSONObject().put("blocked", blocked)
            .put("stage", current?.stage ?: if (blocked) "blocked" else "idle")
    }

    /** 处理四个 typed TCP 方法；错误不包含 Intent、参数或异常文本。 / Handles typed TCP safely. */
    fun handle(method: String, request: JSONObject): JSONObject = BridgeServer.DEVICE_LOCK.withLock {
        val started = SystemClock.elapsedRealtime()
        val id = request.opt("run_id") as? String ?: ""
        if (!RUN_ID.matches(id)) return@withLock failure(id, "invalid_request", "Invalid run_id")
        val result = try {
            when (method) {
                "phone_maa_release" -> release(id)
                "phone_maa_run" -> run(id, request)
                "phone_maa_status" -> find(id)?.let(::snapshot)
                    ?: failure(id, if (blocked) "drain_unknown" else "unknown_run", "Run unavailable")
                "phone_maa_restore" -> restore(id)
                else -> failure(id, "invalid_request", "Unknown PhoneMaa method")
            }
        } catch (_: Exception) {
            // 不能让异常中的 Intent extras 或反射参数进入日志。
            failure(id, "bridge_failure", "PhoneMaa operation failed; ownership remains guarded")
        }
        Ln.i("PhoneMaa run=$id method=$method stage=${result.optString("stage")} " +
            "code=${result.optString("code", "ok")} elapsed_ms=${SystemClock.elapsedRealtime() - started}")
        result
    }

    private fun find(id: String): Run? = current?.takeIf { it.id == id } ?: last?.takeIf { it.id == id }

    private fun release(id: String): JSONObject {
        val active = current
        if (active != null && active.id != id) return failure(id, "busy", "Another run owns the device")
        last?.takeIf { it.id == id }?.let { return snapshot(it) }
        if (active == null && blocked) return failure(id, "drain_unknown", "Orphaned handoff; manual recovery required")
        if (active != null && active.stage != "releasing") return snapshot(active)
        if (active == null && (VirtualDisplayManager.getDisplayId() <= 0 || !NativeBridgeLib.LOADED)) {
            return failure(id, "unsupported_mode", "PhoneMaa requires an active background virtual display")
        }
        val record = active ?: Run(id).also { current = it; blocked = true }
        try {
            val marker = PhoneMaaGuard.marker
            check(marker.parentFile?.isDirectory == true || marker.parentFile?.mkdirs() == true)
            FileOutputStream(marker).use { it.write(id.toByteArray(Charsets.UTF_8)); it.fd.sync() }
            SharedFrameServer.stop()
            check(InputControlUtils.releaseTouchesForHandoff(VirtualDisplayManager.getDisplayId()))
            checkNotNull(stopCapture).invoke()
            check(SharedFrameServer.awaitStopped(3500))
            check(VirtualDisplayManager.getDisplayId() == VirtualDisplayManager.DISPLAY_NONE)
            check(NativeBridgeLib.getFrameCount() == 0L)
            record.apReleased = true
            record.stage = "released"
            record.code = null
            return snapshot(record)
        } catch (_: Exception) {
            record.code = "release_failed"
            return failure(id, "release_failed", "AP capture release was not confirmed")
        }
    }

    private fun run(id: String, request: JSONObject): JSONObject {
        if (current?.id?.let { it != id } == true) return failure(id, "busy", "Another run owns the device")
        val record = find(id) ?: return failure(id, "unknown_run", "Release is required first")
        val host = request.optJSONObject("host")
            ?: return failure(id, "invalid_request", "host object required")
        val pkg = host.opt("package") as? String ?: ""
        val entry = host.opt("entry") as? String ?: ""
        val args = host.optJSONObject("args")
            ?: return failure(id, "invalid_request", "host.args object required")
        val profile = args.opt("profile") as? String
            ?: return failure(id, "invalid_request", "profile string required")
        val timeout = request.opt("timeout_s")
        if (!PACKAGE.matches(pkg) || pkg.length > 255 || entry != ENTRY || profile.length > 256 ||
            (timeout !is Int && timeout !is Long) || (timeout as Number).toLong() !in 1..86400
        ) return failure(id, "invalid_request", "Invalid host, profile, entry or timeout_s")
        if (args.has("tasks")) {
            val tasks = args.optJSONArray("tasks")
                ?: return failure(id, "invalid_request", "tasks must be a nonempty string array")
            if (tasks.length() !in 1..256 || (0 until tasks.length()).any {
                    val task = tasks.opt(it)
                    task !is String || task.isBlank() || task.length > 256
                }) return failure(id, "invalid_request", "Invalid tasks")
        }
        if (args.has("options") && args.optJSONObject("options") == null) {
            return failure(id, "invalid_request", "options must be an object")
        }
        if (args.keys().asSequence().any { it !in setOf("profile", "tasks", "options") }) {
            return failure(id, "invalid_request", "Unknown host argument")
        }
        val payload = JSONObject().put("version", 1).put("run_id", id)
            .put("result_package", BuildConfig.APPLICATION_ID).put("result_action", RESULT_ACTION)
            .put("profile", profile).put("timeout_s", timeout)
        if (args.has("tasks")) payload.put("tasks", args.getJSONArray("tasks"))
        if (args.has("options")) payload.put("options", args.getJSONObject("options"))
        if (payload.toString().toByteArray(Charsets.UTF_8).size > MAX_REQUEST_BYTES - 128) {
            return failure(id, "invalid_request", "Request is too large")
        }
        val key = "$pkg/$entry:${canonical(payload)}"
        record.hostKey?.let {
            if (it != key) return failure(id, "host_mismatch", "Run arguments differ from the original request")
            return snapshot(record)
        }
        if (record !== current || !record.apReleased || record.stage != "released") {
            return failure(id, "invalid_stage", "AP must be released before launch")
        }
        record.hostKey = key
        try {
            val info = FakeContext.get().packageManager.getActivityInfo(ComponentName(pkg, entry), 0)
            check(info.enabled && info.applicationInfo.enabled && info.exported &&
                info.packageName == pkg && info.permission == Manifest.permission.DUMP)
            record.hostUid = info.applicationInfo.uid
        } catch (_: Exception) {
            record.stage = "launch_failed"
            record.code = "host_unavailable"
            record.drained = true
            return snapshot(record)
        }
        record.nonce = Base64.encodeToString(ByteArray(32).also { SecureRandom().nextBytes(it) },
            Base64.NO_WRAP or Base64.URL_SAFE or Base64.NO_PADDING)
        payload.put("nonce", record.nonce)
        val intent = Intent("org.maafw.phone_maa.RUN").setComponent(ComponentName(pkg, entry))
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            .putExtra("phone_maa_request", payload.toString())
        record.attempted = true
        record.stage = "running"
        try {
            val result = ServiceManager.getActivityManager().startExternalActivityOrThrow(intent)
            if (result < 0) {
                record.attempted = false
                record.stage = "launch_failed"
                record.code = "launch_rejected"
                record.drained = true
            } else {
                record.launched = true
            }
        } catch (_: Exception) {
            // Binder 异常无法证明请求未送达：保留 token 和占用，等待可信结果。
            record.code = "launch_unknown"
        }
        return snapshot(record)
    }

    private fun canonical(value: Any?, depth: Int = 0): String {
        require(depth <= 16)
        return when (value) {
            is JSONObject -> value.keys().asSequence().sorted().joinToString(",", "{", "}") {
                JSONObject.quote(it) + ":" + canonical(value.get(it), depth + 1)
            }
            is JSONArray -> (0 until value.length()).joinToString(",", "[", "]") {
                canonical(value.get(it), depth + 1)
            }
            is String -> JSONObject.quote(value)
            else -> value.toString()
        }
    }

    /**
     * 仅供已检查 App UID 的 AIDL 转发；API34 发送者信息只作附加校验。
     *
     * Accepts an app-UID-checked AIDL relay. API 34 sender identity is supplementary;
     * the per-run secret capability remains mandatory on every supported Android version.
     */
    fun complete(id: String, nonce: String, success: Boolean, drained: Boolean, error: String,
                 senderUid: Int): Boolean = BridgeServer.DEVICE_LOCK.withLock {
        val record = current ?: return@withLock false
        if (record.id != id || !record.attempted || record.terminal || nonce.length != 43 ||
            !MessageDigest.isEqual(record.nonce.toByteArray(), nonce.toByteArray()) ||
            (senderUid >= 0 && senderUid != record.hostUid)
        ) return@withLock false
        record.terminal = true
        record.stage = "terminal"
        record.drained = drained
        record.success = success
        record.error = error.replace(record.nonce, "[redacted]").take(512)
        record.code = null
        record.nonce = ""
        Ln.i("PhoneMaa run=$id stage=terminal success=${record.success} drained=$drained")
        true
    }

    private fun restore(id: String): JSONObject {
        if (current?.id?.let { it != id } == true) return failure(id, "busy", "Another run owns the device")
        val record = find(id) ?: return failure(id, if (blocked) "drain_unknown" else "unknown_run", "Run unavailable")
        if (record.stage == "restored") return snapshot(record)
        if (record.attempted && (!record.terminal || !record.drained)) {
            return failure(id, "drain_unknown", "Maa native drain is not confirmed; AP remains blocked")
        }
        try {
            SharedFrameServer.stop()
            checkNotNull(stopCapture).invoke()
            check(SharedFrameServer.awaitStopped(3500))
            val display = checkNotNull(startCapture).invoke()
            check(display > 0)
            SharedFrameServer.start()
            check(SharedFrameServer.isRunning())
            check(PhoneMaaGuard.marker.delete())
            record.stage = "restored"
            record.apReleased = false
            record.code = null
            record.nonce = ""
            current = null
            last = record
            blocked = false
            return snapshot(record)
        } catch (_: Exception) {
            // 恢复失败不留下半开的采集器；哨兵继续阻止 UI/核心启动。
            SharedFrameServer.stop()
            runCatching { stopCapture?.invoke() }
            return failure(id, "restore_failed", "AP capture restore failed; handoff remains blocked")
        }
    }

    private fun snapshot(record: Run): JSONObject = JSONObject().put("ok", record.code == null)
        .put("run_id", record.id).put("stage", record.stage).put("launched", record.launched)
        .put("drained", record.drained).put("ap_released", record.apReleased)
        .put("display_id", VirtualDisplayManager.getDisplayId()).apply {
            record.code?.let { put("code", it); put("error", it) }
            if (record.terminal) { put("success", record.success); put("error", record.error) }
        }

    private fun failure(id: String, code: String, error: String): JSONObject = JSONObject()
        .put("ok", false).put("run_id", id).put("stage", current?.stage ?: if (blocked) "blocked" else "idle")
        .put("code", code).put("error", error)
}
