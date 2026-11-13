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
import android.os.SystemClock
import android.text.Layout
import android.text.StaticLayout
import android.text.TextDirectionHeuristics
import android.text.TextPaint
import android.text.TextUtils
import android.util.TypedValue
import android.view.View
import android.widget.RemoteViews
import kotlin.math.min

internal class HomeWidgetArtwork(private val context: Context, private val data: WidgetData) {
    private val navy = Color.rgb(16, 42, 67)
    private val teal = Color.rgb(8, 103, 95)
    private val gold = Color.rgb(199, 164, 90)
    private val ivory = Color.rgb(247, 242, 224)
    private val white = Color.rgb(255, 252, 247)
    private val night = context.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK ==
        Configuration.UI_MODE_NIGHT_YES
    private val ink = if (night) ivory else navy
    private val secondary = if (night) Color.rgb(182, 200, 209) else Color.rgb(79, 97, 109)
    private val accent = if (night) gold else teal

    private val font by lazy {
        try {
            Typeface.createFromAsset(context.assets, "flutter_assets/assets/fonts/Cairo.ttf")
        } catch (_: Exception) {
            Typeface.create("sans-serif", Typeface.NORMAL)
        }
    }
    private val bold by lazy { Typeface.create(font, Typeface.BOLD) }
    private val mosque by lazy {
        try {
            context.assets.open("flutter_assets/assets/religious/header_medina.png").use(BitmapFactory::decodeStream)
        } catch (_: Exception) {
            null
        }
    }

    private data class Timer(val y: Float, val size: Float, val color: Int, val deadline: Long, val center: Float = .5f)

    fun render(style: WidgetStyle, proposedWidth: Int, proposedHeight: Int): RemoteViews {
        val width = (if (proposedWidth > 0) proposedWidth else style.width).coerceIn(92, 420)
        val height = (if (proposedHeight > 0) proposedHeight else style.height).coerceIn(40, 410)
        val density = context.resources.displayMetrics.density.coerceAtMost(2f)
        val bitmap = Bitmap.createBitmap((width * density).toInt(), (height * density).toInt(), Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        canvas.scale(density, density)
        val card = Card(canvas, width.toFloat(), height.toFloat())
        val next = data.nextPrayer
        val spoken = mutableListOf<String>()
        val timer = when (style) {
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
                card.stack(listOf(title, text), listOf(10f, 17f), listOf(accent, ink))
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
                    else data.word("الصلاة القادمة", "Next prayer", "Sıradaki namaz")
                if (style != WidgetStyle.NEXT_COMPACT) card.background(photograph)
                if (prayer == null) {
                    val message = if (data.hasLocation) data.word("المواقيت غير متاحة", "Times unavailable", "Vakitler yok")
                        else data.word("حدّد موقعك في حق", "Set location in Haq", "Haq’ta konum seçin")
                    if (style == WidgetStyle.NEXT_COMPACT) card.transparentText(message, false)
                    else card.stack(listOf(heading, message), listOf(10f, 14f),
                        listOf(if (photograph) gold else accent, if (photograph) white else ink))
                    spoken.add(message)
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
                            card.transparentText("$name · $time", false)
                            null
                        }
                        WidgetStyle.NEXT_COUNTDOWN -> {
                            card.caption("$name · $time", height * .23f, 12f, ink)
                            Timer(height * .46f, min(19f, height * .40f), accent, prayer.time)
                        }
                        WidgetStyle.PRAYER_SMALL, WidgetStyle.IFTAR -> {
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
                            Timer(height * .30f, 12f, accent, prayer.time, if (data.rtl) .73f else .27f)
                        }
                        WidgetStyle.PRAYER_MEDIUM -> {
                            card.medium(name, time, heading, prayer.index)
                            Timer(height * .65f, 16f, accent, prayer.time, if (data.rtl) .76f else .24f)
                        }
                        WidgetStyle.PRAYER_BOARD -> {
                            card.board(name, time, prayer.index)
                            null
                        }
                        WidgetStyle.PRAYER_WIDE -> {
                            card.wide(heading, name, prayer.index)
                            null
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
            setViewVisibility(R.id.haq_widget_timer, if (timer == null) View.GONE else View.VISIBLE)
            if (timer != null) {
                val pixels = context.resources.displayMetrics.density
                val shift = width * (timer.center * 2 - 1) * pixels
                setViewPadding(R.id.haq_widget_timer, shift.coerceAtLeast(0f).toInt(), (timer.y * pixels).toInt(),
                    (-shift).coerceAtLeast(0f).toInt(), 0)
                setTextViewTextSize(R.id.haq_widget_timer, TypedValue.COMPLEX_UNIT_SP, timer.size)
                setTextColor(R.id.haq_widget_timer, timer.color)
                setChronometerCountDown(R.id.haq_widget_timer, true)
                val remaining = (timer.deadline - data.now).coerceAtLeast(0)
                setChronometer(R.id.haq_widget_timer, SystemClock.elapsedRealtime() + remaining, null, true)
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
                if (photo || night) navy else white, if (photo || night) teal else ivory, Shader.TileMode.CLAMP)
            canvas.drawRoundRect(rect, radius, radius, paint)
            paint.shader = null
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
            shadow: Boolean = false, maxLines: Int = 1,
        ) {
            if (value.isBlank() || width < 5f) return
            val textPaint = TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
                this.color = color
                textSize = size
                typeface = if (weight) bold else font
                textLocale = data.locale
                if (shadow) setShadowLayer(2f, 0f, 1f, navy)
            }
            val layout = StaticLayout.Builder.obtain(value, 0, value.length, textPaint, width.toInt())
                .setTextDirection(TextDirectionHeuristics.FIRSTSTRONG_LTR)
                .setAlignment(alignment)
                .setIncludePad(false)
                .setMaxLines(maxLines)
                .setEllipsize(TextUtils.TruncateAt.END)
                .build()
            val state = canvas.save()
            canvas.translate(left, center - layout.height / 2f)
            layout.draw(canvas)
            canvas.restoreToCount(state)
        }

        fun caption(value: String, y: Float, size: Float, color: Int, weight: Boolean = false) =
            text(value, pad, y, w - pad * 2, size, color, weight)

        fun transparentText(value: String, weight: Boolean) {
            text(value, pad, h / 2, w - pad * 2, if (weight) 19f else 15f, white, weight,
                shadow = true, maxLines = 2)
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
            val selected = moment.index == nextIndex && moment.time == data.nextPrayer?.time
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
            val prior = data.today.lastOrNull { it.time < data.now }?.time
            val fraction = if (prior == null) .24f else
                ((data.now - prior).toDouble() / (prayer.time - prior)).coerceIn(.04, .99).toFloat()
            paint.color = gold
            canvas.drawArc(arc, -90f, fraction * 360, false, paint)
            paint.style = Paint.Style.FILL
            caption(title, h * .13f, 10f, secondary)
            caption(name, h * .22f, 16f, ink, true)
            caption(time, h * .43f, 10f, secondary)
            rows(data.today, prayer.index, pad, h * .54f, w - pad * 2, h * .40f)
        }

        fun full(name: String, time: String, title: String, index: Int) {
            val half = (w - pad * 2 - 8) / 2
            paint.color = if (night) 0x25102A43 else 0xDFFFFFFF.toInt()
            canvas.drawRoundRect(pad, 9f, pad + half, h * .40f, 10f, 10f, paint)
            canvas.drawRoundRect(w - pad - half, 9f, w - pad, h * .40f, 10f, 10f, paint)
            val first = if (data.rtl) w - pad - half else pad
            val second = if (data.rtl) pad else w - pad - half
            text(title, first + 2, h * .12f, half - 4, 9f, accent)
            text(name, first + 2, h * .21f, half - 4, 15f, ink, true)
            text(time, first + 2, h * .27f, half - 4, 9f, ink)
            text(data.city, second + 2, h * .12f, half - 4, 9f, accent)
            text(data.date(), second + 2, h * .21f, half - 4, 11f, ink, true)
            text(data.hijriDate(), second + 2, h * .29f, half - 4, 9f, secondary)
            val items = data.today + data.extras
            rows(items.take(5), index, first, h * .43f, half, h * .51f)
            rows(items.drop(5), index, second, h * .43f, half, h * .41f)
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
            caption("$title · $name", h * .18f, 12f, accent, true)
            val span = (w - 2 * pad) / 5
            data.five.forEachIndexed { i, moment ->
                val x = pad + (if (data.rtl) 4 - i else i) * span
                val selected = moment.index == index && moment.time == data.nextPrayer?.time
                if (selected) {
                    paint.color = if (night) 0x443FB4A3 else 0x222A8C82
                    canvas.drawRoundRect(x + 2, h * .30f, x + span - 2, h * .86f, 8f, 8f, paint)
                }
                val size = min(10f, span * .23f)
                text(data.prayerName(moment.index), x, h * .48f, span, size, ink, selected)
                text(data.time(moment.time), x, h * .69f, span, size, accent, selected)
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
