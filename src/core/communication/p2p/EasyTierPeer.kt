package com.azurpilot.ghio.remoteaccess

import android.content.Context
import android.os.Build
import android.util.Log
import com.azurpilot.ghio.BuildConfig
import com.azurpilot.ghio.core.communication.PeerSignaling
import com.azurpilot.ghio.core.communication.PeerTransport
import java.io.File
import java.io.IOException
import java.net.InetAddress
import java.net.ServerSocket
import java.security.MessageDigest
import java.security.SecureRandom
import kotlin.concurrent.thread
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import okio.ByteString.Companion.toByteString

/** Private, per-connection overlay. Only the paired AP can authenticate a rendezvous reply. */
class EasyTierPeer(private val context: Context) {
    // Native logs can contain network credentials or addresses. Only emit fixed event names.
    private fun tracePunches(process: Process, lane: Int) {
        thread(name = "EasyTier diagnostics", isDaemon = true) {
            try {
                var linesSeen = 0
                process.inputStream.bufferedReader().useLines { lines ->
                    for (line in lines) {
                        if (linesSeen++ < 8 || line.contains("ERROR") || line.contains("failed") ||
                            line.contains("unknown") || line.contains("invalid") || line.contains("Caused") ||
                            line.contains("expected") || line.contains("line ")
                        ) Log.i("AP-EasyTier", "#$lane native: ${line.take(240)}")
                        if ("udp_hole_punch" !in line) continue
                        when {
                            "hole punching get tunnel success" in line -> Log.i("AP-EasyTier", "#$lane UDP tunnel established")
                            "hole punching failed, no punch tunnel" in line -> Log.d("AP-EasyTier", "#$lane UDP attempt missed")
                            "hole punching failed, err:" in line -> Log.w("AP-EasyTier", "#$lane UDP attempt failed")
                            "found peer to do hole punching" in line -> Log.d("AP-EasyTier", "#$lane UDP peer discovered")
                        }
                    }
                }
            } catch (_: IOException) {
                // Closing the transport also closes the process pipe.
            }
        }
        thread(name = "EasyTier exit monitor", isDaemon = true) {
            try {
                val code = process.waitFor()
                Log.e("AP-EasyTier", "#$lane native process exited: $code")
            } catch (_: InterruptedException) {
                Thread.currentThread().interrupt()
            }
        }
    }

    suspend fun connect(token: String, signaling: PeerSignaling): List<PeerTransport> {
        require(token.isNotBlank())
        val key = token.encodeToByteArray().toByteString().sha256()
        fun sign(text: String): String = text.encodeToByteArray().toByteString().hmacSha256(key).hex()
        val nonce = ByteArray(16).also { SecureRandom().nextBytes(it) }.toByteString().hex()
        val offer = "et2:$nonce"
        Log.i("AP-EasyTier", "signaling offer")
        val answer = signaling.answer(signaling.offer("$offer:${sign(offer)}"))
        Log.i("AP-EasyTier", "signaling answer received")
        val parts = answer.split(':')
        require(parts.size == 5 && parts[0] == "et2")
        val payload = parts.subList(1, 4).joinToString(":")
        val proof = sign("answer:$nonce:$payload")
        require(MessageDigest.isEqual(proof.encodeToByteArray(), parts[4].encodeToByteArray()))
        val ports = parts[2].split(',').map { it.toInt() }
        require(ports.size in 1..4 && ports.distinct().size == ports.size && ports.all { it in 1..65535 })
        val seeds = parts[3].split(',')
        require(seeds.size in 1..4 && seeds.all { it.matches(Regex("""\d{1,3}(\.\d{1,3}){3}""")) })
        val opened = mutableListOf<PeerTransport>()
        try {
            withContext(Dispatchers.IO) {
                ports.forEachIndexed { index, port ->
                    val secret = sign("network:$nonce:${parts[1]}:$port")
                    try {
                        opened.add(startPeer(index + 1, secret, port, seeds))
                    } catch (failure: IOException) {
                        if (opened.isEmpty() && index == ports.lastIndex) throw failure
                    }
                }
            }
            return opened
        } catch (failure: Throwable) {
            Log.e("AP-EasyTier", "connect failed at native startup: ${failure::class.java.simpleName}")
            opened.forEach { it.close() }
            throw failure
        }
    }

    private fun startPeer(lane: Int, secret: String, port: Int, seeds: List<String>): PeerTransport {
        Log.i("AP-EasyTier", "#$lane start mesh")
        val name = secret.encodeToByteArray().toByteString().sha256().hex().take(32)
        var transport: PeerTransport? = null
        try {
            // 127.0.0.1 triggers SO_BINDTODEVICE on lo in upstream Linux builds.
            val local = ServerSocket(0, 1, InetAddress.getByName("127.0.0.2")).use { it.localPort }
            val mesh = MeshBootstrap()
            try {
                mesh.start(0, true)
                Log.i("AP-EasyTier", "#$lane mesh ready")
                val config = """
                    hostname = "AOS"
                    ipv4 = "10.181.0.2"
                    listeners = ["udp://0.0.0.0:0","tcp://0.0.0.0:0"]
                    stun_servers = ["162.159.207.0:3478", "74.125.250.129:19302"]
                    [network_identity]
                    network_name = "$name"
                    network_secret = "$secret"
                    [[peer]]
                    uri = "${mesh.uri}"
                    ${seeds.joinToString("\n") { "[[peer]]\nuri = \"tcp://$it:11010\"" }}
                    [[port_forward]]
                    bind_addr = "127.0.0.2:$local"
                    dst_addr = "10.181.0.1:$port"
                    proto = "tcp"
                    [flags]
                        enable_ipv6 = ${!BuildConfig.EASYTIER_IPV4_ONLY && lane !in setOf(2, 4)}
                        default_protocol = "${if (lane in setOf(3, 4)) "tcp" else "udp"}"
                    disable_tcp_hole_punching = false
                    disable_udp_hole_punching = false
                    disable_sym_hole_punching = false
                    no_tun = true
                    bind_device = false
                    p2p_only = false
                    disable_relay_data = false
                    [[acl.acl_v1.chains]]
                    name = "responses"
                    chain_type = 1
                    enabled = true
                    default_action = 2
                    [[acl.acl_v1.chains.rules]]
                    name = "ap"
                    enabled = true
                    priority = 100
                    action = 1
                    source_ips = ["10.181.0.1/32"]
                    source_ports = ["$port"]
                    protocol = 1
                """.trimIndent()
                val libs = File(context.applicationInfo.nativeLibraryDir)
                val nativeX86 = File(libs, "libeasytier_x86_64.so")
                val binary = if ("x86_64" in Build.SUPPORTED_64_BIT_ABIS && nativeX86.isFile)
                    nativeX86 else File(libs, "libeasytier.so")
                val builder = ProcessBuilder(binary.path, "-c", "/dev/stdin").redirectErrorStream(true)
                if (BuildConfig.EASYTIER_ONLY) {
                    builder.command().addAll(listOf("--console-log-level", "info"))
                } else {
                    builder.redirectOutput(File("/dev/null"))
                }
                val process = builder.start()
                    Log.i("AP-EasyTier", "#$lane native process started")
                transport = object : PeerTransport {
                    override val localUrl = "http://127.0.0.2:$local/"
                    override val isAlive get() = process.isAlive
                    override fun close() {
                        process.destroyForcibly()
                        mesh.stop()
                    }
                }
                if (BuildConfig.EASYTIER_ONLY) tracePunches(process, lane)
                process.outputStream.bufferedWriter().use { it.write(config) }
                Log.i("AP-EasyTier", "#$lane config sent, alive=${process.isAlive}")
            } finally {
                if (transport == null) mesh.stop()
            }
            return checkNotNull(transport)
        } catch (failure: Throwable) {
            transport?.close()
            throw failure
        }
    }
}
