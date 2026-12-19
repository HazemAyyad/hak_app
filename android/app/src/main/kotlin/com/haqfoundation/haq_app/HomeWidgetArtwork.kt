package com.haqfoundation.haq_app

import android.content.Context
import android.content.res.Configuration
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.RectF
import android.graphics.Shader
import android.graphics.Typeface
import android.text.Layout
import android.text.StaticLayout
import android.text.TextDirectionHeuristics
import android.text.TextPaint
import android.text.TextUtils
import android.util.TypedValue
import android.view.View
import android.widget.RemoteViews
import kotlin.math.min
import kotlin.math.sqrt

internal class HomeWidgetArtwork(private val context: Context, private val data: WidgetData) {
    private val navy = shade(data.accentColor, .72f)
    private val teal = shade(data.accentColor, .35f)
    private val gold = tint(data.accentColor, .50f)
    private val ivory = Color.rgb(247, 242, 224)
    private val white = Color.rgb(255, 252, 247)
    private val night = context.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK ==
        Configuration.UI_MODE_NIGHT_YES
    private val ink = if (night) ivory else navy
    private val secondary = if (night) tint(data.accentColor, .65f) else shade(data.accentColor, .48f)
    private val accent = if (night) tint(data.accentColor, .45f) else data.accentColor
    private fun shade(color: Int, amount: Float): Int = Color.rgb(
        (Color.red(color) * (1 - amount)).toInt(),
        (Color.green(color) * (1 - amount)).toInt(),
        (Color.blue(color) * (1 - amount)).toInt(),
    )
    private fun tint(color: Int, amount: Float): Int = Color.rgb(
        (Color.red(color) + (255 - Color.red(color)) * amount).toInt(),
        (Color.green(color) + (255 - Color.green(color)) * amount).toInt(),
        (Color.blue(color) + (255 - Color.blue(color)) * amount).toInt(),
    )

    private val font by lazy {
        try {
            Typeface.createFromAsset(context.assets, "flutter_assets/assets/fonts/Cairo.ttf")
        } catch (_: Exception) {
            Typeface.create("sans-serif", Typeface.NORMAL)
        }
    }
    private val bold by lazy { Typeface.create(font, Typeface.BOLD) }
    private val haqLogo by lazy { BitmapFactory.decodeResource(context.resources, R.drawable.haq_launch_logo) }
    private val haqTransparentLogo by lazy {
        try { context.assets.open("flutter_assets/assets/branding/haq_logo_transparent.png").use(BitmapFactory::decodeStream) }
        catch (_: Exception) { null }
    }
    private val mosque by lazy {
        try {
            context.assets.open("flutter_assets/assets/religious/header_medina.webp").use(BitmapFactory::decodeStream)
        } catch (_: Exception) {
            null
        }
    }

    private data class Timer(val y: Float, val size: Float, val color: Int, val deadline: Long, val center: Float = .5f)

    fun render(requestedStyle: WidgetStyle, proposedWidth: Int, proposedHeight: Int): RemoteViews {
        val width = (if (proposedWidth > 0) proposedWidth else requestedStyle.width).coerceIn(92, 420)
        val height = (if (proposedHeight > 0) proposedHeight else requestedStyle.height).coerceIn(40, 410)
        val style = when {
            height < 80 && requestedStyle in setOf(
                WidgetStyle.PRAYER_FULL, WidgetStyle.PRAYER_SMALL, WidgetStyle.PRAYER_WIDE,
                WidgetStyle.PRAYER_MEDIUM, WidgetStyle.PRAYER_BOARD, WidgetStyle.PRAYER_RING,
            ) -> WidgetStyle.NEXT_COUNTDOWN
            requestedStyle == WidgetStyle.PRAYER_FULL && (height < 170 || width < 170) ->
                if (width >= 200) WidgetStyle.PRAYER_WIDE else WidgetStyle.PRAYER_SMALL
            requestedStyle in setOf(WidgetStyle.PRAYER_MEDIUM, WidgetStyle.PRAYER_BOARD, WidgetStyle.PRAYER_WIDE) && width < 170 ->
                if (height < 80) WidgetStyle.NEXT_COUNTDOWN else WidgetStyle.PRAYER_SMALL
            requestedStyle == WidgetStyle.PRAYER_BOARD && height < 125 -> WidgetStyle.NEXT_COUNTDOWN
            requestedStyle == WidgetStyle.PRAYER_MEDIUM && height < 95 -> WidgetStyle.NEXT_COUNTDOWN
            requestedStyle == WidgetStyle.PRAYER_RING && (height < 170 || width < 160) -> WidgetStyle.PRAYER_CIRCLE
            else -> requestedStyle
        }
        val density = context.resources.displayMetrics.density.coerceAtMost(2f)
        val bitmap = Bitmap.createBitmap((width * density).toInt(), (height * density).toInt(), Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        canvas.scale(density, density)
        val card = Card(canvas, width.toFloat(), height.toFloat())
        val next = data.displayedPrayer
        val spoken = mutableListOf<String>()
        val timer = when (style) {
            WidgetStyle.HIJRI_MOON -> {
                card.background()
                card.moon()
                spoken.add(data.hijriDate())
                null
            }
            WidgetStyle.DHIKR, WidgetStyle.DHIKR_BOLD -> {
                val text = data.dhikr(style)
                card.transparentText(text, style == WidgetStyle.DHIKR_BOLD)
                spoken.add(text)
                null
            }
            WidgetStyle.TODAY_DHIKR -> {
                val text = data.dhikr(style)
                val title = data.word("ذكر اليوم", "Today’s remembrance", "Günün zikri")
                card.background()
                card.dailyRemembrance(title, text)
                spoken.addAll(listOf(title, text))
                null
            }
            WidgetStyle.RAMADAN, WidgetStyle.HAJJ -> {
                val ramadan = style == WidgetStyle.RAMADAN
                val title = if (ramadan) data.word("رمضان", "Ramadan", "Ramazan")
                    else data.word("ذو الحجة", "Dhul Hijjah", "Zilhicce")
                val days = data.daysUntil(if (ramadan) 8 else 11)
                val count = if (days == 0) data.word("حلّ الشهر", "Month has begun", "Ay başladı")
                    else data.word("$days يومًا", "$days ${if (days == 1) "day" else "days"}", "$days gün")
                card.background()
                card.season(title, count, ramadan)
                spoken.addAll(listOf(title, count))
                null
            }
            WidgetStyle.QURAN_RESUME -> {
                val title = data.word("أكمل قراءتك", "Continue reading", "Okumaya devam et")
                val surah = data.surah.ifBlank { data.word("القرآن الكريم", "Quran", "Kur’an") }
                val page = data.page?.let { data.word("صفحة $it", "Page $it", "Sayfa $it") }.orEmpty()
                card.background()
                card.reading(title, surah, page)
                spoken.addAll(listOf(title, surah, page))
                null
            }
            else -> {
                val prayer = if (style == WidgetStyle.IFTAR) data.iftar else next
                val photograph = style in setOf(WidgetStyle.MOSQUE_SMALL, WidgetStyle.MOSQUE_WIDE, WidgetStyle.MOSQUE_LARGE)
                val heading = if (style == WidgetStyle.IFTAR) data.word("الإفطار", "Iftar", "İftar")
                    else if (data.countingUp) data.word("منذ صلاة", "Since", "Geçen süre")
                    else data.word("الصلاة القادمة", "Next prayer", "Sıradaki namaz")
                if (style !in setOf(WidgetStyle.NEXT_COMPACT, WidgetStyle.PRAYER_BOARD)) card.background(photograph)
                if (prayer == null) {
                    val message = if (data.hasLocation) data.word("المواقيت غير متاحة", "Times unavailable", "Vakitler yok")
                        else data.word("حدّد موقعك في حق", "Set location in Haq", "Haq’ta konum seçin")
                    val hint = if (data.hasLocation) data.word("افتح حق لتحديث المواقيت", "Open Haq to refresh", "Vakitleri yenilemek için açın")
                        else data.word("اضغط لتحديد الموقع", "Tap to set location", "Konumu seçmek için dokunun")
                    card.locationSetup(message, hint)
                    spoken.addAll(listOf(message, hint))
                    null
                } else {
                    val name = data.prayerLabel(prayer)
                    val time = data.time(prayer.time)
                    spoken.addAll(listOf(heading, name, time))
                    if (style in setOf(WidgetStyle.PRAYER_RING, WidgetStyle.PRAYER_FULL, WidgetStyle.PRAYER_MEDIUM,
                            WidgetStyle.PRAYER_BOARD, WidgetStyle.MOSQUE_LARGE, WidgetStyle.PRAYER_WIDE)) {
                        val schedule = if (style == WidgetStyle.PRAYER_FULL) data.today + data.extras else data.five
                        spoken.addAll(schedule.map { "${data.prayerName(it.index)} ${data.time(it.time)}" })
                    }
                    when (style) {
                        WidgetStyle.NEXT_COMPACT -> {
                            card.transparentPrayer(name, time)
                            Timer(height * .40f, min(23f, height * .24f), accent, prayer.time)
                        }
                        WidgetStyle.NEXT_COUNTDOWN -> {
                            card.strip(name)
                            Timer(height * .31f, min(24f, height * .38f), accent, prayer.time,
                                if (data.rtl) .25f else .75f)
                        }
                        WidgetStyle.PRAYER_SMALL -> {
                            card.small(name, time)
                            Timer(height * .49f, min(19f, height * .18f), accent, prayer.time)
                        }
                        WidgetStyle.PRAYER_CIRCLE -> {
                            card.circle(name, time)
                            null
                        }
                        WidgetStyle.IFTAR -> {
                            val ended = style == WidgetStyle.IFTAR && prayer.time <= data.now
                            card.caption(heading, height * .17f, 10f, accent)
                            card.caption(if (style == WidgetStyle.IFTAR) time else name, height * .38f, 19f, ink, true)
                            card.caption(if (style == WidgetStyle.IFTAR) name else time, height * .56f, 11f, secondary)
                            if (ended) {
                                card.caption(data.word("حان الإفطار", "It’s time to break the fast", "İftar vakti"), height * .77f, 11f, accent, true)
                                null
                            } else Timer(height * .67f, 17f, accent, prayer.time)
                        }
                        WidgetStyle.PRAYER_RING -> {
                            card.ring(name, time, heading, prayer)
                            Timer(height * .29f, 22f, accent, prayer.time)
                        }
                        WidgetStyle.PRAYER_FULL -> {
                            card.full(name, time, heading, prayer.index)
                            val cell = data.today.indexOfFirst { it.index == prayer.index }
                            val column = if (data.rtl) 2 - cell % 3 else cell % 3
                            Timer(height * (.23f + (cell / 3) * .35f + .32f * .85f),
                                9f, accent, prayer.time,
                                (13f + (width - 26f) / 3f * (column + .5f)) / width)
                        }
                        WidgetStyle.PRAYER_MEDIUM -> {
                            card.timeline(prayer.index)
                            Timer(height * .08f, min(13f, width * .045f), accent, prayer.time, .82f)
                        }
                        WidgetStyle.PRAYER_BOARD -> {
                            card.classic(name, prayer.index)
                            Timer(height * .24f, min(26f, height * .23f), Color.WHITE, prayer.time,
                                if (data.rtl) .25f else .75f)
                        }
                        WidgetStyle.PRAYER_WIDE -> {
                            card.wide(heading, name, prayer.index)
                            Timer(height * .23f, min(21f, height * .22f), accent, prayer.time,
                                if (data.rtl) .25f else .75f)
                        }
                        WidgetStyle.MOSQUE_SMALL, WidgetStyle.MOSQUE_WIDE -> {
                            card.mosqueNext(name, time, heading, style == WidgetStyle.MOSQUE_WIDE)
                            null
                        }
                        WidgetStyle.MOSQUE_LARGE -> {
                            card.mosqueSchedule(heading, prayer.index)
                            null
                        }
                        else -> null
                    }
                }
            }
        }

        return RemoteViews(context.packageName, R.layout.haq_home_widget).apply {
            setImageViewBitmap(R.id.haq_widget_image, bitmap)
            setContentDescription(R.id.haq_widget_root, spoken.filter { it.isNotBlank() }.joinToString(" · "))
            setViewVisibility(R.id.haq_widget_timer_row, if (timer == null) View.GONE else View.VISIBLE)
            if (timer != null) {
                val pixels = context.resources.displayMetrics.density
                val shift = width * (timer.center * 2 - 1) * pixels
                setViewPadding(R.id.haq_widget_timer_row, shift.coerceAtLeast(0f).toInt(), (timer.y * pixels).toInt(),
                    (-shift).coerceAtLeast(0f).toInt(), 0)
                setTextViewTextSize(R.id.haq_widget_timer, TypedValue.COMPLEX_UNIT_SP, timer.size)
                setTextViewTextSize(R.id.haq_widget_timer_sign, TypedValue.COMPLEX_UNIT_SP, timer.size)
                val countingUp = data.countingUp && style != WidgetStyle.IFTAR
                // The classic hero keeps a white clock in both directions;
                // semantic red/grey emphasis belongs to the fixed notification.
                val statusColor = if (style == WidgetStyle.PRAYER_BOARD) Color.WHITE else timer.color
                setTextColor(R.id.haq_widget_timer, statusColor)
                setTextColor(R.id.haq_widget_timer_sign, statusColor)
                HaqPrayerClock.bind(this, R.id.haq_widget_timer, R.id.haq_widget_timer_sign,
                    timer.deadline, data.now, countingUp)
            }
        }
    }

    private inner class Card(private val canvas: Canvas, val w: Float, val h: Float) {
        private val paint = Paint(Paint.ANTI_ALIAS_FLAG or Paint.FILTER_BITMAP_FLAG)
        private val pad = min(13f, w * .085f)

        fun background(photo: Boolean = false) {
            val rect = RectF(0f, 0f, w, h)
            val radius = min(20f, h * .24f)
            paint.shader = LinearGradient(0f, 0f, w, h,
                if (photo || night) navy else Color.WHITE,
                if (photo || night) teal else tint(data.accentColor, .95f), Shader.TileMode.CLAMP)
            canvas.drawRoundRect(rect, radius, radius, paint)
            paint.shader = null
            if (!photo) {
                paint.style = Paint.Style.STROKE
                paint.strokeWidth = 1f
                paint.color = if (night) 0x334FB7A7 else 0x2247887A
                canvas.drawRoundRect(RectF(.5f, .5f, w - .5f, h - .5f), radius, radius, paint)
                paint.style = Paint.Style.FILL
            }
            if (photo) {
                mosque?.let { image ->
                    val path = android.graphics.Path().apply { addRoundRect(rect, radius, radius, android.graphics.Path.Direction.CW) }
                    val state = canvas.save()
                    canvas.clipPath(path)
                    val scale = maxOf(w / image.width, h / image.height)
                    val width = image.width * scale
                    val height = image.height * scale
                    val dest = RectF((w - width) / 2, (h - height) / 2, (w + width) / 2, (h + height) / 2)
                    canvas.drawBitmap(image, null, dest, paint)
                    paint.shader = LinearGradient(0f, 0f, w, h, 0xEF102A43.toInt(), 0x90102A43.toInt(), Shader.TileMode.CLAMP)
                    canvas.drawRect(rect, paint)
                    paint.shader = null
                    canvas.restoreToCount(state)
                }
            }
        }

        private fun text(
            value: String, left: Float, center: Float, width: Float, size: Float, color: Int,
            weight: Boolean = false, alignment: Layout.Alignment = Layout.Alignment.ALIGN_CENTER,
            shadow: Boolean = false, maxLines: Int = 1, maxHeight: Float? = null,
        ) {
            if (value.isBlank() || width < 5f) return
            val textPaint = TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
                this.color = color
                textSize = size
                typeface = if (weight) bold else font
                textLocale = data.locale
                if (shadow) setShadowLayer(2f, 0f, 1f, navy)
            }
            fun layoutAt(size: Float): StaticLayout {
                textPaint.textSize = size
                return StaticLayout.Builder.obtain(value, 0, value.length, textPaint, width.toInt())
                    .setTextDirection(TextDirectionHeuristics.FIRSTSTRONG_LTR)
                    .setAlignment(alignment)
                    .setIncludePad(false)
                    .setMaxLines(maxLines)
                    .setEllipsize(TextUtils.TruncateAt.END)
                    .build()
            }
            var layout = layoutAt(size)
            if (maxHeight != null) {
                val minimumSize = min(size, 8f)
                while (textPaint.textSize > minimumSize &&
                    (layout.height > maxHeight || (0 until layout.lineCount).any { layout.getEllipsisCount(it) > 0 })
                ) {
                    layout = layoutAt((textPaint.textSize - 1f).coerceAtLeast(minimumSize))
                }
            }
            val state = canvas.save()
            canvas.translate(left, center - layout.height / 2f)
            layout.draw(canvas)
            canvas.restoreToCount(state)
        }

        fun caption(value: String, y: Float, size: Float, color: Int, weight: Boolean = false) =
            text(value, pad, y, w - pad * 2, size, color, weight)

        fun locationSetup(message: String, hint: String) {
            // Missing location is a branded setup state, never an empty timetable.
            background()
            val compact = h < 80f
            val logoSize = if (compact) min(h * .65f, w * .23f)
                else min(54f, min(w * .30f, h * .32f))
            val logoX = if (compact) {
                if (data.rtl) w - pad - logoSize else pad
            } else (w - logoSize) / 2
            val logoY = if (compact) (h - logoSize) / 2
                else ((h - min(h - 12f, 140f)) / 2).coerceAtLeast(8f)
            val image = haqTransparentLogo ?: haqLogo
            image?.let {
                val scale = min(logoSize / it.width, logoSize / it.height)
                val iw = it.width * scale; val ih = it.height * scale
                paint.style = Paint.Style.FILL; paint.shader = null; paint.alpha = 255
                canvas.drawBitmap(it, null, RectF(logoX + (logoSize-iw)/2, logoY + (logoSize-ih)/2,
                    logoX + (logoSize+iw)/2, logoY + (logoSize+ih)/2), paint)
            }
            val pinR = (logoSize * .15f).coerceIn(3.2f, 7f)
            val pinX = logoX + logoSize * .88f
            val pinY = logoY + logoSize * .78f
            paint.style = Paint.Style.FILL; paint.color = if (night) navy else Color.WHITE
            canvas.drawCircle(pinX, pinY + pinR * .25f, pinR * 1.65f, paint)
            val pin = android.graphics.Path().apply {
                moveTo(pinX, pinY + pinR * 1.7f)
                cubicTo(pinX-pinR*1.7f, pinY, pinX-pinR, pinY-pinR, pinX, pinY-pinR)
                cubicTo(pinX+pinR, pinY-pinR, pinX+pinR*1.7f, pinY, pinX, pinY+pinR*1.7f)
                close()
            }
            paint.color = accent; canvas.drawPath(pin, paint)
            paint.color = if (night) navy else Color.WHITE
            canvas.drawCircle(pinX, pinY, pinR * .34f, paint)
            if (compact) {
                val left = if (data.rtl) pad else pad + logoSize + 10
                text(message, left, h / 2, w - 2*pad - logoSize - 10,
                    min(13f, h * .24f), ink, true, maxLines = 2)
            } else {
                val titleY = logoY + logoSize + min(25f, h * .18f)
                text(message, pad, titleY, w-2*pad, min(17f, w * .115f), ink, true, maxLines = 2)
                if (h >= 115) text(hint, pad, titleY + 29, w-2*pad,
                    min(11f, w * .075f), secondary, maxLines = 2)
            }
        }

        private fun remembranceFontSize(base: Float, baseWidth: Float): Float =
            (base * sqrt(w / baseWidth * (h / 50f))).coerceIn(base * .65f, base * 3f)

        fun transparentText(value: String, weight: Boolean) {
            text(value, pad, h / 2, w - pad * 2,
                remembranceFontSize(if (weight) 19f else 15f, 175f), white, weight,
                shadow = true, maxLines = if (h >= 90f) 3 else 2, maxHeight = h - 8f)
        }

        fun dailyRemembrance(title: String, value: String) {
            val width = w - pad * 2
            text(title, pad, h * .23f, width, remembranceFontSize(10f, 245f), accent,
                maxHeight = h * .30f)
            text(value, pad, h * .66f, width, remembranceFontSize(17f, 245f), ink, true,
                maxLines = if (h >= 90f) 3 else 2, maxHeight = h * .56f)
        }

        fun transparentPrayer(name: String, time: String) {
            text("$name · $time", pad, h * .22f, w - pad * 2, min(20f, h * .20f), white, true, shadow = true)
            text(data.city, pad, h * .82f, w - pad * 2, min(14f, h * .14f), white, true, shadow = true)
        }

        fun strip(name: String) {
            val start = if (data.rtl) w * .52f else pad
            text(name, start, h * .52f, w * .45f - pad, min(23f, h * .38f), ink, true)
            if (h >= 55) caption(data.city, h * .10f, 8f, secondary)
        }

        fun small(name: String, time: String) {
            caption(name, h * .22f, min(20f, w * .14f), ink, true)
            caption(time, h * .39f, min(21f, w * .15f), ink)
            paint.color = accent
            canvas.drawRect(w * .28f, h * .73f, w * .72f, h * .73f + .8f, paint)
            caption(data.city, h * .88f, min(11f, w * .09f), secondary)
        }

        private fun mark(x: Float, y: Float, radius: Float, color: Int) {
            paint.color = color; paint.style = Paint.Style.FILL
            canvas.drawCircle(x, y, radius, paint)
        }

        fun circle(name: String, time: String) {
            val radius = min(w, h) * .41f
            val x = w / 2; val y = h / 2
            val previous = data.previousPrayer?.time
            val next = data.nextPrayer?.time
            val progress = if (previous == null || next == null || next <= previous) 0f
                else ((data.now - previous).toDouble() / (next - previous)).coerceIn(0.0, 1.0).toFloat()
            val arc = RectF(x - radius, y - radius, x + radius, y + radius)
            paint.style = Paint.Style.STROKE; paint.strokeWidth = maxOf(2f, radius * .045f)
            paint.color = if (night) 0x40FFFFFF else tint(data.accentColor, .78f)
            canvas.drawOval(arc, paint)
            paint.color = accent; paint.strokeCap = Paint.Cap.ROUND
            canvas.drawArc(arc, -90f, progress * 360f, false, paint)
            paint.strokeWidth = .6f; paint.color = if (night) 0x30FFFFFF else tint(data.accentColor, .82f)
            canvas.drawCircle(x, y, radius * .82f, paint)
            for (i in 0..3) {
                val angle = i * Math.PI / 2
                canvas.drawLine(x + kotlin.math.cos(angle).toFloat() * radius * .94f,
                    y + kotlin.math.sin(angle).toFloat() * radius * .94f,
                    x + kotlin.math.cos(angle).toFloat() * radius * 1.02f,
                    y + kotlin.math.sin(angle).toFloat() * radius * 1.02f, paint)
            }
            val angle = Math.toRadians(progress * 360.0 - 90)
            mark(x + kotlin.math.cos(angle).toFloat() * radius, y + kotlin.math.sin(angle).toFloat() * radius,
                radius * .065f, accent)
            caption(name, y - radius * .12f, min(19f, radius * .32f), ink, true)
            caption(time, y + radius * .23f, min(23f, radius * .38f), ink, true)
        }

        fun moon() {
            val x = w / 2; val y = h / 2
            val radius = min(w, h) * .40f
            val day = data.hijriDay
            for (i in 0 until 30) {
                val angle = i * Math.PI * 2 / 30 - Math.PI / 2
                mark(x + kotlin.math.cos(angle).toFloat() * radius,
                    y + kotlin.math.sin(angle).toFloat() * radius,
                    if (i + 1 == day) radius * .05f else radius * .027f,
                    if (i + 1 == day) accent else if (i < day) secondary else if (night) 0x50FFFFFF else tint(data.accentColor, .72f))
            }
            // Illustration follows the displayed Hijri day; it is not a moon-sighting calculation.
            val moonRadius = radius * .43f
            mark(x, y, moonRadius, if (night) 0xFF102A43.toInt() else tint(data.accentColor, .89f))
            val phase = (day - 1) / 29.5
            val shape = android.graphics.Path().apply {
                val terminator = kotlin.math.cos(phase * 2 * Math.PI).toFloat() * moonRadius
                val waxing = phase < .5
                moveTo(x, y - moonRadius)
                cubicTo(x + (if (waxing) moonRadius else -moonRadius) * 1.333f, y - moonRadius,
                    x + (if (waxing) moonRadius else -moonRadius) * 1.333f, y + moonRadius, x, y + moonRadius)
                cubicTo(x + (if (waxing) terminator else -terminator) * 1.333f, y + moonRadius,
                    x + (if (waxing) terminator else -terminator) * 1.333f, y - moonRadius, x, y - moonRadius)
            }
            paint.color = tint(data.accentColor, .48f); canvas.drawPath(shape, paint)
            caption(data.hijriYear.toString(), y - radius * .55f, min(13f, radius * .23f), ink, true)
            caption(day.toString().padStart(2, '0'), y + radius * .025f, min(26f, radius * .48f), ink, true)
            caption(data.hijriMonthLabel, y + radius * .58f, min(13f, radius * .24f), ink, true)
        }

        fun classic(name: String, index: Int) {
            val start = min(h * .24f, 42f)
            paint.color = if (night) navy else tint(data.accentColor, .96f)
            canvas.drawRoundRect(0f, start, w, h, 16f, 16f, paint)
            paint.shader = LinearGradient(w * .22f, 0f, w, start,
                shade(data.accentColor, .35f), shade(data.accentColor, .55f), Shader.TileMode.CLAMP)
            val cap = android.graphics.Path().apply {
                moveTo(w * .22f, start);quadTo(w * .28f, 0f, w * .37f, 0f)
                lineTo(w - 20f, 0f);quadTo(w, 0f, w, 20f);lineTo(w, start);close()
            }
            canvas.drawPath(cap, paint);paint.shader = null
            val base = start + 1f
            val domeX = min(43f, w * .15f)
            val ornamentScale = min(1.4f, (start - 2f) / 23f)
            val ornamentState = canvas.save()
            canvas.translate(domeX, base)
            canvas.scale(ornamentScale, ornamentScale)
            paint.shader = LinearGradient(-25f, -23f, 15f, 0f,
                shade(data.accentColor, .22f), shade(data.accentColor, .62f), Shader.TileMode.CLAMP)
            val mosque = android.graphics.Path().apply {
                moveTo(-15f, 0f);lineTo(-15f, -5f)
                cubicTo(-15f, -12f, -4f, -15f, 0f, -22f)
                cubicTo(4f, -15f, 15f, -12f, 15f, -5f)
                lineTo(15f, 0f);close()
            }
            canvas.drawPath(mosque, paint)
            canvas.drawRect(-27f, -14f, -23f, 0f, paint)
            canvas.drawOval(-29f, -18f, -21f, -13f, paint)
            canvas.drawRect(-26f, -23f, -24f, -17f, paint)
            paint.shader = null
            haqTransparentLogo?.let { logo ->
                // Keep the complete approved mark, its proportions and transparency.
                // The earlier Arabic-only crop cut through the logo and the dome edge.
                val markPaint = Paint(Paint.ANTI_ALIAS_FLAG or Paint.FILTER_BITMAP_FLAG).apply {
                    colorFilter = android.graphics.PorterDuffColorFilter(Color.WHITE, android.graphics.PorterDuff.Mode.SRC_IN)
                }
                val logoSize = 14f
                canvas.drawBitmap(logo, null,
                    RectF(-logoSize / 2, -logoSize - .5f, logoSize / 2, -.5f), markPaint)
            }
            canvas.restoreToCount(ornamentState)
            paint.shader = LinearGradient(0f, start, 0f, h * .50f,
                data.accentColor, tint(data.accentColor, .20f), Shader.TileMode.CLAMP)
            canvas.drawRect(0f, start, w, h * .50f, paint);paint.shader = null
            val info = if (data.rtl) w * .52f else pad
            text(name, info, h * .34f, w * .45f - pad, min(26f, h * .23f), Color.WHITE, true)
            text(data.city, w * .38f, start * .52f, w * .62f - pad, min(14f, start * .54f), Color.WHITE, true,
                alignment = if (data.rtl) Layout.Alignment.ALIGN_NORMAL else Layout.Alignment.ALIGN_OPPOSITE)
            val span = w / 5
            paint.shader = LinearGradient(0f, h * .50f, 0f, h * .62f,
                tint(data.accentColor, .96f), tint(data.accentColor, .86f), Shader.TileMode.CLAMP)
            canvas.drawRect(0f, h * .50f, w, h * .62f, paint); paint.shader = null
            val previous = data.previousPrayer?.index
            val next = data.nextPrayer?.index
            data.five.forEachIndexed { i, original ->
                val moment = if (original.index == next) data.nextPrayer ?: original else original
                val x = (if (data.rtl) 4 - i else i) * span
                val upcoming = moment.index == next
                val current = moment.index == previous
                if (upcoming || current) {
                    paint.shader = LinearGradient(x, h * .50f, x, h * .62f,
                        tint(data.accentColor, .12f), data.accentColor, Shader.TileMode.CLAMP)
                    canvas.drawRect(x, h * .50f, x + span, h * .62f, paint)
                    paint.shader = null
                    text(if (upcoming) data.word("لاحقًا", "Next", "Sonraki") else data.word("الآن", "Now", "Şimdi"),
                        x, h * .56f, span, min(10f, h * .08f), Color.WHITE, true)
                }
                if (upcoming) {
                    paint.color = tint(data.accentColor, .15f)
                    canvas.drawRect(x, h * .62f, x + span, h * .86f, paint)
                }
                val color = if (upcoming) Color.WHITE else ink
                text(data.prayerName(moment.index), x, h * .69f, span, min(14f, span * .24f), color, upcoming)
                text(data.time(moment.time), x, h * .81f, span, min(13f, span * .18f), color, upcoming)
            }
            val footer = canvas.save()
            canvas.clipPath(android.graphics.Path().apply {
                addRoundRect(RectF(0f, start, w, h), 16f, 16f, android.graphics.Path.Direction.CW)
            })
            paint.shader = LinearGradient(0f, h * .86f, w, h,
                shade(data.accentColor, .35f), shade(data.accentColor, .48f), Shader.TileMode.CLAMP)
            canvas.drawRect(0f, h * .86f, w, h, paint);paint.shader = null
            val footerSize = min(11f, h * .076f)
            text(data.numericDate(), 10f, h * .93f, w * .30f - 10f, footerSize, Color.WHITE, true,
                alignment = Layout.Alignment.ALIGN_NORMAL)
            text(data.weekday() + " " + data.hijriDate(), w * .33f, h * .93f, w * .67f - 10f,
                footerSize, Color.WHITE, true, alignment = if (data.rtl) Layout.Alignment.ALIGN_NORMAL else Layout.Alignment.ALIGN_OPPOSITE)
            canvas.restoreToCount(footer)
        }

        fun timeline(index: Int) {
            val day = java.text.SimpleDateFormat("dd", data.locale).apply { timeZone = data.zone }.format(java.util.Date(data.now))
            text(day, pad, h * .10f, 30f, 24f, ink, true)
            text(data.date(), pad + 35, h * .06f, w * .47f, 9f, ink)
            text(data.hijriDate(), pad + 35, h * .15f, w * .47f, 8f, secondary)
            val span = (w - 2 * pad) / 5
            val y = h * .34f
            paint.color = if (night) 0x50FFFFFF else tint(data.accentColor, .70f)
            paint.strokeWidth = 1f
            canvas.drawLine(pad + span / 2, y, w - pad - span / 2, y, paint)
            data.five.forEachIndexed { i, original ->
                val moment = if (original.index == index) data.displayedPrayer ?: original else original
                val x = pad + (if (data.rtl) 4 - i else i) * span
                val selected = moment.index == index
                mark(x + span / 2, y, if (selected) 3f else 2.5f, if (selected) accent else secondary)
                text(data.prayerName(moment.index), x, h * .50f, span, min(11f, span * .22f), if (selected) accent else ink, selected)
                text(data.time(moment.time), x, h * .68f, span, min(10f, span * .20f), if (selected) accent else secondary, selected)
            }
            val sunrise = data.today.firstOrNull { it.index == 1 }
            text(sunrise?.let { data.prayerName(1) + " " + data.time(it.time) }.orEmpty(), pad, h * .90f,
                w * .50f, 9f, secondary)
            text(data.city, w * .57f, h * .90f, w * .38f, 9f, secondary)
        }

        fun stack(lines: List<String>, sizes: List<Float>, colors: List<Int>) {
            lines.forEachIndexed { index, label ->
                caption(label, h * ((index + 1f) / (lines.size + 1)), sizes[index], colors[index], index > 0)
            }
        }

        fun season(title: String, count: String, ramadan: Boolean) {
            val iconX = if (data.rtl) w - 20 else 20f
            paint.color = accent
            canvas.drawCircle(iconX, h / 2, 11f, paint)
            text(if (ramadan) "☾" else "◆", iconX - 10, h / 2, 20f, 14f, white, true)
            val start = if (data.rtl) 5f else 33f
            val width = w - 38f
            text(title, start, h * .33f, width, 10f, accent)
            text(count, start, h * .66f, width, 14f, ink, true)
        }

        fun reading(title: String, surah: String, page: String) {
            val x = w / 2f
            val y = h * .22f
            paint.color = accent
            paint.style = Paint.Style.STROKE
            paint.strokeWidth = 1.4f
            val book = android.graphics.Path().apply {
                moveTo(x, y - 6); quadTo(x - 7, y - 10, x - 12, y - 6)
                lineTo(x - 12, y + 6); quadTo(x - 6, y + 4, x, y + 9)
                quadTo(x + 6, y + 4, x + 12, y + 6); lineTo(x + 12, y - 6)
                quadTo(x + 7, y - 10, x, y - 6); lineTo(x, y + 9)
            }
            canvas.drawPath(book, paint)
            paint.style = Paint.Style.FILL
            caption(title, h * .47f, 10f, accent)
            caption(surah, h * .65f, 16f, ink, true)
            caption(page, h * .82f, 10f, secondary)
        }

        private fun row(moment: WidgetPrayer, nextIndex: Int, x: Float, y: Float, width: Float, height: Float, onPhoto: Boolean = false) {
            val selected = moment.index == nextIndex && moment.time == data.displayedPrayer?.time
            val size = min(if (width < 105) 9.5f else 12f, height * .78f)
            if (selected) {
                paint.color = if (onPhoto) 0x55C7A45A else if (night) 0x443FB4A3 else 0x222A8C82
                canvas.drawRoundRect(x, y - height / 2f, x + width, y + height / 2f, 7f, 7f, paint)
            }
            val split = width * .49f
            val nameX = if (data.rtl) x + width - split else x
            val timeX = if (data.rtl) x else x + width - split
            val primary = if (onPhoto && selected) ivory else if (onPhoto) white else if (selected) accent else ink
            val name = data.prayerName(moment.index)
            val time = data.time(moment.time)
            text(name, nameX + 2, y, split - 4, size, primary, selected)
            text(time, timeX + 2, y, split - 4, size, primary, selected)
        }

        private fun rows(moments: List<WidgetPrayer>, index: Int, x: Float, top: Float, width: Float,
                         height: Float, onPhoto: Boolean = false) {
            if (moments.isEmpty()) return
            val rowHeight = height / moments.size
            moments.forEachIndexed { i, moment ->
                row(moment, index, x, top + rowHeight * (i + .5f), width, rowHeight * .94f, onPhoto)
            }
        }

        fun ring(name: String, time: String, title: String, prayer: WidgetPrayer) {
            val center = h * .27f
            val radius = min(w * .27f, h * .235f)
            val arc = RectF(w / 2 - radius, center - radius, w / 2 + radius, center + radius)
            paint.style = Paint.Style.STROKE
            paint.strokeWidth = 3f
            paint.strokeCap = Paint.Cap.ROUND
            paint.color = if (night) 0x44F7F2E0 else 0x332A8C82
            canvas.drawOval(arc, paint)
            val prior = data.previousPrayer?.time
            val end = data.nextPrayer?.time
            val fraction = if (prior == null || end == null || end <= prior) .24f else
                ((data.now - prior).toDouble() / (end - prior)).coerceIn(.04, .99).toFloat()
            paint.color = gold
            canvas.drawArc(arc, -90f, fraction * 360, false, paint)
            paint.style = Paint.Style.FILL
            caption(title, h * .13f, 10f, secondary)
            caption(name, h * .22f, 16f, ink, true)
            caption(time, h * .43f, 10f, secondary)
            rows(data.today, prayer.index, pad, h * .54f, w - pad * 2, h * .40f)
        }

        fun full(name: String, time: String, title: String, index: Int) {
            val day = java.text.SimpleDateFormat("dd", data.locale).apply { timeZone = data.zone }.format(java.util.Date(data.now))
            text(day, pad, h * .105f, 35f, 26f, accent, true)
            text(data.date(), pad + 43, h * .075f, w - 2 * pad - 43, 10f, ink, true,
                alignment = if (data.rtl) Layout.Alignment.ALIGN_OPPOSITE else Layout.Alignment.ALIGN_NORMAL)
            text(data.hijriDate(), pad + 43, h * .14f, w - 2 * pad - 43, 9f, secondary,
                alignment = if (data.rtl) Layout.Alignment.ALIGN_OPPOSITE else Layout.Alignment.ALIGN_NORMAL)
            paint.color = if (night) 0x30FFFFFF else tint(data.accentColor, .80f)
            canvas.drawRect(pad, h * .195f, w - pad, h * .195f + .65f, paint)
            val gap = 6f
            val cellW = (w - 2 * pad - 2 * gap) / 3
            val top = h * .23f
            val cellH = h * .32f
            data.today.map { if (it.index == index) data.displayedPrayer ?: it else it }.forEachIndexed { i, prayer ->
                val column = if (data.rtl) 2 - i % 3 else i % 3
                val x = pad + column * (cellW + gap)
                val y = top + (i / 3) * (cellH + gap)
                val selected = prayer.index == index && prayer.time == data.displayedPrayer?.time
                paint.color = if (selected) { if (night) navy else tint(data.accentColor, .94f) }
                    else if (night) 0x10FFFFFF else 0xAFFFFFFF.toInt()
                canvas.drawRoundRect(x, y, x + cellW, y + cellH, 10f, 10f, paint)
                paint.style = Paint.Style.STROKE
                paint.strokeWidth = if (selected) 1.3f else .6f
                paint.color = if (selected) accent else if (night) 0x30FFFFFF else tint(data.accentColor, .78f)
                canvas.drawRoundRect(x, y, x + cellW, y + cellH, 10f, 10f, paint)
                paint.style = Paint.Style.FILL
                val foreground = if (selected) accent else ink
                val detail = if (selected) accent else secondary
                prayerIcon(prayer.index, x + cellW / 2, y + cellH * .24f,
                    min(6f, cellH * .1f), if (selected) foreground else accent)
                text(data.prayerLabel(prayer), x + 3, y + cellH * .51f, cellW - 6,
                    min(11f, cellW * .18f), foreground, true)
                text(data.time(prayer.time), x + 3, y + cellH * .68f, cellW - 6,
                    min(11f, cellW * .18f), detail)
            }
            caption(data.city, h * .96f, 8f, secondary)
            brand(pad, h * .935f, min(17f, h * .06f))
        }

        private fun brand(x: Float, y: Float, size: Float) {
            haqLogo?.let { canvas.drawBitmap(it, null, RectF(x, y, x + size, y + size), paint) }
        }

        private fun prayerIcon(index: Int, x: Float, y: Float, radius: Float, color: Int) {
            paint.color = color
            paint.style = Paint.Style.STROKE
            paint.strokeWidth = 1.3f
            if (index == 5 || index == 0) {
                val crescent = android.graphics.Path().apply {
                    moveTo(x + radius * .4f, y - radius)
                    cubicTo(x - radius * 1.5f, y - radius, x - radius * 1.5f, y + radius, x + radius * .4f, y + radius)
                    cubicTo(x - radius * .6f, y + radius * .35f, x - radius * .6f, y - radius * .35f, x + radius * .4f, y - radius)
                }
                canvas.drawPath(crescent, paint)
            } else {
                canvas.drawCircle(x, y, radius * .57f, paint)
                for (ray in 0..7) {
                    val a = ray * Math.PI / 4
                    canvas.drawLine(x + kotlin.math.cos(a).toFloat() * radius * .8f,
                        y + kotlin.math.sin(a).toFloat() * radius * .8f,
                        x + kotlin.math.cos(a).toFloat() * radius * 1.12f,
                        y + kotlin.math.sin(a).toFloat() * radius * 1.12f, paint)
                }
                if (index == 1 || index == 4) canvas.drawLine(x - radius * 1.4f,
                    y + radius * .7f, x + radius * 1.4f, y + radius * .7f, paint)
            }
            paint.style = Paint.Style.FILL
        }

        fun medium(name: String, time: String, title: String, index: Int) {
            val info = if (data.rtl) w * .53f else 0f
            val table = if (data.rtl) 0f else w * .49f
            text(title, info + 4, h * .20f, w * .45f - 8, 9f, secondary)
            text(name, info + 4, h * .39f, w * .45f - 8, 15f, ink, true)
            text(time, info + 4, h * .55f, w * .45f - 8, 11f, ink)
            rows(data.five, index, table + 4, h * .09f, w * .49f - 8, h * .83f)
        }

        fun board(name: String, time: String, index: Int) {
            caption("$name · $time", h * .15f, 10f, accent, true)
            rows(data.five, index, 5f, h * .26f, w - 10f, h * .68f)
        }

        fun wide(title: String, name: String, index: Int) {
            val infoX = if (data.rtl) w * .50f else pad
            text(name, infoX, h * .23f, w * .45f - pad, min(19f, h * .23f), ink, true)
            val large = h >= 100
            if (large) {
                caption(data.city, h * .08f, 8f, secondary)
                brand(pad, h * .025f, min(17f, h * .13f))
                paint.color = if (night) 0x30FFFFFF else tint(data.accentColor, .80f)
                canvas.drawRect(pad, h * .44f, w - pad, h * .44f + .6f, paint)
            }
            val moments = data.today.map { if (it.index == index) data.displayedPrayer ?: it else it }
            val span = (w - 2 * pad) / maxOf(1, moments.size)
            moments.forEachIndexed { i, moment ->
                val x = pad + (if (data.rtl) moments.lastIndex - i else i) * span
                val selected = moment.index == index && moment.time == data.displayedPrayer?.time
                if (selected) {
                    paint.color = accent
                    canvas.drawRoundRect(x + 1, h * .425f, x + span - 1, h * .45f, 1f, 1f, paint)
                }
                val size = min(10f, span * .21f)
                val color = if (selected) accent else ink
                text(data.prayerName(moment.index), x, h * .54f, span, size, color, selected)
                text(data.time(moment.time), x, h * .71f, span, size * .9f, color, selected)
            }
            if (large) {
                val half = (w - 2 * pad) / 2
                text(data.hijriDate(), pad, h * .93f, half, 8f, secondary)
                text(data.date(), pad + half, h * .93f, half, 8f, secondary)
            }
        }

        fun mosqueNext(name: String, time: String, title: String, wide: Boolean) {
            if (wide) {
                val x = if (data.rtl) w * .52f else pad
                text(title, x, h * .24f, w * .43f, 10f, ivory)
                text(name, x, h * .47f, w * .43f, 17f, white, true)
                text(time, x, h * .72f, w * .43f, 20f, gold, true)
            } else {
                stack(listOf(title, name, time), listOf(10f, 17f, 20f), listOf(ivory, white, gold))
            }
        }

        fun mosqueSchedule(title: String, index: Int) {
            caption(title, h * .12f, 12f, ivory, true)
            paint.color = 0x99102A43.toInt()
            canvas.drawRoundRect(pad, h * .21f, w - pad, h * .93f, 13f, 13f, paint)
            rows(data.five, index, pad + 4f, h * .24f, w - 2 * pad - 8f, h * .66f, true)
        }
    }
}
