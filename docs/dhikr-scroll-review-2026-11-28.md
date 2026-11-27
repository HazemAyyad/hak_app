# Dhikr reading interaction review — 2026-11-28

## Device reproduction

On the connected Redmi 2201117SI (Android 13), with verification APK from commit `9c172ef`, the user identified a stuck position in the Istighfar collection. A vertical ADB swipe from the letters of the middle dhikr (`540,980` to `540,550`, 800 ms) left the screen unchanged. The before/after PNG files have the same SHA-256 `bb6b115a3527e793c37df7bf4911d21f72ca3c494bcce57666352fca338d5f5d`. A later swipe scrolled the page. This confirms the intermittent failure on the installed build, beyond the earlier single-swipe widget test.

Evidence: `F:/haq-app-build-cache/scroll-review-20261128/user-stuck.png`, `user-text-up.png`, `user-lower-text-up.png`.

## Changes

- Praise, Istighfar, glorification and the feeling collections share the same reader. Their card text now uses ordinary expanding text inside the existing long-press selection surface, removing the nested EditableText scroll viewport.
- A normal tap anywhere inside a dhikr card counts once. Counting is serialized; an accepted count produces one native light vibration, and completed cards cannot exceed their target. Copy, undo and overflow controls keep their own actions. Long press selects text; dismissing an existing selection does not count.
- The existing daily-adhkar tap/selection wrapper is reused without changing its settings or counting policy.
- As a shared safeguard, unbounded SelectableText elsewhere in the app yields vertical scrolling to the page. Bounded text readers and editable fields retain their own scroll behavior.

## Verification

Focused tests cover repeated upward/downward drags beginning on the text in all three collections without counting, whole-card/text/button counting and vibration, copy independence, long-press selection, zero limits/undo, English scripture and progress persistence, and generic multiline text/page scrolling. Daily-adhkar gesture tests remain covered.

The broad curated suite also contains three existing failures unrelated to this change: an obsolete expectation of 46 hadith records (the catalog now contains 1269) and two tests navigating the retired flat hadith list. These were reproduced against the unchanged HEAD source in the isolated F-drive snapshot; baseline log: `baseline-unrelated.log`. They are not claimed as passing.

Logs and final device evidence: `F:/haq-app-build-cache/scroll-review-20261128/`. Verification APK manifest: `F:/haq-app-build-cache/phone-dhikr-scroll-20261128/manifest.json`.
