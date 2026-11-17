package com.haqfoundation.haq_app

import android.Manifest
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.media.AudioFormat
import android.media.AudioManager
import android.media.AudioRecord
import android.media.MediaRecorder
import android.media.ToneGenerator
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.ParcelFileDescriptor
import android.speech.RecognitionListener
import android.speech.RecognizerIntent
import android.speech.SpeechRecognizer
import android.util.Log
import androidx.core.content.ContextCompat
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

/** A single microphone capture feeds a segmented recognizer through an in-memory pipe. */
class HaqContinuousSpeech(
    private val context: Context,
    methods: MethodChannel,
    events: EventChannel,
) : EventChannel.StreamHandler {
    private val main = Handler(Looper.getMainLooper())
    private val worker = Executors.newSingleThreadExecutor()
    private var sink: EventChannel.EventSink? = null
    private var recognizer: SpeechRecognizer? = null
    private var recorder: AudioRecord? = null
    private var source: ParcelFileDescriptor? = null
    private var output: ParcelFileDescriptor.AutoCloseOutputStream? = null
    @Volatile private var generation = 0
    @Volatile private var active = false

    init {
        events.setStreamHandler(this)
        methods.setMethodCallHandler { call, result ->
            when (call.method) {
                "available" -> result.success(Build.VERSION.SDK_INT >= 33 && SpeechRecognizer.isRecognitionAvailable(context))
                "start" -> {
                    try {
                        start(call.argument<String>("locale") ?: "ar-SA")
                        result.success(true)
                    } catch (e: Exception) {
                        stop()
                        result.error("continuous_speech", "Unable to start continuous recognition", null)
                    }
                }
                "stop" -> { stop(); result.success(null) }
                "remind" -> {
                    if (active) {
                        try {
                            val tone = ToneGenerator(AudioManager.STREAM_MUSIC, 40)
                            tone.startTone(ToneGenerator.TONE_PROP_BEEP, 120)
                            main.postDelayed({ tone.release() }, 200)
                        } catch (_: RuntimeException) {}
                    }
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        sink = events
        sink?.success(mapOf("type" to "connected"))
    }
    override fun onCancel(arguments: Any?) { stop(); sink = null }

    private fun start(locale: String) {
        check(Build.VERSION.SDK_INT >= 33)
        check(ContextCompat.checkSelfPermission(context, Manifest.permission.RECORD_AUDIO) == PackageManager.PERMISSION_GRANTED)
        check(sink != null)
        stop()
        val session = ++generation
        val minimum = AudioRecord.getMinBufferSize(16000, AudioFormat.CHANNEL_IN_MONO, AudioFormat.ENCODING_PCM_16BIT)
        check(minimum > 0)
        val capture = AudioRecord.Builder()
            .setAudioSource(MediaRecorder.AudioSource.VOICE_RECOGNITION)
            .setAudioFormat(AudioFormat.Builder().setSampleRate(16000)
                .setChannelMask(AudioFormat.CHANNEL_IN_MONO).setEncoding(AudioFormat.ENCODING_PCM_16BIT).build())
            .setBufferSizeInBytes(maxOf(minimum * 2, 8192)).build()
        recorder = capture
        check(capture.state == AudioRecord.STATE_INITIALIZED)
        val pipe = ParcelFileDescriptor.createPipe()
        source = pipe[0]
        val stream = ParcelFileDescriptor.AutoCloseOutputStream(pipe[1])
        output = stream
        val completed = StringBuilder()
        val engine = SpeechRecognizer.createSpeechRecognizer(context)
        recognizer = engine
        fun current() = active && generation == session
        fun failure(code: Int) {
            if (!current()) return
            Log.w("HaqContinuousSpeech", "session ended: $code")
            sink?.success(mapOf("type" to "unsupported", "code" to code))
            stop()
        }
        fun words(results: Bundle?): String = results?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)?.firstOrNull()?.trim() ?: ""
        fun publish(text: String, segmentEnded: Boolean = false) {
            if (current()) sink?.success(mapOf("type" to "result", "text" to text, "segmentEnded" to segmentEnded))
        }
        engine.setRecognitionListener(object : RecognitionListener {
            override fun onReadyForSpeech(params: Bundle?) {
                if (current()) sink?.success(mapOf("type" to "listening"))
            }
            override fun onBeginningOfSpeech() {
                if (current()) sink?.success(mapOf("type" to "speech"))
            }
            override fun onRmsChanged(rmsdB: Float) {}
            override fun onBufferReceived(buffer: ByteArray?) {}
            override fun onEndOfSpeech() {}
            override fun onError(error: Int) { failure(error) }
            override fun onPartialResults(partialResults: Bundle?) {
                val partial = words(partialResults)
                publish(listOf(completed.toString(), partial).filter { it.isNotBlank() }.joinToString(" "))
            }
            override fun onSegmentResults(segmentResults: Bundle) {
                if (!current()) return
                val segment = words(segmentResults)
                if (segment.isNotBlank()) {
                    if (completed.isNotEmpty()) completed.append(' ')
                    completed.append(segment)
                    publish(completed.toString(), segmentEnded = true)
                }
            }
            override fun onResults(results: Bundle?) {
                // A regular final result means this service ignored segmented input.
                failure(-1)
            }
            override fun onEndOfSegmentedSession() { failure(-2) }
            override fun onEvent(eventType: Int, params: Bundle?) {}
        })
        val intent = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).apply {
            putExtra(RecognizerIntent.EXTRA_LANGUAGE, locale.replace('_', '-'))
            putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
            putExtra(RecognizerIntent.EXTRA_PARTIAL_RESULTS, true)
            putExtra(RecognizerIntent.EXTRA_MAX_RESULTS, 3)
            putExtra(RecognizerIntent.EXTRA_AUDIO_SOURCE, pipe[0])
            putExtra(RecognizerIntent.EXTRA_AUDIO_SOURCE_CHANNEL_COUNT, 1)
            putExtra(RecognizerIntent.EXTRA_AUDIO_SOURCE_ENCODING, AudioFormat.ENCODING_PCM_16BIT)
            putExtra(RecognizerIntent.EXTRA_AUDIO_SOURCE_SAMPLING_RATE, 16000)
            putExtra(RecognizerIntent.EXTRA_SEGMENTED_SESSION, RecognizerIntent.EXTRA_AUDIO_SOURCE)
        }
        active = true
        capture.startRecording()
        check(capture.recordingState == AudioRecord.RECORDSTATE_RECORDING)
        Log.i("HaqContinuousSpeech", "capture started: $session")
        worker.execute {
            val buffer = ByteArray(4096)
            try {
                while (current()) {
                    val size = capture.read(buffer, 0, buffer.size, AudioRecord.READ_BLOCKING)
                    if (size <= 0) { if (current()) main.post { failure(-4) }; break }
                    stream.write(buffer, 0, size)
                }
            } catch (_: Exception) {
                if (current()) main.post { failure(-3) }
            }
        }
        engine.startListening(intent)
    }

    fun stop() {
        if (active) Log.i("HaqContinuousSpeech", "capture stopped: $generation")
        active = false
        generation++
        val capture = recorder
        recorder = null
        try { capture?.stop() } catch (_: Exception) {}
        try { output?.close() } catch (_: Exception) {}
        output = null
        try { source?.close() } catch (_: Exception) {}
        source = null
        try { capture?.release() } catch (_: Exception) {}
        try { recognizer?.cancel(); recognizer?.destroy() } catch (_: Exception) {}
        recognizer = null
    }

    fun dispose() { stop(); sink = null; worker.shutdownNow() }
}
