package com.haqfoundation.haq_app

import android.media.AudioManager

/** Notifications retain playback; calls retain the position and resume intent. */
internal class HaqPlaybackFocus(
    private val volume: (Boolean) -> Unit,
    private val pause: () -> Unit,
    private val resume: () -> Unit,
    private val stop: () -> Unit,
) {
    var paused = false
        private set
    var ducked = false
        private set
    private var closed = false

    fun change(event: Int) {
        if (closed) return
        when (event) {
            AudioManager.AUDIOFOCUS_LOSS_TRANSIENT_CAN_DUCK -> {
                ducked = true
                volume(true)
            }
            AudioManager.AUDIOFOCUS_LOSS_TRANSIENT -> {
                if (!paused) { paused = true; pause() }
            }
            AudioManager.AUDIOFOCUS_GAIN -> {
                ducked = false
                volume(false)
                if (paused) { paused = false; resume() }
            }
            AudioManager.AUDIOFOCUS_LOSS -> { close(); stop() }
        }
    }

    fun close() { closed = true; paused = false; ducked = false }
}
