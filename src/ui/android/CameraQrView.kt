package com.azurpilot.ghio.ui

import android.content.Context
import android.view.View
import androidx.camera.core.CameraSelector
import androidx.camera.core.ImageAnalysis
import androidx.camera.core.Preview
import androidx.camera.lifecycle.ProcessCameraProvider
import androidx.camera.view.PreviewView
import androidx.lifecycle.LifecycleOwner
import com.google.zxing.BinaryBitmap
import com.google.zxing.DecodeHintType
import com.google.zxing.PlanarYUVLuminanceSource
import com.google.zxing.ReaderException
import com.google.zxing.common.HybridBinarizer
import com.google.zxing.qrcode.QRCodeReader
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean

/** Flutter 平台视图只提供相机视频，所有操作界面由 Flutter 绘制。 / Platform view supplies camera video only; Flutter draws all controls. */
class CameraQrViewFactory(private val context: Context, private val owner: LifecycleOwner, private val detected: (String) -> Unit) :
    PlatformViewFactory(StandardMessageCodec.INSTANCE) {
    override fun create(context: Context, viewId: Int, args: Any?): PlatformView = CameraQrView(this.context, owner, detected)
}

/** 单一二维码识别链路；只输出 AP 配对协议，不保留图像或密钥。 / Single QR path emitting AP pairing payloads without retaining images or secrets. */
private class CameraQrView(context: Context, owner: LifecycleOwner, detected: (String) -> Unit) : PlatformView {
    private val view = PreviewView(context)
    private val executor = Executors.newSingleThreadExecutor()
    private val delivered = AtomicBoolean()
    private var disposed = false
    private var provider: ProcessCameraProvider? = null
    private val preview = Preview.Builder().build()
    private val analysis = ImageAnalysis.Builder().setBackpressureStrategy(ImageAnalysis.STRATEGY_KEEP_ONLY_LATEST).build()
    init {
        preview.surfaceProvider = view.surfaceProvider
        val reader = QRCodeReader()
        analysis.setAnalyzer(executor) { image ->
            try {
                if (!delivered.get()) {
                    val plane = image.planes[0]
                    val buffer = plane.buffer.duplicate()
                    val pixels = ByteArray(image.width * image.height)
                    for (y in 0 until image.height) for (x in 0 until image.width) {
                        pixels[y * image.width + x] = buffer.get(y * plane.rowStride + x * plane.pixelStride)
                    }
                    val source = PlanarYUVLuminanceSource(pixels, image.width, image.height, 0, 0, image.width, image.height, false)
                    val payload = reader.decode(BinaryBitmap(HybridBinarizer(source)), mapOf(DecodeHintType.TRY_HARDER to true)).text
                    if (payload.matches(Regex("^azurpilot://pair\\?secret=[a-f0-9]{32}$")) && delivered.compareAndSet(false, true)) {
                        context.mainExecutor.execute { if (!disposed) detected(payload) }
                    }
                }
            } catch (_: ReaderException) { /* 未读到二维码时继续分析下一帧。 */ }
            finally { reader.reset(); image.close() }
        }
        val future = ProcessCameraProvider.getInstance(context)
        future.addListener({
            if (!disposed) {
                provider = future.get()
                provider!!.bindToLifecycle(owner, CameraSelector.DEFAULT_BACK_CAMERA, preview, analysis)
            }
        }, context.mainExecutor)
    }
    override fun getView(): View = view
    override fun dispose() { disposed = true; analysis.clearAnalyzer(); provider?.unbind(preview, analysis); executor.shutdown() }
}
