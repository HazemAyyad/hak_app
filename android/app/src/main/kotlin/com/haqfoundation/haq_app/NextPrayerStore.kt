package com.haqfoundation.haq_app

import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Handler
import android.os.Looper
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel
import org.json.JSONArray
import org.json.JSONObject
import java.util.concurrent.Executors

class NextPrayerNotificationReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val pending = goAsync()
        NextPrayerStore.request(context, refreshStaleSchedule = true) { pending.finish() }
    }
}

internal class NextPrayerNotificationChannel(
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
                        NextPrayerStore.save(activity, call.method, JSONObject(call.arguments as String))
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            } catch (error: Exception) {
                result.error("next_prayer", error.message, null)
            }
        }
    }

    fun capture(intent: Intent?, notify: Boolean = true) {
        if (intent?.action != NextPrayerStore.openAction) return
        val uri = intent.data ?: return
        if (uri.scheme != "haq-next-prayer" || uri.host != "open" || uri.pathSegments.size != 1) return
        val route = uri.lastPathSegment
        val scope = uri.getQueryParameter("scope")
        if (scope != null && scope != NextPrayerStore.scope(activity)) return
        if (route !in NextPrayerStore.routes) return
        pendingRoute = route
        intent.data = null
        if (notify) channel.invokeMethod("routeAvailable", null)
    }

    fun dispose() {
        channel.setMethodCallHandler(null)
    }
}

internal object NextPrayerStore {
    const val channelName = "com.haqfoundation.haq_app/next_prayer"
    const val openAction = "com.haqfoundation.haq_app.OPEN_NEXT_PRAYER"
    val routes = setOf("prayer")
    private const val hour = 3_600_000L
    private val worker = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())
    private var engine: FlutterEngine? = null
    private var lastRefreshAttempt = 0L
    private var lastAttemptConfig: String? = null
    private var refreshRequested = false
    private var updating = false
    private var queued = false
    private val completions = mutableListOf<() -> Unit>()

    private fun prefs(context: Context) = context.getSharedPreferences("haq_next_prayer", Context.MODE_PRIVATE)

    fun scope(context: Context): String = metadata(prefs(context)).optString("scope")

    private fun metadata(store: android.content.SharedPreferences) =
        JSONObject(store.getString("metadata", "{}") ?: "{}")

    fun open(context: Context, route: String, scope: String): PendingIntent {
        val uri = Uri.parse("haq-next-prayer://open/$route").buildUpon().apply {
            appendQueryParameter("scope", scope)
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
        worker.execute {
            try {
                update(app, allowRefresh)
            } catch (error: Exception) {
                android.util.Log.w("HaqNextPrayer", "Notification update failed", error)
            } finally {
                main.post {
                    updating = false
                    if (queued) {
                        queued = false
                        request(app)
                    } else {
                        val callbacks = completions.toList()
                        completions.clear()
                        callbacks.forEach { it() }
                    }
                }
            }
        }
    }

    private fun update(context: Context, allowRefresh: Boolean) {
        val now = System.currentTimeMillis()
        val store = prefs(context)
        val metadata = metadata(store)
        if (!metadata.optBoolean("ongoingNotification") || !NextPrayerNotification.allowed(context)) {
            NextPrayerNotification.clear(context)
            return
        }
        val days = JSONArray(store.getString("schedule", "[]") ?: "[]")
        val model = WidgetData(metadata, days, now)
        val config = store.getString("config", null)
        val needsSchedule = model.latestScheduleKey <= model.dayKeyIn(7) && config != null
        if (allowRefresh && needsSchedule) {
            main.post { refreshSchedule(context, metadata.optString("scope"), config!!, now) }
        }
        NextPrayerNotification.update(context, metadata.optString("scope"), model,
            metadata.optBoolean("ongoingCountdown", true), needsSchedule)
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
            android.util.Log.w("HaqNextPrayer", "Schedule refresh initialization failed", error)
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
                                android.util.Log.w("HaqNextPrayer", "Schedule refresh result failed", error)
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
                    "package:haq_app/features/prayer/data/next_prayer_notification.dart", "refreshNextPrayerNotificationSchedule"),
            )
        } catch (error: Exception) {
            engine?.destroy()
            engine = null
            android.util.Log.w("HaqNextPrayer", "Schedule refresh could not start", error)
        }
    }
}
