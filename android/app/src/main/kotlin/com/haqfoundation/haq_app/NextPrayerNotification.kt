package com.haqfoundation.haq_app

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.SystemClock
import android.view.View
import android.widget.RemoteViews

internal object NextPrayerNotification {
    const val channelId = "haq_next_prayer"
    private const val tag = "haq-next-prayer"
    private const val id = 187
    private const val hour = 3_600_000L

    fun allowed(context: Context): Boolean =
        HaqReminders.allowed(context) && (Build.VERSION.SDK_INT < 26 ||
            context.getSystemService(NotificationManager::class.java)
                .getNotificationChannel(channelId)?.importance != NotificationManager.IMPORTANCE_NONE)

    private fun boundary(context: Context) = PendingIntent.getBroadcast(
        context, 0,
        Intent(context, NextPrayerNotificationReceiver::class.java)
            .setAction("com.haqfoundation.haq_app.REFRESH_NEXT_PRAYER"),
        PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
    )

    fun clear(context: Context) {
        context.getSystemService(NotificationManager::class.java).cancel(tag, id)
        context.getSystemService(AlarmManager::class.java).cancel(boundary(context))
    }

    fun update(context: Context, scope: String, model: WidgetData, countdown: Boolean, needsSchedule: Boolean) {
        val prayer = model.nextPrayer
        if (!model.hasLocation) {
            clear(context)
            return
        }
        if (prayer != null) {
            show(context, scope, model, prayer, countdown)
        } else {
            context.getSystemService(NotificationManager::class.java).cancel(tag, id)
        }

        // System UI runs the countdown. Wake the app only at a prayer or Hijri
        // date boundary, or to retry when the stored timetable is nearly empty.
        val target = minOf(
            prayer?.time ?: Long.MAX_VALUE,
            model.nextMidnight(),
            if (needsSchedule) model.now + hour else Long.MAX_VALUE,
        )
        val at = maxOf(target, System.currentTimeMillis() + 1_000)
        val alarms = context.getSystemService(AlarmManager::class.java)
        val wake = boundary(context)
        try {
            if (Build.VERSION.SDK_INT < 31 || alarms.canScheduleExactAlarms()) {
                alarms.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, wake)
            } else {
                alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, wake)
            }
        } catch (_: SecurityException) {
            alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, wake)
        }
    }

    private fun show(context: Context, scope: String, model: WidgetData, prayer: WidgetPrayer, countdown: Boolean) {
        val manager = context.getSystemService(NotificationManager::class.java)
        val label = model.word("الصلاة القادمة", "Next prayer", "Sıradaki namaz")
        val remaining = model.word("الوقت المتبقي", "Time remaining", "Kalan süre")
        val name = model.prayerName(prayer.index)
        val time = model.time(prayer.time)
        val date = model.hijriDate()
        val builder = if (Build.VERSION.SDK_INT >= 26) {
            manager.createNotificationChannel(NotificationChannel(channelId, label, NotificationManager.IMPORTANCE_LOW).apply {
                setSound(null, null)
                enableVibration(false)
                setShowBadge(false)
            })
            Notification.Builder(context, channelId)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(context).setPriority(Notification.PRIORITY_LOW)
        }
        val view = RemoteViews(context.packageName, R.layout.haq_next_prayer_notification).apply {
            setInt(R.id.haq_next_prayer_root, "setLayoutDirection", if (model.rtl) View.LAYOUT_DIRECTION_RTL else View.LAYOUT_DIRECTION_LTR)
            setTextViewText(R.id.haq_next_prayer_label, label)
            setTextViewText(R.id.haq_next_prayer_name, "$name · $time")
            setTextViewText(R.id.haq_next_prayer_date, date)
            setViewVisibility(R.id.haq_next_prayer_countdown, if (countdown) View.VISIBLE else View.GONE)
            if (countdown) {
                setContentDescription(R.id.haq_next_prayer_countdown, remaining)
                setChronometerCountDown(R.id.haq_next_prayer_countdown, true)
                setChronometer(R.id.haq_next_prayer_countdown,
                    SystemClock.elapsedRealtime() + (prayer.time - System.currentTimeMillis()).coerceAtLeast(0L),
                    null, true)
            }
        }
        builder.setSmallIcon(R.drawable.ic_haq_next_prayer)
            .setColor(0xFF2A8C82.toInt())
            .setContentTitle("$label · $name")
            .setContentText(time)
            .setContentIntent(NextPrayerStore.open(context, "prayer", scope))
            .setCustomContentView(view)
            .setStyle(Notification.DecoratedCustomViewStyle())
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setDefaults(0)
            .setSound(null)
            .setVibrate(null)
            .setShowWhen(false)
            .setVisibility(Notification.VISIBILITY_PUBLIC)
        if (Build.VERSION.SDK_INT >= 26) {
            // Hide expired times if Android delays the next boundary alarm.
            builder.setTimeoutAfter((prayer.time - System.currentTimeMillis()).coerceAtLeast(1L))
        }
        manager.notify(tag, id, builder.build())
    }
}
