package com.azurpilot.ghio.service

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import com.azurpilot.ghio.AppDispatchers
import com.azurpilot.ghio.privileged.RemoteServiceManager
import com.azurpilot.ghio.remote.internal.PhoneMaaHandoff
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.launch
import timber.log.Timber

/**
 * 在真实 App 域接收显式结果广播，只转发给已连接的特权服务；不启动授权流程。
 * 广播身份在旧系统不可可靠查询，因此每次结果必须由特权端验证独立 nonce。
 *
 * Receives explicit results in the real app domain and relays only to an already connected
 * privileged service, never opening permission UI. Older Android versions cannot establish
 * broadcaster identity here, so the privileged side always verifies a fresh secret nonce.
 */
class PhoneMaaResultReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != PhoneMaaHandoff.RESULT_ACTION || intent.`package` != context.packageName) return
        val fields = runCatching {
            val id = intent.getStringExtra("run_id") ?: return
            val nonce = intent.getStringExtra("nonce") ?: return
            val error = intent.getStringExtra("error").orEmpty()
            if (!Regex("[A-Za-z0-9._:-]{1,128}").matches(id) || nonce.length != 43 || error.length > 1024 ||
                intent.extras?.get("success") !is Boolean || intent.extras?.get("drained") !is Boolean
            ) return
            Triple(id, nonce, error)
        }.getOrNull() ?: return
        val success = intent.getBooleanExtra("success", false)
        val drained = intent.getBooleanExtra("drained", false)
        val sender = if (Build.VERSION.SDK_INT >= 34) sentFromUid else -1
        val service = RemoteServiceManager.serviceOrNull() ?: return
        val pending = goAsync()
        CoroutineScope(AppDispatchers.IO).launch {
            try {
                service.reportPhoneMaaResult(fields.first, fields.second, success, drained, fields.third, sender)
            } catch (_: Exception) {
                // 异常可能含 Binder 参数，不打印 throwable 或 Intent。
                Timber.w("PhoneMaa completion relay unavailable; AP remains guarded")
            } finally {
                pending.finish()
            }
        }
    }
}
