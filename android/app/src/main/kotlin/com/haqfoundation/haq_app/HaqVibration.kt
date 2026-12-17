package com.haqfoundation.haq_app

import android.content.Context
import android.media.AudioAttributes
import android.os.Build
import android.os.SystemClock
import android.os.VibrationEffect
import android.os.VibrationAttributes
import android.os.Vibrator
import android.os.VibratorManager
import io.flutter.plugin.common.MethodChannel

/** In-app vibration requested directly, without consulting touch-haptic settings. */
class HaqVibration(context: Context, private val channel: MethodChannel) {
    private val vibrator: Vibrator? = if (Build.VERSION.SDK_INT >= 31) {
        context.getSystemService(VibratorManager::class.java)?.defaultVibrator
    } else {
        @Suppress("DEPRECATION")
        (context.getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator)
    }
    private var foreground = false
    private var activeUntil = 0L
    private val mediaAudioAttributes = AudioAttributes.Builder()
        .setUsage(AudioAttributes.USAGE_MEDIA)
        .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
        .build()

    init {
        channel.setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "cancel" -> cancel()
                    "pulse" -> if (foreground) pulse(
                        call.argument<Boolean>("strong") == true,
                        call.argument<Boolean>("completion") == true
                    )
                    "breathing" -> if (foreground) {
                        val phase = call.argument<String>("phase")
                        val milliseconds = call.argument<Number>("milliseconds")?.toLong()
                        if (phase !in listOf("inhale", "exhale", "hold") ||
                            milliseconds == null || milliseconds !in 1L..20000L) {
                            result.error("vibration", "Invalid breathing vibration", null)
                            return@setMethodCallHandler
                        }
                        breathe(phase!!, milliseconds)
                    }
                    else -> { result.notImplemented(); return@setMethodCallHandler }
                }
                result.success(null)
            } catch (_: RuntimeException) {
                // Missing hardware, denied app-ops and device policies are non-fatal.
                result.success(null)
            }
        }
    }

    fun setForeground(value: Boolean) {
        foreground = value
        if (!value) cancel()
    }

    private fun pulse(strong: Boolean, completion: Boolean = false) {
        val motor = vibrator ?: return
        if (!motor.hasVibrator()) return
        val duration = if (completion) 120L else if (strong) 55L else 25L
        if (Build.VERSION.SDK_INT >= 26) {
            val amplitude = if (motor.hasAmplitudeControl()) {
                if (completion) 255 else if (strong) 190 else 110
            } else VibrationEffect.DEFAULT_AMPLITUDE
            playEffect(motor, VibrationEffect.createOneShot(duration, amplitude))
        } else {
            @Suppress("DEPRECATION")
            motor.vibrate(duration, mediaAudioAttributes)
        }
        activeUntil = SystemClock.elapsedRealtime() + duration
    }

    private fun playEffect(motor: Vibrator, effect: VibrationEffect) {
        // Default/predefined effects can be reclassified as TOUCH and rejected
        // even through Vibrator.vibrate. These opted-in session cues must use
        // media vibration settings, independently of system touch feedback.
        if (Build.VERSION.SDK_INT >= 33) {
            motor.vibrate(effect, VibrationAttributes.Builder()
                .setUsage(VibrationAttributes.USAGE_MEDIA).build())
        } else {
            @Suppress("DEPRECATION")
            motor.vibrate(effect, mediaAudioAttributes)
        }
    }

    private fun breathe(phase: String, milliseconds: Long) {
        val motor = vibrator ?: return
        if (!motor.hasVibrator()) return
        cancel()
        if (phase == "hold" || Build.VERSION.SDK_INT < 26 || !motor.hasAmplitudeControl()) {
            pulse(false)
            return
        }
        val effectDuration: Long
        if (phase == "inhale") {
            // Ten segments rise gently from 30 to 200 over the remaining phase.
            val timings = LongArray(10) { milliseconds / 10 }
            timings[9] += milliseconds % 10
            val amplitudes = IntArray(10) { 30 + it * 170 / 9 }
            playEffect(motor, VibrationEffect.createWaveform(timings, amplitudes, -1))
            effectDuration = milliseconds
        } else {
            // Five fading pulses, with growing gaps, bounded by phase time.
            val timings = ArrayList<Long>()
            val amplitudes = ArrayList<Int>()
            var remaining = milliseconds
            for (index in 0 until 5) {
                if (remaining <= 0) break
                val on = minOf(90L, remaining)
                timings.add(on); amplitudes.add(180 - index * 30)
                remaining -= on
                if (remaining <= 0) break
                val off = minOf(120L + index * 90L, remaining)
                timings.add(off); amplitudes.add(0)
                remaining -= off
            }
            playEffect(motor, VibrationEffect.createWaveform(
                timings.toLongArray(), amplitudes.toIntArray(), -1))
            effectDuration = timings.sum()
        }
        activeUntil = SystemClock.elapsedRealtime() + effectDuration
    }

    fun cancel() {
        // Avoid cancelling unrelated later alerts once this effect has expired.
        if (SystemClock.elapsedRealtime() < activeUntil) {
            try { vibrator?.cancel() } catch (_: RuntimeException) { }
        }
        activeUntil = 0L
    }

    fun dispose() {
        setForeground(false)
        channel.setMethodCallHandler(null)
    }
}
