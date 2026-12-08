package com.azurpilot.ghio.core.keepalive

import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioTrack
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import timber.log.Timber

/**
 * 静音保活音频播放器：循环播放全 0 数据且音量为 0，向系统传递媒体活动信号。
 *
 * Silent looping AudioTrack keep-alive helper playing all-zero samples at zero volume.
 */
class KeepAliveAudioPlayer {
    private val lock = Any()
    private var audioTrack: AudioTrack? = null
    private val _isPlaying = MutableStateFlow(false)
    val isPlaying: StateFlow<Boolean> = _isPlaying.asStateFlow()

    fun start() {
        synchronized(lock) {
            if (audioTrack != null && _isPlaying.value) return
            stopInternal()
            try {
                val sampleRate = 44100
                val channelConfig = AudioFormat.CHANNEL_OUT_MONO
                val encoding = AudioFormat.ENCODING_PCM_16BIT
                val minBuf = AudioTrack.getMinBufferSize(sampleRate, channelConfig, encoding)
                val bufferSize = maxOf(minBuf, sampleRate * 2)
                val track = AudioTrack.Builder()
                    .setAudioAttributes(
                        AudioAttributes.Builder()
                            .setUsage(AudioAttributes.USAGE_MEDIA)
                            .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
                            .build(),
                    )
                    .setAudioFormat(
                        AudioFormat.Builder()
                            .setEncoding(encoding)
                            .setSampleRate(sampleRate)
                            .setChannelMask(channelConfig)
                            .build(),
                    )
                    .setBufferSizeInBytes(bufferSize)
                    .setTransferMode(AudioTrack.MODE_STATIC)
                    .build()
                track.write(ByteArray(bufferSize), 0, bufferSize)
                track.setVolume(0.0f)
                track.setLoopPoints(0, bufferSize / 2, -1)
                track.play()
                audioTrack = track
                _isPlaying.value = true
                Timber.d("KeepAliveAudioPlayer started")
            } catch (e: Exception) {
                Timber.e(e, "KeepAliveAudioPlayer start failed")
                stopInternal()
            }
        }
    }

    fun stop() = synchronized(lock) { stopInternal() }

    fun ensurePlaying() {
        synchronized(lock) {
            val track = audioTrack
            if (track == null || track.playState != AudioTrack.PLAYSTATE_PLAYING) start()
        }
    }

    private fun stopInternal() {
        val track = audioTrack
        audioTrack = null
        _isPlaying.value = false
        if (track != null) {
            runCatching {
                if (track.playState == AudioTrack.PLAYSTATE_PLAYING) track.stop()
                track.release()
            }.onFailure { Timber.w(it, "KeepAliveAudioPlayer stop failed") }
        }
    }
}
