package com.haqfoundation.haq_app

import android.os.SystemClock
import android.view.View
import android.widget.RemoteViews

/** A signed distance from the prayer instant, rendered by the launcher/System UI. */
internal object HaqPrayerClock {
    fun bind(view: RemoteViews, clockId: Int, signId: Int, prayerAt: Long, now: Long, countingUp: Boolean) {
        // A future base produces Android's own negative sign. After the base is
        // reached the SAME clock starts increasing, even if a boundary broadcast
        // is delayed. Countdown mode instead keeps decreasing below zero and,
        // with a separate minus, used to display "− −01:20" on MIUI.
        view.setChronometerCountDown(clockId, false)
        view.setChronometer(clockId, SystemClock.elapsedRealtime() + prayerAt - now, null, true)
        // Android supplies the negative sign; only the explicit elapsed state
        // needs a separate plus (some launchers ignore Chronometer.format).
        view.setTextViewText(signId, if (countingUp) "+" else "")
        view.setViewVisibility(signId, if (countingUp) View.VISIBLE else View.GONE)
    }
}
