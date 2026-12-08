package com.azurpilot.ghio.core.keepalive

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.HandlerThread
import android.os.IBinder
import android.os.Parcel
import timber.log.Timber

/**
 * ITGSA 厂商内存预警协议适配器，响应系统 TRIM / KILL 广播并回传状态应答。
 *
 * ITGSA vendor memory-pressure adapter handling TRIM / KILL broadcasts within the 3-second SLA.
 */
class FairMemoryAdaptation(private val context: Context) {
    private val handlerThread = HandlerThread(THREAD_NAME).apply { start() }
    private val handler = Handler(handlerThread.looper)
    @Volatile private var registered = false

    private val deathRecipient = IBinder.DeathRecipient {
        Timber.d("FairMemory: system callback binder died")
    }

    private val receiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent?) {
            if (intent != null) handle(intent)
        }
    }

    fun start() {
        if (registered) return
        val filter = IntentFilter().apply {
            addAction(ACTION_TRIM)
            addAction(ACTION_KILL)
        }
        runCatching {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                context.registerReceiver(receiver, filter, null, handler, Context.RECEIVER_EXPORTED)
            } else {
                @Suppress("UnspecifiedRegisterReceiverFlag")
                context.registerReceiver(receiver, filter, null, handler)
            }
            registered = true
            Timber.i("FairMemory adaptation registered")
        }.onFailure { Timber.w(it, "FairMemory register failed") }
    }

    fun stop() {
        if (!registered) return
        runCatching { context.unregisterReceiver(receiver) }
        registered = false
        handlerThread.quitSafely()
    }

    private fun handle(intent: Intent) {
        val common = intent.getBundleExtra(BUNDLE_COMMON) ?: return
        val extra = intent.getBundleExtra(BUNDLE_EXTRA) ?: Bundle.EMPTY
        val notifyType = common.getInt(KEY_NOTIFY_TYPE)
        val notifyId = common.getInt(KEY_NOTIFY_ID)
        val action = common.getString(KEY_ACTION) ?: intent.action.orEmpty()
        @Suppress("DEPRECATION")
        val callback: IBinder? = common.getBinder(KEY_CALLBACK)
        Timber.i("FairMemory action=%s type=%d id=%d %s", action, notifyType, notifyId, describe(notifyType, extra))
        if (callback == null) return
        runCatching { callback.linkToDeath(deathRecipient, 0) }
        val result = runCatching {
            if (action == ACTION_KILL) Timber.w("FairMemory KILL received")
            else Runtime.getRuntime().gc()
            RESULT_HANDLED
        }.getOrElse {
            Timber.w(it, "FairMemory handling failed")
            RESULT_UNHANDLED
        }
        reply(callback, notifyType, notifyId, result)
    }

    private fun describe(notifyType: Int, extra: Bundle): String = when (notifyType) {
        NOTIFY_TYPE_PSS -> "pss=${extra.getInt(KEY_PSS)}KB limit=${extra.getInt(KEY_PSS_LIMIT)}KB"
        NOTIFY_TYPE_HEAP -> {
            val alloc = if (extra.containsKey(KEY_HEAP_ALLOC)) extra.getInt(KEY_HEAP_ALLOC) else extra.getInt(KEY_HEAP_SIZE)
            "heapAlloc=${alloc}KB cap=${extra.getInt(KEY_HEAP_CAPACITY)}KB"
        }
        else -> "notifyType=$notifyType"
    }

    private fun reply(callback: IBinder, notifyType: Int, notifyId: Int, result: Int) {
        val data = Parcel.obtain()
        val replyParcel = Parcel.obtain()
        try {
            data.writeInt(notifyType)
            data.writeInt(notifyId)
            data.writeInt(result)
            data.writeBundle(Bundle().apply { putString(KEY_REPLY, REPLY_MESSAGE) })
            callback.transact(TRANSACTION_EXCEPTION_REPLY, data, replyParcel, IBinder.FLAG_ONEWAY)
            replyParcel.readException()
        } catch (e: Exception) {
            Timber.w(e, "FairMemory reply failed")
        } finally {
            data.recycle()
            replyParcel.recycle()
        }
    }

    private companion object {
        const val THREAD_NAME = "fair-memory"
        const val ACTION_TRIM = "itgsa.intent.action.TRIM"
        const val ACTION_KILL = "itgsa.intent.action.KILL"
        const val BUNDLE_COMMON = "common"
        const val BUNDLE_EXTRA = "extra"
        const val KEY_NOTIFY_TYPE = "notifyType"
        const val KEY_NOTIFY_ID = "notifyId"
        const val KEY_ACTION = "action"
        const val KEY_CALLBACK = "callback"
        const val KEY_PSS = "pss"
        const val KEY_PSS_LIMIT = "pssLimit"
        const val KEY_HEAP_ALLOC = "heapAlloc"
        const val KEY_HEAP_SIZE = "heapSize"
        const val KEY_HEAP_CAPACITY = "heapCapacity"
        const val NOTIFY_TYPE_PSS = 1000
        const val NOTIFY_TYPE_HEAP = 2000
        const val RESULT_HANDLED = 0
        const val RESULT_UNHANDLED = 1
        const val KEY_REPLY = "reply"
        const val REPLY_MESSAGE = "The broadcast is received and handled"
        const val TRANSACTION_EXCEPTION_REPLY = IBinder.FIRST_CALL_TRANSACTION
    }
}
