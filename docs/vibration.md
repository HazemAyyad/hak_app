# In-app vibration

Android counting and Sakinah use `HaqVibration`, a small method channel backed by Android's `Vibrator` / `VibratorManager`. Requests explicitly use `VibrationAttributes.USAGE_MEDIA` on Android 13+ and media `AudioAttributes` on older versions. This is essential: the connected Android 13 phone classified direct predefined tick/click requests without attributes as `TOUCH` and rejected them with `ignored_for_settings`. Calling `Vibrator` directly alone did not solve the problem. Short one-shot pulses and breathing waveforms now share the explicit media classification, independent of touch feedback. The existing `VIBRATE` manifest permission is sufficient; no runtime permission dialog or extra package is needed. Media/device-wide vibration restrictions and Android policies still apply; no bypass flags are used.

Feature settings remain the source of truth:

- Tasbih: light pulse for accepted touch counts; medium for accepted voice counts, gated by its existing vibration preference.
- Adhkar: medium on zero and light on each press, gated by the existing independent preferences. The religious-topic adhkar reader uses the same direct light pulse for its enabled per-press feedback.
- Circles: medium pulse on accepted voice contributions, matching the existing trigger.
- Sakinah: rising inhale waveform, fading exhale pulses, and a short hold cue when session vibration is enabled. Devices without amplitude control receive a short cue. Effects never repeat indefinitely and are limited by remaining phase/session time. Disabling feedback, pausing, backgrounding, completing or disposing the session cancels the effect; resuming restarts feedback for the remaining phase.

The Android bridge accepts requests only while the activity is resumed and cancels its active effect when the activity pauses. iOS continues using Flutter's native selection/impact haptics; the Android waveform channel is not used there. Missing hardware or a rejected vibration cannot interrupt counting or session progress.

## Verification

Automated coverage verifies Android requests avoid the system touch-feedback channel, optional-platform failures are non-fatal, iOS feedback remains available, accepted voice counts trigger the direct channel, and Sakinah handles phases, toggling, pause/resume, background and exit without restarting effects on every repaint. Android compilation checks the native bridge.

Physical acceptance check: disable phone touch vibration, keep device-wide vibration available, enable feedback inside each feature, and verify tap/voice counting plus Sakinah phases. Check that turning the feature off, pausing, leaving Sakinah and locking the screen stop its waveform. Verify a device without amplitude control produces a short phase cue. Automated channel tests and APK compilation do not prove physical motor behavior on a specific phone.

Verified on the connected 2201117SI phone (Android API 33) with `haptic_feedback_enabled=0`, TOUCH intensity OFF and MEDIA intensity MEDIUM. A controlled tasbih tap changed the counter from 0 to 1; the system recorded a MEDIA vibration as `finished`, and Undo restored the counter to 0. A Sakinah session with recording disabled produced successful phase cues 4 and 7 seconds apart, then paused and ended. This phone uses the short-cue fallback without amplitude control. Session-recording preferences were restored after testing. The first direct predefined-effect implementation was rejected as TOUCH; the final installed APK uses explicit MEDIA attributes and one-shot pulses. Dart checks and the affected widget tests passed; Android debug packaging and update installation succeeded.
