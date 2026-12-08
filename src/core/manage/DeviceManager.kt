package com.azurpilot.ghio.core.manage

import com.azurpilot.ghio.coredevice.DeviceController
import com.azurpilot.ghio.coredevice.privileged.EmbeddedAdbManager
import com.azurpilot.ghio.coredevice.privileged.RemoteAccessCoordinator
import com.azurpilot.ghio.domain.RemoteBackend
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

/** 设备授权和内置 ADB 的宿主策略；设备层只保留实际控制能力。 / Host policy for grants and embedded ADB, separate from device controls. */
class DeviceManager(private val device: DeviceController) {
    suspend fun authorize(backend: RemoteBackend) {
        device.selectBackend(backend)
        check(withContext(Dispatchers.Main) { RemoteAccessCoordinator.request(backend) }) {
            if (backend == RemoteBackend.SHIZUKU) {
                "未能连接内置 ADB，请在系统设置开启无线调试并完成配对，或改用 Root"
            } else {
                "Root 尚未授权，请允许 root 请求后重试"
            }
        }
    }
    suspend fun activateAdb(port: Int? = null) {
        check(EmbeddedAdbManager.activate(manualPort = port)) { "ADB 连接失败，请开启系统无线调试并配对" }
        authorize(RemoteBackend.SHIZUKU)
    }
    suspend fun pairAdb(port: Int, code: String) {
        require(port in 1..65535 && code.matches(Regex("[0-9]{6}")))
        check(EmbeddedAdbManager.pair(port, code)) { "系统 ADB 配对失败" }
        authorize(RemoteBackend.SHIZUKU)
    }
    fun startAdbPairingNotification() = device.startAdbPairingNotification()
}
