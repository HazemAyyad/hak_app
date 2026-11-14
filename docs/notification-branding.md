# Notification branding

`drawable/ic_haq_reminder.xml` is the monochrome Haq mark used for incoming
reminders, adhan alerts, Firebase public messages, the ongoing next-prayer
notification, and Quran/religious audio playback. It follows the silhouette
of `assets/branding/haq_splash_logo.png`, including the Arabic lettering and arch.
Keep its resource name: the server's existing FCM payload and the manifest's
fallback icon both reference it. No backend payload change is needed.

`values/notification_icons.xml` aliases `ic_haq_next_prayer` and
`ic_quran_notification` to the same mark. Existing native code and audio-service
configuration keep their resource names without maintaining different artwork.
The next-prayer notification remains quiet and ongoing; this only changes its
status-bar icon. Playback controls and notification timing are also unchanged.

Native alert cards also use the navy transparent mark as their large icon.
Android supplies the application name from the existing `حق` application label.
The status-bar icon is monochrome because Android uses its alpha mask; the full
colour launcher tile is not a suitable small notification icon.

New channels for audible reminders, vibration-only prayer alerts, and public
messages use HIGH importance so Android can show a heads-up banner. Public
messages still have no sound or vibration. Silent reminders, overlays, and the
ongoing next-prayer notification retain their quiet behaviour.

Android retains existing channel importance on app updates. If a phone already
has a DEFAULT public-message channel, enable its floating notifications in the
system's notification settings. The app does not recreate channels or override
user settings. Do Not Disturb and vendor settings can also suppress banners.

The debug-only `HaqReminderTestReceiver` accepts `kind=notification` to post a
fixed local test on the real `haq_community_push` channel, using the same native
branding helper as reminders. `kind=clearNotification` removes only that fixture.
The test times out after one minute and does not modify saved reminder settings
or send a message to anyone. This receiver is absent from release APKs.

Verified on 2026-11-14 with the connected Xiaomi 2201117SI (Android 13): the debug
APK built and installed with data preserved. Floating notifications were enabled
in the existing public-message, audible-reminder, and vibration-alert channels.
The local fixture appeared over the home screen with the Haq name and mark, and
the monochrome mark appeared beside the clock. The fixture was then removed.
This checks on-device rendering, not a new end-to-end FCM delivery from the server.

The later unified-icon build was also installed on that phone. Android's compiled
APK resources resolve both the next-prayer and media-player icon aliases to
`ic_haq_reminder`. The real ongoing next-prayer notification was refreshed and
its Haq status-bar mark was visually verified on the home screen; it retained
LOW importance, no sound/vibration, and its ongoing flag. No new media playback
session was started for this icon-only check.
