# Quran playback crash — 16 November 2026

The supplied Samsung recording shows two exits to the launcher shortly after
starting ayah playback, followed by Android's repeated-crash dialog. There is no
crash stack trace from that device, so the precise Samsung exception is not yet
confirmed.

An independently verified release defect was found in the local APK built on
14 November: `aapt2 dump resources` showed that `drawable/ic_quran_notification`
was missing from `app-release.apk`, while it existed in `app-debug.apk`.
`drawable/ic_haq_reminder`, the alias target, existed in both. The Quran
`AudioServiceConfig` requests the missing alias by name; audio_service resolves
it through Android's `getIdentifier()` when creating the playback notification.
A missing small icon can cause Android to reject the foreground notification.
This also explains why a successful debug-device test does not establish release
correctness, regardless of manufacturer.

`android/app/src/main/res/raw/haq_notification_keep.xml` now explicitly retains
the notification aliases and their target during resource shrinking. No player
behavior, catalog, downloads, or user data is changed by this fix.

Build and verify the actual release artifact:

```powershell
flutter build apk --release --no-pub
./tool/verify_android_notification_resources.ps1 `
  -ApkPath build/app/outputs/flutter-apk/app-release.apk `
  -Aapt2Path '<Android SDK>/build-tools/<version>/aapt2.exe'
```

The verification checks the custom icons and the four media control icons in the
packaged resource table. It must run against a Release APK to catch this defect.
It was verified to fail on the old Release APK with
`Missing notification drawable in APK: ic_quran_notification`, and to pass on the
existing Debug APK. All 25 tests in `quran_audio_handler_test`,
`quran_playback_ownership_test`, `quran_reader_player_test`, and
`quran_media_test` passed when run with `--concurrency=1`. The first concurrent
run had a Windows file-lock error during download-test temporary-directory
cleanup; the serial rerun passed.

The rebuilt Release APK passed the same packaged-resource verification: all
seven required drawables are now present, including `ic_quran_notification`.
This verifies the resource-shrinking fix; a playback test on the reported A36
is still required to confirm that it resolves that device's crash.

After installing the updated APK over the existing app on an affected Samsung,
repeat both actions in the recording: follow reading from Al-Baqarah 265, then
play only ayah 265. Also check pause/resume and screen-off playback. If it still
exits, collect `adb logcat -b crash -d -v threadtime` immediately afterward before
attributing the remaining failure to this resource defect.
