package com.haqfoundation.haq_app

import android.graphics.*
import android.graphics.drawable.Drawable

internal class HaqAdhanControlIcon(private val settings: Boolean) : Drawable() {
    private val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = Color.WHITE; style = Paint.Style.STROKE; strokeWidth = 2.1f
        strokeCap = Paint.Cap.ROUND; strokeJoin = Paint.Join.ROUND
    }
    override fun draw(canvas: Canvas) {
        val saved = canvas.save()
        canvas.translate(bounds.left.toFloat(), bounds.top.toFloat())
        canvas.scale(bounds.width() / 24f, bounds.height() / 24f)
        if (settings) {
            val path = Path()
            for (i in 0 until 32) {
                val angle = i * Math.PI / 16 - Math.PI / 2
                val radius = if (i % 4 in 1..2) 10f else 8f
                val x = 12 + kotlin.math.cos(angle).toFloat() * radius
                val y = 12 + kotlin.math.sin(angle).toFloat() * radius
                if (i == 0) path.moveTo(x, y) else path.lineTo(x, y)
            }
            path.close(); canvas.drawPath(path, paint)
            canvas.drawCircle(12f, 12f, 3.2f, paint)
        } else {
            canvas.drawLine(6f, 6f, 18f, 18f, paint)
            canvas.drawLine(18f, 6f, 6f, 18f, paint)
        }
        canvas.restoreToCount(saved)
    }
    override fun setAlpha(alpha: Int) { paint.alpha = alpha; invalidateSelf() }
    override fun setColorFilter(filter: ColorFilter?) { paint.colorFilter = filter; invalidateSelf() }
    @Deprecated("Deprecated in Java")
    override fun getOpacity(): Int = PixelFormat.TRANSLUCENT
}
