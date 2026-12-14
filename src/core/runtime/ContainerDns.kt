package com.azurpilot.ghio.core.runtime

import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.launch
import kotlinx.coroutines.runInterruptible
import kotlinx.coroutines.withTimeoutOrNull
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import okhttp3.HttpUrl.Companion.toHttpUrl
import okhttp3.OkHttpClient
import okhttp3.dnsoverhttps.DnsOverHttps
import timber.log.Timber
import java.io.File
import java.net.URI
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.TimeUnit

/**
 * 容器 DNS 供给：DoH 主路由预解析 + 阿里 UDP 53 兜底。
 *
 * 在 PRoot 会话启动前通过 DoH（443 端口）预解析热更新源、镜像前缀、发布基址与 NTP 域名并写入
 * `/etc/hosts` 受管块，并写入基础 `etc/resolv.conf`，规避部分网络丢弃 UDP 53 造成的解析超时。
 *
 * Container DNS provisioning: DoH-first pre-resolution into `/etc/hosts` plus UDP 53 fallback
 * in `/etc/resolv.conf` before launching PRoot.
 */
class ContainerDns {

    private val http: OkHttpClient = OkHttpClient.Builder()
        .connectTimeout(CONNECT_TIMEOUT_MS, TimeUnit.MILLISECONDS)
        .callTimeout(CALL_TIMEOUT_MS, TimeUnit.MILLISECONDS)
        .build()

    private val resolvers: List<DnsOverHttps> by lazy {
        DOH_URLS.map { DnsOverHttps.Builder().client(http).url(it.toHttpUrl()).includeIPv6(false).build() }
    }

    /**
     * 写出兜底 DNS 配置并重写 `/etc/hosts` 受管块；任何单点解析失败只降级回 `resolv.conf`，绝不阻塞启动。
     *
     * Writes fallback `etc/resolv.conf` and rewrites the managed DoH block inside `etc/hosts`.
     */
    suspend fun provision(rootfsDir: File, mirrorPrefix: String) {
        runCatching {
            writeResolvConf(File(rootfsDir, "etc/resolv.conf"))
            val hosts = criticalHosts(rootfsDir, mirrorPrefix)
            val resolved = resolveConcurrently(hosts)
            writeManagedBlock(File(rootfsDir, "etc/hosts"), resolved)
            Timber.i(
                "container dns: DoH pinned %d/%d hosts [%s]",
                resolved.size, hosts.size, resolved.keys.sorted().joinToString(),
            )
        }.onFailure {
            if (it is CancellationException) throw it
            Timber.w(it, "container dns provision failed")
        }
    }

    private fun writeResolvConf(file: File) {
        file.parentFile?.mkdirs()
        val desired = "nameserver 223.5.5.5\nnameserver 114.114.114.114\noptions timeout:2 attempts:2\n"
        if (!file.isFile || file.readText() != desired) {
            file.writeText(desired)
        }
    }

    internal fun criticalHosts(rootfsDir: File, mirrorPrefix: String): List<String> {
        val manifest = runCatching {
            Json.parseToJsonElement(File(rootfsDir, MANIFEST_REL).readText()).jsonObject
        }.getOrNull()
        val urls = listOf("azurpilot_update_repo", "azurpilot_repo").mapNotNull { key ->
            runCatching { manifest?.get(key)?.jsonPrimitive?.content }.getOrNull()
        }
        // Static entries are already hostnames. URI("ntp.aliyun.com").host is null.
        return ((urls + mirrorPrefix).mapNotNull(::hostOf) + STATIC_HOSTS)
            .distinct()
            .take(MAX_HOSTS)
    }

    private suspend fun resolveConcurrently(hosts: List<String>): Map<String, String> {
        if (hosts.isEmpty()) return emptyMap()
        val resolved = ConcurrentHashMap<String, String>()
        withTimeoutOrNull(RESOLVE_BUDGET_MS) {
            coroutineScope {
                hosts.forEach { host ->
                    launch(Dispatchers.IO) {
                        runInterruptible { resolveOne(host) }?.let { resolved[host] = it }
                    }
                }
            }
        } ?: Timber.w("container dns: DoH budget %dms exceeded, keeping %d entries", RESOLVE_BUDGET_MS, resolved.size)
        return resolved
    }

    private fun resolveOne(host: String): String? {
        for (resolver in resolvers) {
            try {
                return resolver.lookup(host).firstOrNull()?.hostAddress ?: continue
            } catch (interrupted: InterruptedException) {
                throw interrupted
            } catch (error: Exception) {
                Timber.d(error, "container dns: %s via %s failed", host, resolver.url.host)
            }
        }
        return null
    }

    private fun writeManagedBlock(hostsFile: File, resolved: Map<String, String>) {
        val existing = if (hostsFile.isFile) hostsFile.readText() else ""
        val base = existing.replace(MANAGED_BLOCK, "").trimEnd().let {
            if (it.contains("127.0.0.1")) it else "127.0.0.1 localhost\n::1 localhost" + if (it.isEmpty()) "" else "\n$it"
        }
        val content = if (resolved.isEmpty()) {
            base
        } else {
            val entries = resolved.entries.sortedBy { it.key }
                .joinToString("\n") { "${it.value} ${it.key}" }
            val block = "$BEGIN_MARK\n$entries\n$END_MARK\n"
            if (base.isEmpty()) block else "$base\n\n$block"
        }
        if (content.isEmpty() && !hostsFile.isFile) return
        if (content == existing) return
        hostsFile.parentFile?.mkdirs()
        hostsFile.writeText(content)
    }

    private fun hostOf(raw: String): String? = runCatching { URI(raw.trim()).host }
        .getOrNull()
        ?.lowercase()
        ?.takeIf { it.isNotBlank() && it != "localhost" && '.' in it }

    private companion object {
        private val DOH_URLS = listOf("https://223.5.5.5/dns-query", "https://120.53.53.53/dns-query")
        private const val CONNECT_TIMEOUT_MS = 1_500L
        private const val CALL_TIMEOUT_MS = 2_500L
        private const val RESOLVE_BUDGET_MS = 6_000L
        private const val MAX_HOSTS = 14
        private const val MANIFEST_REL = "opt/azurpilot/BUILD_MANIFEST"
        private const val BEGIN_MARK = "# BEGIN azurpilot-doh (managed; rewritten every session start)"
        private const val END_MARK = "# END azurpilot-doh"
        private val MANAGED_BLOCK =
            Regex(Regex.escape(BEGIN_MARK) + ".*" + Regex.escape(END_MARK) + "\\n?", RegexOption.DOT_MATCHES_ALL)
        private val STATIC_HOSTS = listOf(
            "cnb.cool",
            "gitcode.com",
            "mirrorchyan.com",
            "github.com",
            "ntp.aliyun.com",
            "ntp.tencent.com",
            "ntp.ntsc.ac.cn",
            "pool.ntp.org",
            "cn.pool.ntp.org",
            "remote.azurpilot.com",
            "api.azurpilot.com",
        )
    }
}
