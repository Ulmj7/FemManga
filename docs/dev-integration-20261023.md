# Dev integration — 2026-10-23

The local app matched `53ab87bec229de17a8ffa5105fa3dd0d355b82d5`.
GitHub `dev` was fetched at `6d981539d4cf53f66363970639982ac8511fc0ad`
and fast-forwarded on the local `integrate/dev-20261023` branch.

The app had no Git metadata. Its parent still pointed at a missing BigBackup
worktree. The app now has its own Git history and origin remote; the parent was
left intact. No remote branch was changed.

## Preserved local work

The entire original folder is backed up at
`.git/local-backups/dollsmanga-local-before-dev-20261023.tar.gz`.
Twenty-three obsolete Syncthing Dart copies and the orphaned
`profile_header_test.dart` were also archived separately under
`.git/local-backups/obsolete-local-files/`, with a manifest. That orphaned test
requires a ThoughtBubble implementation absent from both the local source and dev.

The compatible local authentication accessibility and profile privacy tests are
retained. Dev's Home, manga detail, reader, comments, profile effects, ranks,
calendar, and chat implementations remain integrated.

## Integration corrections

- Expose customized avatars through the profile module's public navigation API.
- Let spoiler text and next-chapter cards fit enlarged text.
- Bypass reply size animation when reduced motion requests an immediate change.
- Schedule reader-note advances every five seconds independently of frame timing.
- Update tests for the current comment skins, timing, retired visibility toggle,
  catalog data, real drag handoffs, and five navigation tabs.
- Load Flutter test fonts using their case-sensitive filenames and provide the
  required chat repository in detail screenshot tests.
- Keep separate Linux screenshots without replacing the existing Windows files.
- Keep regression tests and Linux baselines visible to Git, and run the suite
  in staging CI after analysis.

## Validation

Formatting, static analysis, the full test suite, Android staging debug APK,
and the staging release web bundle were verified locally. The code graph was
refreshed with AST extraction. Integration fixes are left in the working tree
for review; nothing was pushed to GitHub.

```bash
dart format --output=none --set-exit-if-changed lib test
flutter analyze --no-pub
flutter test --no-pub
flutter build apk --debug --flavor staging --no-pub
flutter build web --release --no-pub \
  --dart-define=APP_ENV=staging \
  --dart-define=API_BASE_URL=https://api-dev.dollsmanga.mn/api \
  --dart-define=DOLLS_MOCK_DATA=true
graphify update .
```

The app retains its existing mock-data and frontend-only service limitations.
Build and widget checks do not validate live backend authentication, payments,
or physical-device media playback.
