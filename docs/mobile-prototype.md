# Doll’s Manga mobile prototype

## Scope

The existing Home/theater is retained. Five independent `go_router` branches expose
Home, Calendar, Reels, Rank and Chat. Detail belongs to its originating branch;
Reader is a root route without bottom navigation. Settings, Login, Register and
Forgot password are root routes. Mobile signup/signin, token rotation, logout,
and password recovery are connected to the backend (see [mobile auth](mobile-auth.md));
the manga catalog with search and filters is `/home/catalog`.
Routes are declared per feature module and composed in `lib/app/app_modules.dart`.

The live catalog now feeds the theater, Home, search, Detail and chapter navigation;
see [catalog APIs](catalog-api.md). `DOLLS_MOCK_CATALOG=true` explicitly selects the
manga module's bundled demo through `lib/app/catalog/manga_catalog_bridge.dart`.
`DOLLS_MOCK_DATA=true` selects the separate chat samples; by default chat uses the
API (see [community APIs](community-api.md)).
Test fixture strings and download simulations are not production content.
Rank uses the public `/api/ranking` endpoint and server-provided reader points;
genre browsing and numeric Reader links are also connected. See
[API integration](catalog-api.md) and `docs/rank-design.md` for details.

## Supplying content

Override `catalogProvider` with `LocalCatalog` (or implement `CatalogRepository`) in
the startup `ProviderScope` in `lib/app/bootstrap.dart`. Supply:

- `manga`: `MangaDetailData`, chapters, optional cover/description/genres/status,
  source-labelled ranking, views, schedule and videos.
- `home`: explicit `HomeFeedData` section memberships and supplied reader notes.
  The app does not guess which manga is a new release or recommendation.
- `featuredIds`: supplied theater selection; identifiers must resolve in `manga`.
- `reels`: direct video assets/URLs with supplied manga/chapter references.

Register supplied local files in Flutter's `pubspec.yaml` assets section. No asset
paths are registered speculatively. `MediaRef(asset: true)` is an app bundle asset;
`asset: false` is a remote URL. TikTok/YouTube links open externally on explicit tap;
direct video references use the video player. Remote media should use HTTPS.

IDs must be stable; chapter IDs must be globally unique. Every `ChapterPage` must
include its actual positive finite width/height aspect ratio. This lets Reader
reserve exact layout before image decoding and restore page-relative positions.
An invalid aspect ratio is rejected by Reader rather than dividing by zero. Never
mark a chapter `purchased` without externally supplied access information.

Ranking is a display contract: include the source, metric and reporting period in
the supplied ranking text. Views are rendered independently, not converted into rank.

## Local state and boundaries

`LocalState` persists schema version 1 under secure-storage key `dolls.prototype.v1`.
Writes are serialized. Saved manga and favourites are independent collections.
Checkpoints contain manga/chapter/page identity, fallback page index, relative
offset, progress and timestamp. Changes save after scroll idle, route exit and app
background. A malformed stored payload is reported and is not silently overwritten.

Preferences are local only, not push subscriptions. Account actions remain disabled
while no account exists. Dark is the only enabled theme. Version/build come from
the platform package information. Rank bundles Noto Sans; other screens retain
the existing font fallback stack.

Image cache clearing touches Flutter's in-memory decoded image cache only. It does not
promise to clear an OS/browser/player disk cache.

Offline is limited to supplied bundle assets. Adding a chapter verifies that every
image can be decoded. Removing it removes the offline-list reference, not the
immutable app bundle file; confirmation correctly reports **0 bytes freed**. A real
download service and writable downloaded-file store are not implemented. No fake
network progress is shown in the primary app.

With the bundled demo catalogue, comment drafts and reactions are session-only;
with the live catalogue comments are served by the API
([community APIs](community-api.md)). Manga, chapter and reel comment
targets are namespaced. The composer labels local submission explicitly and keeps
draft text after a simulated failure. There is no public posting success claim.

## Media and navigation

Video/audio players share media focus. Navigation, tab change and background pause
players. Reader audio is opt-in. Reels mount only the active video controller and
retain per-reel position, user-pause and mute state separately from the controller.
Comment sheets resume a reel only if it was previously playing and reduced motion
is not enabled. Returning from a Detail route leaves video paused until requested.
Reduced motion disables Reel autoplay and Reader toolbar transitions.

Reader has vertical scroll, pinch/double-tap zoom, page pan when zoomed, and
horizontal chapter swipe only at 1x away from system edge-back regions. Chapter
boundaries are disabled; locked routes cannot reveal page content.

## Developer state gallery

Run a debug build with:

```sh
flutter run --dart-define=DOLLS_INITIAL_ROUTE=/debug/states
```

The route is absent from release navigation. It includes queued/downloading/
paused/failed/completed controls, cancel/retry simulations, distinct storage/Wi-Fi/
corrupt-file explanations, locked access and comment failure/draft previews.
Simulation progress is static and explicitly labelled; it never creates downloads.

## Verification

```sh
flutter analyze --no-pub
flutter test --no-pub
flutter build apk --debug --no-pub
```

`mobile_app_test.dart` covers persistence independence, corruption handling,
checkpoint storage, access gating, draft preservation, branch restoration, media
focus and 200% Detail text layout. `mobile_golden_test.dart` covers five screen/state
views at 360, 390, 430, 768 and 1024 widths (tablet portrait and landscape).
Goldens are rendered UI test outputs, not generated content artwork.

Actual video/audio playback, physical-device multi-touch, platform accessibility
focus and Android/iOS profile performance require supplied media and suitable
devices. Golden coverage of empty views is not proof of content 1:1 fidelity.
Production API schemas/endpoints, purchases, push, sync and real downloads remain
deliberately outside this prototype.
