package com.azurpilot.ghio.core.manage

import android.content.Context
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import java.io.File
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import kotlinx.serialization.json.*

/** 宿主只保存连接入口和本机偏好，不保存 AP 业务配置。 / Host storage contains connection entries and local preferences, never AP business settings. */
data class HostConfiguration(
    val theme: String = "system", val endpoint: String = "ws://127.0.0.1:25548/api/v1/ws",
    val targetName: String = "本机", val local: Boolean = true,
    internal val password: String? = null, val privilege: String = "SHIZUKU",
    val targets: List<SavedTarget> = emptyList(),
    val releaseSource: ReleaseSource = ReleaseSource.GITHUB,
    val mirrorId: String = ReleaseUrls.DIRECT,
    val customMirror: String = "",
    val mirrorChyanEnabled: Boolean = false,
    internal val mirrorChyanCdk: String = "",
    val autoUpdateEnabled: Boolean = true,
    val autoHotUpdateEnabled: Boolean = true,
    val updateNotifyEnabled: Boolean = true,
    /** 已通过通知栏提醒过的版本，避免同一版本反复打扰。 / Version already announced, so a release is notified once. */
    val notifiedUpdateVersion: String = "",
    val deviceMode: String = "VIRTUAL_DISPLAY",
    val vdWidth: Int = 1280,
    val vdHeight: Int = 720,
    val vdDpi: Int = 0,
    val vdFps: Float = 0f,
    internal val unlockPin: String = "",
    val lanAccessEnabled: Boolean = false,
    val keepAliveEnabled: Boolean = false,
    val appLockEnabled: Boolean = false,
    val ocrThreads: Int = 0,
    val ocrPrecision: String = "normal",
    val ocrPower: String = "normal",
    val ocrHardwareAccelerationRequested: Boolean = false,
    val localeTag: String = "system",
    val oobeCompleted: Boolean = false,
    val communityNoticeAccepted: Boolean = false,
    val floatingBallEnabled: Boolean = false,
    val borderOverlayEnabled: Boolean = false,
    val screenSaverAuto: Boolean = false,
    val screenSaverBrightness: Float = 0.08f,
    val useDynamicColor: Boolean = true,
    val customAccentArgb: Long = 0L,
    val pureBlack: Boolean = false,
    val liquidGlass: String = "ultra",
    val floatingBar: Boolean = true,
    val textScale: Float = 0f,
    val hiddenResources: List<String> = emptyList(),
) {
    override fun toString() = "HostConfiguration(theme=$theme, local=$local, mirror=$mirrorId, mode=$deviceMode)"
}

internal fun HostConfiguration.needsSourceRestart(next: HostConfiguration): Boolean =
    oobeCompleted && (mirrorChyanEnabled != next.mirrorChyanEnabled ||
        mirrorId != next.mirrorId ||
        (next.mirrorId == ReleaseUrls.CUSTOM && customMirror != next.customMirror) ||
        (next.mirrorChyanEnabled && mirrorChyanCdk.trim() != next.mirrorChyanCdk.trim()))

/** 已配对目标与本机切换独立保存，凭据不能出现在 GUI 快照。 / Saved targets survive local switching; credentials never appear in GUI snapshots. */
class SavedTarget(val id: String, val name: String, val entry: String, internal val password: String?) {
    override fun toString() = "SavedTarget(id=$id)"
}

/** 宿主配置原子写入免备份目录；凭据只以 Keystore 加密形式落盘。 / Host settings are atomically stored in no-backup storage, with credentials encrypted by Keystore. */
class HostPreferences(context: Context) {
    private val file = File(context.noBackupFilesDir, "host-configuration.enc")
    private val mutex = Mutex()
    private val _state = MutableStateFlow(HostConfiguration())
    val state = _state.asStateFlow()
    suspend fun load() = mutex.withLock { withContext(Dispatchers.IO) {
        if (!file.exists()) return@withContext
        val bytes = file.readBytes(); require(bytes.size in 14..1024 * 1024)
        val ivSize = bytes[0].toInt() and 255; require(ivSize in 12..16 && bytes.size > ivSize + 1)
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.DECRYPT_MODE, key(), GCMParameterSpec(128, bytes.copyOfRange(1, ivSize + 1)))
        val json = Json.parseToJsonElement(cipher.doFinal(bytes.copyOfRange(ivSize + 1, bytes.size)).toString(Charsets.UTF_8)).jsonObject
        val rawSource = json["releaseSource"]?.jsonPrimitive?.contentOrNull
        val releaseSource = ReleaseSource.GITHUB
        _state.value = HostConfiguration(
            theme = json["theme"]?.jsonPrimitive?.content ?: "system",
            endpoint = json.getValue("endpoint").jsonPrimitive.content,
            targetName = json["name"]?.jsonPrimitive?.content ?: "AzurPilot",
            local = json["local"]?.jsonPrimitive?.boolean ?: true,
            password = json["password"]?.jsonPrimitive?.contentOrNull,
            privilege = json["privilege"]?.jsonPrimitive?.content ?: "SHIZUKU",
            targets = (json["targets"] as? JsonArray)?.map { item -> item.jsonObject.let {
                SavedTarget(it.getValue("id").jsonPrimitive.content, it.getValue("name").jsonPrimitive.content,
                    it.getValue("entry").jsonPrimitive.content, it["password"]?.jsonPrimitive?.contentOrNull)
            } } ?: emptyList(),
            releaseSource = releaseSource,
            // 旧版本的 CNB 渠道迁移到 Cloudflare CDN。 / Legacy CNB channel migrates to Cloudflare CDN.
            mirrorId = (json["mirrorId"]?.jsonPrimitive?.contentOrNull
                ?: if (rawSource == "CNB") ReleaseUrls.CDN else ReleaseUrls.DIRECT)
                .let { if (it == "cnb") ReleaseUrls.CDN else it },
            customMirror = json["customMirror"]?.jsonPrimitive?.contentOrNull.orEmpty(),
            mirrorChyanEnabled = json["mirrorChyanEnabled"]?.jsonPrimitive?.booleanOrNull ?: false,
            mirrorChyanCdk = json["mirrorChyanCdk"]?.jsonPrimitive?.contentOrNull.orEmpty(),
            autoUpdateEnabled = json["autoUpdateEnabled"]?.jsonPrimitive?.booleanOrNull ?: true,
            autoHotUpdateEnabled = json["autoHotUpdateEnabled"]?.jsonPrimitive?.booleanOrNull ?: true,
            updateNotifyEnabled = json["updateNotifyEnabled"]?.jsonPrimitive?.booleanOrNull ?: true,
            notifiedUpdateVersion = json["notifiedUpdateVersion"]?.jsonPrimitive?.contentOrNull.orEmpty(),
            deviceMode = json["deviceMode"]?.jsonPrimitive?.contentOrNull ?: "VIRTUAL_DISPLAY",
            vdWidth = (json["vdWidth"]?.jsonPrimitive?.intOrNull ?: 1280).coerceAtLeast(320),
            vdHeight = (json["vdHeight"]?.jsonPrimitive?.intOrNull ?: 720).coerceAtLeast(320),
            vdDpi = json["vdDpi"]?.jsonPrimitive?.intOrNull?.takeIf { it == 0 || it in 72..960 } ?: 0,
            vdFps = json["vdFps"]?.jsonPrimitive?.floatOrNull?.takeIf { it.isFinite() && it >= 0f } ?: 0f,
            unlockPin = json["unlockPin"]?.jsonPrimitive?.contentOrNull.orEmpty(),
            lanAccessEnabled = json["lanAccessEnabled"]?.jsonPrimitive?.booleanOrNull ?: false,
            keepAliveEnabled = json["keepAliveEnabled"]?.jsonPrimitive?.booleanOrNull ?: false,
            appLockEnabled = json["appLockEnabled"]?.jsonPrimitive?.booleanOrNull ?: false,
            ocrThreads = (json["ocrThreads"]?.jsonPrimitive?.intOrNull ?: 0).coerceIn(0, 16),
            ocrPrecision = json["ocrPrecision"]?.jsonPrimitive?.contentOrNull?.takeIf { it in setOf("normal", "high", "low") } ?: "normal",
            ocrPower = json["ocrPower"]?.jsonPrimitive?.contentOrNull?.takeIf { it in setOf("normal", "high", "low") } ?: "normal",
            ocrHardwareAccelerationRequested = json["ocrHardwareAccelerationRequested"]?.jsonPrimitive?.booleanOrNull ?: false,
            localeTag = json["localeTag"]?.jsonPrimitive?.contentOrNull ?: "system",
            oobeCompleted = json["oobeCompleted"]?.jsonPrimitive?.booleanOrNull ?: false,
            communityNoticeAccepted = json["communityNoticeAccepted"]?.jsonPrimitive?.booleanOrNull ?: false,
            floatingBallEnabled = json["floatingBallEnabled"]?.jsonPrimitive?.booleanOrNull ?: false,
            borderOverlayEnabled = json["borderOverlayEnabled"]?.jsonPrimitive?.booleanOrNull ?: false,
            screenSaverAuto = json["screenSaverAuto"]?.jsonPrimitive?.booleanOrNull ?: false,
            screenSaverBrightness = (json["screenSaverBrightness"]?.jsonPrimitive?.floatOrNull ?: 0.08f).coerceIn(0.01f, 0.5f),
            useDynamicColor = json["useDynamicColor"]?.jsonPrimitive?.booleanOrNull ?: true,
            customAccentArgb = json["customAccentArgb"]?.jsonPrimitive?.longOrNull ?: 0L,
            pureBlack = json["pureBlack"]?.jsonPrimitive?.booleanOrNull ?: false,
            liquidGlass = json["liquidGlass"]?.jsonPrimitive?.contentOrNull?.takeIf { it in setOf("none", "standard", "ultra") } ?: "ultra",
            floatingBar = json["floatingBar"]?.jsonPrimitive?.booleanOrNull ?: true,
            textScale = (json["textScale"]?.jsonPrimitive?.floatOrNull ?: 0f).let { if (it > 0f) it.coerceIn(0.8f, 1.4f) else 0f },
            hiddenResources = (json["hiddenResources"] as? JsonArray)?.mapNotNull { it.jsonPrimitive.contentOrNull } ?: emptyList())
    } }
    suspend fun save(configuration: HostConfiguration) = update { configuration }

    /** 在锁内读取最新状态，避免异步保存覆盖刚修改的偏好。 */
    suspend fun update(transform: (HostConfiguration) -> HostConfiguration) = mutex.withLock { withContext(Dispatchers.IO) {
        val configuration = transform(_state.value)
        require(configuration.theme in setOf("system", "light", "dark"))
        val value = buildJsonObject {
            put("theme", configuration.theme); put("endpoint", configuration.endpoint)
            put("name", configuration.targetName); put("local", configuration.local)
            configuration.password?.let { put("password", it) }; put("privilege", configuration.privilege)
            put("releaseSource", configuration.releaseSource.name)
            put("mirrorId", configuration.mirrorId); put("customMirror", configuration.customMirror)
            put("mirrorChyanEnabled", configuration.mirrorChyanEnabled)
            if (configuration.mirrorChyanCdk.isNotEmpty()) put("mirrorChyanCdk", configuration.mirrorChyanCdk)
            put("autoUpdateEnabled", configuration.autoUpdateEnabled)
            put("autoHotUpdateEnabled", configuration.autoHotUpdateEnabled)
            put("updateNotifyEnabled", configuration.updateNotifyEnabled)
            put("notifiedUpdateVersion", configuration.notifiedUpdateVersion)
            put("deviceMode", configuration.deviceMode)
            put("vdWidth", configuration.vdWidth); put("vdHeight", configuration.vdHeight)
            put("vdDpi", configuration.vdDpi); put("vdFps", configuration.vdFps)
            if (configuration.unlockPin.isNotEmpty()) put("unlockPin", configuration.unlockPin)
            put("lanAccessEnabled", configuration.lanAccessEnabled)
            put("keepAliveEnabled", configuration.keepAliveEnabled)
            put("appLockEnabled", configuration.appLockEnabled)
            put("ocrThreads", configuration.ocrThreads.coerceIn(0, 16))
            put("ocrPrecision", configuration.ocrPrecision)
            put("ocrPower", configuration.ocrPower)
            put("ocrHardwareAccelerationRequested", configuration.ocrHardwareAccelerationRequested)
            put("localeTag", configuration.localeTag)
            put("oobeCompleted", configuration.oobeCompleted)
            put("communityNoticeAccepted", configuration.communityNoticeAccepted)
            put("floatingBallEnabled", configuration.floatingBallEnabled)
            put("borderOverlayEnabled", configuration.borderOverlayEnabled)
            put("screenSaverAuto", configuration.screenSaverAuto)
            put("screenSaverBrightness", configuration.screenSaverBrightness.coerceIn(0.01f, 0.5f))
            put("useDynamicColor", configuration.useDynamicColor)
            put("customAccentArgb", configuration.customAccentArgb)
            put("pureBlack", configuration.pureBlack)
            put("liquidGlass", configuration.liquidGlass)
            put("floatingBar", configuration.floatingBar)
            put("textScale", configuration.textScale)
            put("hiddenResources", buildJsonArray { configuration.hiddenResources.forEach { add(it) } })
            put("targets", buildJsonArray { configuration.targets.forEach { item -> add(buildJsonObject {
                put("id", item.id); put("name", item.name); put("entry", item.entry)
                item.password?.let { put("password", it) }
            }) } })
        }.toString().toByteArray()
        val cipher = Cipher.getInstance("AES/GCM/NoPadding"); cipher.init(Cipher.ENCRYPT_MODE, key())
        val temporary = File(file.parentFile, file.name + ".partial")
        try {
            temporary.outputStream().use { output -> output.write(cipher.iv.size); output.write(cipher.iv); output.write(cipher.doFinal(value)) }
            android.system.Os.rename(temporary.absolutePath, file.absolutePath)
            _state.value = configuration
        } finally { temporary.delete() }
    } }
    private fun key(): SecretKey {
        val store = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        (store.getKey("host.configuration.v1", null) as? SecretKey)?.let { return it }
        return KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore").apply {
            init(KeyGenParameterSpec.Builder("host.configuration.v1", KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM).setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE).build())
        }.generateKey()
    }
}
