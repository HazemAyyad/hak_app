package com.haqfoundation.haq_app

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.app.Notification
import android.app.NotificationManager
import android.os.Build
import org.json.JSONArray
import org.json.JSONObject

/** Fixed, local development fixtures; this receiver is absent from release APKs. */
class HaqReminderTestReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        try {
            val kind = intent.getStringExtra("kind") ?: "morning"
            if (kind == "nextPrayer") checkNextPrayer(context)
            else if (kind == "adhan") HaqReminders.schedulePrayerTest(context, "adhan", "nusuk-1", "pn-current", false, false)
            else if (kind == "playbackStatus") android.util.Log.i("HaqReminderTest",
                "Playback=${HaqAdhanService.current?.playback()}")
            else if (kind == "audioNotification") checkAudioNotification(context)
            else if (kind == "widgetResize") checkWidgetResize(context)
            else if (kind == "widgetPreviews") checkWidgetPreviews(context, intent.getBooleanExtra("catalog", false))
            else if (kind == "notification") checkNotification(context)
            else if (kind == "clearNotification") context.getSystemService(NotificationManager::class.java).cancel("haq-brand-test", 7247)
            else if (kind == "clear") HaqReminders.clearReminderTests(context)
            else if (kind == "advance") HaqAdhanService.current?.advanceTestRecording()
            else HaqReminders.scheduleReminderTest(context, kind, intent.getBooleanExtra("recurring", false))
        } catch (error: Exception) {
            android.util.Log.e("HaqReminderTest", "Unable to schedule test", error)
        }
    }

    private fun checkAudioNotification(context: Context) {
        val manager = context.getSystemService(NotificationManager::class.java)
        val channel = "haq_debug_audio_check"
        manager.createNotificationChannel(android.app.NotificationChannel(channel,
            "حق • اختبار مقاطعة الصوت", NotificationManager.IMPORTANCE_HIGH).apply {
                setSound(android.provider.Settings.System.DEFAULT_NOTIFICATION_URI,
                    android.media.AudioAttributes.Builder().setUsage(android.media.AudioAttributes.USAGE_NOTIFICATION).build())
            })
        manager.notify("haq-audio-check", 7248,
            HaqReminders.brand(context, Notification.Builder(context, channel))
                .setContentTitle("حق • اختبار إشعار أثناء الأذان")
                .setContentText("اختبار محلي مؤقت لاستمرار الصوت")
                .setTimeoutAfter(5_000).build())
    }

    private fun checkWidgetResize(context: Context) {
        val data = WidgetData(JSONObject().put("language", "ar"), JSONArray(), 3 * 3_600_000L)
        val renderer = HomeWidgetArtwork(context, data)
        fun textBounds(style: WidgetStyle, width: Int, height: Int): android.graphics.Rect {
            val view = renderer.render(style, width, height).apply(context, null)
            val image = view.findViewById<android.widget.ImageView>(R.id.haq_widget_image)
            val bitmap = (image.drawable as android.graphics.drawable.BitmapDrawable).bitmap
            val bounds = android.graphics.Rect()
            for (y in 0 until bitmap.height) {
                for (x in 0 until bitmap.width) {
                    if (android.graphics.Color.alpha(bitmap.getPixel(x, y)) > 100) {
                        bounds.union(x, y, x + 1, y + 1)
                    }
                }
            }
            check(!bounds.isEmpty && bounds.left > 0 && bounds.right < bitmap.width)
            check(bounds.top > 0 && bounds.bottom < bitmap.height)
            return bounds
        }

        for (style in listOf(WidgetStyle.DHIKR, WidgetStyle.DHIKR_BOLD)) {
            val small = textBounds(style, 175, 50)
            val wide = textBounds(style, 245, 50)
            val tall = textBounds(style, 175, 105)
            textBounds(style, 105, 40)
            check(wide.width() > small.width() && tall.height() > small.height()) {
                "Resize failed for $style: small=$small wide=$wide tall=$tall"
            }
        }
        renderer.render(WidgetStyle.TODAY_DHIKR, 105, 50).apply(context, null)
        renderer.render(WidgetStyle.TODAY_DHIKR, 245, 105).apply(context, null)
        android.util.Log.i("HaqWidgetTest", "Remembrance widget resize checks passed")
    }

    private fun checkWidgetPreviews(context: Context, catalog: Boolean) {
        val store = context.getSharedPreferences("haq_home_widgets", Context.MODE_PRIVATE)
        val metadata = JSONObject(store.getString("metadata", "{}") ?: "{}")
        var data = WidgetData(metadata, JSONArray(store.getString("schedule", "[]") ?: "[]"), System.currentTimeMillis())
        if (catalog) {
            val calendar = java.util.Calendar.getInstance(java.util.TimeZone.getTimeZone("Asia/Riyadh")).apply {
                clear(); set(2026, 10, 20, 12, 28)
            }
            val row = JSONArray().put(20261120)
            for ((hour, minute) in listOf(5 to 35, 6 to 56, 12 to 21, 15 to 25, 17 to 46, 19 to 16)) {
                val moment = calendar.clone() as java.util.Calendar
                moment.set(java.util.Calendar.HOUR_OF_DAY, hour); moment.set(java.util.Calendar.MINUTE, minute)
                row.put(moment.timeInMillis)
            }
            data = WidgetData(JSONObject().put("language", "ar").put("zone", "Asia/Riyadh")
                .put("city", "مكة المكرمة").put("accentColor", 0xFF2A8C82L), JSONArray().put(row), calendar.timeInMillis)
        }
        val folder = java.io.File(context.filesDir, if (catalog) "widget-catalog-previews" else "widget-previews").apply { mkdirs() }
        for ((style, width, height) in listOf(
            Triple(WidgetStyle.PRAYER_WIDE, 340, 145),
            Triple(WidgetStyle.PRAYER_FULL, 340, 320),
            Triple(WidgetStyle.PRAYER_SMALL, 120, 110),
            Triple(WidgetStyle.PRAYER_MEDIUM, 340, 160),
            Triple(WidgetStyle.PRAYER_BOARD, 340, 145),
            Triple(WidgetStyle.NEXT_COUNTDOWN, 340, 65),
            Triple(WidgetStyle.NEXT_COMPACT, 340, 145),
            Triple(WidgetStyle.PRAYER_CIRCLE, 170, 170),
            Triple(WidgetStyle.HIJRI_MOON, 170, 170),
        )) {
            val view = HomeWidgetArtwork(context, data).render(style, width, height).apply(context, null)
            val density = context.resources.displayMetrics.density
            val w = (width * density).toInt(); val h = (height * density).toInt()
            view.measure(android.view.View.MeasureSpec.makeMeasureSpec(w, android.view.View.MeasureSpec.EXACTLY),
                android.view.View.MeasureSpec.makeMeasureSpec(h, android.view.View.MeasureSpec.EXACTLY))
            view.layout(0, 0, w, h)
            val bitmap = android.graphics.Bitmap.createBitmap(w, h, android.graphics.Bitmap.Config.ARGB_8888)
            view.draw(android.graphics.Canvas(bitmap))
            java.io.File(folder, "${style.name.lowercase()}.png").outputStream().use {
                bitmap.compress(android.graphics.Bitmap.CompressFormat.PNG, 100, it)
            }
            bitmap.recycle()
        }
        android.util.Log.i("HaqWidgetTest", "Widget previews saved; Hijri=${data.hijriDate()}, Gregorian=${data.date()}")
    }

    private fun checkNotification(context: Context) {
        HaqReminders.channels(context)
        check(HaqReminders.allowed(context))
        val builder = if (Build.VERSION.SDK_INT >= 26)
            Notification.Builder(context, "haq_community_push") else Notification.Builder(context)
        if (Build.VERSION.SDK_INT >= 26) builder.setTimeoutAfter(60_000)
        val notification = HaqReminders.brand(context, builder)
            .setContentTitle("حق • اختبار الإشعار")
            .setContentText("هذا إشعار محلي للتحقق من ظهور شعار حق أعلى الشاشة")
            .setContentIntent(HaqReminders.open(context, "messages", HaqReminders.plan(context).optString("scope")))
            .setAutoCancel(true)
            .setVisibility(Notification.VISIBILITY_PRIVATE)
            .setPriority(Notification.PRIORITY_HIGH)
            .build()
        check(notification.smallIcon.resId == R.drawable.ic_haq_reminder)
        check(notification.getLargeIcon() != null)
        context.getSystemService(NotificationManager::class.java).notify("haq-brand-test", 7247, notification)
        android.util.Log.i("HaqNotificationTest", "Posted branded notice on the real public-message channel")
    }

    private fun checkNextPrayer(context: Context) {
        val now = System.currentTimeMillis()
        val metadata = JSONObject().put("language", "ar").put("zone", "Asia/Hebron")
        val day = WidgetData(metadata, JSONArray(), now).dayKeyIn(0)
        // A short notification boundary fixture. It never changes saved prayer
        // settings, reminders, or the timetable used by widgets and alarms.
        val boundary = now + 15_000
        val row = JSONArray().put(day).put(boundary).put(now + 30_000)
            .put(now + 60_000).put(now + 120_000).put(now + 180_000).put(now + 240_000)
        val days = JSONArray().put(row)
        val before = WidgetData(metadata, days, now)
        check(before.nextPrayer == WidgetPrayer(0, boundary))
        // This is the display timetable; adhan rules separately exclude sunrise.
        check(WidgetData(metadata, days, boundary).nextPrayer?.index == 1)
        check(WidgetData(metadata, days, now + 240_000).nextPrayer == null)
        NextPrayerNotification.update(context, NextPrayerStore.scope(context), before, true, false)
        android.util.Log.i("HaqNextPrayerTest", "Boundary checks passed; real timetable resumes in 15 seconds")
    }
}
