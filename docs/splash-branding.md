# Haq app branding

The Android and iOS launcher icons use `assets/branding/haq_app_icon.png`.
This source is opaque white. The Android adaptive launcher uses the transparent
`haq_splash_logo.png` over a white system layer. Android supplies the outer
shape and applies a 16% foreground inset. Run
`tool/generate_branding_icons.ps1` from the project to refresh the Android and
iOS launcher resources.

The Flutter splash uses `assets/branding/haq_splash_logo.png` for reduced
motion and for its loading fallback. `assets/animations/haq_splash.riv` embeds
the same asset. The Rive source in `tool/haq_splash_rive/scene.rml` uses the
PNG for both the main mark and the reflected-light sweep. Verify the project
from that directory with `rive . --verify` and `rive inspect . --summary`.
The animation fades in and rises 12 points while the dawn glow, rays and
clipped light sweep play. Flutter shows the two localized tagline phrases
starting at 720 ms and 1152 ms. The entrance ends at 2500 ms. Reduced motion
and loading failure show the static mark and complete tagline immediately.

The Android launch window uses an ivory background and hides the system fallback
icon before Flutter starts. The iOS launch storyboard displays the navy and
teal mark on ivory with 160/320/480 px assets.

The home header, About page, illustrated directory and branded share cards
use the transparent navy and teal artwork on light backgrounds and the white
and bright teal variant on dark backgrounds. The Flutter adhan preview and the
native Android full-screen adhan and reminder use the dark-background artwork.

Android uses the same white and teal treatment on the dark next-prayer
notification panel. The large icon in reminder and public-message banners is
the mark on white. Android tints the alpha mask of `ic_haq_reminder` for small
notification icons. Keep that resource name and its next-prayer and Quran
aliases because the app and Firebase notifications reference them.

The built-in ImageGen tool extracted the mark from `شعار التطبيق ابيض.png`
with transparent background enabled. The production variants use the cutout's
alpha for light and dark backgrounds and for the Android notification mask.

```text
Extract the exact Haq logo mark from this supplied image onto a completely transparent alpha background. Remove the white rounded-square tile, shadow, and all white background, including the negative space inside and between the mark. Preserve the exact navy arch, its open ends, the literal uppercase serif HAK, the slim turquoise stroke, the exact Arabic calligraphy حق and its two navy diamond dots, and the original overlapping two-tone teal wave shape and colors. This is the same artwork, with its geometry and placement preserved as accurately as possible. Clean antialiasing with no halos, shadows, bevels, redraw, text substitution, or added decoration. Center the complete intact mark on a square transparent canvas.
```
