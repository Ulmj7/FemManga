# Dev integration — 2026-10-25

The local `dev` branch was fast-forwarded from `2405b23` to `origin/dev`
at `c2cd00a`. This brings in the Home and Reader comment skins, revised
manga detail presentation, Reader navigation, and the existing API adapters.
The pre-existing `.vscode/settings.json` workspace-path edit was preserved.

## Integration fixes

- Prevent the Reader's chapter progress bar from reading the viewport size
  before the list's first layout. This caused a runtime null-check exception
  when opening readable chapters, including chapters loaded through the API.
- Allow the Reader header to grow with enlarged text and keep the compact
  chapter label on one line. The existing 200% text tests now pass across
  phone and tablet widths.
- Update regression expectations for the SVG controls, chapter labels,
  card palette, pinch zoom, and nested comment-skin animations.
- Exercise continuous reading through the actual options menu, since the
  default is now single-chapter reading. Verify that the next chapter's
  checkpoint is saved and resumed from manga details.
- Review and refresh the ten changed Linux manga-detail and empty-Reader
  screenshots. Add five Linux screenshots of a readable chapter so future
  startup and control regressions are caught. Other platform baselines were
  preserved.

## Verification

All checks passed locally with Flutter 3.47.2 and Dart 3.13.2:

```bash
flutter pub get
dart format --output=none --set-exit-if-changed .
flutter analyze --no-pub
flutter test --no-pub
flutter test --no-pub --reporter expanded --concurrency=1 \
  tool/catalog_api_smoke_test.dart tool/community_api_smoke_test.dart
flutter build apk --debug --flavor staging --no-pub \
  --dart-define=APP_ENV=staging \
  --dart-define=DOLLS_MOCK_DATA=false \
  --dart-define=DOLLS_MOCK_CATALOG=false \
  --dart-define=DOLLS_MOCK_ACCOUNT_DATA=true
flutter build web --release --no-pub \
  --dart-define=APP_ENV=staging \
  --dart-define=DOLLS_MOCK_DATA=false \
  --dart-define=DOLLS_MOCK_CATALOG=false \
  --dart-define=DOLLS_MOCK_ACCOUNT_DATA=true
graphify update .
```

The main suite passed **988 tests**, including the Linux screenshot checks.
The **four read-only staging smoke checks** verified public catalog, genres,
ranking, Reader parsing, the audio switch, comments for three series and their
chapters, and the expected anonymous refusals from history and chat.

The release web bundle also booted to the sign-in screen in a fresh headless
Firefox session at 390 × 844, with no browser error logs. This startup check
does not exercise authenticated browsing. No account was used or modified.

The Android artifact is
`build/app/outputs/flutter-apk/app-staging-debug.apk`; the web bundle is in
`build/web/`. No authorized physical device was available, so native runtime
behavior and physical-device audio were not checked.

The AST graph was refreshed without an LLM call. Graphify reported a partial
extraction warning for the existing `linux/runner/my_application.h` and no
symbols for several Gradle/generated files; Flutter analysis and the two
builds succeeded. Curated community labels were not regenerated.

The upstream decision to disable automated tests in staging CI was preserved;
the complete suite was run locally. Account/profile data retain the existing
mock-account setting. Integration fixes are left uncommitted for review, and
nothing was pushed or deployed.
