# Solar System profile artwork

`frame.solar-system` extends the existing profile cosmetics. Its canopy contains
the largest body, the sun, at its center. All eight planets orbit it, with tilted
Saturn rings; 12dp violet star rims flank the profile and an asteroid belt closes
the footer. Body sizes and distances are compressed for readability.

`solar_planet.dart` shares `SolarPlanet` surfaces and `paintSolarPlanet` between
the frame and Solar King. The frame opts into `detailed: true`; Solar King keeps
the default small-scale shading/rings, orbit geometry, and four-second timing.

`ProfileFrameDecoration` supplies top/bottom slivers and an optional posts
overlay. `SolarSystemFrameDecoration` implements it alongside the original
asset-based `FrameDecorationSpec`. `ProfileFrameView` resolves the saved
`profileFrameId`; the free catalog entry participates in dynamic picker selection.

One local controller drives only the planet layer through `CustomPainter(repaint:)`.
Integer revolutions join seamlessly on a 48-second cycle, with faster inner
planets. Bodies pass behind/in front of the sun; their lighting faces the sun.
Recorded planet surfaces and sun artwork are reused and disposed on unmount.
The static nebula backdrop, footer, and rims have separate repaint boundaries.
The clock pauses offscreen, in the background, under disabled `TickerMode`, or
with reduced motion, then resumes from the same phase. Fixed random seeds keep
textures stable; canopy/footer width is capped at 480dp. No dependencies or image
assets are added.

Run from the app root:

```sh
flutter test --no-pub test/features/profile/solar_system_frame_test.dart
flutter test --no-pub --dart-define=SOLAR_FRAME_CAPTURE=true test/features/profile/solar_system_frame_test.dart
```

Verification: 35 focused profile tests passed; widget-test previews covered widths
360/390/430/768. Profile analysis, formatting validation, and `git diff --check`
passed. Motion tests cover rendered movement, the loop boundary, pause/resume
gates, and disposal. Emulator, physical-device appearance, and hardware
performance remain unverified.
