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
            else if (kind == "notification") checkNotification(context)
            else if (kind == "clearNotification") context.getSystemService(NotificationManager::class.java).cancel("haq-brand-test", 7247)
            else if (kind == "clear") HaqReminders.clearReminderTests(context)
            else if (kind == "advance") HaqAdhanService.current?.advanceTestRecording()
            else HaqReminders.scheduleReminderTest(context, kind, intent.getBooleanExtra("recurring", false))
        } catch (error: Exception) {
            android.util.Log.e("HaqReminderTest", "Unable to schedule test", error)
        }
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
        // Sunrise is never selected as the next obligatory prayer.
        check(WidgetData(metadata, days, boundary).nextPrayer?.index == 2)
        check(WidgetData(metadata, days, now + 240_000).nextPrayer == null)
        NextPrayerNotification.update(context, NextPrayerStore.scope(context), before, true, false)
        android.util.Log.i("HaqNextPrayerTest", "Boundary checks passed; real timetable resumes in 15 seconds")
    }
}
