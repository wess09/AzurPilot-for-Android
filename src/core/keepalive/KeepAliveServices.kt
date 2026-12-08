package com.azurpilot.ghio.core.keepalive

import android.app.Service
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.ServiceConnection
import android.os.IBinder
import timber.log.Timber

/**
 * 主进程与 `:daemon` 进程共享的双向互拉看门狗连接辅助器。
 *
 * Shared mutual-restart binder watchdog connector used by both [KeepAliveLocalService] and
 * [KeepAliveDaemonService].
 */
internal class MutualServiceLink(
    private val context: Context,
    private val tag: String,
    private val peerClass: Class<out Service>,
    private val resurrect: (Context) -> Unit,
) {
    private var peer: IKeepAliveDaemon? = null
    @Volatile private var bound = false

    private val deathRecipient = IBinder.DeathRecipient {
        Timber.w("%s: peer process died, resurrecting", tag)
        peer = null
        release()
        resurrect(context)
        bind()
    }

    private val connection = object : ServiceConnection {
        override fun onServiceConnected(name: ComponentName?, service: IBinder?) {
            runCatching {
                service?.linkToDeath(deathRecipient, 0)
                peer = IKeepAliveDaemon.Stub.asInterface(service)
            }.onFailure { Timber.w(it, "%s: linkToDeath failed", tag) }
        }

        override fun onServiceDisconnected(name: ComponentName?) {
            Timber.w("%s: peer disconnected unexpectedly", tag)
            peer = null
            release()
            resurrect(context)
            bind()
        }
    }

    fun bind() {
        if (bound) return
        runCatching {
            bound = context.bindService(Intent(context, peerClass), connection, Context.BIND_AUTO_CREATE)
        }.onFailure {
            bound = false
            Timber.w(it, "%s: bindService failed", tag)
        }
    }

    fun release() {
        if (!bound) return
        bound = false
        runCatching { context.unbindService(connection) }
    }
}

/** 粘性守护服务：START_STICKY 被杀后系统自动重建宿主进程。 / START_STICKY background recovery service. */
class KeepAliveStickyService : Service() {
    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        KeepAliveManager.getInstance()?.onKeepAlivePing()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int = START_STICKY

    companion object {
        fun start(context: Context) {
            runCatching { context.startService(Intent(context, KeepAliveStickyService::class.java)) }
                .onFailure { Timber.w(it, "KeepAliveStickyService start failed") }
        }

        fun stop(context: Context) {
            runCatching { context.stopService(Intent(context, KeepAliveStickyService::class.java)) }
        }
    }
}

/** 双进程互拉：主进程侧服务，绑定并拉起 `:daemon`。 / Main-process side of the dual-process watchdog. */
class KeepAliveLocalService : Service() {
    private val binder = object : IKeepAliveDaemon.Stub() {
        override fun ping() { Timber.d("KeepAliveLocalService: ping") }
    }
    private lateinit var link: MutualServiceLink

    override fun onBind(intent: Intent?): IBinder = binder

    override fun onCreate() {
        super.onCreate()
        link = MutualServiceLink(this, "KeepAliveLocalService", KeepAliveDaemonService::class.java) {
            KeepAliveDaemonService.start(it)
        }
        link.bind()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        link.bind()
        return START_STICKY
    }

    override fun onDestroy() {
        if (::link.isInitialized) link.release()
        super.onDestroy()
    }

    companion object {
        fun start(context: Context) {
            runCatching { context.startService(Intent(context, KeepAliveLocalService::class.java)) }
                .onFailure { Timber.w(it, "KeepAliveLocalService start failed") }
        }

        fun stop(context: Context) {
            runCatching { context.stopService(Intent(context, KeepAliveLocalService::class.java)) }
        }
    }
}

/** 双进程互拉：运行于 `:daemon` 的独立子进程服务，绑定并拉起主进程。 / Independent `:daemon` watchdog service. */
class KeepAliveDaemonService : Service() {
    private val binder = object : IKeepAliveDaemon.Stub() {
        override fun ping() { Timber.d("KeepAliveDaemonService: ping") }
    }
    private lateinit var link: MutualServiceLink

    override fun onBind(intent: Intent?): IBinder = binder

    override fun onCreate() {
        super.onCreate()
        link = MutualServiceLink(this, "KeepAliveDaemonService", KeepAliveLocalService::class.java) {
            KeepAliveStickyService.start(it)
        }
        link.bind()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        link.bind()
        return START_STICKY
    }

    override fun onDestroy() {
        if (::link.isInitialized) link.release()
        super.onDestroy()
    }

    companion object {
        fun start(context: Context) {
            runCatching { context.startService(Intent(context, KeepAliveDaemonService::class.java)) }
                .onFailure { Timber.w(it, "KeepAliveDaemonService start failed") }
        }

        fun stop(context: Context) {
            runCatching { context.stopService(Intent(context, KeepAliveDaemonService::class.java)) }
        }
    }
}
