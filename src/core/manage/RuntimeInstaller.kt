package com.azurpilot.ghio.core.manage

import java.io.File
import java.io.InputStream
import java.nio.file.Files
import java.nio.file.LinkOption.NOFOLLOW_LINKS
import java.nio.file.Path
import java.nio.file.StandardCopyOption.ATOMIC_MOVE
import kotlinx.serialization.json.*
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import org.apache.commons.compress.archivers.tar.TarArchiveInputStream
import org.tukaani.xz.XZInputStream

/** 安装进度与运行进程状态分开。 / Installation progress is separate from process state. */
sealed interface InstallationState {
    data object Idle : InstallationState
    data class Extracting(val entries: Int, val read: Long = 0, val total: Long = 0) : InstallationState
    data class Installed(val version: String) : InstallationState
    data class Failed(val reason: String) : InstallationState
}

/**
 * 校验、解包及原子切换 Runtime；不启动 Linux 管理脚本，不读写 AP 业务配置。
 * Verifies, extracts, and atomically switches runtimes without Linux management scripts or AP business-setting writes.
 */
class RuntimeInstaller(private val home: File) {
    private val mutex = Mutex()
    private val _state = MutableStateFlow<InstallationState>(InstallationState.Idle)
    val state = _state.asStateFlow()
    val current: File get() = File(home, "current")
    private val previous: File get() = File(home, "previous")
    @Volatile private var verifiedInstallation = verifyCurrentInstallation()
    val installed: Boolean get() = verifiedInstallation
    private fun verifyCurrentInstallation(): Boolean = runCatching {
        if (!File(current, ".host-installation").isFile) return@runCatching false
        val contract = Json.parseToJsonElement(File(current, "opt/azurpilot/.runtime-contract.json").readText()).jsonObject
        contract["format"]?.jsonPrimitive?.intOrNull == 1 && contract["inference"]?.jsonPrimitive?.contentOrNull == "kserve-v2"
    }.getOrDefault(false)

    /** 读取已安装运行时版本（结合热更后的源码提交哈希）。 / Reads installed version incorporating hot-updated source commit. */
    fun installedVersion(): String? {
        val marker = File(current, ".host-installation").takeIf { it.isFile }?.readText()?.trim() ?: return null
        val manifest = runCatching {
            Json.parseToJsonElement(File(current, "opt/azurpilot/BUILD_MANIFEST").readText()).jsonObject
        }.getOrNull()
        val manifestVersion = manifest?.get("rootfs_version")?.jsonPrimitive?.contentOrNull
        val sourceCommit = manifest?.get("azurpilot_commit")?.jsonPrimitive?.contentOrNull
        return runtimeVersionWithSource(marker, manifestVersion, sourceCommit)
    }

    fun deployedMarker(): String? = File(current, ".host-installation").takeIf { it.isFile }?.readText()?.trim()

    /** 签名 APK 内的资产由 APK 签名保障；网络包必须先提供并校验 SHA-256。 / Signed APK assets inherit APK integrity; network archives require a verified SHA-256. */
    suspend fun install(version: String, totalBytes: Long? = null, openArchive: () -> InputStream) = mutex.withLock {
        withContext(Dispatchers.IO) {
            require(version.isNotBlank())
            home.mkdirs()
            val staging = File(home, "staging")
            check(!Files.isSymbolicLink(home.toPath()) && !Files.isSymbolicLink(staging.toPath()))
            clearOwnedTree(staging)
            staging.mkdirs()
            try {
                val pendingLinks = mutableListOf<Pair<Path, Path>>()
                var entries = 0
                var read = 0L
                var lastReportAt = System.nanoTime()
                _state.value = InstallationState.Extracting(entries, read, totalBytes ?: 0)
                fun reportProgress() {
                    val now = System.nanoTime()
                    if (now - lastReportAt >= 125_000_000L) {
                        _state.value = InstallationState.Extracting(entries, read, totalBytes ?: 0)
                        lastReportAt = now
                    }
                }
                openArchive().use { source ->
                    // 在读取压缩流时上报，让大文件解压期间也能更新进度。
                    val counted = object : java.io.FilterInputStream(source) {
                        override fun read(): Int {
                            val value = super.read()
                            if (value >= 0) {
                                read++
                                reportProgress()
                            }
                            return value
                        }
                        override fun read(buffer: ByteArray, offset: Int, length: Int): Int {
                            val count = super.read(buffer, offset, length)
                            if (count > 0) {
                                read += count
                                reportProgress()
                            }
                            return count
                        }
                    }
                    XZInputStream(counted).use { compressed ->
                    TarArchiveInputStream(compressed).use { archive ->
                        while (true) {
                            currentCoroutineContext().ensureActive()
                            val entry = archive.nextEntry ?: break
                            val target = resolve(staging.toPath(), entry.name)
                            if (target == staging.toPath()) continue
                            createParents(staging.toPath(), target.parent)
                            when {
                                entry.isDirectory -> Files.createDirectories(target)
                                entry.isSymbolicLink -> {
                                    require(!Files.exists(target, NOFOLLOW_LINKS)) { "Duplicate archive entry" }
                                    Files.createSymbolicLink(target, java.nio.file.Paths.get(entry.linkName))
                                }
                                entry.isLink -> pendingLinks += target to resolve(staging.toPath(), entry.linkName)
                                entry.isFile -> {
                                    require(!Files.exists(target, NOFOLLOW_LINKS)) { "Duplicate archive entry" }
                                    Files.newOutputStream(target).use { archive.copyTo(it) }
                                    if (entry.mode and 0b001001001 != 0) check(target.toFile().setExecutable(true, false))
                                }
                            }
                            entries++
                            reportProgress()
                        }
                    }
                } }
                _state.value = InstallationState.Extracting(entries, read, totalBytes ?: 0)
                // tar 的硬链接可能先于目标；全部常规文件落地后再处理。
                while (pendingLinks.isNotEmpty()) {
                    val resolved = pendingLinks.filter { (_, source) -> Files.isRegularFile(source, NOFOLLOW_LINKS) }
                    require(resolved.isNotEmpty()) { "Unresolved archive hard link" }
                    for ((target, source) in resolved) {
                        createParents(staging.toPath(), target.parent)
                        runCatching { Files.createLink(target, source) }.getOrElse { Files.copy(source, target) }
                    }
                    pendingLinks.removeAll(resolved.toSet())
                }
                check(File(staging, "opt/azurpilot/gui.py").isFile) { "Archive does not contain AzurPilot" }
                check(guestPath(staging.toPath(), "opt/azurpilot/.venv/bin/python").toFile().isFile) { "Python environment is missing" }
                val contract = Json.parseToJsonElement(File(staging, "opt/azurpilot/.runtime-contract.json").readText()).jsonObject
                check(contract["format"]?.jsonPrimitive?.int == 1 && contract["inference"]?.jsonPrimitive?.content == "kserve-v2") {
                    "Runtime does not implement the current host contract"
                }
                File(staging, ".host-installation").writeText(version)
                clearOwnedTree(previous)
                if (current.exists()) Files.move(current.toPath(), previous.toPath(), ATOMIC_MOVE)
                try { Files.move(staging.toPath(), current.toPath(), ATOMIC_MOVE) }
                catch (failure: Exception) {
                    if (previous.exists() && !current.exists()) Files.move(previous.toPath(), current.toPath(), ATOMIC_MOVE)
                    throw failure
                }
                verifiedInstallation = true
                _state.value = InstallationState.Installed(version)
            } catch (failure: Exception) {
                clearOwnedTree(staging)
                _state.value = InstallationState.Failed(failure.message ?: "Runtime installation failed")
                throw failure
            }
        }
    }

    /** 新运行环境探活失败时，由 Manage 明确回滚。 / Manage explicitly rolls back if the new runtime fails health checks. */
    suspend fun rollback() = mutex.withLock { withContext(Dispatchers.IO) {
        check(previous.isDirectory) { "No previous runtime" }
        clearOwnedTree(current)
        Files.move(previous.toPath(), current.toPath(), ATOMIC_MOVE)
        verifiedInstallation = verifyCurrentInstallation()
        _state.value = InstallationState.Installed(File(current, ".host-installation").readText())
    } }

    private fun resolve(root: Path, name: String): Path {
        require(!java.nio.file.Paths.get(name).isAbsolute)
        return root.resolve(name).normalize().also { require(it.startsWith(root)) { "Archive path escapes runtime" } }
    }
    private fun createParents(root: Path, parent: Path) {
        var current = root
        for (part in root.relativize(parent)) {
            current = current.resolve(part)
            require(!Files.isSymbolicLink(current)) { "Archive parent is a symlink" }
            Files.createDirectories(current)
        }
    }
    /** 绝对链接属于 Linux 来宾根目录，不能交给 Android 文件系统直接解析。 / Absolute guest symlinks resolve against the Linux root, never Android's root. */
    private fun guestPath(root: Path, name: String): Path {
        var pending = java.nio.file.Paths.get(name).normalize().map { it.toString() }.toMutableList()
        var current = root
        var links = 0
        while (pending.isNotEmpty()) {
            current = current.resolve(pending.removeAt(0)).normalize()
            require(current.startsWith(root)) { "Guest symlink escapes runtime" }
            if (Files.isSymbolicLink(current)) {
                require(++links <= 40) { "Guest symlink loop" }
                val link = Files.readSymbolicLink(current)
                val resolved = if (link.isAbsolute) root.resolve(link.toString().trimStart('/')) else current.parent.resolve(link)
                require(resolved.normalize().startsWith(root)) { "Guest symlink escapes runtime" }
                pending = (root.relativize(resolved.normalize()).map { it.toString() } + pending).toMutableList()
                current = root
            }
        }
        return current
    }
    private fun clearOwnedTree(target: File) {
        val root = home.toPath().toAbsolutePath().normalize()
        val path = target.toPath().toAbsolutePath().normalize()
        require(path.parent == root && path.fileName.toString() in setOf("current", "previous", "staging"))
        if (!Files.exists(path, NOFOLLOW_LINKS)) return
        Files.walkFileTree(path, object : java.nio.file.SimpleFileVisitor<Path>() {
            override fun visitFile(file: Path, attributes: java.nio.file.attribute.BasicFileAttributes): java.nio.file.FileVisitResult {
                Files.delete(file); return java.nio.file.FileVisitResult.CONTINUE
            }
            override fun postVisitDirectory(directory: Path, error: java.io.IOException?): java.nio.file.FileVisitResult {
                if (error != null) throw error
                Files.delete(directory); return java.nio.file.FileVisitResult.CONTINUE
            }
        })
    }
}
