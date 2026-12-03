package com.azurpilot.ghio.constant

import android.os.Environment
import com.azurpilot.ghio.BuildConfig
import java.io.File
import java.nio.file.Files
import java.nio.file.NoSuchFileException
import java.nio.file.attribute.BasicFileAttributes

/**
 * 用单个无密钥哨兵阻止交接中或异常重启后的 AP 自动化；不是任务队列。
 * App 与特权进程共用已用于诊断文件的外部私有目录。不得自动删除孤立哨兵。
 *
 * Uses one secret-free sentinel to block AP during handoff and after an abnormal restart.
 * Both processes use the external app directory already used for privileged diagnostics.
 * This is not a task queue; an orphaned sentinel must never be cleared automatically.
 */
object PhoneMaaGuard {
    /** 返回不含 nonce 的交接哨兵路径。 / Returns the secret-free handoff sentinel path. */
    val marker: File
        get() = File(
            Environment.getExternalStorageDirectory(),
            "Android/data/${BuildConfig.APPLICATION_ID}/files/phone_maa.pending",
        )

    /** 读取失败也禁止自动化。 / Blocks automation on a guard-read failure as well. */
    fun isBlocked(): Boolean = try {
        Files.readAttributes(marker.toPath(), BasicFileAttributes::class.java)
        true
    } catch (_: NoSuchFileException) {
        false
    } catch (_: Exception) {
        true
    }
}
