# Floating reminders and audio library

The Android floating remembrance uses a wrapping text label without a scroll container or hide/snooze buttons. Tapping the label or card dismisses only the current card. Long text reduces its font to fit the available height. The silent Android foreground-service notification remains independent.

In **الأذكار والتذكيرات**, each morning/evening/sleep reminder opens its sound library. The page shows the selected cue and supports preview/stop, the default group cue, two bundled tones, and multiple personal MP3 imports. These are reminder cues played before the existing Hisn group recordings. Each group has an independent selection. Personal audio stays on the device, is scoped to the account, and is copied into native application storage for background alarms. Limits: 50 personal recordings, 20 MiB per MP3. Audio files themselves are not included in the existing settings backup; missing files fall back to the default cue.

Published `dhikr` recordings from the managed catalog can be previewed, downloaded and selected in the same page. Downloaded files work offline after import. Switching account or leaving the page stops its preview. This selection/import interface is exposed on Android; the existing iOS reminder behavior is unchanged.

In the app's administration panel, **المكتبة الصوتية → إضافة/تعديل → رفع ملفات أو اختيار وتنزيل من المصادر** opens the importer. It supports local MP3 uploads and copying existing Quran/adhan/reminder sources to server storage. Quran uploads use numbered filenames (`001.mp3` … `114.mp3`); source downloads let the administrator select individual surahs or all available surahs, retain completed files and retry the remainder. Limits are 100 MiB per Quran file and 20 MiB for other audio. Host PHP upload/request limits must also permit the selected sizes.

The importer stages files and fills the editor. Saving creates a draft; the existing separate catalog review and publish actions make its metadata available to clients. Published recitations and adhans use their existing consumer selectors. The server requires unrestricted `catalogs.manage` access, validates sources, bounds streamed downloads, rejects redirects and stores files without overwriting completed uploads.

## Full group readings

The separate **قراءة أذكار الصباح/المساء/النوم** controls replace the actual group reading after its independent reminder cue. Users can import several personal recordings, select one per group, preview the complete default queue or a chosen full recording, and restore the original Hisn readings. Cue and reading files have separate native categories. Reading imports support MP3 up to 100 MiB and two hours; files and selected groups are checked before background playback. Import and download use bounded streams; failed or changed downloads are removed.

Seven verified source files provide three readers for each group: Mishary Alafasy (separate morning/evening/sleep files), Fares Abbad, and Sulayman Al-Shuweihi (each has morning/evening and sleep chapters). Their original bytes are not bundled in the APK; users download selected readings. The catalog records byte counts, SHA-256, supported groups and source pages. Sources: [Alafasy morning](https://islamhouse.com/ar/audios/92368/), [evening](https://islamhouse.com/ar/audios/327603/), [sleep](https://islamhouse.com/ar/audios/171291/), [Fares Abbad](https://islamhouse.com/ar/audios/289563/), [Al-Shuweihi](https://islamhouse.com/ar/audios/2799103/).

Administrators use the distinct **قراءة الأذكار كاملة** audio type and assign morning/evening/sleep groups. Local uploads and the same seven existing sources are supported. Known-source downloads are checksum-verified on the server, and the established review/publish workflow still applies. Published full readings appear only in their assigned user groups; they never become short reminder cues implicitly.

## Clock display and the floating service notice

Clock times use 12 hours with an explicit day period throughout settings, prayer screens, prayer notification bodies, the next-prayer notification, home widgets, reminders, account dates and administrative dates. Time pickers ignore the device's 24-hour override; locales whose standard picker uses a 24-hour dial receive a 12-hour selector. Stored minutes, ISO timestamps and countdown durations are unchanged.

**إخفاء إشعار التشغيل من مركز الإشعارات** opens Android settings for channel `haq_overlay`. The user can hide this channel while keeping other Haq notifications enabled. The foreground service remains compliant and may still appear in Android's active-app indicator. REA inspection of Azkari 4.0.1 confirmed that it also creates a foreground-service notification; at inspection time its notification permission was denied on the connected device, explaining shade suppression. The comparison did not launch Azkari or change device settings. See [Android notification permission](https://developer.android.com/develop/ui/compose/notifications/notification-permission).

No deployment, database migration, production content publication or device installation is part of this local change.
