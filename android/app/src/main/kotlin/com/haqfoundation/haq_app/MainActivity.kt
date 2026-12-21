package com.haqfoundation.haq_app

import com.ryanheise.audioservice.AudioServiceActivity
import android.os.StatFs
import android.os.Build
import android.media.AudioAttributes
import android.media.AudioManager
import android.media.MediaPlayer
import android.media.RingtoneManager
import android.os.Handler
import android.os.Looper
import android.content.ContentValues
import android.content.ActivityNotFoundException
import android.content.Intent
import android.provider.CalendarContract
import android.provider.MediaStore
import android.app.Activity
import android.view.KeyEvent
import android.view.WindowInsets
import android.view.WindowManager
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.EventChannel

class MainActivity : AudioServiceActivity() {
    companion object {
        var foreground = false
            private set
    }
    private var prayerDevice: HaqPrayerBridge? = null
    private var reminders: HaqRemindersBridge? = null
    private var nextPrayer: NextPrayerNotificationChannel? = null
    private var homeWidgets: HomeWidgetChannel? = null
    private var adhkarControls: MethodChannel? = null
    private var countWithVolumeKeys = false
    private var continuousSpeech: HaqContinuousSpeech? = null
    private var vibration: HaqVibration? = null
    private var pendingImage: ByteArray? = null
    private var pendingImageResult: MethodChannel.Result? = null
    private var mushafWindow: MushafWindowState? = null

    private data class MushafWindowState(
        val rotationAnimation: Int,
        val fullscreen: Boolean,
        val statusBarVisible: Boolean,
    )

    private var callCover: android.widget.FrameLayout? = null
    private var acceptedCallData: Map<String, Any?>? = null
    private var incomingRingtone: MediaPlayer? = null
    private var ringingCallId: String? = null
    private val ringHandler = Handler(Looper.getMainLooper())
    private val stopRingTimeout = Runnable { stopIncomingRingtone() }

    private fun stopIncomingRingtone(callId: String? = null) {
        if (callId != null && ringingCallId != callId) return
        ringHandler.removeCallbacks(stopRingTimeout)
        incomingRingtone?.release()
        incomingRingtone = null
        ringingCallId = null
    }

    private fun startIncomingRingtone(callId: String) {
        if (ringingCallId == callId) return
        stopIncomingRingtone()
        val audio = getSystemService(AudioManager::class.java)
        if (audio.ringerMode != AudioManager.RINGER_MODE_NORMAL) return
        val ringtone = RingtoneManager.getActualDefaultRingtoneUri(this, RingtoneManager.TYPE_RINGTONE)
            ?: return
        val player = MediaPlayer()
        try {
            player.setAudioAttributes(AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_NOTIFICATION_RINGTONE)
                .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION).build())
            player.setDataSource(this, ringtone)
            player.isLooping = true
            player.prepare()
            player.start()
            incomingRingtone = player
            ringingCallId = callId
            ringHandler.postDelayed(stopRingTimeout, 45000L)
        } catch (_: Exception) {
            player.release()
        }
    }

    override fun onCreate(savedInstanceState: android.os.Bundle?) {
        super.onCreate(savedInstanceState)
        prepareAcceptedCall(intent)
    }

    private fun prepareAcceptedCall(intent: Intent?) {
        if (intent?.action != "com.hiennv.flutter_callkit_incoming.ACTION_CALL_ACCEPT") return
        val data = intent.getBundleExtra(com.hiennv.flutter_callkit_incoming.FlutterCallkitIncomingPlugin.EXTRA_CALLKIT_CALL_DATA)
        val extra = data?.getSerializable(com.hiennv.flutter_callkit_incoming.CallkitConstants.EXTRA_CALLKIT_EXTRA) as? Map<*, *>
        if (extra != null) acceptedCallData = extra.entries.filter { it.key is String }.associate { (it.key as String) to it.value }
        if (callCover != null) return
        if (!getSystemService(android.app.KeyguardManager::class.java).isKeyguardLocked) return
        val cover = android.widget.FrameLayout(this).apply {
            setBackgroundColor(android.graphics.Color.rgb(16, 42, 67))
            isClickable = true
            addView(android.widget.ImageView(context).apply { setImageResource(R.mipmap.ic_launcher) },
                android.widget.FrameLayout.LayoutParams((resources.displayMetrics.density * 104).toInt(),
                    (resources.displayMetrics.density * 104).toInt(), android.view.Gravity.CENTER))
        }
        callCover = cover
        addContentView(cover, android.view.ViewGroup.LayoutParams(-1, -1))
        setCallWindowVisible(true)
        cover.postDelayed({
            if (callCover === cover) {
                setCallWindowVisible(false)
                releaseCallCover()
            }
        }, 25000)
    }

    private fun setCallWindowVisible(show: Boolean) {
        if (show) window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        else window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        if (Build.VERSION.SDK_INT >= 27) {
            setShowWhenLocked(show)
            setTurnScreenOn(show)
        } else {
            val flags = WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON
            if (show) window.addFlags(flags) else window.clearFlags(flags)
        }
    }

    private fun removeCallCover() {
        val cover = callCover ?: return
        (cover.parent as? android.view.ViewGroup)?.removeView(cover)
        callCover = null
    }

    private fun releaseCallCover() {
        val cover = callCover ?: return
        cover.postDelayed({ if (callCover === cover) removeCallCover() }, 450)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.haqfoundation.haq_app/association_permissions")
            .setMethodCallHandler { call, result ->
                if (call.method == "startIncomingRingtone" || call.method == "stopIncomingRingtone") {
                    val id = call.arguments as? String
                    if (id != null) {
                        if (call.method == "startIncomingRingtone") startIncomingRingtone(id)
                        else stopIncomingRingtone(id)
                    }
                    result.success(null)
                    return@setMethodCallHandler
                }
                if (call.method == "acceptedCallData") {
                    result.success(acceptedCallData)
                    return@setMethodCallHandler
                }
                if (call.method == "clearAcceptedCallData") {
                    if (acceptedCallData?.get("call_id") == call.arguments) acceptedCallData = null
                    result.success(null)
                    return@setMethodCallHandler
                }
                if (call.method == "showActiveCallOnLockScreen") {
                    val show = call.arguments == true
                    setCallWindowVisible(show)
                    if (show) removeCallCover() else releaseCallCover()
                    result.success(null)
                    return@setMethodCallHandler
                }
                if (call.method != "callSettings") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                val deviceSettings = Intent("miui.intent.action.APP_PERM_EDITOR")
                    .setPackage("com.miui.securitycenter").putExtra("extra_pkgname", packageName)
                val appSettings = Intent(android.provider.Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                    android.net.Uri.parse("package:$packageName"))
                try { startActivity(deviceSettings) }
                catch (_: android.content.ActivityNotFoundException) { startActivity(appSettings) }
                result.success(null)
            }
        vibration = HaqVibration(this, MethodChannel(flutterEngine.dartExecutor.binaryMessenger,
            "com.haqfoundation.haq_app/vibration"))
        continuousSpeech = HaqContinuousSpeech(this,
            MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.haqfoundation.haq_app/continuous_speech"),
            EventChannel(flutterEngine.dartExecutor.binaryMessenger, "com.haqfoundation.haq_app/continuous_speech_events"))
        prayerDevice = HaqPrayerBridge(this, MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.haqfoundation.haq_app/prayer"),
            EventChannel(flutterEngine.dartExecutor.binaryMessenger, "com.haqfoundation.haq_app/heading"))
        reminders = HaqRemindersBridge(this, MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.haqfoundation.haq_app/reminders"))
        nextPrayer = NextPrayerNotificationChannel(this, MethodChannel(flutterEngine.dartExecutor.binaryMessenger, NextPrayerStore.channelName))
        homeWidgets = HomeWidgetChannel(this, MethodChannel(flutterEngine.dartExecutor.binaryMessenger, WidgetStore.channelName))
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.haqfoundation.haq_app/calendar")
            .setMethodCallHandler { call, result ->
                if (call.method != "add") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                val start = call.argument<Number>("utcStart")?.toLong()
                val title = call.argument<String>("title")
                if (start == null || title.isNullOrBlank()) {
                    result.success(false)
                    return@setMethodCallHandler
                }
                val intent = Intent(Intent.ACTION_INSERT, CalendarContract.Events.CONTENT_URI)
                    .putExtra(CalendarContract.Events.TITLE, title)
                    .putExtra(CalendarContract.Events.DESCRIPTION, call.argument<String>("notes"))
                    .putExtra(CalendarContract.EXTRA_EVENT_BEGIN_TIME, start)
                    .putExtra(CalendarContract.EXTRA_EVENT_END_TIME, start + 86_400_000L)
                    .putExtra(CalendarContract.EXTRA_EVENT_ALL_DAY, true)
                try {
                    startActivity(intent)
                    result.success(true)
                } catch (_: ActivityNotFoundException) {
                    result.success(false)
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.haqfoundation.haq_app/mushaf_display")
            .setMethodCallHandler { call, result ->
                if (call.method == "setActive") {
                    setMushafDisplay(call.arguments == true)
                    result.success(null)
                } else {
                    result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.haqfoundation.haq_app/reading_screen")
            .setMethodCallHandler { call, result ->
                if (call.method == "setKeepScreenOn") {
                    val flag = WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
                    if (call.arguments == true) window.addFlags(flag) else window.clearFlags(flag)
                    result.success(null)
                } else {
                    result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.haqfoundation.haq_app/image_export")
            .setMethodCallHandler { call, result ->
                if (call.method != "saveImage") { result.notImplemented(); return@setMethodCallHandler }
                val bytes = call.argument<ByteArray>("bytes")
                val name = call.argument<String>("name")
                if (bytes == null || bytes.size > 20000000 || name == null || !Regex("haq-[0-9]+\\.png").matches(name)) {
                    result.error("image", "Invalid image", null); return@setMethodCallHandler
                }
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    val values = ContentValues().apply {
                        put(MediaStore.Images.Media.DISPLAY_NAME, name)
                        put(MediaStore.Images.Media.MIME_TYPE, "image/png")
                        put(MediaStore.Images.Media.RELATIVE_PATH, "Pictures/Haq")
                        put(MediaStore.Images.Media.IS_PENDING, 1)
                    }
                    val resolver = contentResolver
                    var uri: android.net.Uri? = null
                    try {
                        uri = resolver.insert(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, values)
                            ?: throw IllegalStateException("Cannot create image")
                        val stream = resolver.openOutputStream(uri) ?: throw IllegalStateException("Cannot write image")
                        stream.use { it.write(bytes) }
                        values.clear(); values.put(MediaStore.Images.Media.IS_PENDING, 0)
                        resolver.update(uri, values, null, null)
                        result.success(true)
                    } catch (e: Exception) {
                        if (uri != null) resolver.delete(uri, null, null)
                        result.error("image", "Unable to save image", null)
                    }
                } else {
                    if (pendingImageResult != null) { result.error("busy", "Save already pending", null); return@setMethodCallHandler }
                    pendingImage = bytes; pendingImageResult = result
                    try {
                        startActivityForResult(Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                            addCategory(Intent.CATEGORY_OPENABLE); type = "image/png"; putExtra(Intent.EXTRA_TITLE, name)
                        }, 7144)
                    } catch (e: Exception) {
                        pendingImage = null; pendingImageResult = null
                        result.error("image", "Unable to open save dialog", null)
                    }
                }
            }
        adhkarControls = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.haqfoundation.haq_app/adhkar_controls")
        adhkarControls?.setMethodCallHandler { call, result ->
            if (call.method == "enable") {
                countWithVolumeKeys = call.arguments == true
                result.success(null)
            } else {
                result.notImplemented()
            }
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.haqfoundation.haq_app/storage")
            .setMethodCallHandler { call, result ->
                if (call.method == "diskSpace") {
                    val stats = StatFs(filesDir.absolutePath)
                    result.success(mapOf("total" to stats.totalBytes, "free" to stats.availableBytes))
                } else {
                    result.notImplemented()
                }
            }
    }

    @Suppress("DEPRECATION")
    private fun setMushafDisplay(active: Boolean) {
        val fullscreen = WindowManager.LayoutParams.FLAG_FULLSCREEN
        val attributes = window.attributes
        if (active) {
            if (mushafWindow != null) return
            val statusBarVisible = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                window.decorView.rootWindowInsets?.isVisible(WindowInsets.Type.statusBars()) ?: true
            } else {
                attributes.flags and fullscreen == 0
            }
            mushafWindow = MushafWindowState(
                attributes.rotationAnimation,
                attributes.flags and fullscreen != 0,
                statusBarVisible,
            )
            // Android honors this rotation setting for fullscreen windows.
            attributes.flags = attributes.flags or fullscreen
            attributes.rotationAnimation = WindowManager.LayoutParams.ROTATION_ANIMATION_JUMPCUT
            window.attributes = attributes
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                window.insetsController?.hide(WindowInsets.Type.statusBars())
            }
        } else {
            val previous = mushafWindow ?: return
            mushafWindow = null
            if (!previous.fullscreen) attributes.flags = attributes.flags and fullscreen.inv()
            attributes.rotationAnimation = previous.rotationAnimation
            window.attributes = attributes
            if (previous.statusBarVisible && Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                window.insetsController?.show(WindowInsets.Type.statusBars())
            }
        }
    }

    override fun dispatchKeyEvent(event: KeyEvent): Boolean {
        if (HaqAdhanService.current?.stopOnKeys == true && event.action == KeyEvent.ACTION_DOWN) {
            HaqAdhanService.stop(this)
            return true
        }
        if (countWithVolumeKeys && (event.keyCode == KeyEvent.KEYCODE_VOLUME_UP || event.keyCode == KeyEvent.KEYCODE_VOLUME_DOWN)) {
            if (event.action == KeyEvent.ACTION_DOWN && event.repeatCount == 0) {
                adhkarControls?.invokeMethod("count", null)
            }
            return true
        }
        return super.dispatchKeyEvent(event)
    }

    override fun onResume() {
        super.onResume()
        foreground = true
        vibration?.setForeground(true)
        NextPrayerStore.request(this, refreshStaleSchedule = true)
        WidgetStore.request(this, refreshStaleSchedule = true)
    }

    override fun onPause() {
        foreground = false
        vibration?.setForeground(false)
        prayerDevice?.stopHeading()
        countWithVolumeKeys = false
        super.onPause()
    }

    override fun onStop() {
        continuousSpeech?.stop()
        super.onStop()
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        prepareAcceptedCall(intent)
        reminders?.capture(intent)
        nextPrayer?.capture(intent)
        homeWidgets?.capture(intent)
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == HaqPrayerBridge.PERMISSION) prayerDevice?.permissionResult()
        if (requestCode == HaqReminders.NOTIFICATION_PERMISSION) reminders?.notificationPermissionResult()
    }
    override fun onDestroy() {
        stopIncomingRingtone()
        vibration?.dispose()
        continuousSpeech?.dispose()
        reminders?.dispose()
        nextPrayer?.dispose()
        homeWidgets?.dispose()
        prayerDevice?.dispose()
        super.onDestroy()
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode == HaqPrayerBridge.LOCATION_SETTINGS) {
            super.onActivityResult(requestCode, resultCode, data)
            prayerDevice?.locationSettingsResult()
            return
        }
        if (requestCode == HaqRemindersBridge.ADHAN_PERMISSION_SETTINGS) {
            super.onActivityResult(requestCode, resultCode, data)
            reminders?.adhanSettingsResult()
            return
        }
        if (requestCode != 7144) { super.onActivityResult(requestCode, resultCode, data); return }
        val result = pendingImageResult ?: return
        val bytes = pendingImage
        pendingImageResult = null; pendingImage = null
        if (resultCode != Activity.RESULT_OK || data?.data == null || bytes == null) { result.success(false); return }
        try {
            val stream = contentResolver.openOutputStream(data.data!!) ?: throw IllegalStateException("Cannot write image")
            stream.use { it.write(bytes) }; result.success(true)
        } catch (e: Exception) { result.error("image", "Unable to save image", null) }
    }
}
