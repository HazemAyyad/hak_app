# Floating reminders and audio library

The Android floating remembrance uses a wrapping text label without a scroll container or hide/snooze buttons. Tapping the label or card dismisses only the current card. Long text reduces its font to fit the available height. The silent Android foreground-service notification remains independent.

In **الأذكار والتذكيرات**, each morning/evening/sleep reminder opens its sound library. The page shows the selected cue and supports preview/stop, the default group cue, two bundled tones, and multiple personal MP3 imports. These are reminder cues played before the existing Hisn group recordings. Each group has an independent selection. Personal audio stays on the device, is scoped to the account, and is copied into native application storage for background alarms. Limits: 50 personal recordings, 20 MiB per MP3. Audio files themselves are not included in the existing settings backup; missing files fall back to the default cue.

Published `dhikr` recordings from the managed catalog can be previewed, downloaded and selected in the same page. Downloaded files work offline after import. Switching account or leaving the page stops its preview. This selection/import interface is exposed on Android; the existing iOS reminder behavior is unchanged.

In the app's administration panel, **المكتبة الصوتية → إضافة/تعديل → رفع ملفات أو اختيار وتنزيل من المصادر** opens the importer. It supports local MP3 uploads and copying existing Quran/adhan/reminder sources to server storage. Quran uploads use numbered filenames (`001.mp3` … `114.mp3`); source downloads let the administrator select individual surahs or all available surahs, retain completed files and retry the remainder. Limits are 100 MiB per Quran file and 20 MiB for other audio. Host PHP upload/request limits must also permit the selected sizes.

The importer stages files and fills the editor. Saving creates a draft; the existing separate catalog review and publish actions make its metadata available to clients. Published recitations and adhans use their existing consumer selectors. The server requires unrestricted `catalogs.manage` access, validates sources, bounds streamed downloads, rejects redirects and stores files without overwriting completed uploads.

No deployment, database migration, production content publication or device installation is part of this local change.
