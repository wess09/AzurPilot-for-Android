package com.azurpilot.ghio.core.manage

import android.content.Context
import android.os.Build
import com.azurpilot.ghio.core.runtime.ContainerDns
import com.azurpilot.ghio.core.runtime.LaunchSpec
import com.azurpilot.ghio.core.runtime.RuntimePort
import com.azurpilot.ghio.core.runtime.RuntimeState
import java.io.File
import java.io.IOException
import java.net.HttpURLConnection
import java.net.URI
import java.net.URL
import java.time.ZoneId
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import kotlinx.serialization.json.*
import timber.log.Timber

/**
 * 负责安装与运行之间的事务协调；所有 AP 数据目录独立于可切换的系统镜像。
 * Coordinates installation and execution, keeping AP data independent of replaceable system images.
 */
class RuntimeManager(
    private val context: Context,
    val installer: RuntimeInstaller,
    private val runtime: RuntimePort,
    private val preferences: HostPreferences,
    private val containerDns: ContainerDns = ContainerDns(),
) {
    private val transaction = Mutex()
    private val data = File(context.filesDir, "azurpilot")
    val localEndpoint = "ws://127.0.0.1:25548/api/v1/ws"
    val bundledManifest: JsonObject?
        get() = runCatching {
            context.assets.open("rootfs/BUILD_MANIFEST").bufferedReader().use {
                Json.parseToJsonElement(it.readText()).jsonObject
            }
        }.getOrNull()
    val bundledAbi: String?
        get() = bundledManifest?.get("rootfs_arch")?.jsonPrimitive?.contentOrNull
    val bundledAvailable: Boolean get() = context.assets.list("rootfs").orEmpty().contains("rootfs.tar.xz")
    val bundledMatchesDeviceAbi: Boolean
        get() = bundledAbi != null && Build.SUPPORTED_ABIS.firstOrNull() == bundledAbi

    /** 下载、校验后才进入安装事务；下载策略由更新管理负责。 / Starts installation only after download verification; update management owns download policy. */
    suspend fun installDownloaded(artifact: Artifact, archive: File) = transaction.withLock { withContext(Dispatchers.IO) {
        runtime.stop()
        installer.install(artifact.version, totalBytes = archive.length()) { archive.inputStream() }
    } }

    /** 只安装与设备 ABI 一致的签名包资产。 / Installs signed APK assets matching the device ABI. */
    suspend fun installBundled() = transaction.withLock { withContext(Dispatchers.IO) {
        val manifest = context.assets.open("rootfs/BUILD_MANIFEST").bufferedReader().use {
            Json.parseToJsonElement(it.readText()).jsonObject
        }
        val abi = manifest.getValue("rootfs_arch").jsonPrimitive.content
        check(Build.SUPPORTED_ABIS.firstOrNull() == abi) { "内置 Runtime 与设备架构不一致" }
        // 版本串以 CI 构建时注入的 avp2 串为准；本地构建缺省时退回 BUILD_MANIFEST，
        // 旧格式标记会由下一次检查触发一次迁移更新。
        // The avp2 string injected at CI build time wins; local builds fall back to
        // BUILD_MANIFEST, whose legacy format triggers one migration update on next check.
        val version = com.azurpilot.ghio.BuildConfig.AZURPILOT_RUNTIME_VERSION.ifBlank {
            manifest.getValue("rootfs_version").jsonPrimitive.content
        }
        HostService.start(context)
        try {
            runtime.stop()
            val archiveLength = runCatching { context.assets.openFd("rootfs/rootfs.tar.xz").use { it.length } }.getOrNull()
            installer.install(
                version,
                totalBytes = archiveLength,
            ) { context.assets.open("rootfs/rootfs.tar.xz") }
        } finally { HostService.stop(context) }
    } }

    /** ML 的启动与凭据由 Core 显式传入，不由 Runtime 发现或拉起。 / Core explicitly supplies ML lifecycle and credentials. */
    suspend fun start(serviceEnvironment: Map<String, String>) = transaction.withLock {
        check(installer.installed) { "请先安装运行环境" }
        // x86 设备上运行 ARM 包（翻译层）时，PRoot 的 ptrace 无法驱动原生进程，
        // tracee 会永久停在 ptrace stop，界面只会一直停在「正在启动」。
        // 必须在拉起 HostService 之前失败：服务刚启动就停会触发
        // ForegroundServiceDidNotStartInTime 崩掉应用。
        // An ARM build running on an x86 host through a translation layer leaves the
        // PRoot tracee parked in a ptrace stop, so startup hangs on "starting" forever.
        // Fail before HostService starts: starting then immediately stopping it raises
        // ForegroundServiceDidNotStartInTime and kills the app.
        require(!armAbiOnX86()) { "当前为 x86_64 设备，但安装的是 ARM 版应用；请安装 x86_64 安装包" }
        prepareGuestEnvironment()
        HostService.start(context)
        try { runtime.start(spec(serviceEnvironment)) }
        catch (failure: Exception) { HostService.stop(context); throw failure }
    }
    suspend fun stop() = transaction.withLock {
        suspendGuestInstances()
        try { runtime.stop() } finally { HostService.stop(context) }
    }

    /** 使用已校验的归档更新；探活失败才回滚镜像，AP 数据始终不参与覆盖。 / Updates verified archives, rolling back failed health checks without overwriting AP data. */
    suspend fun update(version: String, archive: File, serviceEnvironment: Map<String, String>) = transaction.withLock {
        val wasRunning = runtime.state.value == RuntimeState.Ready
        HostService.start(context)
        suspendGuestInstances()
        runtime.stop()
        try { installer.install(version) { archive.inputStream() } }
        catch (failure: Exception) {
            if (wasRunning) {
                prepareGuestEnvironment()
                runtime.start(spec(serviceEnvironment))
            } else HostService.stop(context)
            throw failure
        }
        try {
            prepareGuestEnvironment()
            runtime.start(spec(serviceEnvironment))
        }
        catch (failure: Exception) {
            runtime.stop()
            installer.rollback()
            if (wasRunning) {
                prepareGuestEnvironment()
                runtime.start(spec(serviceEnvironment))
            } else HostService.stop(context)
            throw failure
        }
        if (!wasRunning) { runtime.stop(); HostService.stop(context) }
    }

    /** 查询运行中 AP 的本地源码热更状态。 / Queries hot-update status from runtime `/android/update/status`. */
    suspend fun hotUpdateStatus(): JsonObject = withContext(Dispatchers.IO) {
        callAndroidThinApi("GET", "/android/update/status", readTimeoutMs = 35_000)
    }

    /** 触发运行中 AP 的事务式本地热更。 / Triggers transactional hot update via `/android/update/apply`. */
    suspend fun applyHotUpdate(): JsonObject = withContext(Dispatchers.IO) {
        callAndroidThinApi("POST", "/android/update/apply", readTimeoutMs = 35_000)
    }

    /** 运行状态未知时跳过自动热更。 / Skips automatic hot updates when task activity is unknown. */
    suspend fun tasksIdle(): Boolean = withContext(Dispatchers.IO) {
        val status = callAndroidThinApi("GET", "/android/status")
        status["runner_alive"] == JsonPrimitive(false) && status["tool_alive"] == JsonPrimitive(false)
    }

    private suspend fun suspendGuestInstances() = withContext(Dispatchers.IO) {
        if (runtime.state.value != RuntimeState.Ready) return@withContext
        runCatching {
            callAndroidThinApi("POST", "/android/update/suspend", readTimeoutMs = 15_000)
        }.onFailure { Timber.w(it, "suspend guest instances before stop failed") }
    }

    private fun callAndroidThinApi(method: String, path: String, readTimeoutMs: Int = 5_000): JsonObject {
        val conn = URL("http://127.0.0.1:25548$path").openConnection() as HttpURLConnection
        return try {
            conn.requestMethod = method
            conn.setRequestProperty("X-AzurPilot-Android-Token", AndroidControlAuth.get(context))
            conn.connectTimeout = 2_000
            conn.readTimeout = readTimeoutMs
            if (method == "POST") {
                conn.doOutput = true
                conn.outputStream.use { it.write("{}".toByteArray()) }
            }
            val code = conn.responseCode
            val stream = if (code in 200..299) conn.inputStream else (conn.errorStream ?: conn.inputStream)
            val body = stream.bufferedReader().use { it.readText() }
            if (code >= 500) throw IOException("Android API $path returned HTTP $code")
            if (code !in 200..299) error("Android API $path failed ($code): $body")
            Json.parseToJsonElement(body.ifBlank { "{}" }).jsonObject
        } finally {
            conn.disconnect()
        }
    }

    private suspend fun prepareGuestEnvironment() = withContext(Dispatchers.IO) {
        val root = installer.current
        syncOverlays()
        ensureDeployYaml()
        seedInstanceIfNeeded(root)
        val config = preferences.state.value
        val mirrorPrefix = ReleaseUrls.mirrorPrefix(config.mirrorId, config.customMirror)
        val distBase = ReleaseUrls.distributionBase(config.mirrorId, config.customMirror)
        containerDns.provision(root, mirrorPrefix, distBase)
    }

    private fun syncOverlays() {
        val overlayDir = File(data, "overlays").apply { mkdirs() }
        val names = context.assets.list("overlays").orEmpty()
        for (name in names) {
            runCatching {
                val target = File(overlayDir, name)
                val tmp = File(overlayDir, "$name.tmp")
                context.assets.open("overlays/$name").use { input ->
                    tmp.outputStream().use { input.copyTo(it) }
                }
                if (target.isFile && target.readBytes().contentEquals(tmp.readBytes())) {
                    tmp.delete()
                } else if (!tmp.renameTo(target)) {
                    tmp.copyTo(target, overwrite = true)
                    tmp.delete()
                }
            }.onFailure { Timber.w(it, "sync overlay %s failed", name) }
        }
    }

    /** 渠道切换后立即同步部署配置，不必等下次启动。 / Applies a channel switch without waiting for the next start. */
    suspend fun syncUpdateChannel() = withContext(Dispatchers.IO) {
        if (installer.installed) ensureDeployYaml()
    }

    private fun ensureDeployYaml() {
        val configDir = File(data, "config").apply { mkdirs() }
        val target = File(configDir, "deploy.yaml")
        if (!target.isFile) {
            val bundled = File(data, "overlays/deploy-azurpilot.yaml")
            if (bundled.isFile) bundled.copyTo(target, overwrite = true)
        }
        if (!target.isFile) return
        val raw = target.readText()
        var patched = raw
            .replace(Regex("""(?m)^([ \t]*WebuiHost:[ \t]*)\S+(.*)$"""), """$1127.0.0.1$2""")
            .replace(Regex("""(?m)^([ \t]*RemoteAccessMode:[ \t]*)\S+(.*)$"""), """$1cloudflare$2""")
        // 把宿主「下载渠道」同步进上游部署配置，让运行时自带的上游更新器使用同一套源。
        // Mirrors the host download channel into the upstream deploy config so the
        // runtime's own updater picks the same repository.
        val configuration = preferences.state.value
        val mirrorChyan = configuration.mirrorChyanEnabled
        val cdk = configuration.mirrorChyanCdk.trim()
        val repository = if (mirrorChyan || configuration.mirrorId == ReleaseUrls.CNB) {
            GIT_OVER_CDN_REPOSITORY
        } else {
            AZURPILOT_REPOSITORY
        }
        // Mirror 酱稳定通道只发布 master 的 Git Pack，上游也只在 master 上启用它；
        // 镜像本身已按 master 构建，这里仍显式指定，兼容装在旧 dev 镜像上的用户。
        // MirrorChyan's stable channel only ships master packs (upstream enables it on
        // master alone). Images build from master now; the override keeps older dev
        // installations from mixing the two lines.
        val branch = if (mirrorChyan) MIRROR_CHYAN_BRANCH else deployedBranch()
        val trailingNewline = patched.endsWith("\n")
        val lines = patched.lines().toMutableList()
        setGitOption(lines, "Repository", repository)
        setGitOption(lines, "Branch", branch)
        // 关掉 Mirror 酱时必须清空 CDK，避免残留凭据继续被使用。
        // Clearing the CDK when MirrorChyan is off stops leftovers from being used.
        setGitOption(lines, "UseMirrorChyan", mirrorChyan.toString())
        setGitOption(lines, "MirrorChyanCdk", if (mirrorChyan && cdk.isNotEmpty()) "\"$cdk\"" else "null")
        patched = lines.joinToString("\n").let { if (trailingNewline) "$it\n" else it }
        if (patched != raw) {
            val tmp = File(configDir, "deploy.yaml.tmp")
            tmp.writeText(patched)
            tmp.renameTo(target)
        }
    }

    /** 已安装镜像构建时的上游分支，读不到时按 master 处理。 / Build branch of the installed image, defaulting to master. */
    private fun deployedBranch(): String = runCatching {
        Json.parseToJsonElement(File(installer.current, "opt/azurpilot/BUILD_MANIFEST").readText())
            .jsonObject["azurpilot_branch"]?.jsonPrimitive?.contentOrNull
    }.getOrNull()?.takeIf { it.isNotBlank() } ?: DEFAULT_BRANCH

    /**
     * 在 `Git:` 段内设置键值，缺失时补一行；保留上游模板的注释与键顺序。
     * Sets a key inside the `Git:` block, inserting it when absent, so the upstream
     * template keeps its comments and ordering.
     */
    private fun setGitOption(lines: MutableList<String>, key: String, value: String) {
        val pattern = Regex("""^(\s*)${Regex.escape(key)}:.*$""")
        val index = lines.indexOfFirst { pattern.containsMatchIn(it) }
        if (index >= 0) {
            val indent = pattern.matchEntire(lines[index])?.groupValues?.get(1) ?: "    "
            lines[index] = "$indent$key: $value"
            return
        }
        val gitIndex = lines.indexOfFirst { it.trimEnd() == "  Git:" }
        lines.add(if (gitIndex >= 0) gitIndex + 1 else lines.size, "    $key: $value")
    }

    private fun seedInstanceIfNeeded(root: File) {
        val configDir = File(data, "config").apply { mkdirs() }
        if (File(configDir, "ap.json").isFile) return
        val template = File(root, "opt/azurpilot/config/template.json")
        val seedScript = File(data, "overlays/seed_azurpilot.py")
        val proot = File(context.applicationInfo.nativeLibraryDir, "libproot.so")
        if (!template.isFile || !seedScript.isFile || !proot.isFile) return
        runCatching {
            val cmd = listOf(
                proot.absolutePath, "--link2symlink", "-r", root.absolutePath,
                "-w", "/opt/azurpilot", "-b", "/dev:/dev", "-b", "/proc:/proc", "-b", "/sys:/sys",
                "-b", "${configDir.absolutePath}:/opt/azurpilot/config",
                "-b", "${template.absolutePath}:/opt/azurpilot/config/template.json",
                "-b", "${File(data, "overlays").absolutePath}:/opt/azurpilot/android_overlays",
                ".venv/bin/python", "/opt/azurpilot/android_overlays/seed_azurpilot.py",
            )
            val proc = ProcessBuilder(cmd).directory(File(root, "opt/azurpilot")).redirectErrorStream(true).apply {
                environment().remove("LD_PRELOAD")
                environment().putAll(baseProotEnvironment(root))
            }.start()
            proc.outputStream.close()
            proc.waitFor()
        }.onFailure { Timber.w(it, "seed_azurpilot execution failed") }
    }

    private fun effectiveTimeZone(root: File): String =
        if (File(root, "usr/share/zoneinfo").isDirectory) ZoneId.systemDefault().id else "CST-8"

    private fun baseProotEnvironment(root: File): Map<String, String> {
        val native = File(context.applicationInfo.nativeLibraryDir)
        val temporary = File(context.cacheDir, "proot").apply { mkdirs() }
        val config = preferences.state.value
        val mirrorPrefix = ReleaseUrls.mirrorPrefix(config.mirrorId, config.customMirror)
        val distBase = ReleaseUrls.distributionBase(config.mirrorId, config.customMirror)
        return mapOf(
            "HOME" to "/root",
            "PATH" to "/opt/azurpilot/.venv/bin:/usr/local/bin:/usr/bin:/bin",
            "PYTHONPATH" to "/opt/azurpilot/android_overlays:/opt/azurpilot",
            "LANG" to "C.UTF-8",
            "TZ" to effectiveTimeZone(root),
            "PROOT_LOADER" to File(native, "libproot-loader.so").absolutePath,
            "PROOT_TMP_DIR" to temporary.absolutePath,
            "PROOT_NO_SECCOMP" to "1",
            "LD_LIBRARY_PATH" to native.absolutePath,
            "PYTHONUNBUFFERED" to "1",
            "PYTHONDONTWRITEBYTECODE" to "1",
            "AZURPILOT_ROOT" to "/opt/azurpilot",
            "AZURPILOT_ANDROID" to "1",
            "AZURPILOT_ANDROID_TOKEN" to AndroidControlAuth.get(context),
            "AZURPILOT_ANDROID_GIT_MIRROR" to mirrorPrefix,
            "AZURPILOT_ANDROID_DIST_BASE" to distBase,
            "AZURPILOT_PRIMARY_SOCKET" to com.azurpilot.ghio.coredevice.accessibility.PrimaryDisplayBridge.SOCKET_NAME,
        )
    }

    private fun spec(serviceEnvironment: Map<String, String>): LaunchSpec {
        val native = File(context.applicationInfo.nativeLibraryDir)
        val root = installer.current
        val proot = File(native, "libproot.so")
        val launcher = File(native, "libruntime_launcher.so")
        require(proot.isFile && launcher.isFile) { "当前架构缺少原生启动组件" }
        val temporary = File(context.cacheDir, "proot").apply { mkdirs() }
        val sharedMemory = File(temporary, "shm").apply { mkdirs() }
        val overlayDir = File(data, "overlays").apply { mkdirs() }
        val command = mutableListOf(launcher.absolutePath, proot.absolutePath, "--link2symlink", "-r", root.absolutePath,
            "-w", "/opt/azurpilot", "-b", "/dev:/dev", "-b", "/proc:/proc", "-b", "/sys:/sys",
            "-b", "${sharedMemory.absolutePath}:/dev/shm",
            "-b", "${overlayDir.absolutePath}:/opt/azurpilot/android_overlays")
        for (name in listOf("config", "log", "screenshots")) {
            val directory = File(data, name).apply { mkdirs() }
            command += listOf("-b", "${directory.absolutePath}:/opt/azurpilot/$name")
        }
        val template = File(root, "opt/azurpilot/config/template.json")
        check(template.isFile) { "Runtime 缺少 AP 配置模板" }
        command += listOf("-b", "${template.absolutePath}:/opt/azurpilot/config/template.json")
        command += listOf(".venv/bin/python", "/opt/azurpilot/android_overlays/android_host.py")
        return LaunchSpec(command, File(root, "opt/azurpilot"), baseProotEnvironment(root) + serviceEnvironment,
            URI("http://127.0.0.1:25548/healthz"), File(data, "log/runtime.log"))
    }

    /**
     * x86 设备上是否装到了 ARM 版原生库。
     * Whether an x86 device got ARM native libraries installed.
     *
     * 只能按已安装的 ABI 目录判断：翻译层下 `os.arch` 与真实安装的 ABI 不一致。
     * Only the installed ABI directory tells the truth: under a translation layer
     * `os.arch` disagrees with the ABI that was actually installed.
     */
    private fun armAbiOnX86(): Boolean {
        val host = Build.SUPPORTED_ABIS.firstOrNull()?.lowercase() ?: return false
        if (host != "x86_64" && host != "x86") return false
        // 解包后目录名是 arm64 / x86_64，APK 内嵌时是 arm64-v8a / x86_64。
        // Extracted dirs use arm64 / x86_64; APK-embedded paths use arm64-v8a / x86_64.
        return File(context.applicationInfo.nativeLibraryDir).name.lowercase().startsWith("arm")
    }

    private companion object {
        /** 上游用哨兵值表达国内源，由 config_redirect() 解析为 CNB 或 GitCode。 / Upstream sentinel for domestic mirrors. */
        const val GIT_OVER_CDN_REPOSITORY = "git://git.pull/AzurPilot"

        /** 上游官方仓库，与出厂 deploy.yaml 种子保持一致。 / Official upstream repository used by the seeded deploy.yaml. */
        const val AZURPILOT_REPOSITORY = "https://github.com/wess09/AzurPilot.git"

        /** Mirror 酱 Git Pack 只发布 master；上游同理。 / MirrorChyan ships Git packs for master only. */
        const val MIRROR_CHYAN_BRANCH = "master"

        /** 镜像构建分支读不到时的回退值，与构建脚本默认分支一致。 / Fallback matching the build script default branch. */
        const val DEFAULT_BRANCH = "master"
    }
}
