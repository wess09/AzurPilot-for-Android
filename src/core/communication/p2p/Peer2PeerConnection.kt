package com.azurpilot.ghio.remoteaccess

import com.azurpilot.ghio.core.communication.PeerTransport

/**
 * 已打开的 P2P 隧道；实现负责把帧映射到 DataChannel 消息。
 *
 * An opened P2P tunnel; implementations map frames onto DataChannel messages.
 */
internal interface Peer2PeerConnection : PeerTransport {
    /**
     * 发送一个完整帧；返回 false 表示通道已关闭。
     *
     * Sends one complete frame; false means the channel is already closed.
     */
    fun send(frame: TunnelFrame): Boolean

    /**
     * 设置远端帧回调；实现可能从任意线程调用。
     *
     * Sets the remote-frame callback; implementations may invoke it on any thread.
     */
    fun setFrameListener(listener: ((TunnelFrame) -> Unit)?)

}

