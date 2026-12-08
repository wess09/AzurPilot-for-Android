package com.azurpilot.ghio.core.log

import android.annotation.SuppressLint
import android.util.Log
import com.azurpilot.ghio.BuildConfig
import timber.log.Timber

/** Debug 下裁剪类名作短 tag 的 Timber 树。 / Timber debug logcat tree with compact class tags. */
class ShortTagDebugTree : Timber.DebugTree() {
    override fun createStackElementTag(element: StackTraceElement): String {
        val simple = element.className.substringAfterLast('.')
        val tag = when {
            simple.endsWith("Kt") -> simple.dropLast(2)
            simple.contains('$') -> simple.substringBefore('$')
            else -> simple
        }
        return tag.take(MAX_TAG_LENGTH)
    }

    private companion object {
        const val MAX_TAG_LENGTH = 23
    }
}

/** Release 下仅输出 WARN 及以上的 logcat 树。 / Release logcat tree filtering below WARN. */
class ReleaseTree : Timber.Tree() {
    override fun isLoggable(tag: String?, priority: Int): Boolean = priority >= Log.WARN

    @SuppressLint("LogNotTimber")
    override fun log(priority: Int, tag: String?, message: String, t: Throwable?) {
        when (priority) {
            Log.WARN -> Log.w(tag, message, t)
            Log.ERROR -> Log.e(tag, message, t)
            Log.ASSERT -> Log.wtf(tag, message, t)
        }
    }
}

/** 全量转交 [AppLogWriter] 的落盘树。 / Persistent Timber tree forwarding all entries to [AppLogWriter]. */
class FileLogTree(private val writer: AppLogWriter) : Timber.DebugTree() {
    override fun log(priority: Int, tag: String?, message: String, t: Throwable?) {
        writer.submit(priority, tag, message, t)
    }
}

/** 装配 logcat 与全量落盘 Timber 树。 / Installs logcat and disk-persisted Timber trees at startup. */
class LogTreeHolder(private val writer: AppLogWriter) {
    fun setup() {
        Timber.uprootAll()
        Timber.plant(
            if (BuildConfig.DEBUG) ShortTagDebugTree() else ReleaseTree(),
            FileLogTree(writer),
        )
    }
}
