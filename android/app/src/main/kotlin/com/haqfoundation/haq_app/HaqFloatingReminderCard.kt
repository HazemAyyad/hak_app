package com.haqfoundation.haq_app

import android.animation.ValueAnimator
import android.content.Context
import android.content.res.ColorStateList
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.graphics.drawable.InsetDrawable
import android.graphics.drawable.RippleDrawable
import android.view.Gravity
import android.view.View
import android.widget.Button
import android.widget.LinearLayout
import android.widget.TextView
import androidx.core.graphics.ColorUtils
import org.json.JSONObject
import kotlin.math.roundToInt

internal object HaqFloatingReminderCard {
    fun width(context: Context) = (context.resources.displayMetrics.widthPixels * .92).toInt()

    fun position(config: JSONObject) = Gravity.CENTER_HORIZONTAL or when (config.optString("position")) {
        "bottom" -> Gravity.BOTTOM
        "center" -> Gravity.CENTER_VERTICAL
        else -> Gravity.TOP
    }

    fun offset(config: JSONObject) = if (config.optString("position") == "center") 0 else 72

    fun create(
        context: Context,
        text: String,
        p: JSONObject,
        dismiss: () -> Unit,
        snoozeAction: (() -> Unit)?,
    ): LinearLayout {
        val card = LinearLayout(context).apply {
            orientation = LinearLayout.VERTICAL; layoutDirection = if(HaqNativeText.rtl(p)) View.LAYOUT_DIRECTION_RTL else View.LAYOUT_DIRECTION_LTR; setPadding(24, 16, 24, 12)
            setOnClickListener { dismiss() }
            background = GradientDrawable().apply {
                setColor(if (p.optBoolean("transparent")) Color.TRANSPARENT else p.optLong("background", 0xFF2A8C82).toInt())
                cornerRadius = 24f; setStroke(2, p.optLong("border", 0xFFC7A45A).toInt())
            }
        }
        val message = TextView(context).apply {
            this.text = text; includeFontPadding = true; textSize = p.optInt("fontSize", 20).coerceIn(12, 50).toFloat()
            setOnClickListener { dismiss() }
            setTextColor(p.optLong("textColor", 0xFFFFFCF7).toInt()); gravity = Gravity.CENTER
            val asset = when (p.optString("font")) { "Tajawal" -> "Tajawal-Regular.ttf"; "Amiri" -> "AmiriQuran.ttf"; else -> "Cairo.ttf" }
            try { typeface = Typeface.createFromAsset(context.assets, "flutter_assets/assets/fonts/$asset") } catch (_: Exception) {}
        }
        // A plain wrapping label, with no scroll container. Expand first,
        // then reduce oversized text to keep long remembrances on screen.
        val availableHeight = (context.resources.displayMetrics.heightPixels * .75).toInt() - 100
        val widthSpec = View.MeasureSpec.makeMeasureSpec(width(context) - 48, View.MeasureSpec.EXACTLY)
        val heightSpec = View.MeasureSpec.makeMeasureSpec(0, View.MeasureSpec.UNSPECIFIED)
        message.measure(widthSpec, heightSpec)
        var fittingSize = p.optInt("fontSize", 20).coerceIn(12, 50).toFloat()
        while (message.measuredHeight > availableHeight && fittingSize > 8f) {
            fittingSize -= 1f
            message.textSize = fittingSize
            message.measure(widthSpec, heightSpec)
        }
        card.addView(message, LinearLayout.LayoutParams(-1, -2))
        if (snoozeAction != null && p.optBoolean("showSmartSnooze", true)) {
            val density = context.resources.displayMetrics.density
            fun dp(value: Int) = (value * density).roundToInt()
            val transparent = p.optBoolean("transparent")
            val cardColor = p.optLong("background", 0xFF2A8C82).toInt() or Color.BLACK
            val lightText = 0xFFFFFCF7.toInt()
            val darkText = 0xFF142524.toInt()
            val lightFill = 0x26FFFFFF
            val darkFill = 0x1F142524
            val darkInk = !transparent && ColorUtils.calculateContrast(
                darkText, ColorUtils.compositeColors(darkFill, cardColor)
            ) > ColorUtils.calculateContrast(
                lightText, ColorUtils.compositeColors(lightFill, cardColor)
            )
            val textColor = if (darkInk) darkText else lightText
            val pill = GradientDrawable().apply {
                setColor(when {
                    transparent -> 0xED102A43.toInt()
                    darkInk -> darkFill
                    else -> lightFill
                })
                cornerRadius = dp(24).toFloat()
                setStroke(dp(1), if (darkInk) 0x42142524 else 0x66FFFFFF)
            }
            val snooze = Button(context).apply {
                isAllCaps = false
                this.text = HaqNativeText.text(p, "native.snoozeMinutes",
                    "تأجيل {count} د", "count" to HaqReminders.floatingSnoozeMinutes(p))
                textSize = 14f
                typeface = Typeface.create(message.typeface, Typeface.BOLD)
                setTextColor(textColor)
                gravity = Gravity.CENTER
                minHeight = dp(48)
                minimumHeight = dp(48)
                minWidth = 0
                minimumWidth = 0
                backgroundTintList = null
                stateListAnimator = null
                background = RippleDrawable(
                    ColorStateList.valueOf(if (darkInk) 0x22142524 else 0x33FFFFFF),
                    InsetDrawable(pill, 0, dp(5), 0, dp(5)),
                    null,
                )
                setPadding(dp(18), dp(5), dp(18), dp(5))
                setOnClickListener { snoozeAction() }
            }
            card.addView(snooze, LinearLayout.LayoutParams(-2, -2).apply {
                gravity = Gravity.CENTER_HORIZONTAL
            })
        }
        return card
    }

    fun animate(card: View, config: JSONObject) {
        if (!config.optBoolean("effects", true)) return
        val motion = config.optString("animation", "zoom")
        // Keep the moving edges inside the overlay window at every frame.
        val animator = ValueAnimator.ofFloat(0f, 1f).apply {
            duration = 350
            addUpdateListener { animation ->
                val progress = animation.animatedValue as Float
                val remaining = 1f - progress
                // Keep the text at its final size even when Android suspends animation.
                card.translationX = if (motion == "horizontal") card.width * .06f * remaining else 0f
                card.translationY = if (motion == "vertical") -card.height * .06f * remaining else 0f
                card.alpha = .85f + .15f * progress
            }
        }
        card.addOnAttachStateChangeListener(object : View.OnAttachStateChangeListener {
            override fun onViewAttachedToWindow(view: View) = Unit
            override fun onViewDetachedFromWindow(view: View) {
                animator.cancel()
                view.removeOnAttachStateChangeListener(this)
            }
        })
        animator.start()
    }
}
