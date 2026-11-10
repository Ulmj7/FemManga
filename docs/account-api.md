# Profile, avatar, age and bookmark APIs

## Temporary mock mode

Profile and bookmark data use a local mock repository by default, as requested
while GET /api/user/me and GET /api/user/bookmarks examples are unavailable.
DOLLS_MOCK_ACCOUNT_DATA=true controls both their reads and mutations.
The profile panel labels sample data explicitly. No profile, avatar, age or
bookmark API mutation is sent in this mode. Mobile authentication, catalog,
ranking and Reader/likes keep their existing live connections.

Mock changes persist by authenticated account under separate device keys.
Mock bookmarks never become pending live sync requests. Sample points do not
replace the live Rank tab, and mock age confirmation cannot unlock content
restricted by the real Reader server.

To select the implemented live account adapter explicitly:

    flutter run --flavor staging \
      --dart-define=APP_ENV=staging \
      --dart-define=API_BASE_URL=https://api-dev.dollsmanga.mn/api \
      --dart-define=DOLLS_MOCK_ACCOUNT_DATA=false

The supplied descriptions and staging OpenAPI currently omit detailed GET
profile/bookmark schemas. Parsers and contract tests use provisional fixtures:
profile identity and listed fields are direct object properties; previews
are lists (or an items list), and bookmarks contain seriesId/series or are
direct series objects. Validate these fixtures against a real example before
releasing the live account flag. Missing statistics stay unknown rather than
being inferred from the basic auth user.

## Endpoints and screens

All paths below are relative to API_BASE_URL, which already includes /api.

| Endpoint | Behavior |
| --- | --- |
| GET user/me | Detailed profile, points, rank, premium and previews |
| PATCH user/me | Name only, trimmed and validated to 2–50 characters |
| POST user/me/avatar/presign | fileName and detected image mimeType |
| PUT presigned storage URL | Binary image, exact MIME, no API bearer |
| PATCH user/me/avatar | avatarUrl from the presign response's url |
| POST user/me/confirm-age | No body, after explicit user consent |
| POST user/me/revoke-age | No body, clears confirmed timestamp |
| GET user/bookmarks | Direct bookmark array |
| POST user/bookmarks | seriesId, accepts 201 new or 200 existing |
| DELETE user/bookmarks/{seriesId} | Empty 204, no JSON decoding; a 404 counts as already removed |
| POST user/sync/bookmarks | Merge 1–100 valid series UUIDs per batch |

Own Profile and Settings display account details and bookmarks.
Profile Studio sends a changed name/avatar only on Save; Cancel discards the
draft. Failed requests keep the editor open. Nickname, bio, cover and cosmetic
choices retain their existing local behavior because these endpoints do not
accept them. Points and the local cosmetic COIN wallet remain separate.

Avatar upload uses a dedicated Dio instance without the bearer interceptor.
The signed URL is kept intact, redirects are disabled, and expired five-minute
tickets fail before upload. Final avatar PATCH occurs only after a successful
storage PUT and uses url, never uploadUrl. Failed upload leaves the confirmed
avatar unchanged. Signed URLs and tokens are not included in display errors.

Confirm-age opens a consent dialog. A null ageConfirmedAt response stays
unconfirmed and shows a retry message; a non-null revoke response cannot be
reported as a successful revocation. Live age changes invalidate catalog and
Reader caches so the server rechecks access. Premium fields are displayed from
the profile; no subscription purchase API is assumed.

## Persistence and account boundaries

Bookmark buttons in Detail, Reader and inline Reader share the account store.
Desired changes appear immediately and persist before their HTTP mutation.
Failures retain pending changes with an explicit retry in the bookmark panel.
Requests serialize, so a new remove cannot be lost behind an earlier add.
Late GET responses are overlaid with pending changes and cannot erase them.

After login, valid UUIDs in legacy saved/favourite lists are merged in batches
of at most 100. Only their first authenticated owner claims those global lists;
demo IDs are excluded and the original lists are preserved. A single regular
add uses POST; deletion uses the series UUID and expects 204.

Confirmed caches, pending intents and mock data are scoped per account.
Changing account clears the visible profile and bookmark context immediately.
The protected transport checks the request's captured owner before obtaining
a token and before replay, preventing an old action from acquiring a different
account's credentials. Token rotation shares the existing single refresh and
retries a protected request once.

## Verification

    flutter analyze --no-pub
    flutter test --no-pub test/features/profile/account_api_test.dart
    flutter test --no-pub test/features/profile/bookmarks_controller_test.dart
    flutter test --no-pub test/features/profile/account_flow_test.dart
    flutter test --no-pub
    flutter build apk --debug --flavor staging --no-pub
    flutter build web --release --no-pub --dart-define=APP_ENV=staging

Tests use fake API/storage adapters and in-memory device storage. They cover
upload bytes and missing bearer, ticket expiry, account changes, refresh/retry,
age consent/null responses, durable offline sync, 100-item batching, stale
responses, UI Save/Cancel/error handling and mock/live isolation.

No protected live account requests, uploads or mutations were performed.
Physical-device integration and exact profile/bookmark response examples
remain to be validated when live account data is enabled.

Validation on 2026-10-24: static analysis passed with no issues; all 671 app
tests passed, including 45 new account API, persistence and UI regressions.
The staging workflow explicitly keeps DOLLS_MOCK_ACCOUNT_DATA=true.
