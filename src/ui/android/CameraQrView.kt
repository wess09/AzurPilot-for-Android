package com.azurpilot.ghio.ui

import android.content.Context
import android.graphics.Bitmap
import android.os.SystemClock
import android.util.Size
import android.view.View
import androidx.camera.core.Camera
import androidx.camera.core.CameraSelector
import androidx.camera.core.FocusMeteringAction
import androidx.camera.core.ImageAnalysis
import androidx.camera.core.Preview
import androidx.camera.core.resolutionselector.AspectRatioStrategy
import androidx.camera.core.resolutionselector.ResolutionSelector
import androidx.camera.core.resolutionselector.ResolutionStrategy
import androidx.camera.lifecycle.ProcessCameraProvider
import androidx.camera.view.PreviewView
import androidx.lifecycle.LifecycleOwner
import com.google.zxing.BinaryBitmap
import com.google.zxing.PlanarYUVLuminanceSource
import com.google.zxing.ReaderException
import com.google.zxing.common.HybridBinarizer
import com.google.zxing.qrcode.QRCodeReader
import com.google.zxing.qrcode.detector.Detector
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory
import java.io.ByteArrayOutputStream
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean
import kotlin.math.atan2
import kotlin.math.cos
import kotlin.math.hypot
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sin

/** Flutter 平台视图只提供相机视频，所有操作界面由 Flutter 绘制。 / Platform view supplies camera video only; Flutter draws all controls. */
class CameraQrViewFactory(private val context: Context, private val owner: LifecycleOwner, private val detected: (Map<String, Any>) -> Unit) :
    PlatformViewFactory(StandardMessageCodec.INSTANCE) {
    private var activeView: CameraQrView? = null

    override fun create(context: Context, viewId: Int, args: Any?): PlatformView {
        val created = CameraQrView(this.context, owner, detected) { view ->
            if (activeView === view) activeView = null
        }
        activeView = created
        return created
    }

    fun setTorch(enabled: Boolean): Boolean = activeView?.setTorch(enabled) ?: false
    fun setZoom(ratio: Float): Double = activeView?.setZoom(ratio) ?: 1.0
    fun getZoomRange(): Map<String, Double> = activeView?.getZoomRange() ?: mapOf("min" to 1.0, "max" to 4.0, "current" to 1.0)
    fun focusAt(nx: Float, ny: Float): Boolean = activeView?.focusAt(nx, ny) ?: false
    fun setExposure(index: Int): Int = activeView?.setExposure(index) ?: 0
    fun getExposureRange(): Map<String, Int> = activeView?.getExposureRange() ?: mapOf("min" to 0, "max" to 0, "current" to 0)
}

/** 单一二维码识别链路；只输出 AP 配对协议，不保留图像或密钥。 / Single QR path emitting AP pairing payloads without retaining images or secrets. */
private class CameraQrView(
    context: Context,
    owner: LifecycleOwner,
    detected: (Map<String, Any>) -> Unit,
    private val onDispose: (CameraQrView) -> Unit,
) : PlatformView {
    private val view = PreviewView(context).apply {
        // 使用 COMPATIBLE (TextureView) 让 Flutter 的毛玻璃与圆角遮罩可以稳定叠加在相机画面上。
        implementationMode = PreviewView.ImplementationMode.COMPATIBLE
        scaleType = PreviewView.ScaleType.FILL_CENTER
    }
    private val executor = Executors.newSingleThreadExecutor()
    private val delivered = AtomicBoolean()
    private var disposed = false
    private var provider: ProcessCameraProvider? = null
    private var camera: Camera? = null
    private var pendingPayload: String? = null
    private var pendingSinceMs = 0L
    private var lastSeenMs = 0L
    private var lastAutoZoomMs = 0L
    private var lastManualZoomMs = 0L
    private var lastAutoExpMs = 0L
    private var lastManualExpMs = 0L
    private var frameIndex = 0
    @Volatile private var viewWidth = 0f
    @Volatile private var viewHeight = 0f
    private val preview = Preview.Builder()
        .setResolutionSelector(
            ResolutionSelector.Builder()
                .setAspectRatioStrategy(AspectRatioStrategy.RATIO_4_3_FALLBACK_AUTO_STRATEGY)
                .build()
        )
        .build()
    private val analysis = ImageAnalysis.Builder()
        .setBackpressureStrategy(ImageAnalysis.STRATEGY_KEEP_ONLY_LATEST)
        .setResolutionSelector(
            ResolutionSelector.Builder()
                .setAspectRatioStrategy(AspectRatioStrategy.RATIO_4_3_FALLBACK_AUTO_STRATEGY)
                .setResolutionStrategy(
                    ResolutionStrategy(
                        Size(1440, 1080),
                        ResolutionStrategy.FALLBACK_RULE_CLOSEST_HIGHER_THEN_LOWER,
                    )
                )
                .build()
        )
        .build()
    init {
        view.addOnLayoutChangeListener { _, l, t, r, b, _, _, _, _ ->
            viewWidth = (r - l).toFloat()
            viewHeight = (b - t).toFloat()
        }
        preview.surfaceProvider = view.surfaceProvider
        val reader = QRCodeReader()
        analysis.setAnalyzer(executor) { image ->
            try {
                val vw = viewWidth
                val vh = viewHeight
                if (!delivered.get() && vw > 0f && vh > 0f) {
                    val plane = image.planes[0]
                    val buffer = plane.buffer.duplicate()
                    val imgW = image.width
                    val imgH = image.height
                    // 仅拷贝并解码画面中心 ROI，配合块拷贝大幅提升帧率。
                    val roiSide = (min(imgW, imgH) * 0.72f).toInt().coerceAtLeast(1)
                    val roiLeft = ((imgW - roiSide) / 2).coerceIn(0, imgW - 1)
                    val roiTop = ((imgH - roiSide) / 2).coerceIn(0, imgH - 1)
                    val roiW = roiSide.coerceAtMost(imgW - roiLeft)
                    val roiH = roiSide.coerceAtMost(imgH - roiTop)
                    val roiPixels = ByteArray(roiW * roiH)
                    val rowStride = plane.rowStride
                    val pixelStride = plane.pixelStride
                    if (pixelStride == 1) {
                        for (y in 0 until roiH) {
                            buffer.position((roiTop + y) * rowStride + roiLeft)
                            buffer.get(roiPixels, y * roiW, roiW)
                        }
                    } else {
                        for (y in 0 until roiH) {
                            val base = (roiTop + y) * rowStride + roiLeft * pixelStride
                            for (x in 0 until roiW) {
                                roiPixels[y * roiW + x] = buffer.get(base + x * pixelStride)
                            }
                        }
                    }
                    val source = PlanarYUVLuminanceSource(roiPixels, roiW, roiH, 0, 0, roiW, roiH, false)
                    val now = SystemClock.elapsedRealtime()
                    // 实时高光保护测光：采样中心 ROI 亮度，若白色过曝裁剪则自动压低曝光补偿，让屏幕二维码清晰可读。
                    if (now - lastAutoExpMs > 280L && now - lastManualExpMs > 4000L) {
                        var sum = 0L
                        var clipped = 0
                        var samples = 0
                        var idx = 0
                        while (idx < roiPixels.size) {
                            val lum = roiPixels[idx].toInt() and 0xFF
                            sum += lum
                            if (lum >= 240) clipped++
                            samples++
                            idx += 32
                        }
                        if (samples > 0) {
                            val clippedRatio = clipped.toFloat() / samples
                            val meanLum = sum.toFloat() / samples
                            if (clippedRatio > 0.16f || (meanLum < 72f)) {
                                lastAutoExpMs = now
                                context.mainExecutor.execute {
                                    val es = camera?.cameraInfo?.exposureState
                                    if (!disposed && es != null && es.isExposureCompensationSupported) {
                                        val cur = es.exposureCompensationIndex
                                        val range = es.exposureCompensationRange
                                        val next = if (clippedRatio > 0.16f) {
                                            (cur - 2).coerceAtLeast(range.lower)
                                        } else if (cur < 0) {
                                            (cur + 1).coerceAtMost(0)
                                        } else {
                                            cur
                                        }
                                        if (next != cur) camera?.cameraControl?.setExposureCompensationIndex(next)
                                    }
                                }
                            }
                        }
                    }
                    val binary = BinaryBitmap(HybridBinarizer(source))
                    val result = try {
                        reader.decode(binary)
                    } catch (e: ReaderException) {
                        // 解码失败时隔帧探测二维码定位点，若目标太小则自动拉近变焦（系统会自动切换长焦/主摄）。
                        frameIndex++
                        val now = SystemClock.elapsedRealtime()
                        if (frameIndex % 2 == 0 && now - lastAutoZoomMs > 900L && now - lastManualZoomMs > 2200L) {
                            try {
                                val detected = Detector(binary.blackMatrix).detect()
                                val pts = detected.points
                                if (pts.size >= 3) {
                                    val span = max(
                                        hypot(pts[2].x - pts[1].x, pts[2].y - pts[1].y),
                                        hypot(pts[0].x - pts[1].x, pts[0].y - pts[1].y),
                                    )
                                    if (span in 12f..(min(roiW, roiH) * 0.24f)) {
                                        lastAutoZoomMs = now
                                        context.mainExecutor.execute {
                                            val current = camera?.cameraInfo?.zoomState?.value?.zoomRatio ?: 1.0f
                                            if (current < 2.2f) setZoomInternal((current * 1.45f).coerceAtMost(2.5f))
                                        }
                                    }
                                }
                            } catch (_: Exception) { /* 未检测到定位点 */ }
                        }
                        throw e
                    }
                    val payload = result.text
                    if (payload.matches(Regex("^azurpilot://pair\\?secret=[a-f0-9]{32}$"))) {
                        val imgWf = imgW.toFloat()
                        val imgHf = imgH.toFloat()
                        val rotation = image.imageInfo.rotationDegrees
                        val points = result.resultPoints.orEmpty().filterNotNull()
                        fun rotatePoint(x: Float, y: Float): Pair<Float, Float> = when (rotation) {
                            90 -> (imgHf - y) to x
                            180 -> (imgWf - x) to (imgHf - y)
                            270 -> y to (imgWf - x)
                            else -> x to y
                        }
                        val rotW = if (rotation == 90 || rotation == 270) imgHf else imgWf
                        val rotH = if (rotation == 90 || rotation == 270) imgWf else imgHf
                        val rotatedPts = points.map { rotatePoint(it.x + roiLeft, it.y + roiTop) }
                        val scale = max(vw / rotW, vh / rotH)
                        val offsetX = (vw - rotW * scale) / 2f
                        val offsetY = (vh - rotH * scale) / 2f
                        val viewPts = rotatedPts.map { (rx, ry) ->
                            (rx * scale + offsetX) to (ry * scale + offsetY)
                        }
                        val cx: Float
                        val cy: Float
                        val side: Float
                        val angleRad: Float
                        if (viewPts.size >= 3) {
                            // ZXing 顺序：0=左下, 1=左上, 2=右上
                            val bl = viewPts[0]
                            val tl = viewPts[1]
                            val tr = viewPts[2]
                            angleRad = atan2(tr.second - tl.second, tr.first - tl.first)
                            cx = (bl.first + tr.first) / 2f
                            cy = (bl.second + tr.second) / 2f
                            val edgeTop = hypot(tr.first - tl.first, tr.second - tl.second)
                            val edgeLeft = hypot(bl.first - tl.first, bl.second - tl.second)
                            side = max(edgeTop, edgeLeft).coerceAtLeast(28f) * 1.24f
                        } else if (viewPts.isNotEmpty()) {
                            var minX = Float.MAX_VALUE
                            var minY = Float.MAX_VALUE
                            var maxX = -Float.MAX_VALUE
                            var maxY = -Float.MAX_VALUE
                            for ((vx, vy) in viewPts) {
                                minX = min(minX, vx)
                                minY = min(minY, vy)
                                maxX = max(maxX, vx)
                                maxY = max(maxY, vy)
                            }
                            cx = (minX + maxX) / 2f
                            cy = (minY + maxY) / 2f
                            side = max(maxX - minX, maxY - minY).coerceAtLeast(28f) * 1.24f
                            angleRad = 0f
                        } else {
                            cx = vw / 2f
                            cy = vh / 2f
                            side = min(vw, vh) * 0.45f
                            angleRad = 0f
                        }
                        val nx = cx / vw
                        val ny = cy / vh
                        // 只识别靠近扫描框区域的二维码，且需稳定停留 >= 300ms 才确认锁定。
                        val now = SystemClock.elapsedRealtime()
                        if (nx in 0.24f..0.76f && ny in 0.22f..0.68f) {
                            if (payload != pendingPayload) {
                                pendingPayload = payload
                                pendingSinceMs = now
                            }
                            lastSeenMs = now
                            if (now - pendingSinceMs >= 300L && delivered.compareAndSet(false, true)) {
                                val vLeft = cx - side / 2f
                                val vTop = cy - side / 2f
                                val vRight = cx + side / 2f
                                val vBottom = cy + side / 2f
                                // 直接从当前解码帧的 Y 通道裁剪并扶正二维码，确保坐标与图像 100% 同一帧。
                                val rcx = (cx - offsetX) / scale
                                val rcy = (cy - offsetY) / scale
                                val imgSide = side / scale
                                val cosA = cos(angleRad)
                                val sinA = sin(angleRad)
                                val outSize = 192
                                val argb = IntArray(outSize * outSize)
                                for (oy in 0 until outSize) {
                                    val v = (oy / outSize.toFloat()) - 0.5f
                                    for (ox in 0 until outSize) {
                                        val u = (ox / outSize.toFloat()) - 0.5f
                                        val rx = rcx + (u * cosA - v * sinA) * imgSide
                                        val ry = rcy + (u * sinA + v * cosA) * imgSide
                                        val ix: Int
                                        val iy: Int
                                        when (rotation) {
                                            90 -> { ix = ry.toInt(); iy = (imgHf - rx).toInt() }
                                            180 -> { ix = (imgWf - rx).toInt(); iy = (imgHf - ry).toInt() }
                                            270 -> { ix = (imgWf - ry).toInt(); iy = rx.toInt() }
                                            else -> { ix = rx.toInt(); iy = ry.toInt() }
                                        }
                                        val sx = ix.coerceIn(roiLeft, roiLeft + roiW - 1) - roiLeft
                                        val sy = iy.coerceIn(roiTop, roiTop + roiH - 1) - roiTop
                                        val lum = roiPixels[sy * roiW + sx].toInt() and 0xFF
                                        argb[oy * outSize + ox] = (0xFF shl 24) or (lum shl 16) or (lum shl 8) or lum
                                    }
                                }
                                val cropped = Bitmap.createBitmap(argb, outSize, outSize, Bitmap.Config.ARGB_8888)
                                val out = ByteArrayOutputStream()
                                cropped.compress(Bitmap.CompressFormat.JPEG, 90, out)
                                cropped.recycle()
                                val jpegBytes = out.toByteArray()
                                val data = mapOf<String, Any>(
                                    "payload" to payload,
                                    "left" to (vLeft / vw).toDouble(),
                                    "top" to (vTop / vh).toDouble(),
                                    "right" to (vRight / vw).toDouble(),
                                    "bottom" to (vBottom / vh).toDouble(),
                                    "angle" to angleRad.toDouble(),
                                    "image" to jpegBytes,
                                )
                                context.mainExecutor.execute {
                                    if (!disposed) detected(data)
                                }
                            }
                        } else if (pendingPayload != null && now - lastSeenMs > 250L) {
                            pendingPayload = null
                        }
                    }
                }
            } catch (_: ReaderException) {
                /* 未读到二维码时继续分析下一帧；若离开超过 250ms 则重置 0.3s 确认计时。 */
                if (pendingPayload != null && SystemClock.elapsedRealtime() - lastSeenMs > 250L) {
                    pendingPayload = null
                }
            }
            finally { reader.reset(); image.close() }
        }
        val future = ProcessCameraProvider.getInstance(context)
        future.addListener({
            if (!disposed) {
                provider = future.get()
                camera = provider!!.bindToLifecycle(owner, CameraSelector.DEFAULT_BACK_CAMERA, preview, analysis)
            }
        }, context.mainExecutor)
    }
    fun setTorch(enabled: Boolean): Boolean {
        val current = camera ?: return false
        if (disposed || !current.cameraInfo.hasFlashUnit()) return false
        current.cameraControl.enableTorch(enabled)
        return enabled
    }

    private fun setZoomInternal(ratio: Float): Double {
        val current = camera ?: return 1.0
        if (disposed) return 1.0
        val zs = current.cameraInfo.zoomState.value
        val minZ = zs?.minZoomRatio ?: 1.0f
        val maxZ = min(zs?.maxZoomRatio ?: 4.0f, 8.0f)
        val clamped = ratio.coerceIn(minZ, maxZ)
        current.cameraControl.setZoomRatio(clamped)
        return clamped.toDouble()
    }

    fun setZoom(ratio: Float): Double {
        lastManualZoomMs = SystemClock.elapsedRealtime()
        return setZoomInternal(ratio)
    }

    fun getZoomRange(): Map<String, Double> {
        val zs = camera?.cameraInfo?.zoomState?.value
        return mapOf(
            "min" to (zs?.minZoomRatio ?: 1.0f).toDouble(),
            "max" to min(zs?.maxZoomRatio ?: 4.0f, 8.0f).toDouble(),
            "current" to (zs?.zoomRatio ?: 1.0f).toDouble(),
        )
    }

    fun focusAt(nx: Float, ny: Float): Boolean {
        val current = camera ?: return false
        if (disposed || viewWidth <= 0f || viewHeight <= 0f) return false
        val point = view.meteringPointFactory.createPoint(nx * viewWidth, ny * viewHeight)
        val action = FocusMeteringAction.Builder(
            point,
            FocusMeteringAction.FLAG_AF or FocusMeteringAction.FLAG_AE,
        ).build()
        current.cameraControl.startFocusAndMetering(action)
        return true
    }

    fun setExposure(index: Int): Int {
        val current = camera ?: return 0
        if (disposed) return 0
        lastManualExpMs = SystemClock.elapsedRealtime()
        val es = current.cameraInfo.exposureState
        if (!es.isExposureCompensationSupported) return 0
        val range = es.exposureCompensationRange
        val clamped = index.coerceIn(range.lower, range.upper)
        current.cameraControl.setExposureCompensationIndex(clamped)
        return clamped
    }

    fun getExposureRange(): Map<String, Int> {
        val es = camera?.cameraInfo?.exposureState
        if (es == null || !es.isExposureCompensationSupported) {
            return mapOf("min" to 0, "max" to 0, "current" to 0)
        }
        val range = es.exposureCompensationRange
        return mapOf(
            "min" to range.lower,
            "max" to range.upper,
            "current" to es.exposureCompensationIndex,
        )
    }

    override fun getView(): View = view
    override fun dispose() {
        disposed = true
        onDispose(this)
        camera = null
        analysis.clearAnalyzer()
        provider?.unbind(preview, analysis)
        executor.shutdown()
    }
}
