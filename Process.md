# Process.md — Unifying the Doll's Manga frontend

> Handoff document. Updated after every step so another engineer / AI model can continue at any point.
> Last updated: 2026-10-03 — ownership-based integration of `Ulmj` and `enkhbayr` on `dev`. Historical source notes below describe the initial integration.

### Current feature ownership

Ownership follows the supplied `GitMergeDev.txt`, with profile animations assigned to Ulmj:

| Owner | Existing features retained |
|---|---|
| Ulmj | Login/register/password recovery, discover/search/filters, chat, schedule, ranking, profiles/edit profile/profile animations, settings |
| enkhbayr | Home/theater, manga detail, chapter reader, comments, library/history/downloads, YouTube/video |

The app composition root connects the existing modules. Shared reader canvas, page, options menu and palette live in `core/reader/` and `core/theme/`; their implementations are retained. Feature internals stay private, and cross-feature navigation uses routes/navigation contracts. Backend services and screens absent from the branches are outside this merge.

Required integration fixes: forward `nextRelease` into the shared catalog; connect Calendar tiles and existing Reels detail links; register Library/History/Downloads and Settings; let the shared navigation shell fit narrow screens and detail tabs fit enlarged text. Home and profile implementations are unchanged in this pass. The analyzer excludes the ignored `imgs/` reference fragments.

Verification (2026-10-03): full `flutter analyze --no-pub` reports no issues; all 168 tests pass, including module boundaries and navigation checks; `flutter build apk --debug --flavor staging --no-pub` succeeds. Existing tests now use enkhbayr's supplied demo chapter data and reader-cover geometry; only the five detail screenshot baselines were refreshed for the retained detail implementation. `graphify update .` completed.

## 1. Goal
Unify two frontend components into one modular Flutter app:
- **Homepage app** (base) — this repo, `enkhbayar/DollsmangaMobileApp`, branch `main` @ `f2c62ea`.
- **Auth + manga modules** — `../../dollsapp`, local branch `master` @ `3981d53`
  ("register, login, forgetpassword, mangalist"): login, register, password recovery,
  manga search + filter, mock manga data.

Rules from the product owner: do not rewrite from zero — copy the existing modules and connect them;
make the homepage module-based too; write this file; debug at the end.

## 2. Sources (important)
| Item | Value |
|---|---|
| GitHub repo | `github.com/dollsmanga0921-prog/DollsmangaMobileApp` |
| GitHub `main` | `f2c62ea` — homepage (theater, reels, library, settings, reader, detail) |
| GitHub `Ulmj`, `enkhbayr` | `531cc7f` — empty Flutter scaffold only |
| `dollsapp` local `master` | `3981d53` — **NOT pushed**, root commit (unrelated history), package `dollsapp` |
| `dollsapp` working tree | on `Ulmj` (reset to `origin/Ulmj`) — auth code exists only in git objects of `master` |

`dollsapp` is treated as read-only. Files were extracted with
`git -C dollsapp archive master <paths> | tar -x` (exact bytes).

## 3. Decisions
- Work started on `feature/unified-frontend` (off `main`); after final review it was renamed to local `Ulmj` and integration commit `ee59e7e` was pushed to `origin/Ulmj` without force.
- Mock data: app-wide, on by default; `--dart-define=DOLLS_MOCK_DATA=false` restores the empty catalog.
- Theme: `UI-TOKEN.md` is the source of truth; overlapping tokens keep homepage values,
  dollsapp-only tokens keep dollsapp values.
- Not copied from dollsapp: its own home page/hero/poster card + `hero_stage.png`
  (superseded by the theater homepage), `lib/app/dolls_app.dart`, `lib/main.dart`, platform folders.
- Header: profile icon → Login, search icon → manga catalog.
- Auth handlers stay injectable (`AuthModule(onLogin: ..., onVerifyResetCode: ..., onUpdatePassword: ...)`); no backend is connected yet.
- Password rules live once in `features/auth/domain/password_policy.dart`; Register and Reset Password render the same shared auth checklist, so displayed requirements and submitted-password validation cannot diverge.
- COIN is the app's only currency (XP and the chapter reward were removed): the live balance is `ProfileUserState.coins`, seeded from `UserProfile.coins`, spent by the profile studio, and saved under `coins` (an old `points` value is still read once). Real payments will replace the seed with the wallet.
- Profile privacy lives once in `features/profile/domain/profile_privacy.dart`: the COIN balance is owner-only (`ProfileView.coins` is null and the `UserProfile` record is redacted for every other viewer), and the status an owner chose wins over the connection in profiles and member lists (chat reads it through `profile_navigation.dart`).

## 4. Environment notes (this machine)
- Flutter 3.47.2 / Dart 3.13.2; `flutter doctor` reports no issues.
- `flutter pub get` resolves every package, then exits 1: "Building with plugins requires symlink support"
  (Windows Developer Mode is off; the repo has a `linux/` folder, so plugin symlinks are created).
- Workaround used in this work: run tools with `--no-pub` (`flutter analyze --no-pub`, `flutter test --no-pub`,
  `flutter build <target> --no-pub`), exactly as `docs/mobile-prototype.md` verifies.
- Permanent fix (machine owner): `start ms-settings:developers` → enable Developer Mode, then `flutter pub get`.
- **Update 2026-09-18:** Developer Mode is now on (`AllowDevelopmentWithoutDevLicense = 1`) and `flutter pub get`
  exits 0, so `--no-pub` is no longer required on this machine.

## 5. Architecture

```text
lib/
  main.dart                        Future<void> main() => bootstrap();
  app/                             composition layer — the only place features are wired together
    bootstrap.dart                 restore LocalState, load catalog, ProviderScope overrides, runApp
    app_config.dart                DOLLS_MOCK_DATA (chat samples, default false), WEB_BASE_URL, DOLLS_INITIAL_ROUTE (debug only)
    community_services.dart        reading history, chapter audio, comments and chat: built once, kept on the signed-in
                                   account, supplied as providers (see docs/community-api.md)
    dolls_app.dart                 DollsApp(modules, initialLocation) → MaterialApp.router
    app_modules.dart               composition root: tab modules + root modules + cross-feature links
                                   (nests MangaDetailModule.route() and the catalog under the tabs)
    router/app_router.dart         createRouter({modules, initialLocation}) builds GoRouter from modules
    shell/app_shell.dart           floating bottom bar; icons come from AppModules.tabs; writes activeTabLocation
    catalog/manga_catalog_bridge.dart   List<Manga> → CatalogRepository (homepage contracts)
  core/                            shared, feature-agnostic (imports nothing from app/ or features/)
    router/app_module.dart         AppModule { routes }, TabModule { label, icon, selectedIcon?, path, screen, pages }
    router/active_tab.dart         activeTabLocation: root path of the visible tab (e.g. /reels)
    theme/app_colors.dart          merged color tokens
    theme/app_theme.dart           ThemeData + systemUiOverlayStyle
    app_theme.dart                 barrel → theme/*
    widgets/common_widgets.dart    homepage shared widgets (EmptyState, Cover, MediaImage, PageBody, appSheet…)
    widgets/app_primary_button.dart, app_text_field.dart, app_wordmark.dart   (from dollsapp)
    widgets.dart                   barrel → widgets/*
    media/media_player.dart        MediaFocus, MediaNavigationObserver, MediaPreview, ChapterAudio
    comments/comment_sheet.dart    local comment sheet used by Detail, Reader, Reels, Debug
    reader/                       existing reader canvas, page and options shared by Detail and Reader
    theme/manga_detail_theme.dart  existing shared detail/reader palette loader
    catalog.dart, local_state.dart homepage contracts and device state
    home_feed_data.dart            HomeFeedData / MangaPreview / ReaderNote (part of the catalog contract)
  features/<feature>/              auth, calendar, chat, debug, home, manga, manga_detail, profile, rank, reader, reels, settings
    <feature>_routes.dart          path constants / location builders (no widget imports)
    <feature>_navigation.dart      optional public navigation helpers (e.g. reader: openReader)
    <feature>_module.dart          the feature's GoRoutes
    screens, domain/, data/, application/, presentation/, widgets/ (feature-private)
  features/rank/                   local user points leaderboard at /ranking (see docs/rank-design.md)
  features/profile/                the profile is a *frame* (section 10a)
    domain/profile_frame.dart      ProfileFrame: ordered ProfileFrameSection(type, settings); JSON; ProfileFrame.standard
    domain/profile_repository.dart backend seam: findProfile(userId) (stats, shelf, frame…) + cosmetics() shop
    application/profile_view.dart  ProfileView.resolve: account + profile record + saved state → what the profile shows
    presentation/profile_page.dart frame host: resolves ProfileView, wires ProfileFrameActions, renders ProfileFrameView
    presentation/frame/            ProfileFrameView + section registry (profileSections / profileSectionsProvider)
                                   and one file per section: header_section.dart, message_section.dart
    presentation/frame_decorations/ the equipped `profileFrame` cosmetic: registry of artwork above/below the sections
```

Rule: features depend on `core/` and, when they navigate to another feature, only on that feature's `*_routes.dart`
constants or `*_navigation.dart` helpers. Features never import `app/`, and only `app/` composes features (other
features' screens reach a tab through `AppModules.pagesInside`). `core/` imports neither `app/` nor `features/`.
Every folder in `lib/features/` has a `<name>_module.dart`; a `<name>_routes.dart` is added once another feature links to it.
All four rules are checked by `test/architecture/module_boundaries_test.dart`, so a violation fails `flutter test`.

## 6. Route table
| Path | Owner | Navigator | Notes |
|---|---|---|---|
| `/home` | `homeModule` (tab 0) | Home branch | theater home: `CatalogHome` → `HomeScreen` |
| `/home/manga/:id?hero=` | `MangaDetailModule` | Home branch | detail (same helper nested in every tab) |
| `/home/catalog` | `MangaModule.homeRoutes` | Home branch | **new** — search + status/genre filters |
| `/calendar`, `/calendar/manga/:id` | `calendarModule` (tab 1) | Calendar branch | schedule/list tiles open detail |
| `/reels`, `/reels/manga/:id` | `reelsModule` (tab 2) | Reels branch | |
| `/ranking` | `rankModule` (tab 3) | Rank branch | local sample leaderboard; existing bundled avatars |
| `/chat`, `/chat/user/:id`, `/chat/manga/:id` | `chatModule` (tab 4) | Chat branch | thread/community subroutes belong to Chat |
| `/settings` | `SettingsModule` | root | existing module registered without adding a tab |
| `/reader/:manga/:chapter?start=&offline=` | `ReaderModule` | root | no bottom nav |
| `/login`, `/register`, `/forgot-password` | `AuthModule` | root | **new** — no bottom nav |
| `/verify-reset-code?email=...` | `AuthModule` | root | **new** — 4-digit PIN, 2-minute lifetime, 1-minute resend cooldown |
| `/reset-password?email=...` | `AuthModule` | root | **new** — new password + confirmation + shared live requirements |
| `/debug/states` | `DebugModule` | root | debug builds only |

Header wiring (in `AppModules`): search → `MangaRoutes.catalog`; profile → the current user's profile under Home. The five-tab shell contains Home, Calendar, Reels, Rank and Chat. Settings remains a root route. Rank fully replaces the old collection screens; it has no history, download or manga-list routes.

## 7. Copied code and every change made to it
Source `dollsapp@master` (`3981d53`), extracted with `git archive`, line endings normalized to LF.

| File(s) | Change | Why |
|---|---|---|
| `core/theme/app_colors.dart` | merged with homepage tokens; shared tokens use UI-TOKEN values (`background #020617`, `gold #C5A059`, `muted #64748B`); dollsapp-only tokens keep their values | one palette |
| `core/theme/app_theme.dart` | homepage `ThemeData` + dollsapp `textSelectionTheme` + `systemUiOverlayStyle` | one theme |
| `core/widgets/app_*.dart`, remaining auth files, manga domain/data/application, filter panel, labels, cover, badge | unchanged | |
| `features/auth/auth_module.dart` | `Map<String, WidgetBuilder> routes` → `List<RouteBase> routes`; extends `AppModule` | go_router host |
| `features/auth/auth_navigation.dart` | `Navigator.pop` / `pushReplacementNamed` → `context.canPop()` / `pop()` / `go(AuthRoutes.login)` | no named routes under go_router |
| `features/auth/login/login_page.dart` | fallback `Navigator.pushNamed` → `context.push` | same |
| `features/auth/forgot_password/forgot_password_page.dart` | successful request → verification-code route; missing handler uses the frontend-only demo flow | complete the recovery UI without claiming backend delivery |
| `features/auth/verify_code/*` | timed 4-digit PIN UI, resend cooldown and injectable verifier; registered in `AuthModule` | complete the pending recovery-code work |
| `features/auth/reset_password/*` | new-password form with injectable update handler; verification success opens this route, success returns to Login | complete the recovery journey |
| `features/auth/domain/password_policy.dart`, `features/auth/widgets/password_requirements_panel.dart` | one Unicode-aware rule set and a subtle Mongolian live checklist shared by Register and Reset Password | keep policy, validation and UI consistent and modular |
| `features/profile/domain/profile_privacy.dart`, `features/profile/profile_navigation.dart` | what other viewers may see of a profile: the COIN balance is owner-only, the owner's chosen status wins in profiles and member lists | profile UI and chat lists cannot disagree about privacy; add any new owner-only data here first |
| `features/auth/widgets/auth_scaffold.dart` | visible back control; falls back to `/home` when the route has no history | auth screens can always return to the app |
| `features/manga/manga_routes.dart` | catalog `/manga` → `/home/catalog` (+ `catalogSegment`) | catalog lives in the Home tab |
| `features/manga/manga_module.dart` | route map → `homeRoutes(detailLocation:)`; dollsapp HomePage route removed | theater home replaces the dollsapp home |
| `presentation/catalog/catalog_page.dart` | `_goBack` via go_router; optional `onMangaSelected` | result → detail |
| `presentation/widgets/manga_list_card.dart` | optional `onTap` (Material + InkWell + Ink) | same |
| 5 tests → `test/features/` | package rename; `DollsApp(...)` → `pumpDollsApp(tester, modules: AppModules(...))`; catalog/profile opened via homepage tooltips `Хайх` / `Миний бүртгэл` | run against the unified app |

Not copied: `lib/app/dolls_app.dart`, `lib/main.dart`, `features/manga/presentation/home/*` (HomePage, HomeHero,
MangaPosterCard), `assets/images/hero_stage.png`, platform folders, dollsapp pubspec/analysis_options (only `assets:` merged).
Recover any of them with `git -C ../../dollsapp show master:<path>`.

## 8. Homepage changes
| File | Change |
|---|---|
| `lib/main.dart` | only `bootstrap()`; `MainApp` replaced by `DollsApp` |
| `lib/core/app_router.dart` | removed → `app/router/app_router.dart`, `app/shell/app_shell.dart`, `features/home/presentation/home_page.dart` (`CatalogHome`, now takes search/profile locations), `features/debug/debug_states_screen.dart`, per-feature modules |
| `lib/core/app_theme.dart`, `lib/core/widgets.dart` | became barrels (content → `core/theme/*`, `core/widgets/common_widgets.dart`) |
| `library_screen`, `history_screen`, `reels_screen`, `manga_detail_screen`, `reader_screen` | hardcoded route strings → route constants (identical URLs) |
| `home/domain/home_feed_data.dart`, `home/presentation/sections/home_poster_section.dart` | `MangaStatus.incomplete` + chip label `ДУУСААГҮЙ` |
| `pubspec.yaml` | `assets: - assets/images/` |
| `test/mobile_app_test.dart`, `test/mobile_golden_test.dart` | import paths only |
| `docs/mobile-prototype.md`, `docs/theater-home.md` | empty-catalog / asset / `lib/main.dart` statements updated |

`HomeScreen`, theater, reels, library, settings, reader and detail UIs are otherwise untouched.

## 9. Data flow and switches
`bootstrap()` → `AppModules(manga: MangaModule(repository: Mock | Empty))` → `loadCatalog(repository)` →
`catalogFromManga()` → `catalogProvider.overrideWithValue(...)`. The catalog screen reads the same repository via `MangaModule`.

Mock rules: new releases = `isNew`; latest chapters = first 4 (`Бүлэг <chapterCount>`); recommendations = 6 highest rated;
completed = status completed; theater = first 8; chapters = locked stubs `<id>-ch-<n>`; no reader notes.
Empty result → homepage neutral preview; exception → feed error state + `FlutterError.reportError`.

- `--dart-define=DOLLS_MOCK_DATA=false` → empty catalog. `--dart-define=DOLLS_INITIAL_ROUTE=/debug/states` (debug builds).
- Backend later: implement `MangaRepository` (Dio) and pass it in `bootstrap.dart`; pass real handlers to
  `AuthModule(onLogin:, onGoogleLogin:, onRegister:, onRequestPasswordReset:, onVerifyResetCode:, onUpdatePassword:)` in `AppModules`.
- Other backend seams, each overridden in `bootstrap.dart`'s `ProviderScope` (defaults serve the bundled mock data):
  `chatRepositoryProvider` (`ChatRepository`), `profileRepositoryProvider` (`ProfileRepository`: profiles, per-user
  frames, cosmetic shop), `rankingsProvider` (Home "most read" lists), `entitlementsProvider` (subscription).

## 10. How to add a feature module
1. `lib/features/<name>/<name>_routes.dart` — path constants.
2. `lib/features/<name>/<name>_module.dart` — `extends AppModule` (root routes) or `extends TabModule`
   (bottom tab: `const XModule({super.childRoutes})`, `destination`, and a `root` `GoRoute` whose
   `routes` include `childRoutes`; the branch and its media observer come from `TabModule`).
3. Register it in `lib/app/app_modules.dart` (`rootModules` or `tabs`); pass nested routes of other features
   (e.g. `MangaDetailModule.route()`) as `childRoutes` there. No router edits needed.
4. Navigate with the constants, e.g. `context.push(XRoutes.something)`. Other features may import only
   `x_routes.dart` / `x_navigation.dart`; anything shared by several features belongs in `core/`.
5. Test with `pumpDollsApp(tester, initialLocation: XRoutes.something)` from `test/helpers/pump_dolls_app.dart`;
   `test/architecture/module_boundaries_test.dart` fails if the module breaks the rules in section 5.

## 10b. Reordering what's on screen
Each screen lists its parts in one place, one widget per line. Reorder the lines to reorder the screen;
Ctrl+click a widget name to open the file that draws it.

| What | Where |
|---|---|
| Bottom tabs (icon + screens move together) | `AppModules.tabs` in `lib/app/app_modules.dart` |
| Home sections | `_HomeScreenState._sections` in `lib/features/home/home_screen.dart` (widgets in `home/presentation/sections/`) |
| Home header icons (search, profile) | `HomeHeader` in `home/presentation/sections/home_header.dart` |
| Series page tabs | `DetailTab` enum in `manga_detail/tabs/detail_tab.dart` (each tab in `manga_detail/tabs/`) |
| Reader bottom bar buttons | `_bottomControls` list in `reader/reader_screen.dart` (buttons in `reader/widgets/reader_controls.dart`) |
| Calendar section pills | `CalendarSectionBar._items` in `calendar/widgets/calendar_filter_bars.dart` |
| Profile sections | `ProfileFrame` (section 10a) |

`test/app/tab_order_test.dart` checks that swapping two tabs swaps both their icons and their screens.

## 10a. The profile frame
A profile is one frame: an ordered list of sections, each a self-contained feature. Every user can have their own
frame — resolved as saved by the user (`ProfileController.setFrame`, persisted) → sent by the backend
(`UserProfile.frame` from `ProfileRepository`) → `ProfileFrame.standard` (header, message: today's page).
JSON: `{"sections": [{"type": "header"}, {"type": "shelf", "settings": {"limit": 6}}]}`. Unknown types are skipped,
so a newer backend never breaks an older app.

Add a section:
1. Write `Widget? xSection(BuildContext context, ProfileSectionContext profile)` in `presentation/frame/x_section.dart`.
   It returns a sliver, or null to hide itself. It reads `profile.view` (resolved data, `view.profile` for stats/shelf),
   `profile.actions` (what the host page allows) and `profile.section.settings` (its own options).
2. Profile-owned: add it to `profileSections`. From another feature: override `profileSectionsProvider` in `app/`
   with `{...profileSections, 'x': xSection}` (features still never import each other).
3. Put its type in a user's frame (backend JSON or `setFrame`).

Add a frame decoration (the look of the equipped `ProfileCosmeticType.profileFrame`, not the layout above):
1. Cut a transparent top band and bottom scene (and, for posts, a cap and a base) into
   `assets/images/profile_frames/<name>/` and list the folder under `assets:` in `pubspec.yaml`.
   `tool/build_shrine_frame.py` shows how the Shinto Shrine set is cut from one photo (blue-channel key for the sky,
   one shared scale so the pieces sit together).
2. Register it in `frameDecorations` (`presentation/frame_decorations/frame_decorations.dart`): asset, aspect and the
   share of the profile's width each piece spans, plus `FramePosts` (width, gradient colours sampled from the art, cap,
   base). `ProfileFrameView` puts the top band above the first section (post to post, never over the cover) and the
   bottom scene under the last, clear of
   the shell's floating tab bar (`shellBarClearance`); the posts are fixed to both screen edges and, being narrower
   than the content's 16dp margin, never cover content.
3. List it in `ProfileCosmeticCatalog` as a `profileFrame` item; `test/features/profile/frame_decorations_test.dart`
   fails if the shop and the registry disagree. `--dart-define=FRAME_CAPTURE=name` makes its page test write
   screenshots to `build/shrine-preview/name/`.

## 11. Known issues and follow-ups
- The original auth source still exists only on the local `dollsapp` branch `master` (`3981d53`); it was never pushed independently. Its integrated, modularized copy is included in this app's `Ulmj` publication.
- Auth handlers are not connected: login, Google login and register show the dollsapp "service not connected" messages until handlers are passed to `AuthModule` in `lib/app/app_modules.dart`. Password recovery has a frontend-only demo fallback: submitting a valid email opens code verification, any complete unexpired code is accepted, resend only restarts the countdown, and a valid matching new password returns to Login. There is no session state; Settings still shows "not signed in".
- The production reset API will need to preserve a server-issued verification token between code verification and `onUpdatePassword`; the current frontend contract passes email + new password only.
- Mock cover PNGs are about 2.7 MB each (about 10.8 MB total) and are decoded at full size in the theater and home rows. Convert to WebP or add `cacheWidth` before a release.
- Mock data is on by default, also in release builds, until a real `MangaRepository` exists. Use `--dart-define=DOLLS_MOCK_DATA=false` for content-free builds. Mock chapters are locked stubs, so Reader shows the locked state for mock manga.
- Auth and catalog colors moved to the UI-TOKEN palette (background, gold, muted); auth text fields now use the theme surface fill.
- Golden tests are pixel baselines and passed on this Windows machine before and after the change. Do not regenerate them unless a visual change is intended.
- The `dollsapp` working tree (branch `Ulmj`) has local unrelated edits (compileSdk 37, AGP 9.1.1, README, cupertino_icons) that were not applied here.
- ~~Windows Developer Mode is off on this machine: `flutter pub get` exits 1 at the plugin symlink step~~ — resolved 2026-09-18 (section 4).
- Web build warning: "Expected to find fonts for (MaterialIcons, packages/cupertino_icons/CupertinoIcons)". No code in `lib/` references `CupertinoIcons`; the reference comes from a dependency or the framework, and the original homepage pubspec also lacks `cupertino_icons` (the dollsapp `Ulmj` working tree added `cupertino_icons: ^1.0.9` locally). Fix: `flutter pub add cupertino_icons` once Developer Mode is enabled.

## 12. Next steps for another AI model
1. Read sections 2, 3, 5 and 6. From this repo root run `flutter analyze --no-pub` and `flutter test --no-pub`; expect "No issues found" and "All tests passed" (118 tests, including the architecture guard).
2. Launch with `flutter run -d chrome --no-pub` (or a device). Home search icon opens the catalog; the profile icon opens Login.
3. Connect real services: implement `MangaRepository` with Dio against the Express API and pass it in `lib/app/bootstrap.dart`; pass auth handlers (including `onVerifyResetCode` and `onUpdatePassword`) in `lib/app/app_modules.dart`; preserve the backend reset token between those handlers; keep the login session in `flutter_secure_storage`.
4. Add new screens as modules (section 10).
5. Future reviewed changes should continue on a feature branch and be merged into the desired release branch through the repository's normal review workflow.

## Progress log
- [x] Step 0 — branch `feature/unified-frontend` created from `main`; baseline on untouched code: `flutter analyze --no-pub` → No issues; `flutter test --no-pub` → 72/72 passed (goldens included)
- [x] Step 1 — copied from `dollsapp@master`: `lib/core/theme`, `lib/core/widgets/app_*`, `lib/features/auth`, `lib/features/manga` (without `presentation/home`), 4 cover PNGs + README; `pubspec.yaml` gained `assets: - assets/images/`; 5 tests → `test/features/`
- [x] Step 2 — merged `AppColors`/`AppTheme` in `lib/core/theme/` (`core/app_theme.dart` is now a barrel); homepage widgets moved to `core/widgets/common_widgets.dart` (`core/widgets.dart` is now a barrel)
- [x] Step 3 — `lib/app/` (bootstrap, config, DollsApp, AppModules, router, shell), contracts in `lib/core/router/app_module.dart`, `<feature>_module.dart` + `<feature>_routes.dart` per feature; `core/app_router.dart` removed; hardcoded paths → route constants; `flutter analyze --no-pub lib` → No issues
- [x] Step 4 — `AuthModule` exposes GoRoutes `/login` `/register` `/forgot-password`; `Navigator` named-route calls → go_router; header profile → `/login`
- [x] Step 5 — catalog at `/home/catalog`, result tap → `/home/manga/:id`; `app/catalog/manga_catalog_bridge.dart` feeds theater, home rows, detail, library; home `MangaStatus.incomplete` added; `DOLLS_MOCK_DATA` flag
- [x] Step 6 — `test/helpers/pump_dolls_app.dart`; 5 ported dollsapp tests pass against the unified app; new `test/app/manga_catalog_bridge_test.dart` (5) + `test/app/app_navigation_test.dart` (3) pass; full `flutter analyze --no-pub` → No issues
- [x] Step 7 — final debug + docs. Done: full `flutter analyze --no-pub` → No issues; `flutter build web --no-pub` → built (215 s; CupertinoIcons font warning, section 11); headless Chrome smoke test of the release web build on hash routes /home, /home/catalog, /login, /register → all rendered (theater with mock covers, catalog with 12 manga and filters, auth forms), no console errors; docs updated. Final full `flutter analyze --no-pub` → No issues; final full `flutter test --no-pub` → 102/102 passed (72 original tests incl. goldens + 30 new/ported). `flutter build apk --debug --no-pub` → built `build/app/outputs/flutter-apk/app-debug.apk` (first Gradle run 573 s).
- [x] Step 8 — completed pending auth follow-up: wired `/verify-reset-code?email=...` into `AuthModule`, added injectable verification/resend behavior, connected Forgot Password to the code flow (with frontend-only fallback), added semantic success/warning/danger tokens from `UI-TOKEN.md`, made auth back navigation visible and history-safe, and taught the test helper to avoid settling periodic timers. Final `flutter analyze --no-pub` → No issues; focused auth/navigation tests → 15/15 passed; full `flutter test --no-pub` → 110/110 passed (goldens included).
- [x] Step 9 — completed the full Mongolian password-recovery UX and registration guidance: verification now opens modular `/reset-password`; `AuthModule` exposes `onUpdatePassword`; Register and Reset Password share `PasswordPolicy` and a live five-item checklist directly below the password field (8+ characters, uppercase, lowercase, number, special character); the Login back control returns through history or falls back to `/home`; removed the verification snackbar that obscured the reset submit button. Focused auth/navigation tests → 22/22 passed; formatting check → 98 files unchanged; final `flutter analyze --no-pub` → No issues; final full `flutter test --no-pub` → 113/113 passed (goldens included); final `flutter build web --no-pub` → built successfully (160.3 s, same CupertinoIcons warning documented in section 11).
- [x] Step 10 — owner approved publication: refreshed `origin/Ulmj`, confirmed it was an ancestor (fast-forward safe), renamed the local work branch to `Ulmj`, reviewed and committed all 94 intended files as `ee59e7e` (`Unify modular frontend and complete auth flows`), and pushed successfully to `origin/Ulmj` with upstream tracking. No force-push was used.
- [x] Step 11 (2026-09-18, committed on `Ulmj`, not pushed) — module-boundary cleanup, no UI change. Baseline: `flutter analyze` → No issues, `flutter test --no-pub` → 113/113. Added `test/architecture/module_boundaries_test.dart` (section 5 rules); it first reported 24 cross-feature imports, 1 core→feature import and 4 folders without a module. Fixes: `features/media` → `core/media`, `features/comments` → `core/comments`, `features/home/domain/home_feed_data.dart` → `core/home_feed_data.dart`; `history/` and `downloads/` moved into `features/library/` (their routes were already Library's); `DownloadStateGallery` → `features/debug/` (its only user); `MangaLibraryTile` → `features/library/widgets/`; `openReader` → `features/reader/reader_navigation.dart`; tab modules take `childRoutes` from `AppModules` instead of importing `MangaDetailModule`; Reels autoplay now checks `activeTabLocation == ReelsRoutes.reels` (`core/router/active_tab.dart`, written by `AppShell`) instead of the hard-coded tab index `1`. Results: `dart format` → 0 changed; `flutter analyze --no-pub` → No issues; `flutter test --no-pub` → 118/118 (all goldens unchanged, + 4 architecture tests, + 1 active-tab test); `flutter build web --no-pub` → built (154.5 s, same CupertinoIcons warning); headless Chromium smoke test of the release build at 390×844 on 13 routes (/home, /home/catalog, /home/manga/:id, /reels, /library, /library/manga/:id, /library/history, /library/downloads, /settings, /settings/manga/:id, /login, /register, /forgot-password) → all rendered, 0 console errors.
