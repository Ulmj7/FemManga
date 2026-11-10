# Catalog, genres, ranking and Reader APIs

The app uses the live API by default. API_BASE_URL includes /api and defaults
to https://api-dev.dollsmanga.mn/api.

    flutter run --flavor staging \
      --dart-define=APP_ENV=staging \
      --dart-define=API_BASE_URL=https://api-dev.dollsmanga.mn/api \
      --dart-define=DOLLS_MOCK_CATALOG=false

DOLLS_MOCK_CATALOG=true explicitly selects the bundled manga demo.
DOLLS_MOCK_DATA=true selects the separate chat samples instead of the chat API.
Neither bypasses mobile authentication. Live catalog failures never switch to
demo content.

## Requests

| Endpoint | Purpose | Authentication |
| --- | --- | --- |
| GET curation/home | Home sections and theater order | Optional bearer |
| GET series | q, genre, status search | Optional bearer |
| GET series/{id} | Detail and deep links | Optional bearer |
| GET episodes/latest | Latest chapter rows and UUIDs | Public |
| GET series-statuses | Status IDs, labels and ordering | Public |
| GET genres?sort=count or name | Preferred genre choices with slug/count | Public |
| GET genres/{slug}/series | Genre pages with sort, page and limit | Public |
| GET series/genres | Legacy genre accessor without invented slugs | Public |
| GET ranking?limit=50 | Reader points ranking, limit 1–100 | Public |
| GET schedule?days=7 | Release schedule by day, days 7–30 | Public |
| GET series/trending | Home weekly Top 10, fixed to the last 7 days | Public |
| GET episodes/series/{seriesId}?page=1&limit=50 | Chapter metadata pages | Optional bearer |
| GET episodes/series/{seriesId}/reader/{episodeNo} | Reader by numeric chapter address | Optional bearer |
| GET episodes/{id} | Reader by episode UUID | Optional bearer |
| PUT episodes/{id}/like | Set the desired liked boolean | Required bearer |

Catalog objects and arrays are unwrapped. Genre pages are the direct object
with genre, items, total, page, limit and totalPages. Ranking deliberately uses
its different success/data envelope. The schedule and trending are direct
objects.

## Home and catalog

Home maps sections.HERO, LATEST_CHAPTER, RECOMMENDED and COMPLETED, plus
NEW_RELEASE when supplied. Curation position determines order; inactive rows
and rows outside their startsAt/endsAt window are excluded at fetch time.
Unusable curation rows are skipped and duplicate series within a section appear
once. The curation projection overlays the fresh catalog record, preserving
omitted fields such as chatEnabled, translator and hero image settings. A failed
refresh retains the last successful catalog and sections together; no partial
result enters the cache. Latest chapters prioritize curated series, then append
the other published rows returned by episodes/latest. Each chapter keeps its own UUID.
Explicit deleted rows are excluded; a supplied seriesId must match the embedded
series identity, and an omitted one uses that embedded ID. The latest “More”
grid keeps episode keys and chapter labels, opens the selected UUID in Reader,
and returns to the same section. Home shows the first 10 cards; the grid shows
the complete loaded group, including multiple chapters of one series.

Search is debounced for 300 ms and ignores stale responses. Genre choices now
come from GET genres, retaining backend slugs, counts and server ordering.
Their menu offers count/name sorting. Genre browse uses paginated
genres/{slug}/series with popular/latest sorting, page 1 and limit 24. The
load-more button appends pages, deduplicates IDs and preserves visible rows if
a later page fails. Changing genre/query/sort invalidates pending old pages.

Search fully parses all returned rows before updating the shared catalog cache;
a malformed nested status or genre cannot leave a partially updated snapshot.
The catalog route follows the session/access scope: a session or account-access
change discards the previous page's query, filters and results and loads the new
context. Ordinary cache notifications and detail loads preserve the current
query and scroll state.

Combined text or status filters use GET series with q, genre and status;
they do not filter one incomplete genre page locally. Series status names,
colors and IDs are retained, including backend values outside old UI enums.
The legacy series/genres accessor is available for compatibility; the
application selector uses the preferred genres endpoint.

Thumbnail, banner, CHARACTER artwork, image variants and valid palette colors
map to the existing presentation. The live repository does not manufacture
chapter pages, recommendations, ratings or reading progress from demo fixtures.

On api-dev, `q` is a case-insensitive substring match that the server does not
trim (the app does), and `%` or `_` act as wildcards. `genre` takes the slug
and `status` the status ID; a name, an ID of the other kind or an unknown value
gives an empty array, never an error. A list row embeds only its latest episode
and has no `_count`, so list cards get no chapter total, and the API has no
rating, so a card prints a number only when it is real. `heroArtwork` appears
on the detail endpoint only, although the Swagger list example shows it.

Rechecked on 2026-10-26: the guest list has three published, non-adult, free
series, totaling 4,605 bytes. `page=2&limit=1` is ignored and returns the same
array; general search has no pagination. `q=TEST2` finds `test2`, a padded
query does not, and both `%` and `_` match all rows. A genre UUID or an
upper-case slug returns an empty 200. Combined text, genre-slug and status-ID
filters work with the actual repository. An invalid bearer returns 401, and
localhost browser origins receive 403 CORS_DENIED. The anonymous response has
an ETag without Cache-Control; its conditional response is an empty 304. The
app sends no validators. Non-null live list heroArtwork and authenticated
content differences remain unverified; the supplied slim/rich schema is
covered by fake responses.

series-statuses on api-dev returns six rows already ordered by `sortOrder`, with
slug IDs such as `status-ongoing` (the Swagger example shows a UUID) and the
same grey colour on every row. Only `status-completed` and the default are
named by the old enum, so list cards show the backend status name and let the
enum pick the badge colour.

genres on api-dev returns `{id, name, slug, count}` rows with integer counts.
An unknown or empty `sort` falls back to the default order instead of failing,
and each `count` matched both `series?genre=<slug>` and the `total` of
`genres/<slug>/series`. Genres and statuses are cached for the session and the
catalog list loads them together with the search, so a failing genres request
blanks the list until retried.

genres/{slug}/series on api-dev sanitises its query instead of rejecting it: a
`page` below 1 or not a number becomes 1, a `limit` below 1 becomes 24, a
`limit` above 48 is clamped to 48, and an unknown `sort` falls back to
`popular`. The app always asks for 24, so its check that the echoed `limit`
equals the request holds; asking for more than 48 would fail that check. A page
past the end is a 200 with empty `items`. An unknown, upper-case or malformed
slug gives the Mongolian 404 `Төрөл олдсонгүй` without a `code`. `popular` and
`latest` returned the same order for the three test series, so the sort cannot
be verified there.

series/genres on api-dev returns `{id, name, count}` rows without a slug, and the
route is not shadowed by series/{id}. Unlike genres it also lists genres with no
series (a `test` genre with `count: 0`), so the preferred endpoint hides empty
genres. Nothing in the app calls the legacy accessor; it, `LegacyGenre` and
their test can be deleted if compatibility is not needed.

ranking on api-dev returned an empty `{"success":true,"data":[]}` in earlier
checks and has one reader since 2026-10-26 (`avatar: null`, integer `points`).
Every `limit`, including 0, 101, -1 and `abc`, answers 200, so the server does
not validate it and the app enforces 1–100 itself. The app parses rows strictly: an invalid row, a
duplicate id or a duplicate rank (a tie) fails the whole leaderboard. How the
backend ranks ties is unverified. See `api_watchouts/api_watchouts.md` for the
watch-outs of every API.

episodes/series/{id} on api-dev returns two different shapes. Without `page` and
`limit` it is the legacy array, oldest chapter first, with `isDeleted`, `series`
and audio fields but no `isLocked`, `isFreePreview`, `isPreview`, `accessReason`
or `hasLiked`. With either parameter it is the paginated object, newest first,
with those access flags and `hasLiked` but no `isDeleted`. The app always sends
`page=1&limit=50`, so it gets lock and like state. A missing `limit` falls back to
500 and anything above 500 is clamped to 500; the app requires the echoed `limit`
to equal 50. A bad `page` becomes 1, a page past the end is empty, and an empty
series returns `totalPages: 1`.

episodes/series/{id}/reader/{episodeNo} on api-dev parses the number leniently
(`15`, `15.0`, `015`, `+15`, `15.`, a padded `15`, and also `1e1` and `0x1`, as
JavaScript's `Number()` reads them, all open that chapter) and
answers any missing chapter, unknown series or malformed number with the same
English 404 `Episode not found`, never a 400. The app sends a canonical label and
checks that the response `seriesId` and `number` equal the request. The payload
is identical to episodes/{id} for the same chapter. Premium and age checks are
server-side: the app never reads `isAdult`, shows the server's 403 message as is,
and no 403 has been seen because every api-dev series is free. The app does not
read `mediaExpiresAt`, the expiry of private media URLs; api-dev has no private
media, so the field was never present and the gap is unverified.

## Reader and likes

Series detail is the direct `GET series/{id}` object. The repository fetches
chapter metadata separately through `episodes/series/{id}` in 50-row pages;
embedded episodes or `_count` never substitute for that response. It checks the
series/chapter identities and parses the complete detail before publishing any
cache update. Malformed nested metadata therefore leaves confirmed cache data
intact. A failed chapter dependency still fails the detail rather than pretending
that the series has no chapters.

Successful detail/chapter metadata is cached by ID for the session without a
TTL. Reopening the screen reuses it, and refreshing Home does not evict it;
session/account-access changes or an explicit detail retry reload it. A fresh
500-chapter detail costs 11 metadata requests (one series request and ten
chapter pages). The overview then requests its selected first/resume episode
for the inline preview, which can also download page images before full Reader
navigation. A preview error has an independent retry state.

On 2026-10-26, the focused `series detail and separate chapters parse live`
smoke test parsed all three staging series and their chapter metadata and
verified a missing ID's 404. The captured detail had `_count.episodes: 2` and
no embedded episodes; the separate response provided the two real chapter IDs.
Unknown/malformed/uppercase IDs return English `Series not found` without a
code, and an invalid bearer returns 401. Localhost is blocked by CORS. The
anonymous 200 has an ETag without Cache-Control and its conditional response
is an empty 304; the app sends no validators. See `api_watchouts/api_watchouts.md`
for the detailed findings. Valid premium/age-dependent results remain unverified.

Chapter metadata is requested in batches of 50 until hasNextPage is false.
This keeps the existing full chapter picker and adjacent-chapter navigation
accurate. The older direct-array response is also supported. Invalid or
non-progressing pagination fails instead of looping forever or claiming that
an incomplete chapter list is complete.

Chapter numbers retain numeric precision: zero and fractional values such as
1.5 are not truncated. App links can use /reader/{seriesId}/number/{episodeNo};
the number endpoint resolves the actual UUID, then navigation uses the
existing UUID Reader route and reuses the returned page cache.

Pages are sorted by pageNumber. Reader prefers readerImageUrl, then a suitable
readerVariants image, then the optimized/original URL. Positive width/height
ratios are preserved. readerRevision, readerContextComplete, hasLiked and
likeCount are retained. Only server-returned pages are rendered; access errors
are displayed, and remote pages are never marked as downloaded assets.

The Reader heart commits PUT with the desired liked boolean. It does not call
the POST toggle endpoint. Repeated identical in-flight choices share one
request; different choices serialize in order. The UI disables its button
while awaiting acknowledgement and uses the returned count/state rather than
incrementing a guessed count. A 401 retry resends the same idempotent PUT body.
Failed requests retain confirmed state, and a late Reader response cannot
overwrite a newer acknowledged like.

## Reader ranking

The Rank tab now uses GET ranking and the server's IDs, names, avatars,
points, levels and rank values. Public avatar URLs are supported. Results are
ordered by the supplied rank; missing podium positions are not renumbered.

The own-rank card prefers a real detailed account profile when available;
otherwise it is shown if the signed-in ID exists in the returned top list.
Temporary mock profile points do not replace live ranking. An absent entry
does not imply globally unranked status or zero points. Empty/error states do not use MockRankData. The old fixture remains
available to isolated presentation tests.

## Release schedule

Calendar → Schedule reads GET schedule?days=7 when the live catalogue is on. The
endpoint is public and ignores a bearer, so `ApiScheduleRepository` takes a
client without credentials. It always sends an explicit `days` (7–30, checked
before sending). The server answers 400 to an empty or malformed value (`days=`,
`07`, `+7`, `7.5`), to anything outside 7–30 and to any other query key, and an
empty `days=` does not fall back to 7.

The response is `{timezone, from, to, days: [{date, items: [{id, description,
series: {id, title, thumbnail, isAdult, isAvailable}}]}]}`. `from` is today in
Asia/Ulaanbaatar, and `from`, `to` and every `date` are calendar dates, so the
app keeps them as UTC-midnight values and never reads them through the device's
time zone. The chips read like `Ням 10-25`. The envelope is strict (exactly
`days` entries, consecutive from `from` to `to`); a row the screen cannot show
is dropped instead of failing the schedule. Items keep the server's order
(`sortOrder`, then id). The response carries neither, so the app must not
re-sort them.

`isAvailable: false` announces a series that is not published: the tile says
`Тун удахгүй` and does not open the detail. `true` is no promise of access; the
Reader API still checks premium and age. `isAdult` shows an `18+` badge. One
series can be scheduled more than once, so tiles are keyed by the row `id`.

The section loads each time it is opened and on pull-to-refresh, because the
response is `Cache-Control: no-store`. Nothing polls. The bundled demo
(`DOLLS_MOCK_CATALOG=true`) has no schedule repository and keeps grouping
`Manga.nextRelease` by weekday. api-dev had no schedule rows on 2026-10-25, so
the row shape, the order and `isAvailable: false` were only tested with fakes.
See `api_watchouts/api_watchouts.md` for the watch-outs.

## Home weekly Top

Home's "Долоо хоногийн шилдэг 5 манга" strip reads GET series/trending when the
live catalogue is on. The endpoint is public and takes no parameters: it is a
fixed preview of the ranking service (period `7d`, page 1, limit 10) and
ignores every query key (`period`, `limit`, `page` and unknown keys all
answer 200 with the same list), so `ApiTrendingRepository` sends none and uses
a client without credentials. GET series/ranking is the same service with
`period`, `page` and `limit`, but the app does not call it.

The response is a direct object `{period, windowStart, windowEnd, generatedAt,
items, total, page, limit, totalPages}`. Each item is a whole series record
plus `rank` and `periodViews`; Home reads only `id`, `title` and `thumbnail`,
keeps the server's order and numbers its cards by position. `period` must be
`7d`, because the strip is labelled weekly: another period, a body that is not
an object or an `items` that is not a list is an unreadable response. A row
without an id or a title is dropped, not the list. A week with no views is
`items: []`, `total: 0`, `totalPages: 0`, and the strip then hides.

Home resolves each id through the catalogue snapshot before it keeps the first
five, so a card shows the catalogue's own title and cover and opens the same
detail page. An id the snapshot does not hold, for example a series that
GET series does not list, is dropped and the next one takes its place.

The list loads when Home is first built, again on pull-to-refresh and on the
retry button, and otherwise stays as it is; nothing polls. The server caches
its answer for 60 s. A failed request hides the strip, keeps a list that was
already showing, and is never retried by itself (the endpoint shares the 500
per 15 minutes counter with the other public reads). The bundled demo
(`DOLLS_MOCK_CATALOG=true`) keeps its mock list, because those ids exist only
in the demo. The weekly intro overlay is decided on Home's first frame, before
the request can have finished, so after a cold start with live data it is
skipped and only the strip shows. `tool/catalog_api_smoke_test.dart` checks
live that every trending id is also in GET series. See
`api_watchouts/api_watchouts.md` for the watch-outs.

## Sessions, errors and verification

Optional content requests use the existing shared refresh operation when
signed in. Genres, ranking, latest, statuses, the schedule and trending use public clients; likes use
the required-bearer client. The application's existing route-level login
requirement remains in place.

api-dev rejects an invalid bearer on an optional endpoint with 401
`ACCESS_TOKEN_INVALID` instead of ignoring it, so the shared refresh-and-retry
applies there too. curation/home is a direct `{sections: {...}}` object and takes
no parameters; it ignores extra query keys. Its rows carry `isActive`, `startsAt`
and `endsAt`, which the app checks using the device clock on fetch. Every live
row still had both dates null on 2026-10-26, so scheduled windows are covered
only by fake responses. Its anonymous 200 carries an ETag without Cache-Control;
a matching If-None-Match returns an empty 304. The app sends no validators.
Browser requests from localhost get 403 CORS_DENIED; dev.dollsmanga.mn is allowed.

api-dev answers a missing, malformed or upper-case series ID with 404 `Series
not found`, and a missing episode with `Episode not found`: English and without
`code` or `details`, unlike the Mongolian genre 404. The app shows backend text
as is (see "Backend message text is preserved"), so those two read in English.
Chapters come from `episodes/series/{id}` as a paginated object (`limit` 50 is
echoed); a series with no chapters returns `items: []`, `totalPages: 1`. A
series detail also carries `mangaDetailUiConfig`, a server-driven layout the app
does not use.

episodes/latest was rechecked on 2026-10-26: a public direct array of 7 published
rows across 3 series, 7,448 bytes, in descending publishedAt order. It requires
no bearer, and an invalid bearer is ignored. Query keys such as limit/page are
ignored; the server's documented 30-row cap remains unverified with this data.
Its embedded series carries no isAdult, chatEnabled, description or genres,
and rows contain no page or lock/access flags. Home still prioritizes curated
series over the endpoint's global order, and a curated series without an
episode opens detail. A malformed latest row fails the entire Home refresh
without publishing a partial cache update. “More” uses the last Home snapshot;
refresh Home to see publication changes. A row's id opens through episodes/{id}
using the optional-bearer client; free chapters work anonymously, but premium
and age checks still need a real test account. Localhost origins return 403;
dev.dollsmanga.mn is allowed. ETag conditionals give an empty 304 without
Cache-Control, so the app sends no validators. Page image URLs hold spaces and
parentheses; Uri.parse encodes them and the CDN serves them byte-exact.

Session changes clear catalog/Reader/like caches, and stale responses cannot
restore previous-session content. API FutureProviders disable automatic
retries, including for 403/404/429; explicit retry and pull-to-refresh actions
are available. Backend message text is preserved.

    dart format --output=none --set-exit-if-changed .
    flutter analyze --no-pub
    flutter test --no-pub
    flutter test --no-pub tool/catalog_api_smoke_test.dart
    flutter build apk --debug --flavor staging --no-pub
    flutter build web --release --no-pub --dart-define=APP_ENV=staging

Ordinary tests use fake HTTP responses, including pagination, numeric chapter
links, empty ranking, stale sessions, queueing, refresh/retry and screen flows.
The explicit tool smoke test uses read-only public requests and is outside
the normal test directory. Public endpoint shapes were verified against staging
on 2026-10-24. The live ranking was empty during that check. Live likes were not
changed; authenticated premium access and physical-device testing still need
a test account/device.

[Detailed account APIs](account-api.md) now have profile/avatar/age/bookmark
adapters, with temporary isolated mock data enabled as requested.
[Community APIs](community-api.md) connect reading history, episode audio,
comments and chat. Payments, download services and backend-driven detail layout
configuration remain separate work.
