package com.haqfoundation.haq_app

import android.app.AlarmManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.icu.util.IslamicCalendar
import android.icu.util.TimeZone
import android.net.Uri
import android.os.Handler
import android.os.Looper
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel
import org.json.JSONArray
import org.json.JSONObject
import java.util.Calendar
import java.util.Locale
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicBoolean
import kotlin.math.min

internal enum class WidgetStyle(
    val provider: Class<out AppWidgetProvider>,
    val width: Int,
    val height: Int,
) {
    DHIKR(HaqHomeWidget.Dhikr::class.java, 175, 50),
    DHIKR_BOLD(HaqHomeWidget.DhikrBold::class.java, 175, 50),
    NEXT_COUNTDOWN(HaqHomeWidget.NextCountdown::class.java, 175, 50),
    PRAYER_RING(HaqHomeWidget.PrayerRing::class.java, 190, 220),
    PRAYER_FULL(HaqHomeWidget.PrayerFull::class.java, 245, 220),
    PRAYER_MEDIUM(HaqHomeWidget.PrayerMedium::class.java, 245, 150),
    PRAYER_SMALL(HaqHomeWidget.PrayerSmall::class.java, 105, 105),
    IFTAR(HaqHomeWidget.Iftar::class.java, 105, 105),
    PRAYER_BOARD(HaqHomeWidget.PrayerBoard::class.java, 245, 105),
    NEXT_COMPACT(HaqHomeWidget.NextCompact::class.java, 245, 105),
    PRAYER_CIRCLE(HaqHomeWidget.PrayerCircle::class.java, 110, 110),
    HIJRI_MOON(HaqHomeWidget.HijriMoon::class.java, 110, 110),
    RAMADAN(HaqHomeWidget.Ramadan::class.java, 105, 50),
    HAJJ(HaqHomeWidget.Hajj::class.java, 105, 50),
    MOSQUE_SMALL(HaqHomeWidget.MosqueSmall::class.java, 105, 105),
    MOSQUE_WIDE(HaqHomeWidget.MosqueWide::class.java, 245, 105),
    MOSQUE_LARGE(HaqHomeWidget.MosqueLarge::class.java, 245, 220),
    TODAY_DHIKR(HaqHomeWidget.TodayDhikr::class.java, 245, 50),
    QURAN_RESUME(HaqHomeWidget.QuranResume::class.java, 105, 105),
    PRAYER_WIDE(HaqHomeWidget.PrayerWide::class.java, 245, 105);

    val isPrayer: Boolean get() = this !in setOf(DHIKR, DHIKR_BOLD, TODAY_DHIKR, RAMADAN, HAJJ, QURAN_RESUME, HIJRI_MOON)
    val isDhikr: Boolean get() = this in setOf(DHIKR, DHIKR_BOLD, TODAY_DHIKR)
    // Keep updating old instances while exposing reordered picker entries.
    // MIUI retains the original registration order of existing providers.
    val providers: List<Class<out AppWidgetProvider>> get() = listOf(provider) + listOfNotNull(when (this) {
        DHIKR -> HaqHomeWidget.RemembrancePicker::class.java
        NEXT_COUNTDOWN -> HaqHomeWidget.CountdownPicker::class.java
        PRAYER_FULL -> HaqHomeWidget.PrayerCardsPicker::class.java
        PRAYER_MEDIUM -> HaqHomeWidget.PrayerTimelinePicker::class.java
        PRAYER_SMALL -> HaqHomeWidget.PrayerSquarePicker::class.java
        IFTAR -> HaqHomeWidget.IftarPicker::class.java
        else -> null
    })
}

abstract class HaqHomeWidget : AppWidgetProvider() {
    class Dhikr : HaqHomeWidget()
    class DhikrBold : HaqHomeWidget()
    class NextCountdown : HaqHomeWidget()
    class PrayerRing : HaqHomeWidget()
    class PrayerFull : HaqHomeWidget()
    class PrayerMedium : HaqHomeWidget()
    class PrayerSmall : HaqHomeWidget()
    class Iftar : HaqHomeWidget()
    class PrayerBoard : HaqHomeWidget()
    class NextCompact : HaqHomeWidget()
    class Ramadan : HaqHomeWidget()
    class Hajj : HaqHomeWidget()
    class MosqueSmall : HaqHomeWidget()
    class MosqueWide : HaqHomeWidget()
    class MosqueLarge : HaqHomeWidget()
    class TodayDhikr : HaqHomeWidget()
    class QuranResume : HaqHomeWidget()
    class PrayerWide : HaqHomeWidget()
    class PrayerCircle : HaqHomeWidget()
    class HijriMoon : HaqHomeWidget()
    class RemembrancePicker : HaqHomeWidget()
    class CountdownPicker : HaqHomeWidget()
    class PrayerCardsPicker : HaqHomeWidget()
    class PrayerTimelinePicker : HaqHomeWidget()
    class PrayerSquarePicker : HaqHomeWidget()
    class IftarPicker : HaqHomeWidget()

    override fun onReceive(context: Context, intent: Intent) {
        when (intent.action) {
            AppWidgetManager.ACTION_APPWIDGET_UPDATE,
            AppWidgetManager.ACTION_APPWIDGET_OPTIONS_CHANGED,
            AppWidgetManager.ACTION_APPWIDGET_DELETED,
            AppWidgetManager.ACTION_APPWIDGET_DISABLED -> {
                WidgetStore.requestFromBroadcast(context, goAsync())
            }
            else -> super.onReceive(context, intent)
        }
    }
}

class HaqHomeWidgetClock : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        WidgetStore.requestFromBroadcast(context, goAsync())
    }
}

internal class HomeWidgetChannel(
    private val activity: MainActivity,
    private val channel: MethodChannel,
) {
    private var pendingRoute: String? = null

    init {
        capture(activity.intent, notify = false)
        channel.setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "takeRoute" -> {
                        val route = pendingRoute
                        pendingRoute = null
                        result.success(route)
                    }
                    "metadata", "schedulePending", "schedule" -> {
                        WidgetStore.save(activity, call.method, JSONObject(call.arguments as String))
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            } catch (error: Exception) {
                result.error("home_widget", error.message, null)
            }
        }
    }

    fun capture(intent: Intent?, notify: Boolean = true) {
        if (intent?.action != WidgetStore.openAction) return
        val uri = intent.data ?: return
        if (uri.scheme != "haq-widget" || uri.host != "open" || uri.pathSegments.size != 1) return
        val route = uri.lastPathSegment
        val scope = uri.getQueryParameter("scope")
        if (scope != null && scope != WidgetStore.scope(activity)) return
        if (route !in WidgetStore.routes) return
        pendingRoute = route
        intent.data = null
        if (notify) channel.invokeMethod("routeAvailable", null)
    }

    fun dispose() {
        channel.setMethodCallHandler(null)
    }
}

internal object WidgetStore {
    const val channelName = "com.haqfoundation.haq_app/home_widgets"
    const val openAction = "com.haqfoundation.haq_app.OPEN_HOME_WIDGET"
    val routes = setOf("adhkar-morning", "adhkar-evening", "qibla", "quran-resume", "messages",
        "quran", "adhkar", "adhkar-today", "prayer", "ramadan")
    private const val refreshAction = "com.haqfoundation.haq_app.REFRESH_HOME_WIDGET"
    private const val hour = 3_600_000L
    private val worker = Executors.newSingleThreadExecutor()
    private val broadcastTimeouts = Executors.newSingleThreadScheduledExecutor()
    private val main = Handler(Looper.getMainLooper())
    private var engine: FlutterEngine? = null
    private var lastRefreshAttempt = 0L
    private var lastAttemptConfig: String? = null
    private var refreshRequested = false
    private var updating = false
    private var queued = false
    private val completions = mutableListOf<() -> Unit>()

    private fun prefs(context: Context) = context.getSharedPreferences("haq_home_widgets", Context.MODE_PRIVATE)

    fun scope(context: Context): String = metadata(prefs(context)).optString("scope")

    private fun metadata(store: android.content.SharedPreferences) =
        JSONObject(store.getString("metadata", "{}") ?: "{}")

    fun open(context: Context, route: String, scope: String? = null): PendingIntent {
        val uri = Uri.parse("haq-widget://open/$route").buildUpon().apply {
            if (scope != null) appendQueryParameter("scope", scope)
        }.build()
        return PendingIntent.getActivity(context, 0,
            Intent(context, MainActivity::class.java)
                .setAction(openAction).setData(uri)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
    }

    fun save(context: Context, method: String, data: JSONObject) {
        val store = prefs(context)
        val meta = metadata(store)
        val scope = data.getString("scope")
        val change = store.edit()
        when (method) {
            "metadata" -> {
                if (scope != meta.optString("scope")) change.remove("config").remove("schedule")
                change.putString("metadata", data.toString())
            }
            "schedulePending" -> {
                if (scope != meta.optString("scope")) return
                val config = data.getString("config")
                if (store.getString("config", null) == config) return
                change.putString("config", config).remove("schedule")
            }
            "schedule" -> {
                if (scope != meta.optString("scope")) return
                if (data.has("config") && store.getString("config", null) != data.getString("config")) return
                if (!data.has("config")) change.remove("config")
                change.putString("schedule", data.getJSONArray("days").toString())
            }
        }
        change.apply()
        request(context)
    }

    fun requestFromBroadcast(context: Context, pending: BroadcastReceiver.PendingResult) {
        val finished = AtomicBoolean(false)
        fun finishOnce() {
            if (finished.compareAndSet(false, true)) pending.finish()
        }
        // Rendering can outlast the launcher's foreground broadcast deadline
        // during a cold start. Release Android's broadcast while the work drains.
        val timeout = broadcastTimeouts.schedule({ finishOnce() }, 4, TimeUnit.SECONDS)
        request(context, refreshStaleSchedule = true) {
            timeout.cancel(false)
            finishOnce()
        }
    }

    fun request(context: Context, refreshStaleSchedule: Boolean = false, finished: (() -> Unit)? = null) {
        val app = context.applicationContext
        if (finished != null) completions.add(finished)
        refreshRequested = refreshRequested || refreshStaleSchedule
        if (updating) {
            queued = true
            return
        }
        updating = true
        val allowRefresh = refreshRequested
        refreshRequested = false
        val callbacks = completions.toList()
        completions.clear()
        worker.execute {
            try {
                update(app, allowRefresh)
            } catch (error: Exception) {
                android.util.Log.w("HaqHomeWidget", "Widget update failed", error)
            } finally {
                callbacks.forEach { it() }
                main.post {
                    updating = false
                    if (queued) {
                        queued = false
                        request(app)
                    }
                }
            }
        }
    }

    private fun update(context: Context, allowRefresh: Boolean) {
        val manager = AppWidgetManager.getInstance(context)
        val active = WidgetStyle.entries.mapNotNull { style ->
            val ids = style.providers.flatMap { provider ->
                manager.getAppWidgetIds(ComponentName(context, provider)).toList()
            }.toIntArray()
            if (ids.isEmpty()) null else style to ids
        }
        val alarm = context.getSystemService(AlarmManager::class.java)
        val wake = PendingIntent.getBroadcast(context, 0,
            Intent(context, HaqHomeWidgetClock::class.java).setAction(refreshAction),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
        val now = System.currentTimeMillis()
        val prefs = prefs(context)
        val metadata = metadata(prefs)
        if (active.isEmpty()) {
            alarm.cancel(wake)
            return
        }
        val days = JSONArray(prefs.getString("schedule", "[]") ?: "[]")
        val model = WidgetData(metadata, days, now)
        val hasPrayer = active.any { it.first.isPrayer }
        val refreshConfig = prefs.getString("config", null)
        val needsSchedule = hasPrayer && model.latestScheduleKey <= model.dayKeyIn(7) && refreshConfig != null
        if (allowRefresh && needsSchedule) {
            main.post { refreshSchedule(context, metadata.optString("scope"), refreshConfig!!, now) }
        }
        val renderer = HomeWidgetArtwork(context, model)
        for ((style, ids) in active) {
            for (id in ids) {
                val options = manager.getAppWidgetOptions(id)
                val landscape = context.resources.configuration.orientation == android.content.res.Configuration.ORIENTATION_LANDSCAPE
                val width = options.getInt(if (landscape) AppWidgetManager.OPTION_APPWIDGET_MAX_WIDTH else AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, style.width)
                val height = options.getInt(if (landscape) AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT else AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT, style.height)
                val remote = renderer.render(style, width, height)
                remote.setOnClickPendingIntent(R.id.haq_widget_root, open(context, model.route(style)))
                manager.updateAppWidget(id, remote)
            }
        }
        var next = model.nextMidnight()
        if (active.any { it.first.isDhikr }) {
            next = min(next, (now / hour + 1) * hour)
            next = min(next, model.nextAdhkarChange())
        }
        if (hasPrayer) {
            model.nextPrayer?.let { next = min(next, it.time) }
            next = min(next, model.nextTimerChange())
            model.iftar?.takeIf { it.time > now }?.let { next = min(next, it.time) }
            if (needsSchedule) next = min(next, now + hour)
        }
        if (model.nextPrayer != null && active.any { it.first in setOf(WidgetStyle.PRAYER_RING, WidgetStyle.PRAYER_CIRCLE, WidgetStyle.PRAYER_MEDIUM) }) {
            val quarterHour = hour / 4
            next = min(next, (now / quarterHour + 1) * quarterHour)
        }
        val trigger = maxOf(next, now + 1_000)
        // Counts are drawn by the launcher clock. Refresh the prayer/name/sign
        // at a boundary even in Doze; a non-wakeup RTC alarm can leave the old
        // event displayed after its deadline while the launcher keeps ticking.
        try {
            if (android.os.Build.VERSION.SDK_INT < 31 || alarm.canScheduleExactAlarms()) {
                alarm.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, trigger, wake)
            } else {
                alarm.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, trigger, wake)
            }
        } catch (_: SecurityException) {
            alarm.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, trigger, wake)
        }
    }

    private fun refreshSchedule(context: Context, scope: String, config: String, now: Long) {
        if (engine != null || (lastAttemptConfig == config && now - lastRefreshAttempt in 0 until hour)) return
        lastRefreshAttempt = now
        lastAttemptConfig = config
        val loader = FlutterInjector.instance().flutterLoader()
        try {
            loader.startInitialization(context)
            loader.ensureInitializationCompleteAsync(context, null, main) {
                startRefreshEngine(context, scope, config, now)
            }
        } catch (error: Exception) {
            android.util.Log.w("HaqHomeWidget", "Schedule refresh initialization failed", error)
        }
    }

    private fun startRefreshEngine(context: Context, scope: String, config: String, now: Long) {
        if (engine != null || prefs(context).getString("config", null) != config) return
        try {
            val flutter = FlutterEngine(context, null, false)
            engine = flutter
            val channel = MethodChannel(flutter.dartExecutor.binaryMessenger, channelName)
            val finish = Runnable {
                if (engine === flutter) {
                    channel.setMethodCallHandler(null)
                    engine = null
                    flutter.destroy()
                }
            }
            main.postDelayed(finish, 35_000)
            channel.setMethodCallHandler { call, result ->
                when (call.method) {
                    "refreshArgs" -> result.success(mapOf("scope" to scope, "config" to config, "now" to now))
                    "refreshDone" -> {
                        val packet = call.arguments as? String
                        if (packet != null) {
                            try {
                                save(context, "schedule", JSONObject(packet))
                            } catch (error: Exception) {
                                android.util.Log.w("HaqHomeWidget", "Schedule refresh result failed", error)
                            }
                        }
                        result.success(null)
                        main.removeCallbacks(finish)
                        main.post(finish)
                    }
                    else -> result.notImplemented()
                }
            }
            val bundle = FlutterInjector.instance().flutterLoader().findAppBundlePath()
            flutter.dartExecutor.executeDartEntrypoint(
                DartExecutor.DartEntrypoint(bundle,
                    "package:haq_app/features/home_widgets/home_widget_bridge.dart", "refreshHomeWidgetSchedule"),
            )
        } catch (error: Exception) {
            engine?.destroy()
            engine = null
            android.util.Log.w("HaqHomeWidget", "Schedule refresh could not start", error)
        }
    }
}

internal data class WidgetPrayer(val index: Int, val time: Long)

internal class WidgetData(private val metadata: JSONObject, schedule: JSONArray, val now: Long) {
    val accentColor = metadata.optLong("accentColor", 0xFF2A8C82L).toInt() or 0xFF000000.toInt()
    val language = metadata.optString("language").ifBlank { Locale.getDefault().language }
    val rtl = language in setOf("ar", "ur", "fa")
    val locale: Locale = Locale.forLanguageTag(language + "-u-nu-latn")
    val zone: java.util.TimeZone = metadata.optString("zone").takeIf { it.isNotBlank() && it != "null" }
        ?.let(java.util.TimeZone::getTimeZone) ?: java.util.TimeZone.getDefault()
    val city = metadata.optString("city").takeUnless { it == "null" }.orEmpty()
    val surah = metadata.optString("surah").takeUnless { it == "null" }.orEmpty()
    val page = metadata.optInt("page").takeIf { it in 1..604 }
    private val days = (0 until schedule.length()).mapNotNull { schedule.optJSONArray(it) }
    private val correction = metadata.optInt("hijriOffset").coerceIn(-3, 3)
    private val dayStart = metadata.optInt("dayStart", 360).coerceIn(0, 1439)
    private val nightStart = metadata.optInt("nightStart", 1080).coerceIn(0, 1439)
    // Display boundaries include sunrise, as in a daily prayer timetable.
    // Adhan scheduling is independent and still excludes sunrise.
    private val displayEvents = 0..5
    val latestScheduleKey = days.maxOfOrNull { it.optInt(0) } ?: 0
    private val currentDay = days.firstOrNull { it.optInt(0) == dayKeyIn(0) }
    val today = (0..5).mapNotNull { index -> prayer(currentDay, index) }
    val five = today.filter { it.index != 1 }
    val extras = (6..8).mapNotNull { index -> prayer(currentDay, index) }
    private val nearbyPrayers = days.asSequence()
        .filter { it.optInt(0) in dayKeyIn(-1)..dayKeyIn(1) }
        .flatMap { day -> displayEvents.asSequence().mapNotNull { prayer(day, it) } }
        .toList()
    val nextPrayer = nearbyPrayers.filter { it.time > now }.minByOrNull { it.time }
    val previousPrayer = nearbyPrayers.filter { it.time <= now }.maxByOrNull { it.time }
    val elapsedUntil: Long? = previousPrayer?.let { previous -> nextPrayer?.let { next ->
        // Salatuk's persistent mode counts normal events for 31 minutes.
        // Isha remains the displayed event until the next civil midnight.
        val end = if (previous.index == 5) civil(previous.time).apply {
            add(Calendar.DATE, 1)
            set(Calendar.HOUR_OF_DAY, 0); set(Calendar.MINUTE, 0)
            set(Calendar.SECOND, 0); set(Calendar.MILLISECOND, 0)
        }.timeInMillis else previous.time + 31 * 60_000L
        minOf(end, next.time)
    } }
    val countingUp = elapsedUntil?.let { now < it } == true
    val displayedPrayer get() = if (countingUp) previousPrayer else nextPrayer
    val timerHighlighted get() = if (countingUp) {
        previousPrayer?.let { now - it.time < 30 * 60_000L } == true
    } else nextPrayer?.let { it.time - now <= 30 * 60_000L } == true
    fun nextTimerChange(): Long = listOfNotNull(
        nextPrayer?.time,
        if (countingUp) elapsedUntil else null,
        if (countingUp) previousPrayer?.time?.plus(30 * 60_000L)
            else nextPrayer?.time?.minus(30 * 60_000L),
    ).filter { it > now }.minOrNull() ?: nextMidnight()
    val iftar = today.firstOrNull { it.index == 4 }
    val hasLocation = metadata.optString("zone").let { it.isNotBlank() && it != "null" }
    private val dhikrIndex = Math.floorMod(now / 3_600_000L, 12L).toInt()
    private val prayerNames = listOf(
        word("الفجر", "Fajr", "İmsak"), word("الشروق", "Sunrise", "Güneş"),
        word("الظهر", "Dhuhr", "Öğle"), word("العصر", "Asr", "İkindi"),
        word("المغرب", "Maghrib", "Akşam"), word("العشاء", "Isha", "Yatsı"),
        word("الضحى ≈", "Duha ≈", "Kuşluk ≈"), word("منتصف الليل", "Midnight", "Gece yarısı"),
        word("الثلث الأخير", "Last third", "Son üçte bir"),
    )
    private val shortDhikr = listOf(
        "سُبْحَانَ اللَّهِ", "الْحَمْدُ لِلَّهِ", "اللَّهُ أَكْبَرُ",
        "أَسْتَغْفِرُ اللَّهَ", "سُبْحَانَ اللَّهِ الْعَظِيمِ", "الْحَمْدُ لِلَّهِ",
    )
    private val duas = listOf(
        "رَبِّ زِدْنِي عِلْمًا",
        "رَبَّنَا تَقَبَّلْ مِنَّا",
        "رَبَّنَا آتِنَا فِي الدُّنْيَا حَسَنَةً",
        "رَبِّ اشْرَحْ لِي صَدْرِي",
        "رَبِّ اغْفِرْ لِي وَلِوَالِدَيَّ",
        "رَبَّنَا لَا تُزِغْ قُلُوبَنَا",
    )

    fun word(ar: String, en: String, tr: String): String = when (language) {
        "ar" -> ar
        "tr" -> tr
        else -> en
    }

    fun prayerName(index: Int) = prayerNames[index]
    fun prayerLabel(prayer: WidgetPrayer): String {
        val name = prayerName(prayer.index)
        val nextDate = civil(prayer.time)
        val currentDate = civil(now)
        return if (nextDate.get(Calendar.YEAR) != currentDate.get(Calendar.YEAR) ||
            nextDate.get(Calendar.DAY_OF_YEAR) != currentDate.get(Calendar.DAY_OF_YEAR)) {
            name + " " + word("غدًا", "tomorrow", "yarın")
        } else name
    }
    fun time(value: Long): String {
        val pattern = when (language) {
            "ar" -> "h:mm"
            "tr" -> "h:mm a"
            else -> "h:mm a"
        }
        val clock = java.text.SimpleDateFormat(pattern, locale).apply { timeZone = zone }
        val label = clock.format(java.util.Date(value))
        if (language != "ar") return label
        val hour = civil(value).get(Calendar.HOUR_OF_DAY)
        return label + if (hour < 12) " ص" else " م"
    }

    fun date(): String = java.text.SimpleDateFormat("d MMM yyyy", locale).apply {
        timeZone = zone
    }.format(java.util.Date(now))
    fun numericDate(): String = java.text.SimpleDateFormat("d-M-yyyy", locale).apply { timeZone = zone }.format(java.util.Date(now))
    fun weekday(): String = java.text.SimpleDateFormat("EEEE", locale).apply { timeZone = zone }.format(java.util.Date(now))

    fun hijriDate(): String {
        val today = hijri()
        val months = when (language) {
            "ar" -> listOf("محرم", "صفر", "ربيع الأول", "ربيع الآخر", "جمادى الأولى", "جمادى الآخرة",
                "رجب", "شعبان", "رمضان", "شوال", "ذو القعدة", "ذو الحجة")
            "tr" -> listOf("Muharrem", "Safer", "Rebiülevvel", "Rebiülahir", "Cemaziyelevvel", "Cemaziyelahir",
                "Recep", "Şaban", "Ramazan", "Şevval", "Zilkade", "Zilhicce")
            else -> listOf("Muharram", "Safar", "Rabi I", "Rabi II", "Jumada I", "Jumada II",
                "Rajab", "Sha’ban", "Ramadan", "Shawwal", "Dhul Qi’dah", "Dhul Hijjah")
        }
        return "${today.get(IslamicCalendar.DATE)} ${months[today.get(IslamicCalendar.MONTH)]} ${today.get(IslamicCalendar.YEAR)}"
    }
    val hijriDay get() = hijri().get(IslamicCalendar.DATE)
    val hijriYear get() = hijri().get(IslamicCalendar.YEAR)
    val hijriMonthLabel get() = hijriDate().substringAfter(' ').substringBeforeLast(' ')

    fun daysUntil(month: Int): Int {
        val today = hijri()
        val current = today.get(IslamicCalendar.MONTH)
        if (current == month) return 0
        val target = today.clone() as IslamicCalendar
        target.set(IslamicCalendar.DATE, 1)
        target.set(IslamicCalendar.MONTH, month)
        if (current > month) target.add(IslamicCalendar.YEAR, 1)
        return target.get(IslamicCalendar.JULIAN_DAY) - today.get(IslamicCalendar.JULIAN_DAY)
    }

    private fun hijri(): IslamicCalendar =
        IslamicCalendar(TimeZone.getTimeZone(zone.id), locale).apply {
            setCalculationType(IslamicCalendar.CalculationType.ISLAMIC_UMALQURA)
            timeInMillis = now
            add(IslamicCalendar.DATE, correction)
        }

    fun dhikr(style: WidgetStyle): String = when (style) {
        WidgetStyle.DHIKR_BOLD -> shortDhikr[dhikrIndex % shortDhikr.size]
        WidgetStyle.TODAY_DHIKR -> duas[Math.floorMod(civil(now).get(Calendar.DAY_OF_YEAR), duas.size)]
        else -> duas[dhikrIndex % duas.size]
    }

    fun route(style: WidgetStyle): String = when (style) {
        WidgetStyle.DHIKR, WidgetStyle.DHIKR_BOLD, WidgetStyle.TODAY_DHIKR -> {
            val device = Calendar.getInstance().apply { timeInMillis = now }
            val minute = device.get(Calendar.HOUR_OF_DAY) * 60 + device.get(Calendar.MINUTE)
            val isDay = if (dayStart < nightStart) minute in dayStart until nightStart
                else minute >= dayStart || minute < nightStart
            if (isDay) "adhkar-morning" else "adhkar-evening"
        }
        WidgetStyle.QURAN_RESUME -> "quran-resume"
        WidgetStyle.IFTAR, WidgetStyle.RAMADAN -> "ramadan"
        WidgetStyle.HAJJ -> "prayer"
        else -> "prayer"
    }

    fun nextAdhkarChange(): Long = listOf(dayStart, nightStart).minOf { minute ->
        Calendar.getInstance().apply {
            timeInMillis = now
            set(Calendar.HOUR_OF_DAY, minute / 60)
            set(Calendar.MINUTE, minute % 60)
            set(Calendar.SECOND, 0)
            set(Calendar.MILLISECOND, 0)
            if (timeInMillis <= now) add(Calendar.DATE, 1)
        }.timeInMillis
    }

    fun nextMidnight(): Long = civil(now).apply {
        add(Calendar.DATE, 1)
        set(Calendar.HOUR_OF_DAY, 0)
        set(Calendar.MINUTE, 0)
        set(Calendar.SECOND, 0)
        set(Calendar.MILLISECOND, 0)
    }.timeInMillis

    fun dayKeyIn(offset: Int): Int = civil(now).apply { add(Calendar.DATE, offset) }.let {
        it.get(Calendar.YEAR) * 10000 + (it.get(Calendar.MONTH) + 1) * 100 + it.get(Calendar.DATE)
    }

    private fun civil(value: Long) = Calendar.getInstance(zone, locale).apply { timeInMillis = value }

    private fun prayer(day: JSONArray?, index: Int): WidgetPrayer? =
        day?.optLong(index + 1)?.takeIf { it > 0 }?.let { WidgetPrayer(index, it) }
}
