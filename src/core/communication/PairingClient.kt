package com.azurpilot.ghio.core.communication

import java.io.IOException
import java.net.InetAddress
import java.net.Proxy
import java.util.concurrent.TimeUnit
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Deferred
import kotlinx.coroutines.TimeoutCancellationException
import kotlinx.coroutines.async
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.delay
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.selects.select
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.withTimeoutOrNull
import kotlinx.serialization.json.*
import okhttp3.*
import okhttp3.HttpUrl.Companion.toHttpUrl
import okhttp3.HttpUrl.Companion.toHttpUrlOrNull
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.RequestBody.Companion.toRequestBody
import kotlin.coroutines.resumeWithException

/** 配对只保留稳定入口和独立凭据；临时隧道地址不落盘。 / Pairing retains stable entries and per-client credentials, never temporary tunnel URLs. */
class PairedTarget(val name: String, val entry: String, internal val credential: String)

/** P2P 转发在本机回环地址提供 AP 协议。 / A P2P proxy exposes the AP protocol on loopback. */
interface PeerTransport : AutoCloseable {
    val localUrl: String
    val isAlive: Boolean get() = true
}

/** 只交换 P2P 信令，不携带 AP 登录凭据。 / Exchanges P2P signaling without AP login credentials. */
class PeerSignaling internal constructor(
    val offer: suspend (String) -> String,
    val answer: suspend (String) -> String,
)

/**
 * Cloudflare 注册协议客户端：领取二维码、解析设备、唤醒隧道并核对 AP 身份。
 * Cloudflare registry client for QR claims, device resolution, tunnel wakeup, and AP identity verification.
 */
class PairingClient(
    client: OkHttpClient = OkHttpClient(),
    registry: String = "https://remote.azurpilot.com",
    private val tunnelTimeoutMs: Long = 120_000,
    private val pollIntervalMs: Long = 1_000,
    private val easyTierOnly: Boolean = false,
    private val openPeer: (suspend (credential: String, signaling: PeerSignaling) -> List<PeerTransport>)? = null,
) {
    private val registry = registry.trimEnd('/').toHttpUrl().also {
        require(it.isHttps && it.encodedPath == "/" && it.username.isEmpty() && it.password.isEmpty() && it.query == null && it.fragment == null)
    }.toString().trimEnd('/')
    private val client = client.newBuilder().followRedirects(false).followSslRedirects(false)
        .callTimeout(12, TimeUnit.SECONDS).build()
    private val probeClient = this.client.newBuilder().proxy(Proxy.NO_PROXY)
        .connectTimeout(2, TimeUnit.SECONDS).callTimeout(3, TimeUnit.SECONDS).build()
    private val identity = Regex("[A-Za-z0-9_-]{16,80}")
    private val qr = Regex("azurpilot://pair\\?secret=([a-f0-9]{32})")

    /** 扫码凭据只发送给固定注册服务，拒绝二维码内自带网络地址。 / Scan secrets go only to the configured registry, never to addresses embedded in QR payloads. */
    suspend fun claimQr(payload: String): PairedTarget {
        val secret = qr.matchEntire(payload)?.groupValues?.get(1)
            ?: throw ApiException("INVALID_QR", "这不是 AzurPilot 配对二维码")
        val result = json("$registry/api/v1/pairings/claim", buildJsonObject { put("scan_secret", secret) })
        val id = result.string("device_id")
        val entry = result.string("url")
        val credential = result.string("access_token")
        if (!identity.matches(id) || entry != "$registry/d/$id/" || !credential.matches(Regex("[A-Za-z0-9_-]{43,128}"))) {
            throw ApiException("INVALID_RESPONSE", "配对服务返回了无效设备信息")
        }
        return PairedTarget(result["name"]?.jsonPrimitive?.contentOrNull?.takeIf { it.isNotBlank() } ?: "远程 AP",
            entry.replaceFirst("https://", "wss://") + "api/v1/ws", credential)
    }

    /** 保留稳定的配对入口，重连时重新选择传输路径。 / Retains the stable pairing entry and selects a fresh route on reconnect. */
    fun endpoint(id: String, url: String, password: String?, local: Boolean): Endpoint {
        if (local) return Endpoint(id, url, null, true)
        val prefix = registry.replaceFirst("https://", "wss://") + "/d/"
        val device = url.removePrefix(prefix).removeSuffix("/api/v1/ws")
        require(url.startsWith(prefix) && identity.matches(device) && url == "$prefix$device/api/v1/ws") {
            "仅支持通过 Cloudflare 二维码配对的远程连接"
        }
        return Endpoint(id, url, password, false) { excluded -> resolve(device, excluded, password.orEmpty()) }
    }

    private suspend fun resolve(device: String, excluded: Set<String>, credential: String): ConnectionRoute {
        val api = "$registry/api/v1/devices/$device"
        suspend fun readRecord(): JsonObject = json("$api/resolve").also {
            if (it.string("device_id") != device) throw ApiException("IDENTITY_MISMATCH", "远程设备身份不匹配")
        }

        val record = readRecord()
        // The diagnostic APK must never reach a public AP address or a Quick Tunnel.
        if (easyTierOnly) {
            if (record["p2p"] != JsonPrimitive(true)) {
                throw ApiException("EASYTIER_UNAVAILABLE", "电脑端未启用 P2P，请检查 AP 版本和远程设置")
            }
            return peer(credential, api, device)
                ?: throw ApiException("EASYTIER_FAILED", "EasyTier 打洞失败，测试包已禁用公网直连和隧道回退")
        }
        direct(record, device, excluded)?.let { return it }
        if ("p2p" !in excluded && record["p2p"] == JsonPrimitive(true)) {
            peer(credential, api, device)?.let { return it }
        }
        return withTimeoutOrNull(tunnelTimeoutMs) {
            tunnel(record, device)?.let { return@withTimeoutOrNull it }
            json("$api/fallback", JsonObject(emptyMap()))
            var route: ConnectionRoute?
            do {
                delay(pollIntervalMs)
                route = tunnel(readRecord(), device)
            } while (route == null)
            route
        } ?: throw ApiException("TUNNEL_TIMEOUT", "Cloudflare 隧道启动超时，请确认远程 AP 在线")
    }

    private suspend fun direct(record: JsonObject, device: String, excluded: Set<String>): ConnectionRoute? = coroutineScope {
        val candidates = (record["endpoints"] as? JsonArray).orEmpty().mapNotNull { candidate ->
            val raw = ((candidate as? JsonObject)?.get("url") as? JsonPrimitive)?.contentOrNull
            raw?.toHttpUrlOrNull()?.takeIf { it.isRoot() && it.isPublicIp() && it.toString() !in excluded }
        }.distinct()
        // 并行探活，避免不可达的 IPv6 地址拖慢其他候选。
        val pending = candidates.map { address ->
            async {
                if (candidateHealthy(address, device)) {
                    ConnectionRoute(address.websocketUrl(), retryKey = address.toString(), bypassProxy = true,
                        transport = if (':' in address.host) "IPv6" else "IPv4")
                } else null
            }
        }.toMutableList()
        while (pending.isNotEmpty()) {
            val (probe, route) = select<Pair<Deferred<ConnectionRoute?>, ConnectionRoute?>> {
                pending.forEach { candidate -> candidate.onAwait { candidate to it } }
            }
            if (route != null) {
                pending.forEach { it.cancel() }
                return@coroutineScope route
            }
            pending.remove(probe)
        }
        null
    }

    private suspend fun peer(credential: String, api: String, device: String): ConnectionRoute? {
        val connect = openPeer ?: return null
        val signaling = PeerSignaling(
            offer = { payload -> json("$api/signal", buildJsonObject { put("offer", payload) }).string("id") },
            answer = { id -> pollAnswer(api, id) },
        )
        var opened = emptyList<PeerTransport>()
        var winner: PeerTransport? = null
        try {
            opened = connect(credential, signaling)
            val selected = coroutineScope {
                val pending = opened.map { peer -> async { probePeer(peer, device) } }.toMutableList()
                while (pending.isNotEmpty()) {
                    val (probe, ready) = select<Pair<Deferred<PeerTransport?>, PeerTransport?>> {
                        pending.forEach { candidate -> candidate.onAwait { candidate to it } }
                    }
                    pending.remove(probe)
                    if (ready != null) {
                        pending.forEach { it.cancel() }
                        return@coroutineScope ready
                    }
                }
                null
            } ?: return null
            val route = ConnectionRoute(selected.localUrl.toHttpUrl().websocketUrl(), "p2p", bypassProxy = true,
                transport = "EasyTier", probeTransport = {
                    try {
                        val status = json(selected.localUrl.toHttpUrl().resolve("/route").toString(), transport = probeClient)
                        when (status.string("path")) {
                            "direct" -> "P2P"
                            "relay" -> "Relay"
                            else -> "EasyTier"
                        }
                    } catch (_: IOException) {
                        "EasyTier"
                    } catch (_: ApiException) {
                        "EasyTier"
                    }
                }, release = selected::close)
            winner = selected
            return route
        } catch (_: TimeoutCancellationException) {
            // P2P 各阶段另有超时；超时后继续尝试 Cloudflare。
            currentCoroutineContext().ensureActive()
            return null
        } catch (cancelled: CancellationException) {
            throw cancelled
        } catch (_: Exception) {
            return null
        } finally {
            opened.filterNot { it === winner }.forEach { it.close() }
        }
    }

    private suspend fun probePeer(peer: PeerTransport, device: String): PeerTransport? {
        val address = peer.localUrl.toHttpUrlOrNull() ?: return null
        if (address.host !in setOf("127.0.0.1", "127.0.0.2") || !address.isRoot()) return null
        val started = System.nanoTime()
        while (peer.isAlive) {
            // Finish a fresh probe even if the UDP tunnel opened right at the deadline.
            // Relay discovery should fail fast. A long probe made an app restart
            // appear frozen even though the relay was already reachable.
            val last = System.nanoTime() - started >= TimeUnit.SECONDS.toNanos(20)
            if (candidateHealthy(address, device)) return peer
            if (last) break
            delay(300)
        }
        return null
    }

    private suspend fun pollAnswer(api: String, id: String): String {
        val url = "$api/signal".toHttpUrl().newBuilder().addPathSegment(id).build().toString()
        return withTimeoutOrNull(20_000) {
            var answer: String?
            do {
                answer = try { (json(url)["answer"] as? JsonPrimitive)?.contentOrNull?.takeIf { it.isNotBlank() } }
                catch (failure: ApiException) {
                    if (failure.code != "HTTP_404") throw failure
                    null
                }
                if (answer == null) delay(1_500)
            } while (answer == null)
            answer
        } ?: throw IOException("P2P 信令等待超时")
    }

    private suspend fun candidateHealthy(address: HttpUrl, device: String): Boolean = try {
        checkHealth(json(address.resolve("/healthz").toString(), transport = probeClient), device)
        true
    } catch (cancelled: CancellationException) {
        throw cancelled
    } catch (_: ApiException) {
        false
    } catch (_: IOException) {
        false
    }

    private suspend fun tunnel(record: JsonObject, device: String): ConnectionRoute? {
        val address = (record["tunnel_url"] as? JsonPrimitive)?.contentOrNull?.takeIf { it.isNotBlank() } ?: return null
        val tunnel = address.toHttpUrlOrFailure()
        val health = try { json(tunnel.resolve("/healthz").toString()) }
        catch (_: IOException) { return null }
        catch (failure: ApiException) {
            if (failure.code.startsWith("HTTP_")) return null
            throw failure
        }
        checkHealth(health, device)
        return ConnectionRoute(tunnel.websocketUrl(), transport = "Cloudflare Tunnel")
    }

    private fun checkHealth(health: JsonObject, device: String) {
        if (health["device_id"] != JsonPrimitive(device)) {
            throw ApiException("IDENTITY_MISMATCH", "远程入口指向了其他设备")
        }
        if (health["status"] != JsonPrimitive("ok") || health["protocolVersion"] != JsonPrimitive(1)) {
            throw ApiException("PROTOCOL_MISMATCH", "远程 AP 协议不受支持")
        }
    }

    private fun HttpUrl.isRoot(): Boolean =
        username.isEmpty() && password.isEmpty() && query == null && fragment == null && encodedPath == "/"

    private fun HttpUrl.isPublicIp(): Boolean {
        if (host.contains(':')) {
            val bytes = InetAddress.getByName(host).address
            return bytes.size == 16 && (bytes[0].toInt() and 0xe0) == 0x20 &&
                !host.startsWith("2001:db8:") && !host.startsWith("2002:") && !host.startsWith("3fff:")
        }
        val octets = host.split('.').map { it.toIntOrNull() ?: return false }
        if (octets.size != 4 || octets.any { it !in 0..255 }) return false
        val (first, second, third) = octets
        return first in 1..223 && first !in setOf(10, 127) &&
            !(first == 100 && second in 64..127) && !(first == 169 && second == 254) &&
            !(first == 172 && second in 16..31) && !(first == 192 && second in setOf(0, 168)) &&
            !(first == 198 && (second in 18..19 || second == 51 && third == 100)) &&
            !(first == 203 && second == 0 && third == 113)
    }

    private fun HttpUrl.websocketUrl(): String =
        requireNotNull(resolve("/api/v1/ws")).toString().replaceFirst("$scheme:", if (isHttps) "wss:" else "ws:")

    private fun String.toHttpUrlOrFailure(): HttpUrl {
        val value = runCatching { toHttpUrl() }.getOrNull()
        if (value == null || !value.isHttps || !value.isRoot()) {
            throw ApiException("INVALID_TUNNEL", "注册服务返回了无效 Cloudflare 地址")
        }
        return value
    }

    /** 取消连接时立即取消 HTTP，包括尚未收到响应的隧道解析请求。 / Cancelling a connection also cancels HTTP, including unresolved tunnel requests. */
    private suspend fun json(url: String, body: JsonObject? = null, transport: OkHttpClient = client): JsonObject = suspendCancellableCoroutine { continuation ->
        val request = Request.Builder().url(url).header("Accept", "application/json")
        if (body != null) request.post(body.toString().toRequestBody("application/json".toMediaType()))
        val call = transport.newCall(request.build())
        continuation.invokeOnCancellation { call.cancel() }
        call.enqueue(object : Callback {
            override fun onFailure(call: Call, e: IOException) {
                continuation.resumeWithException(e)
            }
            override fun onResponse(call: Call, response: Response) {
                try {
                    val result = response.use {
                        if (!it.isSuccessful) {
                            // 不回显服务器正文，防止异常页包含扫码密钥或访问凭据。
                            val code = if (url.endsWith("/pairings/claim") && it.code in setOf(404, 409, 410)) "PAIRING_UNAVAILABLE" else "HTTP_${it.code}"
                            throw ApiException(code, when (code) {
                                "PAIRING_UNAVAILABLE" -> "二维码已过期或已被领取，请重新生成"
                                "HTTP_404" -> "远程设备未注册或已离线"
                                "HTTP_429" -> "请求过于频繁，请稍后重试"
                                else -> "远程服务暂不可用（HTTP ${it.code}）"
                            })
                        }
                        val source = it.body.source()
                        if (source.request(65_537)) throw ApiException("INVALID_RESPONSE", "远程服务响应过大")
                        (Json.parseToJsonElement(source.readUtf8()) as? JsonObject)
                            ?: throw ApiException("INVALID_RESPONSE", "远程服务响应格式错误")
                    }
                    continuation.resumeWith(Result.success(result))
                } catch (failure: Exception) {
                    continuation.resumeWithException(if (failure is ApiException || failure is IOException) failure
                        else ApiException("INVALID_RESPONSE", "远程服务响应格式错误"))
                }
            }
        })
    }
    private fun JsonObject.string(key: String): String = (get(key) as? JsonPrimitive)?.contentOrNull
        ?: throw ApiException("INVALID_RESPONSE", "远程服务缺少必要信息")
}
