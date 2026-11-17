# Quran page gestures — 2026-11-17

## Reference and evidence

The reference is the previously supplied Azkari APK, package `com.mbh.azkari`,
version 3.8.47 / 32642, SHA-256
`93ba0f46f8325203301d3a00d537e489aec8185be91e6ca66fbdc6173b04b7cc`.
REA inspected the APK with JADX; it did not run the app. Selected normalized
evidence is retained locally in `build/quran-paging-rea/evidence.json`.

| Observation | Static evidence |
| --- | --- |
| The Quran reading activity builds its Compose content through `ha7.invoke` → `dpe.f`. | `ev_c7a8970536ceaeab7279dd8008b1289bfe3127b753edba2fda45bb05e4c0b3e5`, `ev_2fe03e36abed3bfd163a417e3197ac1f2d6c56f527c3a8f74cf0a65ceabb98b1` |
| Page mode calls `gud.c` with default arguments, including the default fling behavior from `nsd.A`. | `ev_f58ee6cc84a9cc86641230ff0710ff2e96b0043264cbc04063f864a6a459178e`, `ev_fed8d78f52c7092dad6b9e37ec240434bccbb445318a965e2402e9566d0363ba` |
| The snap spring has stiffness 400, damping ratio 1 and a Float visibility threshold of 1. `wm.S` applies the damping default through its first flag bit. | `ev_19717cacd1db8deaa4edbbeb4d471dae033e75d361478fc374a7aeb1449e9250`, `ev_c06853912cf82a6b81c1e349071371c8877076be0447d3c5f5b7613fe07e17d7` |

The reference uses Compose paging, rather than a fixed-duration animation that
begins only after a swipe ends. Matching its snap coefficients is a deliberate
Flutter adaptation; it does not establish identical complete fling trajectories
or measured device frame times. No Android device was connected for comparison.

## Implementation

- One gesture recognizer handles the page surface. Normal-scale single-finger
  updates drive the actual page scroll position immediately, and release velocity
  drives its snap. The competing PageView touch recognizer is disabled.
- Scale recognition uses the normal page-drag touch threshold instead of doubled
  pan slop. The original gesture settings remain in force for ayah taps and long
  presses.
- The Flutter snap spring uses mass 1, stiffness 400 and damping ratio 1.
  RTL/LTR and horizontal/vertical directions use the scroll position's axis rules.
- Adding a second finger cancels the page drag and restores its starting page.
  The entire multi-touch sequence stays excluded from paging, including 2→1
  fingers and returning to normal scale. Magnified-page panning remains local.
- Touches can interrupt settling immediately. Cancelling a pointer restores the
  starting page. Disposing an active sheet defers cancellation until after
  deactivation and only cancels the same still-attached activity.
- Existing Quran text, fonts, page data and neighboring-page preloading are unchanged.

## Verification

`test/quran_paging_test.dart` has 15 passing behavior tests against the final
implementation. Two regressions were demonstrated before their fixes: a coarse
diagonal move and a short 24 px move left the page stationary while held down.
The disposal test also exposed ticker creation during deactivation and passed
after cancellation was deferred.

The suite covers horizontal/vertical RTL/LTR tracking, fast short flings, slow
return/commit, interrupted settling, first/last boundaries, pinch transitions,
pointer cancellation/recovery and removing the reader during an active drag.
A separate reader-interaction/playback-following rerun passed all 15 tests;
scoped Dart analysis reported no issues. After the final disposal cleanup, both
cancellation and removal regressions passed again. These checks do not replace
real-device frame timing.
