# Hologram profile artwork

`frame.hologram` extends the existing profile cosmetics with a rotating, bobbing
wireframe octahedron, translucent facets, a cyan scan band, and segmented emitter
rings. Static circuit/radar panels, lock brackets, circuit rails, and a footer
carry Holo HUD's existing visual language into the frame. Profile content and
actions retain their existing layout.

[`holo_palette.dart`](holo_palette.dart) is the shared source for the incumbent
Holo HUD colors: cyan (`#19E6FF`), dim cyan (`#0A7C8C`), and red (`#FF3B4A`). The
frame, HUD painter, HUD avatar border, and Hologram Sync effect reuse these
values. The palette extraction changes no other avatar motion behavior.

[`HologramFrameDecoration`](../frame_decorations/hologram_frame.dart) implements
the existing `ProfileFrameDecoration` contract: top/bottom slivers and a posts
overlay. Its entry in `frameDecorations` matches the free catalog ID
`frame.hologram`; `ProfileFrameView` resolves the saved `profileFrameId` through
that registry. Frame and avatar remain independently selectable. Pairing it with
`avatar.holo-hud` is optional and leaves the HUD's paid status unchanged.

The centered canopy and footer use the existing 480dp maximum artwork width.
The canopy scales from a 174dp reference height at 480dp width; circuit rails
remain 12dp wide. The footer uses `shellBarClearance` to stay above navigation.
Decorative layers ignore pointer input and are excluded from semantics.

One local eight-second controller drives only the projection through
`CustomPainter(repaint:)`. Static panels, rails, and footer have independent
repaint boundaries. The frame clock pauses for reduced motion, disabled
`TickerMode`, background lifecycle states, and scrolling the canopy offscreen;
it resumes from its phase and disposes on unmount. These gates belong to the
frame; the existing avatar animation runner was not changed. The new frame adds
no production dependencies, image assets, blur, or `saveLayer` calls.

For further frame extensions, preserve the sliver/overlay contract, registry and
catalog ID agreement, shared palette, content clearance, and separation of
static painting from animated painting. Keep cosmetic selection independent.

## Optional Hologram Sync combination

The free `effect.hologram-sync` cosmetic appears as `Hologram Sync` in
`Профайл эффект`. Its eight-second sequence now projects a large full-body robot
with segmented armor, eye visor, chest reactor and an articulated raised arm.
It assembles from boots upward, then projects three expanding energy rings.
A broad scan, sixteen enlarged diamond fragments, floor rings and corner locks
complement the frame's projection and Holo HUD avatar. The
effect emitter matches the frame's capped 480dp artwork width, and its sequence
ends with a fade and quiet seam. See the
[effect animation documentation](../effect_animations/README.md) for playback
and capture commands.

Frame, avatar, and effect use independent clocks and saved slots; there is no
forced pairing or purchase. Holo HUD remains paid at 220 coins. Only Hologram
Sync and Meteor Shower opt into the effect runner's avatar protection. A persistent key measures
the first profile header's avatar, decoration, and presence badge; the existing
feathered wrapper clears this area with `saveLayer` and `BlendMode.dstOut`.
The new effect painter itself adds no `saveLayer`, assets, dependencies, or
controllers. Touch dismissal, reduced motion, live preference changes,
`TickerMode`, backgrounding, and covering routes use the existing effect runner.

Run from the app root:

```sh
flutter test --no-pub test/features/profile/hologram_frame_test.dart
flutter test --no-pub --dart-define=HOLOGRAM_CAPTURE=true test/features/profile/hologram_frame_test.dart
python tool/build_hologram_frame_preview.py
```

The optional Python preview utility requires Pillow. Capture produces profile
PNGs and 120 frames at 390×844; the utility encodes the eight-second preview at
`build/hologram-frame-preview/hologram.gif`.

Verification at implementation review: five new frame tests and 35 existing
profile tests passed (40 total); analyzer, formatting, and diff checks were clean.
Tests cover saved independent selection, rendered movement and loop continuity,
motion gates, disposal, and usable profile actions. Actual profile widget
captures cover 360×740, 390×844, 430×932, 768×1024, 844×390, and 1280×800, including
bottom-scrolled states checking footer clearance on shorter screens. Review is
limited to local widget rendering and source: emulator/device performance and
OS insets remain unverified. Existing icon/HUD readout glyph boxes in widget
captures are a test-font limitation.

Combination implementation review passed 55 focused profile tests, scoped
analysis, formatting, and diff checks. Tests include independent selection and
persistence, the complete trio at the six viewports above, duplicate headers,
pixel verification of avatar protection, lifecycle and touch behavior, and
rasterized sequence phases. Review inspected nine page captures and ten
sequence frames, plus the verified 120-frame, 390×844, eight-second preview at
`build/hologram-sync-preview/hologram-sync.gif`. This remains widget-rendering
verification; native OS insets, device appearance, and hardware performance
remain unverified.
