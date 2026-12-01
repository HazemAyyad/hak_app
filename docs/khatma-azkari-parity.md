# Khatma reference and implementation — 2026-11-28

Reference: the installed `com.mbh.azkari` 4.0.4 (32694), base APK SHA-256 `e1567490ff922cf19d38d2c73e2ce2d523a74907aa2150a05e37435fa0f4b076`.

The reference was pulled and inspected through REA/JADX. Device interaction used the existing Android SDK ADB; REA CLI captured screenshots because the connected MCP server did not have ADB on PATH. No application configuration was changed to repair this. The complete APK set, reference screenshots and exported evidence bundle are retained outside Git at `C:\Users\Hazem\.codex\visualizations\2026\11\28\azkari-khatma`.

## Observed reference → Haq

| Area | Reference | Implemented in Haq |
| --- | --- | --- |
| Icon | `ic_quran_ikraa`, open Quran/stand and اقرأ paths | Original seven vector paths, tinted with current Haq accent; home and More entries |
| Portion list | Numbered cards, completed ticks, current portion highlight, verse count/current verse and overall progress | Same structure; verse-based overall progress, existing page statistics retained |
| Goal | 10/15/30/40/60/120/604 day presets, custom pages 1–604, plus/minus and slider, completion date | Same controls, Gregorian/Hijri dates, remaining-page preview, animated changes |
| Reminder | Enable, selected weekdays, 12-hour time, overlay toggle | Durable account-scoped fields, native weekday jobs and permission-aware overlay |
| Reader | Only the assigned portion; double-tap a verse to save and color it | Bounded canonical Quran verses, explicit save, stale-account/epoch guards |
| Exit | Unsaved-position notice, Return / Confirm exit | Same Arabic text and actions |
| End of portion | أتممت القراءة / أتمم وانتقل إلى التالي | Confirm portion end, return or replace with next portion; no automatic credit from opening |
| Display | Uthmani/Shahrazad, size 12–60, tajweed, page separators, scrolling surah name | Persisted per account; actual Quran glyph colors for tajweed |
| Help/motion | Double-tap teaching demo and animated sheets/settings | Animated touch ripple, saved highlight/check, sheet transitions and setting/progress transitions in Haq colors; the tutorial automatically opens over the first unread portion once per account and khatma, and remains available from the help button |
| Downloads | Current reciter, select surahs, selected/all download, per-surah download state | Actual approved verse-reciter selection and existing offline download queue; pause/resume and errors |

## Evidence anchors

- APK package declarations: `ev_d752a5a1c3fda876945cc6a51ac345d02ed3db4fce614d30e6c9d0f87926657a` (summary of `ev_2a377dd3a2743128de570982494cde12a78e9fcb3d87b96628efb52724848be3`).
- Portion fields / saved read flag: `ev_c4a659cefd337af206e300f0a83958891423c9d9180d4395df88d2df25dc361f`.
- Open current portion intent: `ev_d378d9bf942b047c4fc12d4c58f86a1775b0fa3398f9ecca4df546df94d50ada`.
- Goal dispatch and legacy juz/page modes: `ev_5d10e20c568fdc95e772de99a0663bc455edd35cda81ca940c4492210c471d49`.
- Page remainder merged into last portion: `ev_cedad0bfd66045cdc3e2994e9747680308b8cc2c1bc31046372882fbd3d85e6e`.
- Current adaptive page schedule, remaining-verse boundary and remainder merging: `ev_dcbe491277a44dcd56f1bb4880bd9a226e03921500d098a1be5e25a48e700278`.
- Adaptive goal save preserves current verse and dates: `ev_67c99749369cef0b89e990110b6423e533bb622fdfaffc0989f40d40a809fec2`.

Static decompilation establishes code paths, not live execution. Screenshots and UI hierarchy reads corroborate the settings, help, exit warning and end buttons. Motion is recreated in Flutter; it is not an extracted copy of proprietary animation code.

## Compatibility and release boundaries

- Existing Haq plans, page statistics, reading events and old cycles remain intact. Legacy plans retain their previous equal-duration partition until their goal is edited. New daily-page plans merge a remainder into the final portion, matching current reference behavior.
- Confirming a later verse retains Haq's cumulative read-through semantics and never moves progress backward. Reopening a reader alone never records progress.
- Haq retains its approved/published audio providers. Reciter labels and downloaded files always identify the actual selected provider; reference branding, advertising and premium AI are not copied.
- The Android floating reminder uses the existing explicitly started overlay service. After a reboot, user Stop or process termination, ordinary scheduled notification delivery continues; the floating service requires starting again.
- Backend `ReligiousModuleSync` accepts the additional fields. Deploy that backend before distributing clients that sync the new fields. Committing and pushing the source does not deploy the server or build/install an APK; no server deployment or device installation was performed by this task.
- Widget and native JVM checks do not establish background behavior on a physical device. Phone validation of overlay permissions, scheduled delivery, audio/network and animation smoothness remains a release check.

Validation logs and rendered screenshots are generated under `build/` (not source assets).

## Validation outcome

- 2026-12-01: first-portion tutorial now opens automatically over the verses once per account/plan. A new widget test verifies dismissal, reopening another portion, persistence after rebuilding, a new plan, manual help and account-switch dismissal without recording reading. All 15 progress-screen/preference tests passed (`build/khatma-first-open-tests.log`).

- 53 feature tests passed together: progress/reader UI, display preferences, reminders and personal activity synchronization (`build/khatma-accepted-tests.log`).
- Focused More/content navigation passed; the SVG service entry dispatch check passed in the broader navigation run.
- Scoped Dart analysis: no issues. Backend module tests: 16 passed / 153 assertions. The existing native JVM harness compiled current Kotlin and passed scheduling checks without building an APK.
- Screens were rendered at 390 px / 100% text and also checked at 320 px / 130% text in both palettes. The download screen has a separate passing visual/interaction test.
- The broader shared-workspace navigation run had five `pumpAndSettle` timeouts (settings root/detail destination switching, the five-tab system-back flow, and narrow More section flows in light/dark). Those do not establish their cause, and they are not reported as passing. Their log is `build/khatma-regression-final.log`; concurrent article/admin work was present in this workspace and was preserved.
