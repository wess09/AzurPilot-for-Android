package com.azurpilot.ghio

import android.content.Context
import android.media.MediaCodec
import android.media.MediaFormat
import android.os.SystemClock.elapsedRealtime
import android.view.Surface
import com.azurpilot.ghio.remoteaccess.EasyTierPeer
import io.flutter.view.TextureRegistry
import java.io.Closeable
import java.net.DatagramPacket
import java.net.DatagramSocket
import java.net.InetSocketAddress
import java.net.SocketTimeoutException
import java.nio.ByteBuffer
import java.util.ArrayDeque
import java.util.concurrent.atomic.AtomicBoolean
import javax.crypto.AEADBadTagException
import javax.crypto.Cipher
import javax.crypto.spec.GCMParameterSpec
import javax.crypto.spec.SecretKeySpec
import kotlin.concurrent.thread
import okio.ByteString.Companion.decodeHex
import okio.ByteString.Companion.toByteString

/** A single texture and authenticated datagram session per foreground player. */
internal class EmulatorPlayer(
    context: Context, val entry: TextureRegistry.SurfaceTextureEntry,
    rootHex: String, payload: String,
) : Closeable {
    private val root = rootHex.decodeHex()
    private fun derive(label: String) = label.encodeToByteArray().toByteString().hmacSha256(root)
    private val tx = SecretKeySpec(derive("input").toByteArray(), "AES")
    private val rx = SecretKeySpec(derive("video").toByteArray(), "AES")
    private val peer = EasyTierPeer(context.applicationContext)
    private val port = payload.split(':', limit = 3)[1].toInt()
    private val hosts = payload.split(':', limit = 3)[2].split(',').filter { ':' in it }
    private val surface = Surface(entry.surfaceTexture())
    private val closed = AtomicBoolean()
    private val refresh = AtomicBoolean(true)
    private val decoder = AvcRenderer(surface)
    @Volatile private var path = "连接中"
    @Volatile private var error = ""
    @Volatile private var loss = 0
    @Volatile private var size = listOf(0, 0)
    private var serial = 0L
    private var ack = 0
    private var current = ByteArray(2)
    private val queue = ArrayDeque<ByteArray>()
    private var moving = false

    fun status() = mapOf("size" to size, "path" to path, "error" to error)

    @Synchronized fun input(points: List<Int>, key: Int, move: Boolean) {
        require(points.size % 3 == 0 && points.size <= 30)
        val buf = ByteBuffer.allocate(2 + points.size / 3 * 5)
        buf.put(key.toByte()).put((points.size / 3).toByte())
        points.chunked(3).forEach { (id, x, y) -> buf.put(id.toByte()).putShort(x.toShort()).putShort(y.toShort()) }
        if (moving && move && queue.size > 1) queue.removeLast()
        moving = move
        if (queue.size >= 48) {
            error = "操作积压，请重新连接"
            return
        }
        queue.add(buf.array())
    }

    @Synchronized private fun accept(id: Int) {
        if (id == ack + 1 && queue.isNotEmpty()) {
            current = queue.removeFirst()
            ack = id
        }
    }

    @Synchronized private fun command(stop: Boolean): ByteArray {
        val state = queue.peekFirst() ?: current
        val plain = ByteBuffer.allocate(6 + state.size)
        plain.putInt(if (queue.isEmpty()) ack else ack + 1)
            .put(state[0]).put(loss.toByte()).put(state[1])
            .put((if (stop) 2 else if (refresh.get()) 1 else 0).toByte())
            .put(state, 2, state.size - 2)
        val nonce = ByteBuffer.allocate(12).putInt(0).putLong(++serial).array()
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.ENCRYPT_MODE, tx, GCMParameterSpec(128, nonce))
        return nonce + cipher.doFinal(plain.array())
    }

    fun start() = thread(name = "AP emulator video", isDaemon = true) {
        try {
            DatagramSocket().use { socket ->
                socket.receiveBufferSize = 2 shl 20
                socket.soTimeout = 8
                peer.media(derive("overlay").hex(), port).use { overlay ->
                    val relay = InetSocketAddress("127.0.0.2", java.net.URI(overlay.localUrl).port)
                    val v6 = hosts.map { InetSocketAddress(it, port) }
                    fun send(stop: Boolean, probe: Boolean) {
                        val data = command(stop)
                        if (path != "IPv6 UDP" || probe || stop) {
                            socket.send(DatagramPacket(data, data.size, relay))
                        }
                        if (path == "IPv6 UDP" || probe || stop) {
                            v6.forEach { runCatching { socket.send(DatagramPacket(data, data.size, it)) } }
                        }
                    }
                    val data = ByteArray(1500)
                    val cipher = Cipher.getInstance("AES/GCM/NoPadding")
                    var last = elapsedRealtime()
                    var next = 0L
                    var probeAt = 0L
                    var connected = false
                    var newestAck = 0L
                    var report = last
                    var received = 0
                    var missed = 0
                    var highest = 0L
                    try {
                        while (!closed.get() && error.isEmpty()) {
                            val now = elapsedRealtime()
                            check(now - last < if (connected) 3500 else 22000) { "远控无响应，请检查模拟器和网络" }
                            if (now - last > 700) path = "连接中"
                            if (now >= next) {
                                send(false, now >= probeAt)
                                if (now >= probeAt) probeAt = now + 300
                                next = now + if (connected) 16 else 80
                            }
                            decoder.drain()
                            val packet = DatagramPacket(data, data.size)
                            try { socket.receive(packet) } catch (_: SocketTimeoutException) { continue }
                            if (packet.length < 29) continue
                            cipher.init(Cipher.DECRYPT_MODE, rx, GCMParameterSpec(128, data, 0, 12))
                            val msg = try { ByteBuffer.wrap(cipher.doFinal(data, 12, packet.length - 12)) }
                                catch (_: AEADBadTagException) { continue }
                            val seq = ByteBuffer.wrap(data).getLong(4)
                            if (seq > highest) {
                                missed += (seq - highest - 1).coerceAtMost(1000).toInt()
                                highest = seq
                            } else if (missed > 0) missed--
                            received++
                            if (now - report > 1000) {
                                loss = 100 * missed / (missed + received)
                                missed = 0
                                received = 0
                                report = now
                            }
                            when (msg.get().toInt().toChar()) {
                                'A' -> if (seq > newestAck) {
                                    newestAck = seq
                                    connected = true
                                    last = now
                                    accept(msg.int)
                                    path = when (msg.get().toInt()) {
                                        6 -> "IPv6 UDP"
                                        4 -> "EasyTier P2P"
                                        else -> "TCP 中转"
                                    }
                                }
                                'V' -> video(msg)
                            }
                        }
                    } finally {
                        repeat(3) { runCatching { send(true, true) } }
                    }
                }
            }
        } catch (e: Exception) {
            if (!closed.get()) error = if (e is IllegalStateException && e.message?.startsWith("远控") == true)
                e.message.orEmpty() else "远控连接失败 (${e.javaClass.simpleName})"
        } finally {
            decoder.close()
            surface.release()
        }
    }

    private var frame = 0
    private var parts = arrayOfNulls<ByteArray>(0)
    private var remaining = 0
    private fun video(msg: ByteBuffer) {
        val id = msg.int
        val index = msg.short.toInt()
        val count = msg.short.toInt()
        val w = msg.short.toInt()
        val h = msg.short.toInt()
        val key = msg.get().toInt() != 0
        if (id < frame || count !in 1..1500 || index !in 0 until count) return
        if (id > frame) {
            if (remaining > 0 || id != frame + 1) refresh.set(true)
            frame = id
            remaining = count
            parts = arrayOfNulls(count)
        }
        if (parts.size != count || parts[index] != null) return
        parts[index] = ByteArray(msg.remaining()).also { msg.get(it) }
        if (--remaining != 0 || refresh.get() && !key) return
        val ok = decoder.submit(w, h, key, parts)
        refresh.set(!ok)
        if (ok && size != listOf(w, h)) size = listOf(w, h)
    }

    override fun close() {
        if (closed.compareAndSet(false, true)) entry.release()
    }
}

private class AvcRenderer(private val surface: Surface) : Closeable {
    private var codec: MediaCodec? = null
    private var width = 0
    private var height = 0
    private val info = MediaCodec.BufferInfo()

    fun drain() {
        val c = codec ?: return
        while (true) {
            val index = c.dequeueOutputBuffer(info, 0)
            if (index == MediaCodec.INFO_TRY_AGAIN_LATER) return
            if (index >= 0) c.releaseOutputBuffer(index, true)
        }
    }

    fun submit(w: Int, h: Int, key: Boolean, parts: Array<ByteArray?>): Boolean {
        if (w != width || h != height) {
            if (!key) return false
            close()
            width = w
            height = h
            val format = MediaFormat.createVideoFormat("video/avc", w, h)
            format.setInteger(MediaFormat.KEY_MAX_INPUT_SIZE, 2 shl 20)
            codec = MediaCodec.createDecoderByType("video/avc")
            codec!!.configure(format, surface, null, 0)
            codec!!.start()
        }
        val c = codec ?: return false
        val index = c.dequeueInputBuffer(2000)
        if (index < 0) return false
        val input = requireNotNull(c.getInputBuffer(index))
        input.clear()
        parts.forEach { input.put(requireNotNull(it)) }
        c.queueInputBuffer(index, 0, input.position(), System.nanoTime() / 1000, 0)
        drain()
        return true
    }

    override fun close() {
        codec?.release()
        codec = null
    }
}
