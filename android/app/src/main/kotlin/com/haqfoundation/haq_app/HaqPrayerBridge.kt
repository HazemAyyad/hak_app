package com.haqfoundation.haq_app

import android.Manifest
import android.content.*
import android.content.pm.PackageManager
import android.hardware.*
import android.location.*
import android.net.Uri
import android.os.*
import android.provider.Settings
import android.view.Surface
import androidx.core.location.LocationCompat
import androidx.core.location.altitude.AltitudeConverterCompat
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.util.TimeZone
import java.util.Locale
import java.util.concurrent.Executors
import kotlin.math.exp

internal object HaqPrayerLocationPolicy {
    fun providers(fine: Boolean, gps: Boolean, network: Boolean, fused: Boolean = false): List<String> = buildList {
        if (fine && gps) add(LocationManager.GPS_PROVIDER)
        if (fused) add("fused")
        if (network) add(LocationManager.NETWORK_PROVIDER)
    }
    fun usable(hasAccuracy: Boolean, accuracy: Float, ageNanos: Long) =
        hasAccuracy && accuracy.isFinite() && accuracy in 0f..5000f && ageNanos in 0L..300000000000L
}

// Smooth using elapsed time so the response stays consistent across sensors.
internal class HaqHeadingFilter {
    private var filtered: Double? = null
    private var lastSample = 0L
    private var lastEmit = 0L

    fun reset() {
        filtered = null
    }

    fun update(degrees: Double, now: Long): Double? {
        val previous = filtered
        if (previous == null) {
            filtered = degrees
            lastSample = now
            lastEmit = now
            return degrees
        }
        val delta = (degrees - previous + 540) % 360 - 180
        val weight = 1 - exp(-(now - lastSample) / 60.0)
        val next = (previous + delta * weight + 360) % 360
        lastSample = now
        filtered = next
        if (now - lastEmit < 50) return null
        lastEmit = now
        return next
    }
}

/** Foreground-only location and real orientation. System place naming is used
 * after an explicit location request, without background location grants. */
class HaqPrayerBridge(private val activity: MainActivity, channel: MethodChannel, events: EventChannel) : SensorEventListener {
    companion object {
        const val PERMISSION = 7351
        const val LOCATION_SETTINGS = 7352
        // Sample at 100 Hz, below Android's high-rate sensor permission threshold.
        private const val HEADING_SAMPLE_PERIOD_US = 10_000
    }
    private val locations = activity.getSystemService(LocationManager::class.java)
    private val sensors = activity.getSystemService(SensorManager::class.java)
    private val handler = Handler(Looper.getMainLooper())
    private val geocoderWorker = Executors.newSingleThreadExecutor()
    private var pending: MethodChannel.Result? = null
    private var requestRevision = 0L
    private var openingLocationSettings = false
    private var fallback: Location? = null
    private val listeners = mutableListOf<LocationListener>()
    private var sink: EventChannel.EventSink? = null
    private var declination = 0f
    private var accuracy = SensorManager.SENSOR_STATUS_UNRELIABLE
    private var useVector = false
    private var gravity: FloatArray? = null
    private var magnetic: FloatArray? = null
    private val headingFilter = HaqHeadingFilter()
    private val headingMatrix = FloatArray(9)
    private val headingDisplay = FloatArray(9)
    private val headingAngles = FloatArray(3)
    private var headingRotation = -1
    private val timeout = Runnable {
        val recent = fallback?.takeIf(::usable)
        if (recent != null) accept(recent) else finishError("timeout", "No recent location available")
    }
    private val acceptFallback = Runnable { fallback?.takeIf(::usable)?.let(::accept) }
    private fun permission() = activity.checkSelfPermission(Manifest.permission.ACCESS_COARSE_LOCATION) == PackageManager.PERMISSION_GRANTED ||
        activity.checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION) == PackageManager.PERMISSION_GRANTED
    private fun enabled() = if (Build.VERSION.SDK_INT >= 28) locations.isLocationEnabled else
        locations.isProviderEnabled(LocationManager.GPS_PROVIDER) || locations.isProviderEnabled(LocationManager.NETWORK_PROVIDER)
    init {
        channel.setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "status" -> result.success(mapOf("permission" to permission(), "enabled" to enabled(),
                        "zone" to TimeZone.getDefault().id,
                        "heading" to (sensors.getDefaultSensor(Sensor.TYPE_ROTATION_VECTOR) != null ||
                            (sensors.getDefaultSensor(Sensor.TYPE_ACCELEROMETER) != null && sensors.getDefaultSensor(Sensor.TYPE_MAGNETIC_FIELD) != null))))
                    "requestLocation" -> {
                        if (pending != null) { result.error("busy", "Location request pending", null); return@setMethodCallHandler }
                        pending = result
                        requestRevision++
                        if (!permission()) activity.requestPermissions(arrayOf(Manifest.permission.ACCESS_FINE_LOCATION, Manifest.permission.ACCESS_COARSE_LOCATION), PERMISSION)
                        else locate(offerSettings = true)
                    }
                    "settings" -> { activity.startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:${activity.packageName}"))); result.success(null) }
                    "reverseGeocode" -> {
                        val lat = call.argument<Number>("lat")!!.toDouble()
                        val lng = call.argument<Number>("lng")!!.toDouble()
                        require(lat.isFinite() && lng.isFinite() && lat in -90.0..90.0 && lng in -180.0..180.0)
                        reverseGeocode(lat, lng, result)
                    }
                    "openMap" -> {
                        val uri = Uri.parse(call.arguments as String)
                        require(uri.scheme == "https" && (
                            uri.host == "www.openstreetmap.org" ||
                            (uri.host == "www.google.com" && uri.path?.startsWith("/maps/") == true)
                        ))
                        activity.startActivity(Intent(Intent.ACTION_VIEW, uri)); result.success(null)
                    }
                    else -> result.notImplemented()
                }
            } catch (_: Exception) {
                if (call.method == "requestLocation") finishError("location", "Location unavailable")
                else result.error("device", "Device operation unavailable", null)
            }
        }
        events.setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
                stopHeading(); sink = events
                try {
                    val args = arguments as Map<*, *>
                    val lat = (args["lat"] as Number).toDouble(); val lng = (args["lng"] as Number).toDouble()
                    require(lat.isFinite() && lng.isFinite() && lat in -90.0..90.0 && lng in -180.0..180.0)
                    declination = GeomagneticField(lat.toFloat(), lng.toFloat(), 0f, System.currentTimeMillis()).declination
                    val a = sensors.getDefaultSensor(Sensor.TYPE_ACCELEROMETER)
                    val m = sensors.getDefaultSensor(Sensor.TYPE_MAGNETIC_FIELD)
                    val pairRegistered = a != null && m != null &&
                        sensors.registerListener(this@HaqPrayerBridge, a, HEADING_SAMPLE_PERIOD_US) &&
                        sensors.registerListener(this@HaqPrayerBridge, m, HEADING_SAMPLE_PERIOD_US)
                    useVector = !pairRegistered
                    if (useVector) {
                        sensors.unregisterListener(this@HaqPrayerBridge)
                        val vector = sensors.getDefaultSensor(Sensor.TYPE_ROTATION_VECTOR) ?: throw IllegalStateException()
                        if (!sensors.registerListener(this@HaqPrayerBridge, vector, HEADING_SAMPLE_PERIOD_US)) throw IllegalStateException()
                    }
                } catch (_: Exception) { events.error("sensor", "Heading sensor unavailable", null); stopHeading() }
            }
            override fun onCancel(arguments: Any?) { stopHeading() }
        })
    }
    fun permissionResult() { if (pending != null) { if (permission()) locate(offerSettings = true) else finishError("denied", "Location permission denied") } }
    private fun reverseGeocode(lat: Double, lng: Double, result: MethodChannel.Result) {
        if (!permission() || !Geocoder.isPresent()) { result.success(null); return }
        var completed = false
        val timeout = Runnable { if (!completed) { completed = true; result.success(null) } }
        handler.postDelayed(timeout, 4500)
        fun finish(addresses: List<Address>?) {
            handler.post {
                if (!completed) {
                    completed = true; handler.removeCallbacks(timeout)
                    val address = addresses?.firstOrNull()
                    val city = address?.locality?.takeIf { it.isNotBlank() }
                        ?: address?.subAdminArea?.takeIf { it.isNotBlank() }
                        ?: address?.adminArea?.takeIf { it.isNotBlank() }
                    val district = address?.subLocality?.takeIf { it.isNotBlank() && it != city }
                    val country = address?.countryName
                    result.success(if ((city != null || district != null) && !country.isNullOrBlank()) mapOf("city" to city, "district" to district, "country" to country, "countryCode" to address?.countryCode) else null)
                }
            }
        }
        val geocoder = Geocoder(activity.applicationContext, Locale.forLanguageTag("ar"))
        try {
            if (Build.VERSION.SDK_INT >= 33) {
                geocoder.getFromLocation(lat, lng, 1, object : Geocoder.GeocodeListener {
                    override fun onGeocode(addresses: MutableList<Address>) { finish(addresses) }
                    override fun onError(errorMessage: String?) { finish(null) }
                })
            } else {
                geocoderWorker.execute {
                    @Suppress("DEPRECATION")
                    val names = try { geocoder.getFromLocation(lat, lng, 1) } catch (_: Exception) { null }
                    finish(names)
                }
            }
        } catch (_: Exception) { finish(null) }
    }
    fun locationSettingsResult() {
        if (!openingLocationSettings) return
        openingLocationSettings = false
        if (pending != null) locate(offerSettings = false)
    }

    private fun usable(location: Location) = HaqPrayerLocationPolicy.usable(
        location.hasAccuracy(), location.accuracy,
        SystemClock.elapsedRealtimeNanos() - location.elapsedRealtimeNanos
    )

    private fun locate(offerSettings: Boolean) {
        val revision = requestRevision
        try {
            if (!enabled()) {
                if (offerSettings) {
                    openingLocationSettings = true
                    @Suppress("DEPRECATION")
                    activity.startActivityForResult(Intent(Settings.ACTION_LOCATION_SOURCE_SETTINGS), LOCATION_SETTINGS)
                } else finishError("disabled", "Location services disabled")
                return
            }
            val fine = activity.checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION) == PackageManager.PERMISSION_GRANTED
            val gps = fine && locations.isProviderEnabled(LocationManager.GPS_PROVIDER)
            val providers = HaqPrayerLocationPolicy.providers(fine, gps,
                locations.isProviderEnabled(LocationManager.NETWORK_PROVIDER),
                "fused" in locations.allProviders && locations.isProviderEnabled("fused"))
            if (providers.isEmpty()) {
                if (!fine) finishError("denied", "Precise location is needed on this device")
                else finishError("disabled", "Location providers unavailable")
                return
            }
            fun receive(location: Location) {
                if (revision != requestRevision || !usable(location)) return
                if (!gps || location.accuracy <= 200f) {
                    accept(location)
                } else if (fallback == null || location.accuracy < fallback!!.accuracy) {
                    if (fallback == null) handler.postDelayed(acceptFallback, 5000)
                    fallback = location
                }
            }
            for (provider in providers) {
                val callback = object : LocationListener {
                    override fun onLocationChanged(location: Location) { receive(location) }
                    override fun onProviderDisabled(provider: String) {}
                    override fun onProviderEnabled(provider: String) {}
                    @Deprecated("Legacy location callback")
                    override fun onStatusChanged(provider: String?, status: Int, extras: Bundle?) {}
                }
                try {
                    locations.requestLocationUpdates(provider, 1000L, 0f, callback, Looper.getMainLooper())
                    listeners.add(callback)
                } catch (_: IllegalArgumentException) { }
                catch (_: SecurityException) { }
            }
            handler.postDelayed(timeout, 25000)
            // Fresh cached fixes provide a fallback indoors without preventing a GPS fix.
            fallback = providers.mapNotNull { provider ->
                try { locations.getLastKnownLocation(provider)?.takeIf(::usable) }
                catch (_: Exception) { null }
            }.minByOrNull { it.accuracy }
            if (fallback != null) handler.postDelayed(acceptFallback, if (listeners.isEmpty()) 0L else 5000L)
        } catch (_: SecurityException) { finishError("denied", "Location permission denied") }
        catch (_: Exception) { finishError("location", "Location unavailable") }
    }
    private fun accept(location: Location) {
        val result = pending ?: return
        requestRevision++; cleanupLocation()
        val reading = Location(location)
        val precise = activity.checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION) == PackageManager.PERMISSION_GRANTED
        // GPS altitude uses WGS84. Convert off the UI thread before labelling it
        // as sea-level altitude, including on devices older than Android 14.
        geocoderWorker.execute {
            if (reading.hasAltitude() && reading.altitude.isFinite()) {
                runCatching { AltitudeConverterCompat.addMslAltitudeToLocation(activity.applicationContext, reading) }
            }
            val altitude = if (LocationCompat.hasMslAltitude(reading))
                LocationCompat.getMslAltitudeMeters(reading).takeIf { it.isFinite() } else null
            handler.post {
                if (pending !== result) return@post
                pending = null
                result.success(mapOf("lat" to reading.latitude, "lng" to reading.longitude,
                    "accuracy" to reading.accuracy.toDouble(), "altitude" to altitude,
                    "measured" to reading.time, "zone" to TimeZone.getDefault().id, "precise" to precise))
            }
        }
    }
    private fun cleanupLocation() {
        handler.removeCallbacks(timeout)
        handler.removeCallbacks(acceptFallback)
        openingLocationSettings = false
        fallback = null
        val callbacks = listeners.toList(); listeners.clear()
        callbacks.forEach { try { locations.removeUpdates(it) } catch (_: SecurityException) {} }
    }
    private fun finishError(code: String, message: String) {
        val result = pending; pending = null; requestRevision++; cleanupLocation(); result?.error(code, message, null)
    }
    fun stopHeading() {
        sensors.unregisterListener(this); sink = null; gravity = null; magnetic = null
        accuracy = SensorManager.SENSOR_STATUS_UNRELIABLE; headingFilter.reset(); headingRotation = -1
    }
    fun dispose() { stopHeading(); finishError("cancelled", "Activity closed"); geocoderWorker.shutdownNow() }
    override fun onAccuracyChanged(sensor: Sensor?, value: Int) {
        if (sensor?.type == Sensor.TYPE_MAGNETIC_FIELD || sensor?.type == Sensor.TYPE_ROTATION_VECTOR) accuracy = value
    }
    override fun onSensorChanged(event: SensorEvent) {
        if (sink == null) return
        if (SystemClock.elapsedRealtimeNanos() - event.timestamp > 5000000000L) return
        val matrix = headingMatrix
        if (useVector) { SensorManager.getRotationMatrixFromVector(matrix, event.values); accuracy = event.accuracy }
        else {
            if (event.sensor.type == Sensor.TYPE_ACCELEROMETER) {
                val sample = gravity ?: FloatArray(3).also { gravity = it }
                event.values.copyInto(sample, endIndex = 3)
            }
            if (event.sensor.type == Sensor.TYPE_MAGNETIC_FIELD) {
                val sample = magnetic ?: FloatArray(3).also { magnetic = it }
                event.values.copyInto(sample, endIndex = 3)
                accuracy = event.accuracy
            }
            val a = gravity ?: return; val m = magnetic ?: return
            if (!SensorManager.getRotationMatrix(matrix, null, a, m)) return
        }
        val now = SystemClock.elapsedRealtime()
        @Suppress("DEPRECATION") val rotation = activity.windowManager.defaultDisplay.rotation
        if (headingRotation != rotation) {
            headingRotation = rotation
            headingFilter.reset()
        }
        val axes = when (rotation) {
            Surface.ROTATION_90 -> Pair(SensorManager.AXIS_Y, SensorManager.AXIS_MINUS_X)
            Surface.ROTATION_180 -> Pair(SensorManager.AXIS_MINUS_X, SensorManager.AXIS_MINUS_Y)
            Surface.ROTATION_270 -> Pair(SensorManager.AXIS_MINUS_Y, SensorManager.AXIS_X)
            else -> Pair(SensorManager.AXIS_X, SensorManager.AXIS_Y)
        }
        val display = headingDisplay
        if (!SensorManager.remapCoordinateSystem(matrix, axes.first, axes.second, display)) return
        val angles = SensorManager.getOrientation(display, headingAngles)
        val degrees = ((Math.toDegrees(angles[0].toDouble()) + declination) % 360 + 360) % 360
        val filtered = headingFilter.update(degrees, now) ?: return
        sink?.success(mapOf("degrees" to filtered, "accuracy" to accuracy, "trueNorth" to true))
    }
}
