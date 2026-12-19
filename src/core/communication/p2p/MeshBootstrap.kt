package com.azurpilot.ghio.remoteaccess

import fi.iki.elonen.NanoHTTPD
import fi.iki.elonen.NanoWSD
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.Response as HttpResponse
import okhttp3.WebSocket as RemoteSocket
import okhttp3.WebSocketListener
import okio.ByteString
import okio.ByteString.Companion.toByteString
import java.io.IOException
import java.util.UUID

/**
 * The static executable has no Android DNS resolver. Let OkHttp resolve the registry
 * and verify its TLS certificate. Only EasyTier discovery frames traverse this bridge.
 */
internal class MeshBootstrap : NanoWSD("127.0.0.1", 0) {
    private val path = "/" + UUID.randomUUID()
    val uri get() = "ws://127.0.0.1:$listeningPort$path"
    private val client = OkHttpClient.Builder().followRedirects(false).build()

    override fun openWebSocket(session: NanoHTTPD.IHTTPSession) = object : WebSocket(session) {
        private var upstream: RemoteSocket? = null

        override fun onOpen() {
            if (session.uri != path) return finish()
            val request = Request.Builder().url("wss://remote.azurpilot.com/mesh").build()
            upstream = client.newWebSocket(request, object : WebSocketListener() {
                override fun onMessage(webSocket: RemoteSocket, bytes: ByteString) {
                    try {
                        send(bytes.toByteArray())
                    } catch (_: IOException) {
                        webSocket.cancel()
                    }
                }
                override fun onFailure(webSocket: RemoteSocket, t: Throwable, response: HttpResponse?) = finish()
                override fun onClosing(webSocket: RemoteSocket, code: Int, reason: String) = finish()
            })
        }

        private fun finish() {
            upstream?.cancel()
            runCatching { close(WebSocketFrame.CloseCode.NormalClosure, "", false) }
        }

        override fun onMessage(frame: WebSocketFrame) {
            if (frame.opCode == WebSocketFrame.OpCode.Binary &&
                upstream?.send(frame.binaryPayload.toByteString()) != true) finish()
        }
        override fun onClose(code: WebSocketFrame.CloseCode?, reason: String?, initiatedByRemote: Boolean) {
            upstream?.cancel()
        }
        override fun onPong(frame: WebSocketFrame) = Unit
        override fun onException(exception: IOException) { upstream?.cancel() }
    }

    override fun stop() {
        super.stop()
        client.dispatcher.cancelAll()
        client.connectionPool.evictAll()
    }
}
