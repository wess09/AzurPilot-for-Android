package com.azurpilot.ghio.core.manage

import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import java.io.File
import java.security.MessageDigest
import java.util.concurrent.TimeUnit
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.serialization.json.*
import okhttp3.OkHttpClient
import okhttp3.Request

/** 更新流水线的可见状态；阶段由流水线自己汇报，界面不自行推断。 */
data class UpdateState(
    val busy: Boolean = false,
    val runtime: Artifact? = null,
    val app: Artifact? = null,
    val latestAppVersion: String? = null,
    val error: String? = null,
    val runtimeCheck: RuntimeUpdateCheck = RuntimeUpdateCheck(),
    val needsInstallPermission: Boolean = false,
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
 * 唯一更新流水线：查 → 比 → 下 → 换 → 试。
 *
 * 本类不持锁；调用方必须在核心协调器的操作锁内调用，全系统只有这一把更新锁。
 * Mirror 酱只充当加速直链，拿不到链接就静默回落清单直链，不参与版本判断。
 */
class UpdateManager(
    private val context: Context,
    private val runtime: RuntimeManager,
    private val downloader: ArtifactDownloader,
    private val preferences: HostPreferences,
    private val notifier: UpdateNotifier = UpdateNotifier(context),
    private val mirrorChyan: MirrorChyanClient = MirrorChyanClient(),
    private val indexClient: OkHttpClient = OkHttpClient.Builder()
        .connectTimeout(12, TimeUnit.SECONDS)
        .readTimeout(20, TimeUnit.SECONDS)
        .callTimeout(25, TimeUnit.SECONDS)
        .build(),
) {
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

    private fun resolveChannelUrl(url: String, config: HostConfiguration): String =
        ReleaseUrls.selected(url, ReleaseUrls.source(config.mirrorId, config.customMirror))

    /** 单一下载路径：镜像酱能给直链就用（多线程分段），否则回落清单直链（单流）；校验交给下载器。 */
    private suspend fun downloadArtifact(artifact: Artifact, resource: MirrorChyanResource, config: HostConfiguration): File {
        _state.value = _state.value.copy(phase = UpdateState.PHASE_DOWNLOADING)
        var url = resolveChannelUrl(artifact.url, config)
        var accelerated = false
        val cdk = config.mirrorChyanCdk.trim()
        if (config.mirrorChyanEnabled && cdk.isNotEmpty()) {
            mirrorChyan.resolveUrl(resource, cdk, artifact.version, artifact.size, artifact.sha256)?.let {
                url = it
                accelerated = true
            }
        }
        // Mirror 酱 CDN 按连接限速，多线程分段才有意义；CNB/GitHub 维持单流。
        // The MirrorChyan CDN throttles per connection, so only its direct links go
        // multi-connection; CNB and GitHub stay single-stream.
        return downloader.download(url, artifact.sha256, artifact.size, accelerated)
    }

    /** 查一次清单并落判断结果；不装任何东西。 */
    private suspend fun checkInner() {
        val config = preferences.state.value
        val abi = preferredAbi()
        val catalog = readCatalog(config, abi)
        val installedRuntime = withContext(Dispatchers.IO) { runtime.installer.installedVersion() }
        val installedAppCode = withContext(Dispatchers.IO) {
            context.packageManager.getPackageInfo(context.packageName, 0).longVersionCode
        }
        _state.value = _state.value.copy(
            runtime = catalog.runtime.takeIf {
                !runtime.installer.installed || runtimeUpdateNeeded(installedRuntime, catalog.runtime.version)
            },
            app = catalog.app.takeIf { catalog.versionCode > installedAppCode },
            latestAppVersion = catalog.app.version,
            runtimeCheck = RuntimeUpdateCheck(
                checked = true,
                latestVersion = catalog.runtime.version,
                installedVersion = installedRuntime,
            ),
            needsInstallPermission = !canInstallPackages(),
        )
        val availableApp = _state.value.app
        if (availableApp != null) announce(availableApp.version) else notifier.cancel()
    }

    suspend fun check() = transaction { checkInner() }

    /** 有新版本就发一条通知；同一版本只发一次。 */
    private suspend fun announce(version: String) {
        val config = preferences.state.value
        if (!config.updateNotifyEnabled) return
        if (version == config.notifiedUpdateVersion) return
        if (notifier.announce(version)) preferences.save(config.copy(notifiedUpdateVersion = version))
    }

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

    /** 整包更新；首次安装走同一条路径（探活失败回滚，无旧版本时保留新装）。 */
    suspend fun updateRuntime(serviceEnvironment: Map<String, String>, allowCheck: Boolean = false) = transaction {
        var artifact = state.value.runtime
        if (artifact == null && allowCheck) { checkInner(); artifact = state.value.runtime }
        val target = requireNotNull(artifact) { "没有可用的运行环境更新" }
        val config = preferences.state.value
        val archive = downloadArtifact(target, MirrorChyanResource.runtime(preferredAbi()), config)
        _state.value = _state.value.copy(phase = UpdateState.PHASE_UNPACKING)
        try {
            runtime.update(target.version, archive, serviceEnvironment)
            _state.value = state.value.copy(runtime = null)
        } finally { archive.delete() }
    }

    /** 下载安装包，四重校验后交给系统安装器。 */
    suspend fun updateApp() = transaction {
        if (!canInstallPackages()) {
            _state.value = state.value.copy(needsInstallPermission = true)
            openInstallPermissionSettings()
            error("请先授予「安装未知应用」权限后重试")
        }
        val artifact = requireNotNull(state.value.app) { "没有可用的应用更新" }
        notifier.cancel()
        val config = preferences.state.value
        val archive = downloadArtifact(artifact, MirrorChyanResource.updateApk(Build.SUPPORTED_ABIS.firstOrNull()), config)
        _state.value = _state.value.copy(phase = UpdateState.PHASE_INSTALLING)
        withContext(Dispatchers.IO) {
            val packageInfo = requireNotNull(
                context.packageManager.getPackageArchiveInfo(archive.absolutePath, PackageManager.GET_SIGNING_CERTIFICATES),
            ) { "更新文件不是有效 APK" }
            require(packageInfo.packageName == context.packageName) { "更新包名不一致" }
            val installed = context.packageManager.getPackageInfo(context.packageName, PackageManager.GET_SIGNING_CERTIFICATES)
            require(packageInfo.longVersionCode > installed.longVersionCode) { "更新版本没有提高" }
            fun certificates(info: android.content.pm.PackageInfo) = info.signingInfo?.apkContentsSigners.orEmpty()
                .map { MessageDigest.getInstance("SHA-256").digest(it.toByteArray()).toList() }.toSet()
            require(certificates(installed).isNotEmpty() && certificates(installed) == certificates(packageInfo)) { "更新签名不一致" }
        }
        val uri = FileProvider.getUriForFile(context, context.packageName + ".updates", archive)
        withContext(Dispatchers.Main) {
            context.startActivity(Intent(Intent.ACTION_VIEW).setDataAndType(uri, "application/vnd.android.package-archive")
                .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK))
        }
    }

    /** 流水线外壳：进入置忙，出错记原因，收尾必清忙。 */
    private suspend fun transaction(block: suspend () -> Unit) {
        _state.value = state.value.copy(busy = true, error = null, phase = UpdateState.PHASE_PREPARING)
        try { block() }
        catch (failure: Exception) { _state.value = state.value.copy(error = failure.message ?: "更新失败"); throw failure }
        finally { _state.value = _state.value.copy(busy = false, phase = null) }
    }
}
