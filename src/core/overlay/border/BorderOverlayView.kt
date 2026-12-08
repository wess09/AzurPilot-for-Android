package com.azurpilot.ghio.core.overlay.border

import android.animation.ValueAnimator
import android.annotation.SuppressLint
import android.content.Context
import android.graphics.Canvas
import android.graphics.Matrix
import android.graphics.Paint
import android.graphics.Path
import android.graphics.RectF
import android.graphics.SweepGradient
import android.os.Build
import android.view.RoundedCorner
import android.view.View
import android.view.WindowInsets
import android.view.animation.LinearInterpolator

/**
 * 沿物理屏幕边缘绘制的流动渐变提示边框（不可触摸）。
 *
 * Untouchable animated gradient ring drawn along device screen edges and corner cutouts.
 */
class BorderOverlayView(context: Context, private val style: BorderStyle = BorderStyle()) : View(context) {
    private val borderWidthPx: Float = style.widthDp * resources.displayMetrics.density
    private val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        this.style = Paint.Style.STROKE
        strokeWidth = borderWidthPx
    }
    private val borderPath = Path()
    private val borderRect = RectF()
    private val gradientMatrix = Matrix()
    private var rotationAngle = 0f
    private var sweepGradient: SweepGradient? = null
    private var cornerTopLeft = 0f
    private var cornerTopRight = 0f
    private var cornerBottomLeft = 0f
    private var cornerBottomRight = 0f

    private val animator = ValueAnimator.ofFloat(0f, 360f).apply {
        duration = style.animationDurationMs
        repeatCount = ValueAnimator.INFINITE
        interpolator = LinearInterpolator()
        addUpdateListener {
            rotationAngle = it.animatedValue as Float
            invalidate()
        }
    }

    override fun onAttachedToWindow() {
        super.onAttachedToWindow()
        animator.start()
    }

    override fun onDetachedFromWindow() {
        animator.cancel()
        super.onDetachedFromWindow()
    }

    override fun onApplyWindowInsets(insets: WindowInsets): WindowInsets {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            insets.getRoundedCorner(RoundedCorner.POSITION_TOP_LEFT)?.let { cornerTopLeft = it.radius.toFloat() }
            insets.getRoundedCorner(RoundedCorner.POSITION_TOP_RIGHT)?.let { cornerTopRight = it.radius.toFloat() }
            insets.getRoundedCorner(RoundedCorner.POSITION_BOTTOM_LEFT)?.let { cornerBottomLeft = it.radius.toFloat() }
            insets.getRoundedCorner(RoundedCorner.POSITION_BOTTOM_RIGHT)?.let { cornerBottomRight = it.radius.toFloat() }
            updateBorderPath()
        }
        return super.onApplyWindowInsets(insets)
    }

    override fun onSizeChanged(w: Int, h: Int, oldw: Int, oldh: Int) {
        super.onSizeChanged(w, h, oldw, oldh)
        val half = borderWidthPx / 2f
        borderRect.set(half, half, w - half, h - half)
        sweepGradient = SweepGradient(w / 2f, h / 2f, style.colors, null).also { paint.shader = it }
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) {
            val radius = legacyCornerRadius()
            cornerTopLeft = radius
            cornerTopRight = radius
            cornerBottomLeft = radius
            cornerBottomRight = radius
        }
        updateBorderPath()
    }

    @SuppressLint("DiscouragedApi")
    private fun legacyCornerRadius(): Float = runCatching {
        val id = resources.getIdentifier("rounded_corner_radius", "dimen", "android")
        if (id > 0) resources.getDimension(id) else 0f
    }.getOrDefault(0f)

    private fun updateBorderPath() {
        borderPath.reset()
        borderPath.addRoundRect(
            borderRect,
            floatArrayOf(
                cornerTopLeft, cornerTopLeft,
                cornerTopRight, cornerTopRight,
                cornerBottomRight, cornerBottomRight,
                cornerBottomLeft, cornerBottomLeft,
            ),
            Path.Direction.CW,
        )
    }

    override fun onDraw(canvas: Canvas) {
        super.onDraw(canvas)
        sweepGradient?.let {
            gradientMatrix.setRotate(rotationAngle, width / 2f, height / 2f)
            it.setLocalMatrix(gradientMatrix)
        }
        canvas.drawPath(borderPath, paint)
    }
}
