package com.azurpilot.ghio.constant

import android.content.Context
import com.azurpilot.ghio.BuildConfig
import java.io.File

/** 与现有 Binder/JNI 保持一致的设备 ABI 常量。 / Device ABI constants shared with Binder/JNI. */
object DefaultDisplayConfig {
    const val VD_NAME = "AzurPilotVirtualDisplay"
    const val DISPLAY_NONE = -1
    const val WIDTH = 1280
    const val HEIGHT = 720
    const val DPI = 160
}
/** Binder 模式编号。 / Binder display-mode identifier. */
object DisplayMode { const val BACKGROUND = 2 }
/** Android API 级别，不承载设备策略。 / Android API levels without device policy. */
object AndroidVersions {
    const val API_23_ANDROID_6_0 = 23
    const val API_26_ANDROID_8_0 = 26
    const val API_29_ANDROID_10 = 29
    const val API_31_ANDROID_12 = 31
    const val API_33_ANDROID_13 = 33
    const val API_34_ANDROID_14 = 34
    const val API_35_ANDROID_15 = 35
}
/** 保留现有 IPC 返回码。 / Preserves existing IPC result codes. */
object WakeUnlockResult {
    const val OK = 0; const val WAKE_FAILED = 1; const val CREDENTIAL_REQUIRED = 2
    const val CREDENTIAL_REJECTED = 3; const val NO_KEYGUARD = 4; const val UNSUPPORTED = 5; const val LOCK_FAILED = 6
}
/** 保留现有 IPC 权限位。 / Preserves existing IPC permission bits. */
object PrivilegedGrant {
    const val NOTIFICATION = 1; const val BATTERY = 2; const val BACKGROUND = 4
    const val OVERLAY = 8; const val ACCESSIBILITY = 16; const val STORAGE = 32
    const val ALL = 63
}
/** 仅供底层进程协调的固定文件名。 / Fixed filenames for low-level process coordination. */
object ShellDirs {
    val SCREEN_FLAG = File("/data/local/tmp/azurpilot_screen_flag_${BuildConfig.APPLICATION_ID}")
    val POWER_OFF_FLAG = File("/data/local/tmp/azurpilot_power_off_flag_${BuildConfig.APPLICATION_ID}")
}
/** 日志目录属于应用私有空间。 / Logs belong to app-private storage. */
object AppPaths {
    lateinit var DEBUG_DIR: File
        private set
    fun init(context: Context) { DEBUG_DIR = File(context.filesDir, "debug").apply { mkdirs() } }
}
/** 特权进程诊断目录标识。 / Privileged-process diagnostics directory identifier. */
object AppFiles { const val DEBUG_DIR = "debug" }
