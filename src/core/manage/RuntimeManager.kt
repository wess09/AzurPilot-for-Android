package com.azurpilot.ghio.core.manage

import android.content.Context
import android.os.Build
import com.azurpilot.ghio.constant.AppPaths
import com.azurpilot.ghio.core.runtime.ContainerDns
import com.azurpilot.ghio.core.runtime.LaunchSpec
import com.azurpilot.ghio.core.runtime.RuntimePort
import com.azurpilot.ghio.core.runtime.RuntimeState
import java.io.File
import java.io.IOException
import java.net.HttpURLConnection
import java.net.URI
import java.net.URL
import java.security.MessageDigest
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
    private var lanAccess = false
    @Volatile private var webuiPort = 25548
    val currentWebuiPort: Int get() = webuiPort
    val localEndpoint get() = "ws://127.0.0.1:$webuiPort/api/v1/ws"

    /** 使用已校验的归档更新；首次安装与整包更新共用同一条路径，探活失败才回滚镜像。 */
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
            // 孤儿 proot 还会占住 WebUI 端口，探活前再清一次。
            // Orphaned proot also squats the WS port; sweep again before probing.
            withContext(Dispatchers.IO) { installer.killOrphansReferencingHome() }
            // 安装事务内把合并分发的 OCR 模型复制进宿主模型库：推理只读宿主自己的副本，
            // 不碰会被原子切换/回滚的 Runtime 目录。旧归档没有 ocr-models/ 时跳过。
            // Copy the merged OCR models into the host's own store inside the install
            // transaction: inference reads only the host copy, never the runtime
            // directory that atomic switches and rollbacks replace. Legacy archives
            // without ocr-models/ are skipped.
            storeOcrModels()
            prepareGuestEnvironment()
            runtime.start(spec(serviceEnvironment))
        }
        catch (failure: Exception) {
            runtime.stop()
            if (installer.hasPrevious) installer.rollback()
            if (wasRunning) {
                prepareGuestEnvironment()
                runtime.start(spec(serviceEnvironment))
            } else HostService.stop(context)
            throw failure
        }
        if (!wasRunning) { runtime.stop(); HostService.stop(context) }
    }

    /** ML 的启动与凭据由 Core 显式传入，不由 Runtime 发现或拉起。 */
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

    /**
     * 把归档根部的 ocr-models/ 按 manifest 的 sha256 复制进宿主模型库（哈希即文件名，
     * 与 MnnEngine.materialize 的落位一致）。复制即校验，哈希不符判安装失败并触发回滚；
     * 旧归档没有 ocr-models/ 时静默跳过（旧 full APK 的模型仍在 APK 资产里）。
     * Copies archive-root ocr-models/ into the host's own store, keyed by the manifest
     * sha256 (matching MnnEngine.materialize's layout). Copying verifies hashes, so a
     * mismatch fails the install and triggers rollback; archives without ocr-models/
     * (legacy full APKs keep their weights in assets) are skipped silently.
     */
    private suspend fun storeOcrModels() = withContext(Dispatchers.IO) {
        val manifest = File(installer.current, "ocr-models/manifest.json").takeIf { it.isFile }
            ?: return@withContext
        val models = Json.parseToJsonElement(manifest.readText()).jsonObject.getValue("models").jsonArray
        val store = File(context.noBackupFilesDir, "mnn-models").apply { mkdirs() }
        for (model in models) {
            val conversion = model.jsonObject.getValue("mnn").jsonObject
            val asset = conversion.getValue("asset").jsonPrimitive.content
            val hash = conversion.getValue("sha256").jsonPrimitive.content
            require(hash.matches(Regex("[a-f0-9]{64}"))) { "Invalid OCR model hash: $asset" }
            val target = File(store, "$hash.mnn")
            if (target.isFile) continue
            val temporary = File(store, "$hash.partial")
            try {
                File(installer.current, "ocr-models/$asset").inputStream().use { input ->
                    temporary.outputStream().use { input.copyTo(it) }
                }
                check(sha256(temporary) == hash) { "OCR model checksum mismatch: $asset" }
                android.system.Os.rename(temporary.absolutePath, target.absolutePath)
            } finally { temporary.delete() }
        }
    }

    private fun sha256(file: File): String = file.inputStream().use { input ->
        val digest = MessageDigest.getInstance("SHA-256")
        val buffer = ByteArray(65536)
        while (true) { val count = input.read(buffer); if (count < 0) break; digest.update(buffer, 0, count) }
        digest.digest().joinToString("") { "%02x".format(it) }
    }

    /** Switch complete images while keeping user configuration outside both images. */
    suspend fun switchToPrevious(serviceEnvironment: Map<String, String>) = transaction.withLock {
        check(installer.hasPrevious) { "没有可切换的上一版 Runtime" }
        val wasRunning = runtime.state.value == RuntimeState.Ready
        suspendGuestInstances()
        runtime.stop()
        var switched = false
        try {
            withContext(Dispatchers.IO) { installer.killOrphansReferencingHome() }
            installer.rollback()
            switched = true
            if (wasRunning) {
                prepareGuestEnvironment()
                runtime.start(spec(serviceEnvironment))
            }
        } catch (failure: Exception) {
            runtime.stop()
            if (switched) installer.rollback()
            if (wasRunning) {
                prepareGuestEnvironment()
                runtime.start(spec(serviceEnvironment))
            }
            throw failure
        } finally {
            if (!wasRunning) HostService.stop(context)
        }
    }

    /** 任务暂停交给容器内的 AP 自己处理，宿主只负责在停容器前通知一次。 */
    private suspend fun suspendGuestInstances() = withContext(Dispatchers.IO) {
        if (runtime.state.value != RuntimeState.Ready) return@withContext
        runCatching {
            callAndroidThinApi("POST", "/android/update/suspend", readTimeoutMs = 15_000)
        }.onFailure { Timber.w(it, "suspend guest instances before stop failed") }
    }

    private fun callAndroidThinApi(method: String, path: String, readTimeoutMs: Int = 5_000): JsonObject {
        val conn = URL("http://127.0.0.1:$webuiPort$path").openConnection(java.net.Proxy.NO_PROXY) as HttpURLConnection
        return try {
            conn.instanceFollowRedirects = false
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
        containerDns.provision(root, mirrorPrefix)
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

    suspend fun syncStoppedSource() = transaction.withLock {
        if (installer.installed) withContext(Dispatchers.IO) {
            check(runtime.state.value == RuntimeState.Stopped)
            ensureDeployYaml()
        }
    }

    private fun ensureDeployYaml() {
        val configDir = File(data, "config").apply { mkdirs() }
        val target = File(configDir, "deploy.yaml")
        val bundled = File(data, "overlays/deploy-azurpilot.yaml")
        val raw = if (target.isFile) target.readText() else ""
        var patched = DeployFiles.initialText(raw, bundled)
        // 把宿主「下载渠道」同步进上游部署配置，让运行时自带的上游更新器使用同一套源。
        // Mirrors the host download channel into the upstream deploy config so the
        // runtime's own updater picks the same repository.
        val configuration = preferences.state.value
        val mirrorChyan = configuration.mirrorChyanEnabled
        val cdk = configuration.mirrorChyanCdk.trim()
        val repository = if (mirrorChyan || configuration.mirrorId == ReleaseUrls.CDN) {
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
        val lines = patched.removeSuffix("\n").lines().toMutableList()
        lanAccess = configuration.lanAccessEnabled
        DeployFiles.configureAccess(lines, lanAccess)
        DeployFiles.setOption(lines, "Git", "Repository", repository)
        DeployFiles.setOption(lines, "Git", "Branch", branch)
        // 关掉 Mirror 酱时必须清空 CDK，避免残留凭据继续被使用。
        // Clearing the CDK when MirrorChyan is off stops leftovers from being used.
        DeployFiles.setOption(lines, "Git", "UseMirrorChyan", mirrorChyan.toString())
        DeployFiles.setOption(lines, "Git", "MirrorChyanCdk", if (mirrorChyan && cdk.isNotEmpty()) "'$cdk'" else "null")
        patched = lines.joinToString("\n").let { if (trailingNewline) "$it\n" else it }
        webuiPort = DeployFiles.webuiPort(patched)
        if (patched != raw) {
            val tmp = File(configDir, "deploy.yaml.tmp")
            tmp.writeText(patched)
            check(tmp.renameTo(target)) { "无法写入 deploy.yaml" }
        }
    }

    /** 已安装镜像构建时的上游分支，读不到时按 master 处理。 / Build branch of the installed image, defaulting to master. */
    private fun deployedBranch(): String = runCatching {
        Json.parseToJsonElement(File(installer.current, "opt/azurpilot/BUILD_MANIFEST").readText())
            .jsonObject["azurpilot_branch"]?.jsonPrimitive?.contentOrNull
    }.getOrNull()?.takeIf { it.isNotBlank() } ?: DEFAULT_BRANCH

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
        return mapOf(
            "HOME" to "/root",
            "PATH" to "/opt/azurpilot/.venv/bin:/usr/local/bin:/usr/bin:/bin",
            "PYTHONPATH" to "/opt/azurpilot/android_overlays:/opt/azurpilot",
            "LANG" to "C.UTF-8",
            "TZ" to effectiveTimeZone(root),
            "PROOT_LOADER" to File(native, "libproot-loader.so").absolutePath,
            "PROOT_TMP_DIR" to temporary.absolutePath,
            "LD_LIBRARY_PATH" to native.absolutePath,
            "PYTHONUNBUFFERED" to "1",
            "PYTHONDONTWRITEBYTECODE" to "1",
            "AZURPILOT_ROOT" to "/opt/azurpilot",
            "AZURPILOT_ANDROID" to "1",
            "AZURPILOT_ANDROID_LAN" to if (lanAccess) "1" else "0",
            "AZURPILOT_ANDROID_TOKEN" to AndroidControlAuth.get(context),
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
        for (name in listOf("config", "screenshots")) {
            val directory = File(data, name).apply { mkdirs() }
            command += listOf("-b", "${directory.absolutePath}:/opt/azurpilot/$name")
        }
        // guest 日志统一落在外部应用目录，经 bind 挂载映射进容器内 /opt/azurpilot/log。
        command += listOf("-b", "${AppPaths.AP_LOG_DIR.absolutePath}:/opt/azurpilot/log")
        val template = File(root, "opt/azurpilot/config/template.json")
        check(template.isFile) { "Runtime 缺少 AP 配置模板" }
        command += listOf("-b", "${template.absolutePath}:/opt/azurpilot/config/template.json")
        val deployTemplate = DeployFiles.template(root, File(overlayDir, "deploy-azurpilot.yaml"))
        command += listOf("-b", "${deployTemplate.absolutePath}:/opt/azurpilot/config/${DeployFiles.TEMPLATE}")
        command += listOf(".venv/bin/python", "/opt/azurpilot/android_overlays/android_host.py")
        return LaunchSpec(command, File(root, "opt/azurpilot"), baseProotEnvironment(root) + serviceEnvironment,
            URI("http://127.0.0.1:$webuiPort/healthz"), File(AppPaths.AP_LOG_DIR, "runtime.log"))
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
