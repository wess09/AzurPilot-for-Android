package com.azurpilot.ghio.core.manage

import android.app.Activity
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.*
import com.azurpilot.ghio.MainActivity

/** Foreground handoff to a private process. Wait for the old host to die before opening the new one. */
class SourceRestartActivity : Activity() {
    private var requested = false

    override fun onResume() {
        super.onResume()
        if (requested) return
        requested = true
        val host = intent.extras?.getBinder(HOST)
        if (host == null) {
            reopen()
            return
        }
        try {
            host.linkToDeath({ runOnUiThread { reopen() } }, 0)
            Messenger(host).send(Message.obtain())
        } catch (_: RemoteException) {
            reopen()
        }
    }

    private fun reopen() {
        if (isFinishing || isDestroyed) return
        startActivity(Intent.makeRestartActivityTask(ComponentName(this, MainActivity::class.java)))
        finish()
    }

    companion object {
        private const val HOST = "host"

        fun restart(context: Context) {
            val exit = Messenger(Handler(Looper.getMainLooper()) {
                android.os.Process.killProcess(android.os.Process.myPid())
                true
            })
            val intent = Intent.makeRestartActivityTask(ComponentName(context, SourceRestartActivity::class.java))
            intent.putExtras(Bundle().apply { putBinder(HOST, exit.binder) })
            context.startActivity(intent)
        }
    }
}
