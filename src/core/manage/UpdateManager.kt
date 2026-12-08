package com.azurpilot.ghio.core.manage

import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import com.azurpilot.ghio.BuildConfig
import java.io.File
import java.security.MessageDigest
import java.util.concurrent.TimeUnit
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.jsonObject
import okhttp3.OkHttpClient
import okhttp3.Request

/** 两个安装通道共用一个更新事务。 / Both installation channels share one update transaction. */
data class UpdateState(
    val busy: Boolean = false,
    val runtime: Artifact? = null,
    val app: Artifact? = null,
    val latestAppVersion: String? = null,
    val error: String? = null,
    val runtimeCheck: RuntimeUpdateCheck = RuntimeUpdateCheck(),
    val mirrorNotice: MirrorChyanNotice? = null,
    val needsInstallPermission: Boolean = false,
    /** 当前事务的真实阶段，供 UI 直接显示，不允许 UI 自行推断。 */
    val phase: String? = null,
) {
    companion object {
        const val PHASE_PREPARING = "preparing"
        const val PHASE_DOWNLOADING = "downloading"
        const val PHASE_UNPACKING = "unpacking"
        const val PHASE_INSTALLING = "installing"
    }
}

/**
 * Core 管理更新下载、校验、运行环境回滚及 APK 系统安装，不在 Linux 中运行更新服务。
 * Core owns download, validation, runtime rollback, and system APK installation without Linux update services.
 */
class UpdateManager(
    private val context: Context, private val runtime: RuntimeManager,
    private val downloader: ArtifactDownloader,
    private val preferences: HostPreferences,
    private val releases: ReleaseClient = ReleaseClient(),
    private val mirrorChyan: MirrorChyanClient = MirrorChyanClient(),
    private val indexClient: OkHttpClient = OkHttpClient.Builder()
        .connectTimeout(12, TimeUnit.SECONDS)
        .readTimeout(20, TimeUnit.SECONDS)
        .callTimeout(25, TimeUnit.SECONDS)
        .build(),
) {
    private val mutex = Mutex()
    private val _state = MutableStateFlow(UpdateState())
    val state = _state.asStateFlow()
    val downloadProgress = downloader.progress

    private fun preferredAbi(): String =
        Build.SUPPORTED_ABIS.firstOrNull { it == "arm64-v8a" || it == "x86_64" } ?: Build.SUPPORTED_ABIS.first()

    private suspend fun readCatalog(config: HostConfiguration, abi: String): ReleaseCatalog = withContext(Dispatchers.IO) {
        val url = ReleaseUrls.indexUrl(config.mirrorId, config.customMirror)
        indexClient.newCall(Request.Builder().url(url).build()).execute().use { response ->
            check(response.isSuccessful) { "发布清单读取失败：HTTP ${response.code}" }
            ReleaseCatalog.parse(Json.parseToJsonElement(response.body.string()).jsonObject, abi, config.releaseSource)
        }
    }

    private fun resolveChannelUrl(url: String, config: HostConfiguration): String {
        val source = ReleaseUrls.source(config.mirrorId, config.customMirror)
        return ReleaseUrls.selected(url, source)
    }

    private suspend fun downloadWithAcceleration(
        artifact: Artifact,
        resource: MirrorChyanResource,
        config: HostConfiguration,
    ): File {
        _state.value = _state.value.copy(phase = UpdateState.PHASE_DOWNLOADING)
        var notice: MirrorChyanNotice? = null
        if (config.mirrorChyanEnabled && config.mirrorChyanCdk.isNotBlank()) {
            val resolved = mirrorChyan.resolve(resource, config.mirrorChyanCdk, artifact.version, artifact.size, artifact.sha256)
            notice = resolved.notice
            _state.value = _state.value.copy(mirrorNotice = notice)
            if (resolved.url != null) {
                runCatching {
                    return downloader.download(resolved.url, artifact.sha256, artifact.size)
                }.onFailure {
                    _state.value = _state.value.copy(mirrorNotice = MirrorChyanNotice.FAILED)
                }
            }
        }
        return downloader.download(resolveChannelUrl(artifact.url, config), artifact.sha256, artifact.size)
    }

    suspend fun check() = mutex.withLock { transaction {
        val config = preferences.state.value
        val abi = preferredAbi()
        val catalog = readCatalog(config, abi)
        val installed = withContext(Dispatchers.IO) { runtime.installer.installedVersion() }
        val deployed = withContext(Dispatchers.IO) { runtime.installer.deployedMarker() }
        val checkSnapshot = RuntimeUpdateCheck(
            checking = false,
            checked = true,
            latestVersion = catalog.runtime.version,
            installedVersion = installed,
            deployedVersion = deployed,
        )
        val availableRuntime = catalog.runtime.takeIf { checkSnapshot.available || !runtime.installer.installed }
        val availableApp = catalog.app.takeIf { catalog.versionCode > BuildConfig.VERSION_CODE }
        _state.value = _state.value.copy(
            runtime = availableRuntime,
            app = availableApp,
            latestAppVersion = catalog.app.version,
            runtimeCheck = checkSnapshot,
            needsInstallPermission = !canInstallPackages(),
        )
    } }

    /** 轻量 APK 没有内置镜像或架构不匹配时，下载本架构正式 Runtime 后安装。 */
    suspend fun installRuntime() = mutex.withLock { transaction {
        HostService.start(context)
        try {
            val config = preferences.state.value
            val abi = preferredAbi()
            val catalog = readCatalog(config, abi)
            val artifact = catalog.runtime
            val archive = downloadWithAcceleration(artifact, MirrorChyanResource.runtime(abi), config)
            _state.value = _state.value.copy(phase = UpdateState.PHASE_UNPACKING)
            try { runtime.installDownloaded(artifact, archive) } finally { archive.delete() }
        } finally { HostService.stop(context) }
    } }

    suspend fun updateRuntime(serviceEnvironment: Map<String, String>) = mutex.withLock { transaction {
        val artifact = requireNotNull(state.value.runtime) { "没有可用的运行环境更新" }
        val config = preferences.state.value
        val abi = preferredAbi()
        val archive = downloadWithAcceleration(artifact, MirrorChyanResource.runtime(abi), config)
        _state.value = _state.value.copy(phase = UpdateState.PHASE_UNPACKING)
        try { runtime.update(artifact.version, archive, serviceEnvironment); _state.value = state.value.copy(runtime = null) }
        finally { archive.delete() }
    } }

    fun canInstallPackages(): Boolean =
        Build.VERSION.SDK_INT < Build.VERSION_CODES.O || context.packageManager.canRequestPackageInstalls()

    fun openInstallPermissionSettings() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            context.startActivity(
                Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:${context.packageName}"))
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
            )
        }
    }

    suspend fun updateApp() = mutex.withLock { transaction {
        if (!canInstallPackages()) {
            _state.value = state.value.copy(needsInstallPermission = true)
            openInstallPermissionSettings()
            error("请先授予「安装未知应用」权限后重试")
        }
        val artifact = requireNotNull(state.value.app) { "没有可用的应用更新" }
        val config = preferences.state.value
        val abi = Build.SUPPORTED_ABIS.firstOrNull()
        val archive = downloadWithAcceleration(artifact, MirrorChyanResource.updateApk(abi), config)
        _state.value = _state.value.copy(phase = UpdateState.PHASE_INSTALLING)
        withContext(Dispatchers.IO) {
            val packageInfo = requireNotNull(context.packageManager.getPackageArchiveInfo(archive.absolutePath, PackageManager.GET_SIGNING_CERTIFICATES)) { "更新文件不是有效 APK" }
            require(packageInfo.packageName == context.packageName) { "更新包名不一致" }
            require(packageInfo.longVersionCode > BuildConfig.VERSION_CODE) { "更新版本没有提高" }
            val installed = context.packageManager.getPackageInfo(context.packageName, PackageManager.GET_SIGNING_CERTIFICATES)
            fun certificates(info: android.content.pm.PackageInfo) = info.signingInfo?.apkContentsSigners.orEmpty()
                .map { MessageDigest.getInstance("SHA-256").digest(it.toByteArray()).toList() }.toSet()
            require(certificates(installed).isNotEmpty() && certificates(installed) == certificates(packageInfo)) { "更新签名不一致" }
        }
        val uri = FileProvider.getUriForFile(context, context.packageName + ".updates", archive)
        withContext(Dispatchers.Main) {
            context.startActivity(Intent(Intent.ACTION_VIEW).setDataAndType(uri, "application/vnd.android.package-archive")
                .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK))
        }
    } }

    private suspend fun transaction(block: suspend () -> Unit) {
        _state.value = state.value.copy(busy = true, error = null, phase = UpdateState.PHASE_PREPARING)
        try { block() }
        catch (failure: Exception) { _state.value = state.value.copy(error = failure.message ?: "更新失败"); throw failure }
        finally { _state.value = _state.value.copy(busy = false, phase = null) }
    }
}
