# Profile effect animations

## Image cost review (2026-10-13)

Keep the current image-based Samurai and Shrine artwork. Their assets ship in
the mobile app bundle; playback reads local files and does not contact the API.
More users increase installation distribution, not server work per animation.
Meteor Shower, Hologram Sync, avatar decorations, and the Solar System and
Hologram frames already use code-drawn artwork.

| Artwork | Files bundled, bytes | Estimated decoded RGBA memory |
| --- | ---: | ---: |
| Samurai, four active JPEGs | 12,376,019 | 6.58–26.34 MiB per active effect |
| Samurai, four legacy WebPs (unused by the painter) | 566,838 | Not decoded by the effect |
| Shrine, four WebPs | 32,228 | 0.58 MiB, before cache/renderer overhead |

The Samurai loader clamps physical width to 540–1080 pixels and preserves each
image's aspect ratio (three portraits and one landscape). The estimate is
`sum(decoded width * decoded height * 4)`: approximately 6.58 MiB at 540 pixels,
13.73 MiB at 780, and 26.34 MiB at 1080. This excludes compressed input buffers,
decode scratch space, GPU copies and compositing surfaces; it is not peak app RAM.
The four images decode once when an effect starts and are reused across animation
frames. They are disposed when the run ends; backgrounding pauses the clock and
retains the images for resume. Reduced motion suppresses playback.

A Flutter allocation probe at device pixel ratios 1, 2 and 3 verified four
decoded images per run, no additional image creation over 600 paint calls at
each ratio, and disposal of all four image handles. The decoded pixel totals
were 6,901,200, 14,401,920 and 27,622,080 bytes respectively. This checks image
reuse and disposal, not phone frame rate or total process memory.

Verification used Flutter 3.47.2 in a clean checkout. Analysis passed, as did
147 focused auth/profile/navigation checks (including the three allocation
probes). The full run passed 271 checks and failed 31; all 31 also failed on
the previous `dev` commit `253d123`, which had 51 failures. The broader suite
is not green; its remaining Home/Reader, architecture and golden failures
were not repaired as part of this image-cost review.

Together these folders contain 12,975,085 bytes (12.98 MB). One million fresh
mobile installations distribute approximately 12.98 TB of these assets before
package compression/delivery optimizations, normally through the app store.
Effect playback adds zero backend image traffic. A web deployment instead
downloads bundled assets from its static host, subject to browser/CDN caching.

Code-only artwork is not automatically cheaper: paths, gradients and offscreen
blending also cost rendering time. No mobile device was connected for this
review, so phone frame times and peak process memory remain unmeasured. Keep the
visuals; profile on a lower-end physical phone before deciding on compression,
a smaller decode limit, or simpler compositing. Asset conversion is unnecessary
to address concurrent-user server load.

References: [Flutter asset bundles](https://docs.flutter.dev/ui/assets/assets-and-images),
[decode dimensions](https://api.flutter.dev/flutter/dart-ui/instantiateImageCodec.html),
[rendering costs](https://docs.flutter.dev/perf/best-practices).

Meteor Shower (`effect.shooting-stars`) and `effect.hologram-sync` are free cosmetics in the
`Профайл эффект` picker. They extend the existing Samurai effect system;
profile typography, UI colors, and layout stay unchanged.

`shooting_stars.dart` now paints eighteen accelerating molten meteors in three
waves over a ten-second cycle. Rotating irregular rock bodies have shaded facets,
bright rims and molten cracks. Broad orange plumes have two hot inner tongues,
up to 460 scaled pixels of tail, and trailing embers. Arrivals break into twelve
fragments and an expanding pressure ring, followed by a quiet loop seam.
Each wave has six meteors. Geometry is deterministic and scales with the stage.
The catalog name is `Meteor Shower`; the original ID is retained so saved
Shooting Stars loadouts automatically use the new artwork.
The painter uses Flutter paths and
gradients, with no new production dependency or image asset. It adds no
`saveLayer`; the shared avatar-protection wrapper does use `saveLayer`.

## Hologram Sync

Select `Профайл эффект` → `Hologram Sync` to equip `effect.hologram-sync`.
[`hologram_sync.dart`](hologram_sync.dart) is a part of `effect_animations.dart`
and reuses [`HoloPalette`](../hologram/holo_palette.dart). Its eight-second loop
materializes a large robot from boots to helmet in a downward projection. The
robot has articulated arms, segmented armor, a bright eye visor and a rotating
chest reactor. It lifts its right hand and emits three expanding energy rings.
A broad cyan scan, sixteen enlarged diamond fragments, floor rings and large
corner locks support the robot. It occupies most of the available stage height,
offset right to keep its face clear of the avatar mask. The sequence fades into
a quiet seam. The emitter matches the Hologram frame's
capped 480dp projection width; the effect covers the top 90% of the profile and
allows short screens (`minScreenHeight: 0`). Geometry is deterministic and uses
Flutter paths and gradients, with no new assets, dependencies, controllers, or
`saveLayer` calls in the painter.

Hologram Sync, `frame.hologram`, and `avatar.holo-hud` share visual language but
retain separate clocks and cosmetic slots. Any combination is optional; the
free effect requires no purchase, and Holo HUD remains paid at 220 coins.

## Extension point and runtime

Add a painter as a part of `effect_animations.dart`, register its cosmetic ID in
`effectAnimations` with an `EffectAnimationSpec`, and add the matching catalog
entry. `start` receives the shared 0–1 timeline and returns an `EffectRun`; supply
its optional `dispose` callback when an effect owns resources. Each spec controls
cycle duration, stage height, and minimum screen height. Meteor Shower covers the
top 95% of the profile and allows short screens (`minScreenHeight: 0`).

`ProfileEffectLayer` owns playback for Hologram Sync, Meteor Shower, and Samurai.
A painter repaints through the runner's animation clock inside a repaint boundary.
`EffectAnimationSpec.protectAvatar` opts into a measured, feathered exclusion for
the avatar, its decoration, and presence badge. Hologram Sync and Meteor Shower
enable it; Samurai retains the default `false`. `ProfileFrameView` keeps a persistent
avatar `GlobalKey` on the first header only, so repeated saved headers do not
duplicate the key. The existing `_AvatarSafePainter` wrapper uses `saveLayer`
and `BlendMode.dstOut` to clear the measured area. Any touch fades the effect
over 250ms and passes through to the profile action; playback remains dismissed
until the profile reopens or another
effect is equipped.

Reduced motion suppresses playback. Backgrounding and disabled `TickerMode` pause
the clock and preserve its phase; a covering route stops the effect and restarts
it when the profile returns. Asynchronous starts recheck route, motion, lifecycle,
and selection state before displaying an effect, and release obsolete resources.
The profile child stays in place through playback changes to preserve scrolling.

## Verification and captures

Run from the app root:

```sh
flutter test --no-pub test/features/profile/shooting_stars_effect_test.dart
flutter test --no-pub --dart-define=SHOOTING_STARS_CAPTURE=true test/features/profile/shooting_stars_effect_test.dart
python tool/build_shooting_stars_preview.py
flutter test --no-pub test/features/profile/hologram_sync_effect_test.dart
flutter test --no-pub --dart-define=HOLOGRAM_SYNC_CAPTURE=true test/features/profile/hologram_sync_effect_test.dart
python tool/build_hologram_sync_preview.py
```

The optional GIF utility requires Pillow. Capture mode records actual Flutter
widget renders in `build/shooting-stars-preview/`; the utility encodes 150 frames
at 390×844 into the ten-second `meteor-shower.gif` preview.
Hologram Sync capture mode and its utility encode 120 widget-rendered frames at
390×844 into `build/hologram-sync-preview/hologram-sync.gif` (8000ms).

Recorded verification: the initial version passed 44 focused profile tests. The
eighteen-star version passed all nine Shooting Stars and Samurai tests; effect module
analysis was clean. Tests cover catalog/loadout integration, rendered
movement, deterministic frames, the quiet seam, touch pass-through, reduced motion,
pause gates, asynchronous selection, and disposal. Native Flutter widget captures
cover widths 360/390/430/768; painter coverage includes portrait, tablet, and
landscape sizes.

Hologram Sync implementation review passed 55 focused profile tests, scoped
analysis, formatting, and diff checks. Coverage includes independent selection
and persistence, the full effect/frame/HUD trio at six viewports, duplicate
headers, pixel verification of avatar exclusion, lifecycle gates, touch
pass-through, and rasterized sequence phases. Review inspected nine page
captures and ten sequence frames; the 120-frame GIF was verified.

The larger meteor/robot revision passed all 55 focused profile tests and scoped
analysis. Raster assertions check substantial meteor area and warm fire colors,
and a robot body extending through the lower profile. The robot placement
correction was verified by the six Hologram Sync tests with refreshed captures.
Both previews are actual Flutter widget renders; no production raster assets
or additional animation controllers were added.

Verification uses Flutter widget renders. Emulator and physical-device
appearance, native OS insets, and hardware performance remain unverified.
