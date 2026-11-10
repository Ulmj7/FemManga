# API watch-outs

Updated 2026-10-26 · server `https://api-dev.dollsmanga.mn/api` · branch `dev`

Things to keep an eye on for every API the app uses. They were collected while each
endpoint was checked against its Swagger entry, one by one.

**Severity**

- **HIGH**: can break a flow, or hide a failure, once there is real data or a real account.
- **MEDIUM**: degrades the experience, or is likely to be hit.
- **LOW**: good to know.

**How each endpoint was checked**

1. The app code and its tests were read.
2. Live requests were sent to api-dev with harmless input: invalid bodies, garbage tokens,
   an `@example.com` address nobody can own, and public GETs.
3. The app's real repository and controller code was run offline on payloads captured from
   api-dev.

No real account was created, so no response that needs a login was ever seen. Each section
says what stays **unverified**; the "Backend source check" section further down settles many of those from the backend's own code. Public Home comments, the three history routes, the short
video routes, the reader audio routes and `GET /comments` are checked below. The other community APIs (audio, thread comments, chat) are covered in
`docs/community-api.md`.

---

## At a glance

| # | Endpoint | Real response seen live | Biggest watch-out |
| --- | --- | --- | --- |
| 1 | `POST /auth/mobile/signup` | No (it would create an account) | The Swagger omits rules: Latin-only casing, ASCII digits, name 2–50; every rejected try costs one of 20 per hour |
| 2 | `POST /auth/mobile/signin` | Bad credentials only (401) | 10 per hour per email, failures and malformed bodies count; a second device's sign-in ends this session |
| 3 | `POST /auth/mobile/refresh` | Garbage tokens only (400, 401) | Rotation: a lost response forces a re-login; only a 400 or 401 clears the session |
| 4 | `POST /auth/mobile/logout` | Garbage tokens only (204, 400) | Needs the server: offline, 400, 429 and 5xx keep the session; malformed JSON is a 500 |
| 5 | `GET /auth/mobile/me` | 401s only | Called once at launch, before the first frame; spends the catalog's 500 per 15 min counter |
| 6 | `POST /auth/mobile/forgot-password` | Yes (unregistered address, earlier round) | 10 per 15 min per email, malformed tries count; a failed resend discards the still-valid pending challenge |
| 7 | `POST /auth/mobile/verify-reset-code` | Random challenges only (400) | Validator rejects codes starting with 0; the only limit is 20 per 15 min per address, no per-challenge cap seen |
| 8 | `POST /auth/mobile/reset-password` | Garbage tokens only (400) | Shares the 20 per 15 min counter with verify; a dead token is a 400 and the page stays put |
| 9 | `GET /curation/home` | Yes (guest 200, bad auth 401) | Home also depends on `series` and `episodes/latest`; localhost gets `CORS_DENIED` |
| 10 | `GET /series` | Yes (3 rows and combined filters) | Unpaginated; `%` and `_` are wildcards; genre needs a slug and status needs its ID |
| 11 | `GET /series/{id}` | Yes (3 guest series) | Detail waits for every chapter metadata page; cached successes have no expiry |
| 12 | `GET /episodes/latest` | Yes (7 guest rows) | One bad row fails Home; curation changes display order; the server's 30-row cap is unverified |
| 13 | `GET /series-statuses` | Yes | Slug ids, one colour for every status; unused statuses are listed, and an unknown id filters to an empty 200 |
| 14 | `GET /genres` | Yes | Hides empty genres; cached all session; a failure blanks the list; `sort` is never rejected and cannot be proven on 2 genres; slugs are case-sensitive |
| 15 | `GET /genres/{slug}/series` | Yes | Server caps `limit` at 48 and the app rejects a mismatch; bad `page`/`limit`/`sort` are silently replaced; the 404 has no `code`; items have no `_count` |
| 16 | `GET /series/genres` | Yes | Legacy and unused; no `slug`, lists empty genres, and the Swagger schema is untyped |
| 17 | `GET /ranking` | Yes (1 reader) | A tie or any bad row, even an empty name, blanks the whole leaderboard; ties, several rows and the `limit` cap were never seen; `limit` is never validated |
| 18 | `GET /episodes/series/{id}` | Yes | Without `page`/`limit` the rows are a different shape and lose the lock and like flags |
| 19 | `GET /episodes/series/{id}/reader/{episodeNo}` | Yes (all 7 free chapters) | The app ignores `mediaExpiresAt`, so private media URLs will go stale in a cached chapter; age and premium gating rests on a server 403 that was never seen; the server parses the number like `Number()` (`1e1`, `0x1`) |
| 20 | `GET /schedule` | Yes (every day empty) | No schedule rows on api-dev, so the row shape and order were never seen; browser origins that are not allow-listed get 403 |
| 21 | `POST /auth/mobile/google` | No (503 `GOOGLE_AUTH_DISABLED`) | Switched off on api-dev; the app has no Google SDK yet; a Google token works only once |
| 22 | `POST /auth/mobile/google/link` | No (401 only, no account) | A wrong password may be a 401, which the shared client turns into a sign-out; Google is off on api-dev |
| 23 | `GET /series/trending` | Yes (3 test series) | Home keeps only ids the catalogue also lists; 7-day views start at go-live, so the early list is thin or empty; every query key is ignored |
| 24 | `GET /comments/home` | Yes (empty selection) | No selected rows on staging, so ordering, filters and real cursor paging remain unverified; a missing cursor comment returns 400 |
| 25 | `GET /series/ranking` | Yes (3 test series) | The app does not call it (Home uses its fixed preview, `/series/trending`); validation is strict and `limit` tops out at 50, which the Swagger omits; 30 days looks like 7 days until the data is a month old |
| 26 | `PUT /episodes/{id}/like` | No (401s only, nothing was liked) | The 200 body was never seen; the app accepts it only if `liked` and `hasLiked` both equal the request; invalid JSON is a 500; the auth check runs before validation and the 404 |
| 27 | `POST /episodes/{id}/like` | No (401s only, nothing was toggled) | The app deliberately never calls it: each POST flips the state, so a resend undoes the like; a JSON body of `null` or `""` is a 500 even though no body is needed |
| 28 | `GET /user/me` | No (401s only, no account) | Not called by default: the app and staging CI ship with `DOLLS_MOCK_ACCOUNT_DATA=true`; the parser rests on fixtures and fails the whole profile on one bad value (`rank: 0`, a negative `premiumDaysLeft`, a blank name) |
| 29 | `PATCH /user/me` | No (401s only, nothing was renamed) | Default builds only rename a local mock; the 2 to 50 rule is counted in code points by the app and in an unknown unit by the server; a rename during the first profile GET leaves points and rank empty until restart |
| 30 | `POST /user/me/avatar/presign` | No (401s only, no ticket issued) | Default builds use a mock; the allowed types and size are undocumented, and every storage failure shows one generic message; a failed PATCH after a good PUT leaves an unused file in storage |
| 31 | `PATCH /user/me/avatar` | No (401s only, nothing saved) | Default builds use a mock; the app accepts a 200 with a null or different `avatar` as success; no way to remove an avatar; a reused URL would keep the old picture behind an immutable CDN cache |
| 32 | `POST /user/me/confirm-age` | No (401s only, nothing confirmed) | Default builds use a mock; a `null` timestamp is possible and the app can only say "not saved"; the Reader's 403 does not link to the switch; no adult content on api-dev to test the effect |
| 33 | `POST /user/me/revoke-age` | No (401s only, nothing revoked) | The Swagger text says `null` but its example shows a timestamp; the app treats a timestamp as a failure and keeps its caches, so a correct server revoke could look like an error |
| 34 | `GET /user/bookmarks` | No (401s only, no account) | Default builds use a mock; the row shape was never seen; the app re-reads the whole unpaged list after every toggle, and a failed read makes a saved bookmark look like an error |
| 35 | `POST /user/bookmarks` | No (401s only, nothing added) | Default builds use a mock; a refused add stays on screen as saved and is resent forever; only 200 and 201 count as success; two pending adds switch to the batch route |
| 36 | `DELETE /user/bookmarks/{seriesId}` | No (401s only, nothing removed) | A refused delete used to stall every later removal and the list refresh; a 404 now counts as removed. Any other non-204 answer still stalls the queue |
| 37 | `POST /user/sync/bookmarks` | No (401s only, nothing merged) | Default builds use a mock; the app also uses it for ordinary two-add batches, so it depends on "merge" meaning "add"; one refused batch freezes all bookmark changes and the list refresh |
| 38 | `GET /user/history` | No (401s only, no account) | Runs in default builds, unlike the account endpoints (the catalogue is live); the GET row was never seen and the parser guesses its field names (it does read the row the POST returns), so a wrong guess leaves resume-from-account silently dead; read once per sign-in, never retried |
| 39 | `POST /user/history` | Guest saves only (3 on one test episode); no signed-in save | The server keeps the highest progress only; the first save of an episode adds a view and moves `updatedAt` of the episode and series; the 200 carries points and a level-up that the app drops; no token is a 200 for a guest, not an error; a 403 or 404 removes the position from the queue for good |
| 40 | `POST /user/sync/history` | No (401s only, no account) | Nothing past the auth check was ever seen; the first sign-in sends every old chapter through it; a refused batch is retried row by row through the single route, which has no `readAt`, so the dates are lost; a 429 with `Retry-After: 0` used to be a request loop (fixed) |
| 41 | `GET /short-videos/feed` | No (switched off: 503 `SHORT_VIDEO_DISABLED` for everything) | The feed is off on api-dev, so no video was ever seen; the Reel tab now loads it, so staging builds show the ordinary empty state while it is off; the whole `/short-videos/*` router answers 503 before auth, validation or routing; the 500-video, 30-minute shuffle ends in a 410 that a client must handle |
| 42 | `GET /short-videos/{id}` | No (switched off: 503 for everything under `/short-videos`) | Same switch as the feed, so no video was ever seen; 404 hides why a video is missing (unpublished, hidden, deleted, 18+); the 400 lists cursor and watch codes that cannot apply; nothing in the app opens a reel by id |
| 43 | `PUT /short-videos/{id}/like` | No (switched off: 503 for everything under `/short-videos`) | Same switch, so no like was ever sent; the Reel heart now calls it for server videos, with the DELETE below as its undo; the app accepts only an exact acknowledgement; a body that is not JSON is a 500 before the switch |
| 44 | `DELETE /short-videos/{id}/like` | No (switched off: 503 for everything under `/short-videos`) | Same switch, so no unlike was ever sent; it is the heart's second tap, one request per video at a time, rolled back with the reason on a refusal; it needs the exact `hasLiked: false` acknowledgement; whether a repeat leaves the count alone is the server's word only |
| 45 | `POST /short-videos/{id}/views` | No (switched off: 503 for everything under `/short-videos`) | Same switch, so no view was ever sent; the Reel tab now reports a view after 3 s of real playing (the whole video if it is shorter), once per feed session, best effort and never shown; a number the client reports, one per user, video and UTC day; guests are not counted; a body that is not JSON is a 500 before the switch |
| 46 | `GET /episodes/audio-config` | Yes (`enabled: true`, five times in a row) | Now on in api-dev (it was off on 2026-10-24) but no chapter checked has audio; the app trusts the flag for 5 minutes although the server says `no-store`; an unreadable flag hides the controls for a minute; a 304 comes back for a matching ETag; `PUT` and `DELETE` on the same path are 401s from the episode routes |
| 47 | `GET /episodes/{id}/audio` | Yes (all 7 chapters: `audio: null`; no success body) | No chapter on api-dev has audio, so the signed link, its 5 minute life and real playback were never seen; expiry is judged by the device clock (a clock 4.5 min ahead never reuses a link); a chapter that said `none` stays `none` until restart; 403/409/503 show the server's words and wait for a tap; non-UUID and upper-case ids are 404, not 400 |
| 48 | `POST /episodes/{id}/audio/metrics` | Yes (validation 400s, and 204s from three stray valid metrics) | Public and unchecked: any UUID is accepted (the all-zero id too), so a 204 proves nothing about the episode; `durationMs` has no definition and the Swagger example puts the 120000 maximum on a start; its own budget of 2000 per 15 min; fractional times pass and any extra field is a 400; fire and forget, so every failure is silent |
| 49 | `GET /comments` | Yes (one real thread: 1 comment, 2 replies; 9 empty) | One malformed row fails the whole page; the cursor is a comment id and a missing one is a 400 on every retry; no `cache-control` and `Vary: Origin` only on a per-viewer answer; a parent's `updatedAt` moves when someone replies; only one page was ever seen, so real paging is unverified |
| 50 | `POST /comments` | No (401s only, nothing posted) | Needs a login, and the credential is checked before the body, so the validation 400s, the 201 body, the content limit and the 5 writes a minute per IP were never seen; a POST with no answer may still be saved (the app now refreshes the list so a retry is not blind); a reply needs both `parentId` and `replyToUserId` (the app now refuses a half reply unsent); the 5 per minute is per IP, so a shared network shares it |
| 51 | `GET /comments/{parentId}/replies` | Yes (the one real thread: 2 replies, paged one at a time) | The cursor is a reply id, and a deleted or foreign one is a 400 on every retry; a reply's id used as `parentId` is an empty 200, not a 404; the errors are English and carry no `code`; nothing past 2 replies per thread was ever seen, so the default page of 20 is untested |
| 52 | `PATCH /comments/{id}` | No (401s only, nothing edited) | Needs a login and the credential comes before the id and the body, so the 200 body, the 403 for another's comment, the content limit and any edit window were never seen; an edit that got no answer now refreshes the list; an edit that changes nothing is no longer sent; every method on `/comments/{id}` is a 401 without a token, `GET` included |
| 53 | `DELETE /comments/{id}` | No (401s only, nothing deleted) | Needs a login and the credential comes before the id, so the 204, the soft-delete rule, the 403 and the 404 were never seen; a 404 on a delete now counts as gone and a delete that got no answer refreshes the list; whether a comment with only deleted replies is hidden or kept is the server's choice and the app guesses from its own reply count |
| 54 | `POST /comments/{id}/reactions/heart` | No (401s only, nothing toggled) | A toggle: repeating a request flips it back, so the app never repeats one (only the shared 401 replay, which is safe); the credential is checked before the id, so the 200 body, the 403 and the 404 were never seen; the answer is applied only if it names the same comment (new check); a heart set on another device makes a tap undo it |
| 55 | `GET /chat/series` | No (401s only; the room list needs Premium or staff) | Needs a Premium or staff account, so nothing past the auth check was seen; a room row is documented as "an object" and the parser guesses `id`, `title` or `name`, `thumbnail`, `memberCount`; one row without an id fails the whole list; staging builds show chat live, so every ordinary account meets the 403; relative thumbnails need `WEB_BASE_URL`; a Socket.IO server answers on the API host but its contract is not documented |
| 56 | `GET /chat/series/{seriesId}` | No (401s only; needs Premium or staff) | Same gate as the room list, so the room fields and `memberCount` were never seen; the app uses it only for the member count, a name and a picture, asks for it beside every room load and hides its failures; the body's `id` was trusted as the room's key (now pinned to the id asked for); `global` is the unified room |
| 57 | `GET /chat/series/{seriesId}/messages` | No (401s only; needs Premium or staff) | Same gate, so no message was ever seen; one malformed message fails the whole page (and with it the room, if it is on the first page); which way `nextCursor` leads and the page order are assumed; new messages from others arrive only when the room is loaded again, since the Socket.IO contract is missing |
| 58 | `POST /chat/series/{seriesId}/messages` | No (401s only; needs Premium or staff) | Never repeated, because a repeated POST can post twice; an answer that may be lost reloads the room and tells the viewer to check before sending again; the 500 limit is counted in UTF-16 units and the box has no counter; the 201 body, the 400 messages, the rate limit and the 403/404 were never seen |
| 59 | `DELETE /chat/messages/{id}` | No (401s only; needs Premium or staff) | Nothing past the auth check was seen; the app offers it only on the viewer's own messages, so an admin's extra right is unused; a 404 counts as gone; a delete with no answer now reads the room again; a reload now drops deleted messages inside its span (before, a message deleted by someone else stayed on screen); replies quoting a deleted message keep the quote |
| + | `GET /episodes/{id}` | Yes (all 7 free chapters) | Same payload as the by-number route, so the app also ignores `mediaExpiresAt`; opening by id waits for the whole series detail first; locked and premium chapters were not checked |

---

## Across all APIs

1. **HIGH: success paths that need a login were never seen.** The 201/200 bodies of signup,
   signin, refresh and me, a real logout, and the 200s of verify-reset-code and
   reset-password are unverified. They need a throwaway account and, for the recovery flow, a
   mailbox that can be read. Google sign-in cannot be tried at all while api-dev has it
   switched off.
2. **HIGH: strict parsers let one bad row blank a whole screen.** This applies to the home
   (three requests via `Future.wait`), the catalog list (search + statuses + genres via
   `Future.wait`), the ranking, the genre pages and the chapter pagination. Unusable curation
   display rows are now skipped, but a bad catalog/latest row still fails Home. Real data is
   messier than the three test series on api-dev.
3. **HIGH (web builds only): a browser origin that is not allow-listed gets 403
   `CORS_DENIED`.** Every request that carries an `Origin` header is checked: a GET was
   refused on `curation/home`, `comments/home`, `series`, `series/{id}`, `schedule`,
   `series/trending`, `series-statuses`, `genres`, `ranking` and `episodes/latest`, and
   the preflight on `schedule` (the preflight was not tried elsewhere). The body is
   `{"status":"error","message":"Энэ эх сурвалжаас хандах боломжгүй
   байна","code":"CORS_DENIED"}`. Of the origins tried, only `https://dev.dollsmanga.mn`
   and the API's own origin passed (the origin is echoed with
   `access-control-allow-credentials: true`). `https://www.dollsmanga.mn`, `localhost` and
   `127.0.0.1` on any port, and several guessed names were refused. So `flutter run -d
   chrome` or a web bundle served from localhost cannot reach api-dev, and a staging web
   bundle must be hosted on an allow-listed origin. Native Android and iOS builds send no
   `Origin` and are unaffected. The preflight allows `GET,POST,PUT,DELETE,PATCH,OPTIONS`
   and only the headers `Content-Type,Authorization`, so a custom request header would also
   fail in a browser. `WEB_BASE_URL` is unrelated: it only prefixes images the API serves
   relative to the web frontend.
4. **MEDIUM: the first frame waits on the network.** `bootstrap()` awaits `restore()`, which
   calls `/auth/mobile/me` (and a refresh first if the 15-minute access token expired). On a
   network that accepts connections but never answers, launch can wait for the Dio timeouts
   (15 s connect, 20 s receive).
5. **MEDIUM: optional-bearer endpoints reject a bad bearer.** `curation/home`, `series`,
   `series/{id}`, `episodes/series/{id}` and its `reader/{episodeNo}` route answer 401
   `ACCESS_TOKEN_INVALID` for a garbage token instead of ignoring it. The app depends on its
   refresh-and-retry for that. `/schedule`, `/series/trending` and `/comments/home`, public
   endpoints, ignore a garbage bearer (200).
6. **MEDIUM: refresh failures.** Only a 400 or 401, the two refusals the contract documents,
   clears the session. Every other answer keeps it: no response, a 5xx, a 429 and any other
   4xx. This is deliberate. Earlier code signed users out on an offline launch, and a 403
   from the edge or a 404 from a bad deploy would have signed everyone out at their next
   refresh. Do not widen it to "any failure clears the session".
7. **MEDIUM: rate limits, as seen in the `ratelimit-policy` header.**

   | Endpoint | Limit |
   | --- | --- |
   | signup | 20 per hour, for the whole address whatever the email |
   | signin | 10 per hour per email (case-insensitive); failures and malformed bodies count |
   | forgot-password | 10 per 15 min per email (case-insensitive); malformed tries count |
   | verify-reset-code, reset-password | 20 per 15 min per client address, one shared counter, not per challenge; validation failures count |
   | refresh, logout | 120 per 15 min each (separate counters, and separate from google) |
   | `/me`, `curation/home`, `comments/home`, `schedule`, `series/trending` and the other catalog reads | 500 per 15 min (`ratelimit-policy: 500;w=900`), one shared counter, 401s included |
   | `google`, `google/link` | 120 per 15 min (`ratelimit-policy: 120;w=900`), one shared counter, every response counts |

   Failed and malformed signin requests count. The counters look per server instance (the
   same failing verify request showed 16 remaining, then 18), so treat the headers as a
   rough guide. The public reads share one counter: `/me` (even its 401s), `schedule`,
   `series/trending`, `genres`, `series-statuses` and `ranking` each took one from the same
   `ratelimit-remaining`; a request refused with 403 `CORS_DENIED` took none. A counter was also seen to restart at 499 about six minutes into
   its 15-minute window.
8. **MEDIUM: error bodies are not uniform.**
   - A validation 400 is `{status, message: generic, code: VALIDATION_ERROR,
     details: {issues: [{path, message, code}]}}`. The useful text is `issues[0].message`.
     Only the auth code shows it. `ApiFailure.from` (catalog, comments, chat, history, audio)
     still shows the generic message.
   - Some errors have no `status` (`/me` 401s) and some have no `code` or `details` (the
     404s).
   - Language is mixed. Most text is Mongolian, but series and episode 404s are English and
     validation fragments such as "Invalid UUID" appear.
   - The app shows backend text as is, on purpose ("Backend message text is preserved").
9. **MEDIUM: the shared client treats every 401 as a dead token.** On an authenticated
   request a 401 makes it rotate the refresh token, resend the request once and, on a second
   401, clear the session. An endpoint that answers 401 for a business reason, such as a
   wrong current password, would sign the user out and could resend a single-use body. A
   request opts out with `apiKeepSessionOn401Key`; only the Google link call does so far.
   Check the 401 codes of any new endpoint that checks a password before sending it through
   the shared client.
10. **LOW: probing.** Cloudflare answers the default `Python-urllib` User-Agent with
    403 "Error 1010" on every request, which looks like an outage. Use `curl` or `dart:io`.
    Safe probes: an invalid email or a garbage token (nothing is looked up), an unauthenticated
    `GET /me`, or an `@example.com` address on forgot-password (it does create a challenge).
11. **LOW: api-dev has almost no data.** There are 3 junk test series, 7 published chapters
    (rechecked on 2026-10-26),
    2 genres plus 1 empty genre, a ranking of one reader, no schedule rows and a trending list of just
    those 3 series. Home comments also have no selected rows. Sorting, caps, ordering and ties
    cannot be verified there.
12. **LOW: session caches.** Genres and statuses are cached until the session changes or the
    app restarts. Series details are cached per id. Session changes reset the catalog.
13. **LOW: a body that is not valid JSON is a 500, not a 400.** `not json` and a truncated
    object both answer `500 {"status":"error","message":"Серверийн алдаа гарлаа"}` with no
    rate-limit headers. Seen on logout, refresh, signin and forgot-password. The app always
    sends valid JSON, so it cannot trigger this, but a proxy that mangles a body would look
    like a server outage to it.


---

## Backend source check (2026-10-26)

The app was compared with the backend repository `khishigg/DollsManga`, branch `dev`, read as a shallow clone at
commit `0be09fd` (2026-10-24, "zaswar ci"). Nothing from it was run; the Express routes (`server/src/index.ts` and
`routes/*.ts`: 182 of them), the Zod schemas, the services, the rate limiters and the Socket.IO handlers were read.
api-dev may run a later build. **Where this section disagrees with an older "unverified" or "guess" note in this
file, this section is the better evidence.**

### The routes the app calls

Every path the app calls exists in the backend, so there is no dead call. `GET /api/comments/home`, the video, audio,
chat, comment, history, bookmark, profile and auth routes all match by method and path.

### The routes the app does not call

| Backend route | What it is | Why it matters |
| --- | --- | --- |
| `GET /api/notifications`, `PATCH /api/notifications/:id/read`, `PATCH /api/notifications/read-all` | The inbox. The server writes notifications for replies to a comment, replies in chat (`CHAT_REPLY`) and root comments on a creator's series. | The app has only a placeholder `messages` tab. |
| `POST /api/celebrations/current/claim` | Claim the current celebration reward. | No screen. |
| `GET /api/episodes/:id/offline-manifest`, `POST /api/offline/verify`, `POST /api/offline/events` | Offline reading (manifest with identity, rollout and quota; revision check; telemetry). | The event types (`sw_registration`, `sw_update_waiting`, `outbox_sync`...) are written for the web service worker, so a native client would need different ones. |
| `GET /api/payments/packages`, `POST /api/payments/request`, `GET /api/payments/subscription/:id`, `POST .../check`, `PATCH .../cancel` | Buying Premium through QPay. | The app can only read Premium from `/user/me`; there is no purchase flow. |
| `GET /api/push/public-key`, `POST` and `DELETE /api/push/subscribe` | **Web Push only**: the subscription endpoint must be on a browser push host. | There is **no route for a device token** (FCM or APNs), so a mobile push needs a new backend route first. |
| `POST /api/analytics/heartbeat` | Active-reader count; skipped by the global rate limit. | Not used. |
| `GET /api/series/ranking`, `GET /api/series/genres` | A ranking by window; a legacy genre list. | Known and unused (see their sections). |
| Socket.IO on `/socket.io` | Realtime chat and comments. | Not used; the whole contract is below. |

Admin, creator and web-only routes are not for this app: `/api/admin/*`, `/api/upload/*`, `/api/manage/short-videos`,
`/api/admin/short-videos`, the cookie flows under `/api/auth/*` (signup, signin, refresh, logout, forgot and reset
password, `google`), `/api/ops/*`, the writes on `/api/series` and `/api/episodes`, and `/api/analytics/*` other than
the heartbeat. The backend's own `docs/FLUTTER_API_CLASSIFICATION.md` (2026-10-13) lists the same split.

### The Socket.IO contract (read from the source; nothing is built)

The app has no Socket.IO client (`socket_io_client` is not in `pubspec.yaml`). The server side is:

- Connect to the API origin (path `/socket.io`, polling then WebSocket) with `auth: {token: <access token>}`. The
  server closes the socket when the token expires (`session_expired {code: ACCESS_TOKEN_EXPIRED}`), sends
  `FORCE_LOGOUT {reason}` when the session is revoked, rechecks access every 30 s, and allows 20 rooms per socket and 60
  joins a minute (`SOCKET_ROOM_LIMIT`, `SOCKET_RATE_LIMITED`).
- **Chat**: emit `join_chat_room` with `'global'` or a series UUID (Premium or staff, chat on); `leave_chat_room`. The
  server emits `new_chat_message` (the same object as the REST message), `chat_message_deleted {id, seriesId}`,
  `chat_member_count {seriesId, count}` (debounced to one a second) and `chat_error {code, message}` (`CHAT_DISABLED`,
  `CHAT_AUTH_REQUIRED`, `CHAT_PREMIUM_REQUIRED`, `SOCKET_ROOM_INVALID`, `CHAT_JOIN_FAILED`).
- **Comments**: emit `join_comment_room` / `leave_comment_room` with the series or episode UUID; the server emits
  `new_comment`, `update_comment`, `delete_comment` and `comment_reaction_updated`, and `comment_error {code}`.
- `memberCount` in the REST room cards is the **number of sockets in the room right now** (an online count), so it is 0
  whenever nobody is connected through Socket.IO, which includes every Flutter user today.

### Facts the source settles (they replace earlier guesses)

- **Rate limits.** The global 500 per 15 min counter is kept **per signed-in user** (the key is `user:<id>` when the Bearer
  verifies, else a session or guest cookie, else the IP); a garbage bearer falls back to the IP. Comment posts:
  5 a minute per **IP**, in an `express-rate-limit` with its own body `{"error": "..."}` (no `status`, no `message`), so the
  app shows its generic 429 wording. Chat: 20 sends, 30 history reads and 30 list reads a minute; plus an admin
  **slow mode** that answers 429 `CHAT_SLOW_MODE` with `details.retryAfterMs`. Short video feed and interactions: 120 a
  minute each. `POST /episodes/:id/audio/metrics` reuses the upload-session limiter (2000 per 15 min).
- **Audio metrics.** The route writes nothing to the database: it adds to in-process counters (starts, buffering, errors since the
  API process started) and keeps the last 1000 `playback-start` durations for a p95. So `durationMs` of a start **is the time to start**,
  which is what the app sends, and the stray metrics sent while probing api-dev left no row (they are gone at the next restart).
- **History.** `GET /user/history` = the latest row per series, newest first, no paging. `POST /user/history` keeps the
  **highest** progress, defaults a missing `progress` to 0, answers 403 `PREMIUM_REQUIRED` for a locked chapter, and gives
  points when progress first reaches **80**. `POST /user/sync/history` is one transaction (a bad row rolls the batch
  back), skips unknown episodes without an error, does **not** check the paywall, gives **no** points, keeps the later
  `readAt`, needs a Zulu `readAt` (`z.string().datetime()`: fractional seconds are fine, offsets are not), and adds a view
  to the episode and the series for each new row.
- **Comments.** Text is at most **2000** characters (the app's box stops at 1000). A user's delete of a root comment with
  replies is a **soft delete** (`content` blanked, `isDeleted: true`); a reply or a root without replies is removed; when the
  last reply of a deleted root goes, the root goes too; staff with the ADMIN role delete a whole thread. Deleted rows stay
  in lists. A heart or an edit on a deleted comment is a 400. A list cursor must be a root comment of the same target, a
  replies cursor a reply of the same parent. `replyToUserId` is only checked to be present.
- **Chat.** Messages come **newest first**; `nextCursor` is the last item's id and leads to older ones; an unknown cursor is
  ignored (the newest page comes back). A message is `{id, content, createdAt, user: {id, name, avatar, role, level},
  replyTo: {id, content, userName} | null}`. Deleting is a **hard delete**, allowed to the author and to ADMIN only. The
  global room is a card with `thumbnail: "/images/negdsen_chat.jpg"` (relative to the web origin). Only series with chat
  switched on are listed. A send is cut at 500 characters **after** escaping.
- **Text is escaped on save.** The server runs `filterXSS` on comments and chat messages, so `<` and `>` come back as
  `&lt;` and `&gt;` (and an unknown tag is escaped whole): "<3" is stored as "&lt;3". The web client shows the entities as
  they are.
- **Short videos.** A feed page is at most **20**, and the query is strict (an unknown key is a 400). `durationSeconds` is the
  probed length and **not a whole number**; a view needs `min(3000, ceil(durationSeconds * 1000))` ms, and `watchedMs`
  is an integer from 0 to 90000. The error codes are `VIDEO_NOT_FOUND` (404), `VIDEO_FORBIDDEN` and
  `VIDEO_ADULT_NOT_ALLOWED` (403), `VIDEO_NOT_READY` (409), `VIDEO_CURSOR_INVALID`, `VIDEO_WATCH_TOO_SHORT` (400) and
  `FEED_SESSION_EXPIRED` (410).
- **Errors.** Prisma errors are not mapped, so a database error is a **500**: deleting a bookmark that is not there, a
  bookmark of an unknown series, and a bookmark batch with an unknown id (the batch is rolled back).
- **Profile.** `GET /user/me` returns `rank: 0` for an account that is not ranked (no points yet, or not a `USER`), fractional
  `points`, `premiumDaysLeft` 0 or more, `bookmarkPreview` rows `{id, title, thumbnail, banner, status, episodeCount,
  bookmarkedAt}` and `historyPreview` rows `{seriesId, title, thumbnail, banner, status, episodeNo, progress,
  lastReadAt}`. `GET /user/bookmarks` has no `orderBy`, so its order is the database's.
- **Auth.** The mobile session answer is `{user: {id, email, name, role, createdAt}, accessToken, refreshToken,
  accessExpiresIn: 900, refreshExpiresAt}` with no envelope, as the app reads it. The user's `role` is available to the app.

### What was fixed in the app because of it

1. `GET /user/me` with `rank: 0` **failed to parse** (the parser required rank 1 or more), so every new account's profile
   would have been an error once the live account adapter is switched on. Rank 0 is now "unranked".
2. The history preview's episode number is read from `episodeNo`.
3. A chat quote showed no author: the server names it in `replyTo.userName`, the app looked for `replyTo.user.name`.
4. Comment and chat text shows as typed: `&lt;` and `&gt;` are turned back into `<` and `>` when a comment, a reply, a
   chat message, a quote or a Home comment is read (a heart typed as "<3" no longer shows "&lt;3"). The text is sent
   unescaped, the server escapes it again, and an unchanged edit is still recognised as unchanged.
5. Deleting the last reply of a deleted comment removes the placeholder from view, as the server does.
6. A short video of less than 3 seconds needs `ceil(durationSeconds * 1000)` ms; the app cut the length to whole seconds
   and could report a view that the server refuses (`VIDEO_WATCH_TOO_SHORT`). `durationSeconds` is now read as a number.
   The feed refuses a page above 20 before sending.
7. A repeated bookmark delete is a 500 on the server; the app now reads the list and counts the bookmark as removed when it
   is gone.

### Still open

- Realtime chat and comments (the contract above), notifications, offline reading, the Premium purchase flow and a mobile
  push token route are **not built**. They are features, not fixes, and each needs a decision: the Socket.IO client is a new
  dependency; QPay payments move money; offline telemetry and push need new backend routes or a native variant.
- ADMIN delete of another person's chat message is allowed by the server and not offered by the app, although the app knows
  the signed-in user's `role`.
- A bookmark of an unknown series (a 500) and a sync batch with one unknown id (a rolled-back 500) still stall the bookmark
  queue; the server gives the app no way to tell them from an outage.
- The comment box stops at 1000 characters, the server at 2000.

---

## Auth

### POST /auth/mobile/signup

Probed on 2026-10-26 with 9 guarded requests. Each carried a deliberately invalid
`deviceId`, so validation failed whatever else was sent and no account could be created.

- **HIGH**: the server's password casing rule is Latin only (A–Z, a–z). A Cyrillic-cased
  password passes a Unicode check but is rejected. The app mirrors the server and its
  checklist says "латин". The same rule applies to reset-password, so keep `PasswordPolicy`
  and the server in sync.
- **MEDIUM (fixed)**: the name must be 2–50 characters (not in the Swagger): "Нэр хамгийн
  ихдээ 50 тэмдэгт байх ёстой". 50 Cyrillic letters pass, so it is not counted in bytes. The
  app had no maximum and sent longer names to the server; the form now refuses them.
- **MEDIUM (fixed)**: digits are ASCII 0–9 only. Arabic-Indic digits get "needs a digit".
  The app counted any Unicode digit while its own label said (0–9), so the checklist could
  show green for a password the server refuses.
- **MEDIUM (fixed)**: the 8–100 length is counted in UTF-16 units, not code points and not
  bytes. `Aa1!` plus 60 emoji (64 code points, 124 units) is "too long"; 50 Cyrillic letters
  (54 units, 104 bytes) pass; 100 ASCII characters pass, 101 fail, and 7 is "at least 8".
  The app counted code points.
- **MEDIUM**: every rejected signup costs one of 20 per hour (`ratelimit-policy:
  20;w=3600`): the first guarded probe, a validation 400, left 19. A form that lets invalid
  values through burns the budget, and a developer testing registration is locked out for up
  to an hour. That is why the three fixes above matter more than their rarity suggests.
- **MEDIUM**: `platform` accepts only `ANDROID` and `IOS`. Web and desktop builds cannot
  sign up, and the app refuses before sending.
- **LOW**: the server's email check is stricter than the app's: `a@b.c` is refused ("И-мэйл
  хаягийн формат буруу байна"), while the app accepts anything shaped like `x@y.z`. The
  validator is shared with login, so it was left alone. A 300-character local part passed,
  so no maximum was seen.
- **LOW**: special characters: `_`, a space and `№` each count. The app counts `_` and `№`
  but not a space, which is stricter and harmless.
- **LOW**: error text. Name, email and password issues arrive in Mongolian; `deviceId`
  ("Invalid UUID") and `platform` in English. All issues arrive together in schema order
  (email, password, name, deviceId, platform) and the app shows only the first.
- **LOW**: `deviceId` must be a UUID. The app generates a v4, keeps it across logout, and
  refuses to sign up when it cannot store it (tests pin both).
- **Unverified**: the 201 body (the Swagger example has no `isNewUser`), the duplicate-email
  answer (the Swagger lists no 409), email case normalisation, and whether the server trims
  `name`.

### POST /auth/mobile/signin

Probed on 2026-10-26 with 8 requests: one credential attempt with an address nobody can own,
the rest guarded with an invalid `deviceId` so they failed validation before any credential
was checked. None used a real account's counter.

- **HIGH**: 10 attempts per hour, per email. The counter belongs to the lower-cased email:
  `{}` and an empty email shared one counter, every other email started at 10, and the
  upper-case form of an address continued its lower-case count. A wrong password costs one
  try and so does a malformed body. Other accounts are not affected, so ten typos lock only
  that account for up to an hour. Signup differs: its 20 per hour counted every request from
  this address, whatever the email. Whether the client address is part of the signin key is
  unknown.
- **HIGH**: signing in invalidates the previous mobile session; the web session is separate.
  A second device signing in ends this device's session, and the app only learns it when its
  refresh is refused. The redirect to Login carries no reason, so the Login page shows none.
  How long the old access token keeps working (up to its 15 minutes) is unverified.
- **MEDIUM**: bad credentials are `401 {"status":"error","message":"И-мэйл эсвэл нууц үг
  буруу байна"}`: Mongolian, no `code`, no `details`. This was seen for an address nobody
  can own; a wrong password for a real account was not tried. The app shows the message as
  it is and nothing may branch on a code here. The public client has no refresh-and-retry,
  so the 401 is never repeated, and a repeat would cost another try.
- **MEDIUM**: there is no password-strength rule on signin: a 1-character password and a
  1,000-character one both passed validation, and only an empty one is refused ("Нууц үг
  хоосон байж болохгүй"). Never apply the signup policy there, or accounts with older,
  weaker passwords are locked out. There is no length cap on the email either (a
  300-character local part passed).
- **MEDIUM**: the email format rule is signup's, stricter than the app's: `a@b.c` is refused
  ("И-мэйл хаягийн формат буруу байна") while the app accepts it. The validator is shared
  with the other forms, so it was left alone, and that 400 costs a try on that email.
- **MEDIUM**: the app rejects a 200 whose user has an empty or missing `name`, `email` or
  `role`, even with correct credentials. Accounts created without a name (for example social
  logins) could hit this.
- **LOW**: required fields are `email`, `password`, `deviceId` and `platform` (`ANDROID` or
  `IOS`), checked in that schema order; email and password messages are Mongolian,
  `deviceId` and `platform` English. The response carries `Cache-Control: private,
  no-store`.
- **Unverified**: the 200 body, the 429 body, a wrong password for a real account, how the
  account lookup treats email case, and how long a revoked session's access token lives.

### POST /auth/mobile/refresh

Probed on 2026-10-26 with 13 harmless requests (garbage tokens only, so nothing could be
rotated or revoked).

- **HIGH**: rotation. Every refresh issues a new refresh token and kills the old one. If a
  response is lost after the server rotated, the next attempt is refused and the user must
  sign in again. A response is lost when Dio gives up waiting first (the 20 s receive
  timeout; a connect timeout fires before anything is sent), when the app is killed or
  suspended mid-request (a cold start refreshes before the first frame once the access token
  has expired), or when the secure-storage write fails. Never refresh from two processes or
  isolates; the app shares one in-flight refresh, and `api.refresh` has a single caller.
- **HIGH**: reuse is a revocation, not just a refusal. Per the Swagger, presenting an
  already rotated token answers `REFRESH_TOKEN_REUSED` and revokes that whole mobile
  session, so even the replacement token dies. The app follows the three rules it gives:
  parallel refreshes share one request, the new pair is written to secure storage before the
  retried request leaves, and a 400 or 401 clears the local session and returns to Login. A
  test pins each, the reuse code included, and a fresh sign-in works afterwards.
- **MEDIUM (fixed)**: only a 400 or 401 signs the user out. The old rule treated every 4xx
  except 429 as a verdict on the token, but the contract documents only 200, 400, 401 and
  429. A 403 from the edge or a WAF rule, a 404 from a bad deploy or base URL, a 408 or a
  409 would have signed every user out at their next refresh. Those answers now keep the
  pair. The cost is small: a dead token still gets its 401 on the next try.
- **MEDIUM**: no backoff. While the server is down or answers 429, each request retries the
  refresh at once and `Retry-After` is unused, so screens that poll can keep the 120 per 15
  min counter exhausted for as long as the outage lasts.
- **LOW**: token rules, seen with garbage tokens: `refreshToken` must be a string of 1 to
  512 characters (5,000 is a 400 `too_big`, a number or an empty string a 400). Any other
  string, a JWT-shaped one included, is `401 {"status":"error","message":"Refresh token
  хүчингүй байна","code":"REFRESH_TOKEN_INVALID"}` with no `details`. A bearer header is
  ignored.
- **LOW**: the limit is 120 per 15 min with a counter of its own: logout and google each
  have theirs, so refresh retries cannot starve a sign-in.
- **LOW**: the refresh deadline `refreshExpiresAt` is compared with the device clock, so a
  clock far ahead signs the user out without asking the server. The refresh lifetime, and
  whether a refresh extends it, are unknown.
- **Unverified**: the real 200 rotation, the `REFRESH_TOKEN_REUSED` answer (it needs a real
  session), the 429 body, and any answer outside 200, 400, 401 and 429.

### POST /auth/mobile/logout

Probed on 2026-10-26 with 9 harmless requests (garbage tokens only, so no session was
revoked).

- **MEDIUM**: it is idempotent. Any token it does not know, a 512-character one included,
  answers 204 with an empty body, again and again, so a dead session can always sign out.
  The 204 carries `Cache-Control: no-store`.
- **MEDIUM**: it needs the server. The app clears the session locally only on 204 or 401. A
  401 includes `REFRESH_TOKEN_REUSED`, which a stale token gets after a lost refresh
  response: the server has no live session left to revoke. Anything else leaves the user
  signed in with an error and the same token so the revoke can be retried: no answer, 429,
  any 5xx, 403 and a 400. Nothing queues a revoke for later, so signing out offline simply
  fails. A 400 would trap a user whose stored token is malformed (empty or over 512
  characters), which the app's own storage checks make practically impossible. Tests pin
  every one of these.
- **LOW**: the token rules are refresh's: a string of 1 to 512 characters. 513 characters, a
  number and an empty object are a 400 with `path: ["body", "refreshToken"]`. A bearer
  header and unknown keys are ignored, and the app sends neither.
- **LOW**: logout has a counter of its own, 120 per 15 min, separate from refresh and
  google. Every answer counts.
- **LOW**: a body that is not JSON is a 500 here, as on every POST tried (see "Across all
  APIs" #13).
- **Unverified**: a real revocation, that the web session and other mobile sessions stay
  intact, and when the 401 appears at all (an unknown token is a 204).

### GET /auth/mobile/me

Probed on 2026-10-26 with 13 harmless requests (garbage credentials only, so just the 401
family was reachable).

- **MEDIUM**: it is called once, by `restore()` at launch, and `bootstrap()` waits for it
  before `runApp`. Nothing revalidates later, so a revoked session is found at launch or at
  the next refresh. On a network that accepts connections but never answers, the first frame
  can wait for the Dio timeouts (15 s to connect, 20 s to receive), and a refresh can come
  first. Showing the cached user and validating in the background, or capping the launch
  wait at a few seconds, would remove it, but it changes launch behaviour, so it was not
  done.
- **MEDIUM**: launch signs the user out only when the session is dead. A `/me` that answers
  429, a 5xx, nothing, or a body the app cannot read keeps the cached account. A 401
  triggers one refresh and one retry with the new token, and a refused refresh signs out.
  Tests pin each of these.
- **MEDIUM**: the limit is 500 per 15 min, and it is the catalog's counter: remaining fell
  483, 482, 481, 480 across `/me`, `/schedule`, `/genres` and `/me`. A 401 counts. The
  launch call spends the same budget as browsing.
- **LOW**: the 401 bodies have no `status`. `AUTH_REQUIRED` ("Нэвтрэх шаардлагатай") means
  no header; `ACCESS_TOKEN_INVALID` ("Токен хүчингүй байна") is everything else that is
  wrong with it: an empty `Bearer `, a lower-case scheme, a `Basic` scheme or a JWT-shaped
  junk token. The parser never reads `status`; keep it that way.
- **LOW**: a 10 KB `Authorization` header answers `400 Request Header Or Cookie Too Large`,
  an HTML page from the origin rather than an API answer, with no rate-limit headers. A
  `POST` is an HTML 404, and a query string is ignored because authentication runs first.
- **LOW**: this is only the basic identity: `id`, `email`, `name`, `role`, `createdAt`. The
  profile comes from `GET /user/me`. The app rejects a body with a missing or blank field,
  which at launch is swallowed and keeps the cached account.
- **Unverified**: the 200 body, and the 400 the Swagger lists (nothing here can be invalid
  once the bearer is good).

### POST /auth/mobile/forgot-password

Probed on 2026-10-26 with 7 requests, all invalid on purpose (a missing, malformed or
non-string email), so no challenge was created and no mail could be sent. The 200 was seen
in an earlier round with an unregistered address.

- **MEDIUM**: 10 per 15 min, per email. The counter belongs to the lower-cased email string:
  `a@b.c` and `A@B.C` shared one (9, 8, 7 remaining), a missing, empty or non-string email
  shared another, and any other string started fresh. A request that fails validation
  counts. Whether the client address is part of the key is unknown (question 31). So nobody
  can use up another address's budget, but anyone can trigger up to 10 reset emails per 15
  minutes to a registered address, and whether a cooldown sits between sends is unknown
  (question 39).
- **MEDIUM**: it always returns 200 with a generic message and a UUID `challengeId`, even
  for an unregistered address, so the shape does not reveal registration. Timing, and
  whether the email really arrives, were not checked. The app ignores the message and always
  continues to the code page.
- **MEDIUM**: every valid call creates a challenge, so probing leaves rows on api-dev. The
  4-digit code lives 10 minutes; the app counts them from the moment it sends the request,
  so its own deadline falls slightly before the server's.
- **MEDIUM**: every try, answered or not, makes the app forget the pending challenge first
  (tests pin it for 400, 429, 503 and offline). A failed resend therefore leaves the verify
  page saying the code expired until a new request succeeds, even though the emailed code
  may still be valid on the server. It fails closed. Whether a new request invalidates the
  previous challenge there is unknown (question 39).
- **MEDIUM**: the format rule is signup's. `a@b.c` and `nobody` are a 400 ("И-мэйл хаягийн
  формат буруу байна"), an empty string adds "И-мэйл хаяг шаардлагатай", and a number is a
  400 ("expected string"). The app's own check is looser, so a typo shaped like `a@b.c` goes
  out and costs a try.
- **LOW**: the email is sent as typed apart from trimming, case included, while the app
  matches its own challenge case-insensitively. How the server matches case is unverified.
- **LOW**: the email is in the URL query of the verify and reset routes. It is not a secret,
  but it is visible in logs.
- **LOW**: the 401 the Swagger lists is not expected on this public endpoint (none was
  seen). The response carries `Cache-Control: private, no-store`.
- **Unverified**: the 200 body today (not re-probed, because a valid request creates a
  challenge), delivery of the mail, and its timing.

### POST /auth/mobile/verify-reset-code

Probed on 2026-10-26 with 10 requests, all against random challenge ids that do not exist,
so no real challenge was touched.

- **HIGH (backend question)**: the validator still rejects any code that starts with 0.
  `0123` answers 400 "4 оронтой код оруулна уу" (`invalid_format`) before any lookup, while
  `1000` reaches the lookup (`RESET_CODE_INVALID`); a letter and Arabic-Indic digits are
  refused the same way. If the generator can send a code like `0123`, about 10% of users can
  never verify, and the page tells them to enter a 4-digit code with four digits on screen.
  The only way out is a new code after the 1-minute resend cooldown. A generator of 1000 to
  9999 would make the rule consistent; only the backend knows. The app, one test and the
  docs assume leading zeros are valid, and the code travels as a string for that reason.
- **HIGH (backend question)**: no per-challenge attempt cap was seen. The only limit is per
  client address, 20 per 15 min (`ratelimit-policy: 20;w=900`): the counter fell 18, 17, 16
  across the same and across different challenge ids, validation failures included. Eight
  wrong codes in a row on a throwaway challenge did not lock it in an earlier round. One
  address therefore gets at most 20 tries per 15 min over all challenges, but nothing seen
  caps the attempts on one challenge, and an attacker can create a challenge for any
  registered address (10 per 15 min per email) and read its `challengeId` in the 200. A
  4-digit code needs a per-challenge cap.
- **MEDIUM**: the limit is per address and shared with reset-password, so users behind one
  shared (carrier NAT) address share the 20, and a few resets at once can exhaust it. Every
  request counts, mistyped codes included.
- **MEDIUM**: an unknown challenge answers like a wrong code: `400
  {"status":"error","message":"Код буруу байна","code":"RESET_CODE_INVALID"}`, no `details`.
  An expired, replaced or never-existing challenge therefore looks like a typo. The app maps
  `RESET_CODE_INVALID` to `false` (the page clears the field), and its own 10-minute
  countdown is the only thing that tells the user a code is dead. If the server renames the
  code, the UX quietly degrades to error text.
- **MEDIUM**: format. `challengeId` must be a UUID ("Invalid UUID", in English) and `code` a
  string (a number is a 400, "expected string"). The app sends only four ASCII digits, so a
  validation 400 means the server refused a well-formed code.
- **LOW**: the reset-token lifetime is counted from when the response arrives, so the app
  may think it valid about a second longer than the server does. The token is kept in memory
  only, never in secure storage.
- **LOW**: a 429, a 5xx or no answer keeps the challenge, so the same code can be tried
  again. A 200 that is not a non-empty `resetToken` with an integer `expiresIn` above 0
  opens nothing. A malformed code (`123`, `12345`, `12a4`, a space, non-ASCII digits) never
  leaves the app. Tests pin all three.
- **Unverified**: the 200 `{resetToken, expiresIn}` (it needs a real challenge and the
  emailed code), whether wrong codes lock a real challenge, and the 401 the Swagger lists.

### POST /auth/mobile/reset-password

Probed on 2026-10-26 with 10 requests, all with a garbage `resetToken`. A request that
passed validation could only end at "token invalid", so no password changed and no session
was touched.

- **MEDIUM**: one counter with verify. `verify-reset-code` and `reset-password` draw from
  the same 20 per 15 min counter per client address: the reset probes took it from 19 to 11,
  and a verify probe then read 10. Validation failures count. A user who spends the tries on
  wrong codes has fewer left for the reset itself, and users behind one shared address share
  all of it.
- **MEDIUM**: a dead or expired token is 400 `RESET_TOKEN_INVALID` ("Reset token хүчингүй
  байна"), not 401. The page shows the message and stays put, so the user has to go back and
  request a new code. The controller keeps the token, so repeating the request would fail
  the same way.
- **MEDIUM**: the password schema is signup's, and its checks run before the token lookup,
  so a bad password is reported even for a bogus token. Checked live: Latin-only casing
  (Cyrillic casing gets both the lower and the upper case message), digits 0-9 only
  (Arabic-Indic digits get "needs a digit"), 8 to 100 counted in UTF-16 units (60 emoji and
  101 ASCII characters are "too long", 100 pass) and `_` counts as special. The app's
  `PasswordPolicy` is shared with signup, so all of it holds on both. The two passwords must
  match (`confirmPassword: Нууц үг таарахгүй байна`); the app checks first and sends one
  value twice.
- **MEDIUM (fixed)**: a reset that worked is no longer reported as failed when the stored
  pair cannot be deleted. The password has changed and, per the Swagger, the server has
  ended every session by then, the pair is already gone from memory, and a pair left in
  storage dies at the next launch, so the old error told the user a finished reset had
  failed.
- **MEDIUM**: nothing is cleared before the server confirms. A failed reset (a rejected
  password, a dead token, a 429, a 5xx or no answer) keeps the reset token and any signed-in
  session, so the user can retry. Tests pin every one of these.
- **LOW**: `resetToken` is a string of 1 to 512 characters (a 400 with English default
  messages otherwise). The app keeps it in memory only, so killing the app between verify
  and reset loses it and the user starts over.
- **LOW**: the 200 `{message}` is ignored; the app shows its own message and returns to
  Login.
- **Unverified**: the 200 itself, the "all sessions end" effect (web sessions included),
  whether a rejected password leaves a valid token usable, the 429 body, and the 401 the
  Swagger lists.

### POST /auth/mobile/google

Public. JSON body `{idToken, deviceId, platform}`, plus optional `deviceName` and
`appVersion`. Probed on 2026-10-25 with 16 harmless requests (invalid bodies and garbage
tokens). No real Google token was sent, so no account or session was touched.

- **HIGH**: Google sign-in is switched off on api-dev. Every request that passes body
  validation answers 503 `GOOGLE_AUTH_DISABLED` ("Google нэвтрэлт идэвхгүй байна"), whatever
  the token. Validation runs first, so a bad body is still a 400. So the 200 and 201 bodies,
  the invalid-token answer and all three 409 codes have never been seen, and a real login
  cannot be tried until the backend enables it.
- **HIGH**: the app cannot produce an `idToken` yet. There is no Google SDK
  (`google_sign_in`) in pubspec. The API call, the controller method and the module seam are
  done and tested with fakes, but `bootstrap()` passes no token source, so the Google button
  still says the service is not connected. Still needed: the plugin; the OAuth client ID the
  backend accepts as the token's audience (the SDK's `serverClientId` on Android, the client
  ID and URL scheme on iOS); and the Android signing fingerprints (SHA-1 and SHA-256, debug
  and release) registered for that client.
- **HIGH**: a Google token works once. A repeat is 409 `GOOGLE_TOKEN_REUSED`. If the
  response is lost after the server accepted the token, the same token cannot be sent again
  even though a session may exist server-side; the user has to take a new one. Nothing
  retries automatically and nothing caches the token: the app asks the SDK on every button
  press, and a test pins that a second attempt carries a different token.
- **MEDIUM**: 409 `GOOGLE_ACCOUNT_LINK_REQUIRED` means the email belongs to an existing
  account that is not a Gmail or verified Workspace address. The user must sign in with that
  account's password. The app has no linking flow and shows the server's text. 409
  `GOOGLE_IDENTITY_CONFLICT` means the Google identity is tied to another account.
- **MEDIUM**: cancelling must throw. The Google handler completing normally means "signed
  in" and opens Home, so the SDK wrapper has to throw an `AuthFailure` when the user cancels
  or the account picker fails.
- **MEDIUM**: request rules seen live. `platform` must be exactly `ANDROID` or `IOS`:
  `android` and `WEB` are 400, so browser and desktop builds cannot use this endpoint and
  the app refuses before sending. `deviceId` must be a UUID. `idToken` needs at least 1
  character (5,000 passed validation). `deviceName` allows 100 characters and `appVersion`
  40, and a `null` for either is a 400, so leave them out instead of sending null (the app
  sends neither). Unknown keys are ignored, unlike the strict query of `/schedule`.
- **MEDIUM**: 200 versus 201 and `isNewUser`. The Swagger shows `isNewUser: true` in both
  examples, the 200 one included. The app accepts both statuses, commits the session and
  reads neither the flag nor the status. Do not build onboarding on the examples.
- **MEDIUM**: the limit is 120 per 15 min (`ratelimit-policy: 120;w=900`), not the 10 per
  hour of password signin, and every response counts, 400s and 503s included. A foreign
  `Origin` is refused with 403 `CORS_DENIED` before the limiter (no rate-limit headers);
  `https://dev.dollsmanga.mn` passes.
- **LOW**: a garbage bearer is ignored (400, not 401), and the 400 carries `Cache-Control:
  private, no-store`. The app sends no bearer here anyway.
- **LOW**: the 400 body is the zod style with `path: ["body", field]` and English
  `details.issues[].message`, for example "Invalid UUID". The app shows that first issue, so
  such a failure would read in English; the app sends a valid UUID and platform, so users
  cannot reach it.
- **Unverified**: the 200 and 201 bodies, the invalid-token status and code (the Swagger
  says 400 for a bad token and 401 for a bad session), whether a Google sign-in ends the
  user's other mobile sessions the way password signin does, and the effect of the optional
  `deviceName` and `appVersion`.

### POST /auth/mobile/google/link

Needs the bearer. JSON body `{idToken, currentPassword}`; the answer is an empty 204 and no
new session. Probed on 2026-10-26 with 11 harmless requests (dummy values; no valid bearer
exists, so only the 401s and the 403 were reachable).

- **HIGH**: nothing past the 401 has been seen. No account exists for these checks, and
  authentication runs before validation (no bearer, or a bad one, is a 401 even for an empty
  body). So the 204, the password rule, the email match, the 400s and the three 409s are all
  unverified. Google is also switched off on the sibling endpoint (503
  `GOOGLE_AUTH_DISABLED`), so a well-formed request with a real bearer may well get that
  same 503. A throwaway account is needed to see more.
- **HIGH (handled)**: a 401 here can be a wrong password. The Swagger describes its 401 as
  "credentials or session invalid", so a wrong password may well be a 401 (signin's
  bad-credentials 401 has not been seen live either). Through the shared client any 401
  rotates the refresh token, resends the body and, on a second 401, signs the user out, and
  the resend could also burn the single-use Google token (409 `GOOGLE_TOKEN_REUSED`). The
  call is sent with `apiKeepSessionOn401Key`, so every 401 comes back untouched: no
  rotation, no resend, no sign-out (tests pin it for a password code and a token code). The
  cost: a token the server rejects but the clock still accepts, such as a phone clock
  running slow, fails with `ACCESS_TOKEN_INVALID` until another request refreshes it.
- **MEDIUM**: 204 is the only success. The app requires exactly 204, never parses the body,
  and treats any other 2xx as an error. No session is created, so the stored pair is
  untouched and the Google token is not kept.
- **MEDIUM**: the Google email must match the account's email. What a mismatch answers is
  unknown (a 400, or 409 `GOOGLE_ACCOUNT_LINK_REQUIRED`); the app shows the server's text.
  The account picker cannot be pinned to one email, so a user with several Google accounts
  can pick the wrong one, and a failed attempt may have spent the token, so every retry
  needs a new one.
- **MEDIUM**: wrong passwords. The visible limit is the shared 120 per 15 min
  (`ratelimit-policy: 120;w=900`), far looser than signin's 10 per hour. Each guess needs a
  fresh Google token, which slows guessing, but whether repeated wrong passwords lock the
  account, as at signin, is unknown.
- **MEDIUM**: a forgotten password goes through the existing reset flow. A successful reset
  ends every session, so the user lands on Login and signs in again before linking.
- **LOW**: the 401 bodies have no `status` key, like `/me`: `AUTH_REQUIRED` ("Нэвтрэх
  шаардлагатай") with no header, and `ACCESS_TOKEN_INVALID` ("Токен хүчингүй байна") for a
  bad token, a `Basic` scheme or an empty `Bearer`.
- **LOW**: the counter is shared with `/auth/mobile/google` (remaining fell 98, 97, 96
  across a request to each). A foreign `Origin` is 403 `CORS_DENIED` before anything, with
  no rate-limit headers; `https://dev.dollsmanga.mn` reaches the 401. `GET` is an HTML 404,
  and responses carry `Cache-Control: private, no-store`.
- **Unverified**: every answer past the 401, and a signed-in difference.

---

## Catalog

### GET /curation/home

Rechecked on 2026-10-26 with public GETs, deliberately invalid credentials, two browser
origins and a conditional GET. The real repository also passed a live smoke test. No real
token was used. The guest response had 3 `HERO`, 1 `LATEST_CHAPTER`, 3 `RECOMMENDED` and 0
`COMPLETED` rows; `NEW_RELEASE` was absent. All activation dates were null.

- **HIGH**: Home still waits for three requests (`curation/home`, `series`, `episodes/latest`).
  A failed dependency, malformed envelope, bad catalog row or invalid latest episode number
  fails the feed. A failed refresh now keeps the last successful catalog and sections intact;
  it cannot publish a partially parsed catalog. Explicit retry and pull-to-refresh reload it,
  with no automatic retry or substitution of demo content.
- **HIGH (web)**: `Origin: http://localhost:8080` answers 403 `CORS_DENIED`, before rate-limit
  headers. `https://dev.dollsmanga.mn` answers 200 with its origin echoed and credentials
  allowed. Native requests without an `Origin` answer 200. See the shared CORS warning above.
- **MEDIUM (fixed)**: the curation series projection omits `chatEnabled`, `isAdult`,
  `heroImageMode`, `characterImageUrl`, translator/editor/typesetter and access fields present
  in `GET /series`. Replacing that fuller record used to turn `chatEnabled: false` into the
  mapper's default `true` and erase the translator. The app now overlays the supplied curation
  fields onto the fresh catalog record, retaining omitted metadata. Reader access still rests
  on the server's episode checks, not the presence of a curated card.
- **MEDIUM (fixed)**: inactive, future and expired rows are excluded; malformed dates, absent
  series, blank identities/titles, mismatched `seriesId` and unusable status/genre metadata
  skip that row. Valid rows retain `position` order and each series occurs once per section.
  The window is evaluated on fetch using the device clock; crossing a boundary needs a
  refresh. Non-null schedules were tested with fakes, not seen live.
- **MEDIUM**: an invalid bearer, or a non-Bearer `Authorization: Basic ...`, is a 401
  `ACCESS_TOKEN_INVALID`, not a guest fallback. The optional-bearer client sends no token for
  a guest and uses the shared rotation/retry once for a signed-in user. A revoked session can
  show a home error until refresh/sign-out and a reload finish. Late previous-session answers
  are discarded, including an old home refresh completing after a new one.
- **LOW**: the response is the direct object `{sections: {...}}`, without `data`. A wrapper or
  an invalid section array is an error. Missing/empty `HERO`, `NEW_RELEASE`, `RECOMMENDED`
  and `COMPLETED` sections stay empty; the app does not invent those cards.
- **LOW**: the latest row combines curated series with the public `episodes/latest` feed,
  keeping episode UUIDs for Reader links. A curated series outside that endpoint's window,
  or with no chapters, appears without a chapter link and opens its detail instead. The
  embedded `series.episodes` projection is not a full chapter list or a chapter total.
- **LOW**: no parameters are needed or sent. `?limit=1&unknown=codex` still returned the same
  full body, so query keys cannot be used for pagination. Responses advertise the shared
  `500;w=900` rate limit, including invalid-token 401s; Home does not poll.
- **LOW**: the anonymous 200 has a weak `ETag` and no `Cache-Control`. Reusing its tag in
  `If-None-Match` returns 304 with no body, which the current Dio defaults treat as an error.
  The app sends no validators. Its memory cache resets on session and account-access changes;
  authenticated cache headers were not checked.
- **Unverified**: a valid signed-in/premium/under-age response and how its content differs,
  live non-null activation windows, and a real 429 response for this route. The success of
  authenticated refresh/retry and stale-session rejection is covered by fake HTTP tests.

### GET /series

Rechecked on 2026-10-26 with public GETs, individual and combined filters, an invalid bearer,
two browser origins and a conditional GET. The real repository also passed a live combined
search smoke test. Staging returned 3 published, non-adult, free series (4,605 response bytes).
No real bearer or account was used.

- **HIGH (fixed)**: search used to cache and notify listeners before converting nested status
  and genre metadata. A later parse failure could corrupt the shared catalog even though the
  search failed. It now parses the entire result before changing the cache. One malformed row
  still fails the whole search, but no partial result reaches Home or other cache readers.
- **HIGH (fixed)**: the search page previously retained rows after the repository reset for a
  session or account-access change. It now follows the catalog scope, discards its previous
  controller/query/filters and loads the new context. A late old response cannot restore the
  previous rows. Ordinary repository notifications and detail loads preserve the current query
  and do not trigger another list request.
- **MEDIUM**: the list is unpaginated. `?page=2&limit=1` returned the same 3 rows as the default
  request. A home refresh or search downloads the full matching list, and the size grows with
  the catalog. The app debounces typing for 300 ms and sends only `q`, `genre` and `status`.
  Genre-only browsing uses `GET /genres/{slug}/series`; combined text/status filters use this
  route, rather than filtering one genre page locally.
- **MEDIUM**: `q` is a case-insensitive substring match (`TEST2` found `test2`). The server
  does not trim it (a padded `test2` returned `[]`); the app trims it and omits an empty query.
  `%` and `_` act as wildcards and each matched all 3 rows. A user searching for either
  character will not get a literal-character search.
- **MEDIUM**: `genre` takes the case-sensitive slug (`test2`), not its UUID; the UUID and
  `TEST2` both returned `[]`. `status` takes the backend ID such as `status-ongoing`, not its
  display name. Unknown filters return an empty 200 rather than a validation error, so a wrong
  value looks like "no results". The app uses the real genre slugs and status IDs from their
  public metadata endpoints; the combined filter was checked live.
- **MEDIUM**: loading the catalog also waits on `genres` and `series-statuses`. A failed
  metadata request can therefore block a successful series list. Those menus are cached for
  the session, while series searches are fetched again. Retry uses the current search/filter
  values; errors keep backend text and never switch to demo data.
- **MEDIUM**: a bad bearer returns 401 `ACCESS_TOKEN_INVALID`, rather than a guest result.
  Guests send no bearer. Signed-in requests rotate and retry once, preserving the exact
  filters; another 401 fails the search and clears the rejected session instead of retrying
  anonymously. A 403 is shown as an access error; it does not trigger token rotation. These
  authenticated paths are covered with fakes, not a real account.
- **MEDIUM (web)**: localhost returns 403 `CORS_DENIED`, while
  `https://dev.dollsmanga.mn` and requests without `Origin` returned 200. A local browser
  cannot bypass the API's origin allow-list. See the shared CORS finding above.
- **LOW**: the response is a direct array. An unexpected envelope is an error, not an empty
  catalog. The app keeps server order and maps description, thumbnail/banner, artwork,
  views/followers, `isAdult` and `chatEnabled`. A row without status or genres is also supported
  as in the supplied schema. Rich artwork variants and palette mapping were tested with fakes;
  the live list had legacy `characterImageUrl` values but no `heroArtwork`.
- **LOW**: list rows embed only their latest episode and have no `_count`. That is not a
  chapter total. Cards hide an unknown chapter count and the absent rating rather than
  inventing them. Ask the backend for `_count.episodes` if a total is required.
- **LOW**: `publishStatus`, `isComingSoon`, `accessMode` and `freeChapterCount` are not used
  to grant access or change the card; a coming-soon row would look like a normal card. Opening
  the Reader still asks the episode API to check access.
- **LOW**: the anonymous 200 carries a weak `ETag` without `Cache-Control`. A matching
  `If-None-Match` produces an empty 304, which Dio treats as an error by default. The app sends
  no validators. Authenticated cache headers remain unverified.
- **Unverified**: a valid signed-in/premium/under-age response and its content differences,
  non-Latin search matching, a large catalog, real 429s and non-null live `heroArtwork`.
  Physical-device behavior and actual Firebase startup were not run; widget tests cover the
  catalog route and access-scope lifecycle.

### GET /series/{id}

Rechecked on 2026-10-26 using IDs from `GET /series`. The real repository's focused live
smoke test read all 3 staging series and their separate chapter metadata, and checked a
missing ID. A captured detail response was a direct object with `_count.episodes: 2`, no
embedded episodes and `heroArtwork: null`; its chapter endpoint returned the 2 real chapter
UUIDs. No real bearer was used and no comment, like or account was changed.

- **HIGH (fixed)**: a detail used to enter the shared series/detail/chapter caches and notify
  listeners before its nested status and genre metadata was parsed. A parse failure could
  therefore poison Home or another snapshot reader after a failed detail load. The complete
  detail is now parsed before any cache update. Failed refreshes leave confirmed metadata
  intact, and a later retry can fetch it again.
- **MEDIUM**: an unknown UUID, `not-a-uuid` and an upper-case spelling of an existing ID all
  return 404 `{"status":"error","message":"Series not found"}` without `code` or `details`.
  The app preserves that English message. Use the ID exactly as returned by the list; the
  client checks response identity rather than accepting a different series or silently
  normalizing an ID. The backend should localize the 404 and document its actual shape.
- **MEDIUM**: the detail screen waits for both `series/{id}` and every chapter metadata page
  from `episodes/series/{id}?page=1&limit=50`. A failed chapter request fails the detail even
  when the series object succeeded. This avoids presenting a failed chapter load as an empty
  chapter list. There is one metadata request plus at least one chapter request; 500 chapters
  means 11 API requests before the preview request described below. One malformed chapter
  or non-progressing page also fails the load.
- **MEDIUM**: successful metadata and chapter lists are cached by ID for the current session,
  without a TTL. Reopening Detail reuses that result, and a Home refresh does not evict it.
  New metadata or chapters can stay stale until a session/account-access reset or an explicit
  detail retry. Simultaneous callers share the same request. Session/access changes clear the
  caches and revalidate the screen; old content is hidden while loading or after a new denial,
  and a late previous-session response cannot restore it.
- **MEDIUM**: the overview automatically fetches its chosen first/resume chapter through
  `episodes/{id}` for the inline preview. That is an additional API request and can download
  page images before the user opens the full Reader. The request still checks access with the
  server; metadata alone never supplies or grants chapter pages. A preview failure has its
  own error/retry state. Selecting a chapter uses its real UUID from the chapter endpoint.
- **MEDIUM**: an invalid bearer returns 401 `ACCESS_TOKEN_INVALID`, not a guest fallback.
  Guests send no token; signed-in metadata and chapter requests use the optional-bearer
  client. Concurrent 401s share one token rotation and retry their original requests. A 403,
  404, 429 or 503 preserves the backend message, is not cached as a success and is not retried
  automatically. The screen's retry action requests the detail and chapters again.
- **MEDIUM (web)**: localhost returns 403 `CORS_DENIED`; `https://dev.dollsmanga.mn` and
  requests without `Origin` return 200. CORS refusals have no rate-limit headers. Other
  responses advertise the shared `500;w=900` counter, including 404s and invalid-token 401s.
- **LOW**: the success is the direct object, without `data`. An envelope, array or response
  belonging to another series is an error. Chapters come from their own endpoint; embedded
  episodes and `_count` are not used to manufacture a chapter list. Zero/fractional chapter
  numbers are retained, deleted/draft rows are excluded when flagged, and an empty chapter
  response stays empty.
- **LOW**: the response also carries `mangaDetailUiConfig`, its revision and its source. The
  app uses its existing detail layout and does not consume that server-driven configuration.
  Rich artwork/variant/palette mapping is supported, but the captured live sample's
  `heroArtwork` was null and used its legacy artwork URLs.
- **LOW**: the anonymous 200 has a weak `ETag` without `Cache-Control`. Sending its tag as
  `If-None-Match` returns an empty 304, which Dio treats as an error by default. The app sends
  no validators. Invalid-token 401s carry `Cache-Control: private, no-store`; valid signed-in
  cache headers were not checked.
- **Unverified**: valid signed-in/premium/under-age content differences, real locked-series
  behavior, non-null live `heroArtwork`, large chapter collections and this route's real 429.
  Physical-device behavior and an actual Firebase startup were not run. Fake HTTP and widget
  tests cover token rotation, malformed metadata, dependency errors, access changes and
  chapter navigation.

### GET /episodes/series/{id} (chapters)

Optional bearer. Checked live on 2026-10-26 with the 3 test series (1, 2 and 4 free chapters,
every one `PUBLISHED`, `isLocked: false`, `accessReason: SERIES_FREE`). The app reads it in
`allChapterRows` (50 per page) when a detail opens, together with `GET /series/{id}`.

- **HIGH**: always send both `page` and `limit`. With neither, the endpoint returns the legacy
  array, and its rows are different from the paginated ones. The array has `isDeleted`,
  `series` and the audio fields but no access flags and no `hasLiked`. The paginated object has
  `isLocked`, `isFreePreview`, `isPreview`, `accessReason` and `hasLiked` but no `isDeleted`.
  The app always sends `page=1&limit=50`, as the Swagger recommends, so it gets lock and like
  state. The array fallback in `allChapterRows` would silently lose both (chapters would be
  checked only when opened).
- **MEDIUM**: the two shapes also differ in order. The array is oldest first (`[1, 15]`) and
  the paginated object is newest first (`[15, 1]`). The app re-sorts by chapter number, so it
  does not depend on the server order.
- **MEDIUM**: the app requires the echoed `limit` to equal 50 and `hasNextPage` to equal
  `page < totalPages`; any mismatch fails the whole detail. The server falls back to 500 for a
  bad `limit` (0, -1, `abc`, empty), truncates a fractional one (`1.5` gives 1) and clamps
  anything above 500 to 500, so never ask for more than 500. Genre pages behave differently
  (fallback 24, cap 48).
- **MEDIUM**: `page` below 1, empty or not a number becomes 1 (`1.5` gives 1). A page past the
  end is a 200 with empty `items` and the **requested** page echoed, even `9007199254740991`
  (the genre route caps it at 1000000), so the app's echo check still passes there.
- **MEDIUM**: an unknown, malformed, space-padded or **upper-case** series id is a 404 with
  `{"status":"error","message":"Series not found"}`. The message is English and there is no
  `code` or `details`, unlike the Swagger example, and the app shows `message` as it is. UUIDs
  are case-sensitive here, so a deep link with an upper-case id fails; the server's own ids are
  lower-case.
- **MEDIUM**: this route does not ignore a bad `Authorization` header. A garbage bearer is a
  401 `{"message":"Токен хүчингүй байна","code":"ACCESS_TOKEN_INVALID"}` (no `status` field),
  and so is a `Basic` scheme, so a stale token cannot even read free chapters. Across all APIs
  #5 and #9 cover what the shared client does with a 401.
- **LOW**: the paginated rows have no `isDeleted`, so the app's `isDeleted != true` filter
  cannot act on them. The server must simply not return deleted chapters.
- **LOW**: an empty series returns `totalPages: 1`, not 0. A detail open fetches every chapter
  page (`ceil(chapters / 50)` requests; up to 500 per request is possible) and caches the
  result for the session.
- **LOW**: the app dedupes rows by id but never compares the collected rows with `total`. If
  chapters are added or removed while the pages load, a row can repeat (removed by the dedupe)
  or, after a delete, be skipped without any error.
- **LOW**: only a request with neither `page` nor `limit` gets the array (`?x=1` alone still
  does). `page=1` alone gives `limit: 500`, as the Swagger says, and `limit=50` alone gives
  page 1. The array is oldest first (12, 13) and the paginated object newest first (13, 12);
  both listed the same chapters on every series checked.
- **LOW**: `total` equals `_count.episodes` from `GET /series/{id}` for all 3 series (2, 1, 4),
  so the count a detail page shows and the chapters it lists agree today.
- **LOW**: rows are public data that includes `uploaderId` (an account UUID) and, in the array
  shape, the whole embedded `series`. Both shapes have `audio` (null here) and
  `audioRevision`; only the array adds `audioAssetId`, `audioLoop` and `audioDefaultVolume`.
- **LOW**: the weak `ETag` answers an empty 304 to a conditional GET; there is no
  `Cache-Control` and the app sends no validators. A trailing slash resolves, a POST is an
  HTML 404, and a browser origin that is not allow-listed gets 403 `CORS_DENIED`. A bearer-less
  call spends one of the shared 500 per 15 min.
- **Verified live (2026-10-26)**: the paginated envelope and echoes, `hasNextPage` equal to
  `page < totalPages`, a `limit=1` walk with the same chapters as `limit=50` and as the legacy
  array, `total` equal to the detail count, and an empty page past the end. Re-run with
  `flutter test --no-pub tool/catalog_api_smoke_test.dart --plain-name "chapter pages agree"`.
- **Unverified**: locked and premium states (every api-dev series is free), what a signed-in
  user sees in `hasLiked`, that drafts, scheduled and deleted chapters stay out of the list
  (none exist on api-dev), a series with more than 50 chapters, and the 429 body.

### GET /episodes/series/{id}/reader/{episodeNo}

Optional bearer. Checked live on 2026-10-26 on all 7 chapters of the 3 test series (4 to 96
pages each, every one free, `accessReason: SERIES_FREE`, `readerContextComplete: true`). The app
opens a chapter by number through `fetchEpisodeByNumber`: it fetches `GET /series/{id}` and
this route together and caches the result for the session.

- **HIGH**: the app ignores `mediaExpiresAt`. Nothing in `lib/` reads it. The Swagger says
  private media URLs are bearer capabilities that all expire at `mediaExpiresAt` and that the
  client must fetch this route again before then. The app keeps every opened chapter for the
  session (`_numberRequests`, `_chapters`), a failed page's retry button asks for the same URL
  again, and the only new request is the screen retry after a whole-chapter failure. Once
  premium or private chapters exist, a chapter reopened or read past the expiry will show
  "Хуудасны файл ачаалсангүй." on its pages until the app restarts or the session changes. Not
  seen on api-dev, which has no private media: all 7 chapters have plain `img.dollsmanga.mn`
  URLs without a query string, no `mediaExpiresAt` key and empty `readerVariants`. The fix is to
  parse the field, treat a cached chapter as stale shortly before it and fetch again on open
  (and for a long read).
- **HIGH**: age and premium gating rest entirely on a server 403 that was never seen. Every
  api-dev series is free and not adult. The Swagger names the codes `PREMIUM_REQUIRED` and
  `AGE_CONFIRMATION_REQUIRED`; the app does not branch on `code`, so both show the server's own
  message (for example "Premium шаардлагатай.") with a retry button and no sign-in, upgrade or
  age-confirmation step. The app never reads `series.isAdult` (the reader payload carries it),
  so if the server returned adult content with only a flag, nothing in the app would stop it. A
  403 is not a session problem: the shared client reacts only to a 401, so it does not refresh
  or sign the user out, as the Swagger requires.
- **MEDIUM**: the server parses the number like JavaScript's `Number()`. `15`, `15.0`, `015`,
  `+15`, `15.`, a space-padded `15`, `1e0`, `1e1` (chapter 10 once it exists; it did on the
  third series) and hex `0x1` all open that chapter. `.5`, `1,5`, `-0`, `-1`, `abc`, `NaN`,
  `Infinity`, `99999999999999999999` and a chapter that does not exist are 404. Chapter `0` and
  fractional chapters (`1.5`) have never existed on api-dev, so the Swagger's "0 or fractional"
  addresses were never opened. The app always sends its canonical label (`15`, `1.5`, `0`) and
  requires the response `number` and `seriesId` to equal the request, so a server that
  reformatted a fractional number would fail the load with "Серверийн хариуг уншиж чадсангүй.".
- **MEDIUM**: a missing chapter, an unknown series, an upper-case series id, `-1`, `abc`, `NaN`
  and `Infinity` all give the same English 404 `{"status":"error","message":"Episode not
  found"}` (no `code` or `details`, never a 400). The user cannot tell a missing series from a
  missing chapter.
- **MEDIUM**: the deep link route `/reader/:manga/number/:number` parses the number with Dart
  `num.tryParse`, which also accepts hex and exponents (`0x10` is 16, `1e1` is 10). A
  hand-edited link can open a different chapter than the one typed. Negative and non-finite
  values are refused before any request. The server is just as lenient, so the check that the
  response `number` equals the request is what catches a mismatch.
- **MEDIUM**: page parsing is strict. Each page needs a valid http(s) image URL and a positive
  width and height; one bad page fails the whole chapter. The image is picked from
  `readerImageUrl`, then `readerVariants`, then `optimizedImageUrl`, then `imageUrl`. All 7
  chapters on api-dev have `readerVariants: []` (`optimizationStatus` is `READY` or `SKIPPED`),
  so the variant selection has never run on live data.
- **MEDIUM**: the fallback order ends at the original `imageUrl`. On api-dev a `READY` page's
  reader image is 1.1 to 14.7 times smaller than the original (page 1: 561,612 bytes against
  2,800,316). A `SKIPPED` page has `optimizedImageUrl: null` and a `readerImageUrl` equal to the
  original (same bytes), so it costs full size; a page with no `readerImageUrl` and no variants
  at all (never seen) would too.
- **LOW**: do not log the media URLs: they may be bearer capabilities. The app has no
  `LogInterceptor`, `print` or `debugPrint` in `lib/`. `bootstrap()` sends Flutter errors to
  Crashlytics as fatal, and an image load failure's text includes the URL, so the reader keeps an
  `errorBuilder` on `Image.network` (`reader_page.dart`) and a failed page never reaches that
  handler. Keep that when pages are rebuilt, and do not add logging of responses.
- **LOW**: the payload is identical to `GET /episodes/{id}` for the same chapter (the same JSON,
  checked on chapter 1; the smoke test compares page ids and `readerRevision`). Pages arrive in
  `pageNumber` order and the app sorts them anyway. `readerRevision` and `readerContextComplete`
  are stored but nothing reads them. A bad bearer is a 401, not ignored.
- **LOW**: the response is `cache-control: private, no-store` (like `/schedule`, unlike the other
  catalog reads), yet it still carries a weak `ETag` and answers an empty 304 to a conditional
  GET. The app sends no validators. A 5-page chapter is about 4.4 KB and a 96-page chapter about
  67 KB in 0.36 s, because each page lists two or three image URLs and the reader URL repeats
  the optimized or the original one.
- **LOW**: the embedded series carries `isAdult` and `chatEnabled` as in the Swagger, plus
  `accessMode`, `coverStyle`, `creatorId`, `freeChapterCount`, `publishStatus` and
  `publishedAt`. The route also answers a trailing slash, 404s a POST (HTML) and gives a browser
  origin that is not allow-listed a 403 `CORS_DENIED`.
- **Verified live (2026-10-26)**: 200 and the object shape on every chapter, the response `id`,
  `seriesId` and `number` matching the chapter list, pages in `pageNumber` order with positive
  sizes and http(s) URLs, no `mediaExpiresAt` and a future one if it ever appears, and the same
  pages and `readerRevision` as `GET /episodes/{id}`. Re-run with
  `flutter test --no-pub tool/catalog_api_smoke_test.dart --plain-name "Reader episodes by number"`.
- **Unverified**: the 403 body and codes, locked and premium chapters, adult series, private
  media and `mediaExpiresAt`, `readerVariants` with data, chapter `0` and fractional chapters,
  a signed-in response, and the 429 body.

### GET /episodes/{id} (open a chapter)

Optional bearer. The same ReaderEpisode object as `GET /episodes/series/{id}/reader/{episodeNo}`
(identical JSON and the same `ETag` for chapter 1), so that section's media, gating and number
notes apply. Checked live on 2026-10-26 on all 7 chapters (4 to 96 pages, all free). The app uses
it for a chapter opened from a latest-chapters row or a link by id, and for the reader's next
chapter, always after the series detail is loaded.

- **HIGH**: the app ignores `mediaExpiresAt` here too (see the by-number section). The reader
  asks for the next chapter's manifest only when it is within two screens of the last loaded
  artwork, which spreads the requests out, and the continuation's retry does fetch again
  (`retryEpisode`); the per-page retry does not. Pages of a long chapter that load after the
  expiry will fail. api-dev has no private media, so this was not observed.
- **MEDIUM**: opening by id first loads the series detail (`GET /series/{id}` plus
  `ceil(chapters / 50)` chapter pages), one request after the other, and only then asks this
  route. If any of those fails, for example with a 429, the chapter does not open although this
  route would have answered. The by-number route runs them in parallel. Later chapters of the
  same series reuse the cached detail.
- **MEDIUM**: the app requires the response `id` and `seriesId` to equal what it asked for. A
  latest-chapters row whose series id differs from the chapter's own would fail with "Серверийн
  хариуг уншиж чадсангүй.".
- **MEDIUM**: one page with a bad URL or a non-positive size fails the whole chapter.
- **MEDIUM**: every wrong id is the same English 404 `{"status":"error","message":"Episode not
  found"}`: unknown, upper-case (UUIDs are case-sensitive), padded, malformed, `0`, 3,000
  characters long, or a series id. There is no `code` or `details`, unlike the Swagger example,
  and the app shows `message` as it is. A trailing slash and any query string are ignored (200).
- **MEDIUM**: the 403 `PREMIUM_REQUIRED` / `AGE_CONFIRMATION_REQUIRED` cases were never seen.
  The shared client reacts only to a 401, so a 403 does not refresh or sign out; the reader shows
  the server's message with a retry button and no sign-in, upgrade or age step.
- **LOW**: page image URLs contain literal spaces and parentheses (285 of 288 in the 96-page
  chapter; none are percent-encoded). `Uri.parse` encodes them and the CDN serves them (200
  `image/webp`, `cache-control: public, max-age=31536000, immutable`), but any custom image
  loader must encode them too.
- **LOW**: all media is on `img.dollsmanga.mn`, with no query string and no signature, so anyone
  holding a URL can fetch the image without a token. That will change for private media.
- **LOW**: `optimizationStatus` is `READY` or `SKIPPED`. A `SKIPPED` page has no
  `optimizedImageUrl` and its `readerImageUrl` is the original; a `READY` page's reader image is
  1.1 to 14.7 times smaller.
- **LOW**: the response is `cache-control: private, no-store` with a weak `ETag` that answers an
  empty 304; the app sends no validators. A garbage bearer is a 401 `ACCESS_TOKEN_INVALID` and so
  is a `Basic` scheme, a POST is an HTML 404, and a browser origin that is not allow-listed gets
  403 `CORS_DENIED`.
- **Verified live (2026-10-26)**: 200 and the object on every chapter, `id` and `seriesId`
  equal to the chapter row, the same page ids and `readerRevision` as the by-number route, and a
  404 through the app's own repository for an unknown id. Re-run with
  `flutter test --no-pub tool/catalog_api_smoke_test.dart --plain-name "Reader episodes by number"`.
- **Unverified**: locked and premium chapters, adult series, the 403 body and codes, private media
  and `mediaExpiresAt`, `readerVariants` with data, a signed-in response, and the 429 body.

### PUT /episodes/{id}/like

Bearer required. **No like was ever sent to api-dev:** it needs a login and would change staging
data, and no account was created. Checked live on 2026-10-26 without a token or with garbage
ones, so the 200 body and everything behind the auth check are unverified. The Reader's heart
(`EpisodeLikeButton`) and the double-tap like, in the Reader and in the manga detail page's inline
reader, call it through `setEpisodeLiked` with the desired state, never the POST toggle.

- **MEDIUM**: the app trusts the 200 body only if it matches exactly. `episodeId` and `seriesId`
  must equal the request, `liked` and `hasLiked` must both equal the state sent, and `likeCount`
  must be an integer of 0 or more. Anything else, for example `hasLiked` still holding the
  previous state, a missing field or a string count, is "Серверийн хариуг уншиж чадсангүй." and
  the heart keeps its old state even though the server may have applied the like. A second tap
  sends the same PUT, which is safe because PUT is idempotent.
- **MEDIUM**: the server checks the credential before anything else. With no token it is a 401
  `{"message":"Нэвтрэх шаардлагатай","code":"AUTH_REQUIRED"}`; with a garbage bearer or a
  `Basic` scheme it is a 401 `{"message":"Токен хүчингүй байна","code":"ACCESS_TOKEN_INVALID"}`.
  Neither body has a `status` key. A garbage token with a bad body (`{"liked":"yes"}`) or an
  unknown chapter id is still a 401, so the validation 400 and the chapter 404 were never seen.
- **MEDIUM**: a request body that is not valid JSON is a 500 `Серверийн алдаа гарлаа`, not a 400,
  even with a garbage token (the body parser runs before the auth check, and that 500 has no
  `ratelimit-*` headers). Valid JSON that is not an object, such as `null` or `""`, is a 500 too
  (seen on the POST route, which shares the parser); `{}` and an empty body pass. The app always
  sends an object through Dio, so only another client would hit it (question 37).
- **MEDIUM**: a 401 on a request that carried a bearer makes the shared client refresh the token
  and send the same PUT once more; a second 401 rejects the token. Resending is safe for a PUT.
  Across all APIs #9 covers what the client does with a 401 it cannot recover from.
- **LOW**: the app is login-gated in live mode: a signed-out session redirects every route to the
  login screen, so the heart is only reachable with a session. If the session ends mid-read, a
  like fails with `AuthFailure.expired` ("Нэвтрэх хугацаа дууссан. Дахин нэвтэрнэ үү.") before
  any request, and a test pins that no request is sent.
- **LOW**: the POST toggle exists (401 without a token). Repeating a POST flips the state, so it
  must not be used for the heart. `GET` and `DELETE` on this path are HTML 404 ("Cannot GET").
  A trailing slash on the PUT still reaches the auth check.
- **LOW**: the 401s are `cache-control: private, no-store` with a weak `ETag`, and each spends one
  of the shared 500 per 15 min requests (`ratelimit-policy: 500;w=900`). A 429 shows the server's
  message in a snackbar and keeps the last confirmed state and count.
- **LOW**: the CORS preflight for a web build is fine: from `https://dev.dollsmanga.mn` it is a
  204 with `PUT` allowed and `Content-Type, Authorization` as allowed headers; `localhost` gets
  403 `CORS_DENIED`.
- **LOW**: the app serialises its own taps. Identical choices in flight share one request,
  opposite choices run in order and the last wins, the button is disabled while a request is
  pending, the two double-tap likes only ever send `true` (and do nothing on a liked chapter), and a
  late response after a session change is discarded. Counts always come from the server.
- **Unverified**: the 200 body and `likeCount` semantics, the 400 for a non-boolean `liked`, the
  404 for an unknown chapter, whether a locked, premium, preview, draft or deleted chapter can be
  liked (and with what 403 code), the real `hasLiked` a signed-in user gets from the chapter
  list, whether `likeCount` agrees with the list rows, any per-user like limit, and the 429 body.

### POST /episodes/{id}/like (toggle)

Bearer required. **The app does not call it, by design:** the only like request in `lib/` is
`CatalogApi.like`, which sends a PUT, and the reels heart is local state with no request. The
Swagger recommends the PUT for the Flutter heart. Checked live on 2026-10-26 without a token or
with garbage ones, so nothing behind the auth check, including the toggle itself, was seen, and
no like was sent. Existing tests assert the method (`['PUT', 'PUT', 'PUT']`), and the test
harness answers a like only to a PUT.

- **MEDIUM**: a trap, not a bug. Each POST flips the state, so repeating one undoes it. A lost
  response, a timeout, a double tap or any resend after the server already handled the first
  request would leave the heart and the server disagreeing, and the app has no desired state to
  compare an answer with. The PUT, which sets a state, is safe to repeat; that is why the shared
  client may resend it after a token refresh. Do not switch the heart to POST, and do not add it
  to a retry path.
- **MEDIUM**: the app's acknowledgement check cannot be reused. `CatalogApi.like` requires
  `liked` and `hasLiked` to equal the state it asked for; a POST has no asked-for state, so the
  result would have to be taken from the response alone.
- **MEDIUM**: the credential is checked first, as for the PUT. No token is a 401
  `{"message":"Нэвтрэх шаардлагатай","code":"AUTH_REQUIRED"}`; a garbage bearer is a 401
  `{"message":"Токен хүчингүй байна","code":"ACCESS_TOKEN_INVALID"}`. A garbage token with `{}`,
  `{"liked":true}` or an unknown chapter id is still a 401. The Swagger lists no body and no 401,
  400 or 404 for this route, so whether a body is read at all, and what a missing chapter gives,
  are unknown.
- **MEDIUM**: the body parser can fail a POST that needs no body. With `Content-Type:
  application/json` and a garbage token, an empty body and `{}` reach the auth check (401), but
  `null`, `""` and malformed JSON are a 500 `Серверийн алдаа гарлаа`. `createApiDio` sets that
  content type on every request, so a client that sent a bare JSON literal would get a 500.
- **LOW**: the 401s are `cache-control: private, no-store` and each spends one of the shared 500
  per 15 min requests. The CORS preflight for `POST` from `https://dev.dollsmanga.mn` is a 204, and
  a trailing slash still reaches the auth check.
- **Unverified**: the 200 body, that it really flips (and by how much `likeCount` moves), two
  concurrent POSTs, whether it shares its record with the PUT (a PUT after a POST should simply set
  the state), and any 400, 403, 404 or 429 body.

### GET /episodes/latest

Rechecked on 2026-10-26. Anonymous GET returns a direct array, no `data` envelope:
7 published episodes across 3 series, 7,448 bytes, ordered by `publishedAt` descending.
An invalid bearer still returns the same 200. The app uses its public client with no
query, body or authorization, including while signed in (covered with fake auth).

- **Fixed**: explicit `isDeleted: true` and non-published rows are excluded. A supplied
  `seriesId` must match the embedded series ID; a conflicting pair fails before publishing
  cache changes. If `seriesId` is omitted, the embedded ID is used. This also prevents a
  duplicate chapterless curated card. Episode UUIDs are deduplicated without collapsing
  distinct chapters of one series, and zero/fractional chapter numbers are preserved.
- **Fixed**: Home's latest “More” grid used to discard chapter identities and show repeated
  series cards. It now uses episode keys and chapter labels, opens `GET /episodes/{id}`
  through Reader with that exact row's UUID, and returns to the latest section. A widget
  flow covers all 30 rows of a fake response, including opening the last one. Home's
  carousel deliberately shows at most 10; “More” shows the complete loaded group.
- **HIGH**: a malformed array, null embedded `series`, invalid `number` or conflicting
  series identity fails the whole Home refresh. Home also waits for `curation/home` and
  `series`; any dependency failure fails the group. The previous confirmed snapshot stays
  cached, but the screen shows the error. Backend 429/503 messages and explicit retry are
  covered; the app does not automatically retry a failed Home request or switch to demos.
- **MEDIUM**: curation determines display priority. Chapters of each selected
  `LATEST_CHAPTER` series appear first, then other endpoint rows in server order, so the
  UI is not globally ordered by publication time. A curated series without an episode
  gets a chapterless card that opens detail, even when the array is empty. Do not sort by
  chapter number: the live number 15 is older than several number 12 rows.
- **MEDIUM**: latest is public while curation and the series list accept an optional
  bearer. Its embedded series lacks `isAdult`, `chatEnabled`, `description` and `genres`,
  and it carries no chapter lock/access flags or pages. Existing full catalog metadata is
  retained when available. A visible card does not establish reading access: Reader still
  uses the optional-bearer episode endpoint. Live premium and age restrictions remain
  unverified.
- **MEDIUM**: latest rows remain in the Home snapshot until Home is refreshed or the
  session/access scope changes. Opening “More” uses that snapshot; its pull-to-refresh is
  currently available for the schedule section only. Publication, deletion or entitlement
  changes may leave a stale card that later returns 403/404 when opened.
- **LOW**: `limit=1&page=2&unknown=codex` is ignored and returns the same 7 IDs. There is no
  pagination or supported filter here; use `episodes/series/{seriesId}` for a series' full
  chapter list. One prolific series can occupy most of the latest 30.
- **LOW (web/cache)**: localhost origin returns 403 `CORS_DENIED`;
  `https://dev.dollsmanga.mn` is allowed. Headers advertise 500 requests per 900 seconds and
  a weak ETag, with no `Cache-Control`. A conditional request returns an empty 304; the app
  sends no validator and has no response-body cache, so do not add conditional headers
  without retaining the previous body.
- **Unverified**: the server's 30-row cap with more than 30 eligible episodes, tie ordering,
  server-side exclusion of drafts/deletions, authenticated premium/age behavior and
  physical-device behavior. The live sample has only 7 published rows and no access flags;
  429 was simulated rather than induced.

### GET /series-statuses

- **MEDIUM**: ids are slugs such as `status-ongoing`, not UUIDs like the Swagger example. The
  app treats ids as opaque strings; keep it that way.
- **MEDIUM**: the old three-value `MangaStatus` enum only knows "completed" and the default.
  Four of the six statuses (hiatus, dropped, caught-up, finished) used to read "Дуусаагүй" on
  list cards. Cards now show the backend name but keep the enum's badge colour.
- **LOW**: every status has the same colour, `#555B5F`, which is low-contrast text on the
  dark card, so the badge does not use it.
- **MEDIUM**: the dropdown lists all six statuses, but on api-dev only `status-ongoing`
  matches any series (3); the other five give an empty result. Unlike `/genres`, the endpoint
  does not hide statuses nobody uses, so most picks look like a dead end on test data.
- **MEDIUM**: the id is the filter value for `GET /series?status=<id>` and it is exact and
  case-sensitive. An unknown or upper-case id (`nope`, `STATUS-ONGOING`) is a 200 with `[]`,
  never a 400, so a stale or mistyped id looks like "no series" rather than an error. Always
  send the id the server returned, untouched.
- **MEDIUM**: the parser is strict. A row with a missing or blank `id` or `name` throws, and
  because the catalog loads `series`, `series-statuses` and `genres` together, one bad row
  blanks the whole catalog list. Softer fields do not fail: a bad `sortOrder` becomes 0, a
  missing `color` becomes `#777777`, and `isDefault` / `isCompleted` are true only for a real
  boolean `true`.
- **LOW**: `isCompleted` and `isDefault` drive the old `MangaStatus` enum (completed, then
  default = ongoing, otherwise incomplete). A new backend status that is neither stays
  "incomplete" for the badge colour, the Home status pill and the completed list
  (`manga_catalog_bridge.dart`), which are built on the enum.
- **LOW**: statuses are cached for the session and loaded together with the search, so a
  failure blanks the list. Series rows embed the same status object and cards read their
  label from it, so a status renamed on the server can show two names until the app restarts.
- **LOW**: the endpoint is public and takes no parameters. A garbage bearer still gets 200
  (it cannot sign the user out), and any query string (`?x=1&limit=0`) or a trailing slash
  is ignored with 200. A POST gets an HTML error page, not the JSON error body. The
  Swagger's 400 cannot be produced by the app, which sends none.
- **LOW**: 429 shares the 500 per 15 min counter (`ratelimit-limit: 500`, `ratelimit-policy:
  500;w=900`). The response has an ETag (conditional request answers an empty 304) but no
  `Cache-Control`; the app sends no validators and caches only successes, so a 429 is retried
  on the next catalog load. Browser origins that are not allow-listed get 403 `CORS_DENIED`
  like the other endpoints.
- **Verified live (2026-10-26)**: 200, direct array of six rows sorted by `sortOrder`, field
  types match the Swagger, ids unique, every series row's embedded status is in the list, and
  each id filters `series` to rows of that status only. Re-run with
  `flutter test --no-pub tool/catalog_api_smoke_test.dart --plain-name "series statuses"`.
- **Unverified**: how the backend orders ties in `sortOrder`, whether statuses with a custom
  colour ever appear (all six are `#555B5F`), and whether a deleted status is removed from
  existing series or only from this list.

### GET /genres

- **MEDIUM**: it hides genres that have no series (the legacy route lists them).
- **MEDIUM**: the parser is strict. `id`, `slug` and `name` must be non-blank strings and
  `count` an integer of 0 or more (`3.0` or `"3"` is rejected). One bad row fails the whole
  catalog load, because `series`, `series-statuses` and `genres` load together.
- **MEDIUM**: genres are cached for the session (one request per `sort`, successes only), so
  counts and new genres stay stale until a restart or session change. A failure blanks the
  list and is retried on the next catalog load.
- **MEDIUM**: the `slug` is the filter value for `GET /series?genre=<slug>` and
  `GET /genres/{slug}/series`. It is exact and case-sensitive: `TEST1`, ` test1` and an
  unknown slug all return a 200 with `[]` from `/series`, never an error. Send the slug the
  server returned, untouched.
- **MEDIUM**: `sort` is not provably honoured. `count`, `name`, `COUNT`, an empty value, a
  bad value and a repeated `sort` all return 200 with the same two rows, so a bad value
  never errors. api-dev has only two genres (`test1` 3, `test2` 1), and name order and
  count order give the same result for them. The Swagger does not say the direction either.
- **LOW**: changing the sort re-runs the whole catalog load, not just `genres`: the series
  list (or the genre page) is requested again plus `genres` for the new sort once. Each
  sort change costs about 2 of the shared 500 per 15 min requests; the first load costs 3.
- **LOW**: the endpoint is public. A garbage bearer still gets 200, and browser origins that
  are not allow-listed get 403 `CORS_DENIED`. The response has an ETag (a conditional request
  answers an empty 304) but no `Cache-Control`; the app sends no validators.
- **Verified live (2026-10-26)**: 200, direct array, field types match the Swagger, slugs
  unique, both `sort` values return the same slug set, counts are non-increasing under
  `sort=count`, and each `count` equals both `series?genre=<slug>` and the `total` of
  `genres/<slug>/series`. Re-run with
  `flutter test --no-pub tool/catalog_api_smoke_test.dart --plain-name "public genres"`.
- **Unverified**: that `sort=name` sorts at all (and how it collates Cyrillic), whether
  adult series are counted for guests, how a duplicate id or slug would behave, and what the
  list looks like with many genres (the chip row is one unbounded horizontal scroll).

### GET /genres/{slug}/series

- **HIGH**: the server clamps `limit` at 48 and echoes it, and the app requires the echo to
  equal its request. Never ask for more than 48 (the app uses 24) or every genre page fails.
- **MEDIUM**: the server sanitises the query instead of rejecting it: `page` below 1, empty or
  not a number becomes 1, `limit` below 1, empty or not a number becomes 24, a fractional
  `limit` is truncated (`1.5` gives 1), and an unknown, upper-case or empty `sort` becomes
  `popular`. `page` is also capped (`99999999999` is echoed as `1000000`), which the app's
  echo check would reject, but its own paging never gets near it. Bad values never error;
  they return other data.
- **MEDIUM**: an unknown, upper-case, space-padded or non-ASCII slug gives a 404 with
  `{"status":"error","message":"Төрөл олдсонгүй"}`. Slugs are case-sensitive. The body has no
  `code` or `details`, unlike the Swagger example, so do not branch on `code`; the app shows
  `message`.
- **MEDIUM**: the strict envelope check can fail a page the server thinks is fine. The app
  throws "Invalid genre page" unless `genre.slug`, `page` and `limit` echo the request,
  `items.length <= limit`, and `hasNextPage` (if present) equals `page < totalPages`. A
  backend that normalised the slug or capped `page` would blank the screen.
- **MEDIUM**: items are whole series records (about 1.6 KB each, with `genres` and the
  latest `episodes` row), so `limit=48` is roughly 77 KB per page. They have no `_count`,
  like `/series` rows (see `/series` above), so genre-page cards have no chapter total.
- **MEDIUM**: this route and `GET /series?genre=<slug>` list the same series in a different
  order (`popular` here, the default order there), and only this route is paginated. Adding a
  text query or a status in the catalog moves the screen from this route to the unpaginated
  one, so the order and the "load more" behaviour change with it.
- **LOW**: `sort=popular` is views descending (7, 2, 1 on api-dev) and `sort=latest` is
  `publishedAt` descending. Earlier notes that they gave the same order were wrong. Ties are
  untested; if the backend orders ties unstably, pages can overlap or skip. "Load more"
  drops a repeated id but cannot notice a skipped one.
- **LOW**: a page past the end is a 200 with empty `items`, `page` echoed as asked and
  `hasNextPage: false`. A genre with no series, reached by its slug (it is not in `/genres`),
  is a 200 with `items: []`, `total: 0`, `totalPages: 0`, which the app accepts.
- **LOW**: the route is public. A garbage bearer still gets 200, a browser origin that is
  not allow-listed gets 403 `CORS_DENIED`, and the response has an ETag (an empty 304 for
  a conditional request) but no `Cache-Control`; the app sends no validators. Every page
  costs one of the shared 500 per 15 min requests, and the first genre-only catalog load is
  three (this page, `series-statuses`, `genres`).
- **LOW**: outside the app's control: `/genres/test1//series` is an HTML 404 from Express
  ("Cannot GET"), a POST is an HTML 404, and a malformed percent-encoding in the slug
  (`%00`, `%E0%A4%A`) is an HTML 400 from Cloudflare. The app encodes the slug with
  `Uri.encodeComponent`, so it cannot send those. Scripts that use Python's default
  `Python-urllib` User-Agent get a Cloudflare 403 `error code: 1010`; curl and Dart pass.
- **Verified live (2026-10-26)**: 200 envelope and field types, a limit-2 walk of every
  listed genre with no overlap and as many ids as `count`, both sorts returning the same
  set, and a 404 for an unknown slug. Re-run with
  `flutter test --no-pub tool/catalog_api_smoke_test.dart --plain-name "genre pages walk"`.
- **Unverified**: 429 (never induced) and the Swagger's 400 (nothing the app can send
  produced one), tie ordering, adult-series gating for guests (every dev row has
  `isAdult: false`), and pages of real size (api-dev has 3 series in its biggest genre).

### GET /series/genres (legacy)

- **LOW**: nothing in the app calls it. The only callers are `CatalogApi.legacyGenres`, its
  wrapper `ApiMangaRepository.fetchLegacyGenres` (which is not on the `MangaRepository`
  interface, so no controller or screen can reach it), the `LegacyGenre` model, one offline
  test, one harness fixture and a bare call in the smoke tool. Prefer `/genres`; the Swagger
  describes this as an extra existing route and recommends `/genres` for choices and slugs.
- **MEDIUM**: rows have no `slug`, so a row cannot open a genre page. On api-dev the empty
  genre `test` happens to open at `/genres/test/series` because its slug equals its name,
  but that is test data. Never build a slug from `name`; real names (Cyrillic, spaces) need
  not match their slug, and the genre page 404s on a wrong slug.
- **LOW**: it lists genres with no series (`test`, `count: 0`) which `/genres` hides. For the
  others the `id` and `count` equal `/genres`. The order was alphabetical by name on api-dev
  (`test`, `test1`, `test2`) while `/genres` is by count; there is no `sort` parameter, so
  any query string is ignored (200), as is a trailing slash.
- **LOW**: the Swagger schema is untyped (`additionalProp1`), so the row shape
  `{id, name, count}` comes only from live data. The parser is strict (`id` and `name`
  non-blank, `count` an integer of 0 or more), so one bad row fails the call; no screen
  depends on it, so nothing can break today.
- **LOW**: public like the other catalog GETs. A garbage bearer still gets 200, a browser
  origin that is not allow-listed gets 403 `CORS_DENIED`, the response has an ETag (an empty
  304 for a conditional request) but no `Cache-Control`, and it spends the shared 500 per
  15 min counter. It is not shadowed by `/series/{id}` (`/series/genres/series` is an HTML
  404). A POST is an HTML 404.
- **Verified live (2026-10-26)**: 200 and direct array, and every `/genres` id has the same
  `count` here. Re-run with
  `flutter test --no-pub tool/catalog_api_smoke_test.dart --plain-name "public genres"`.
- **Unverified**: the Swagger's 400 and 429 (neither was seen), and what decides the order.
- **Option**: if compatibility with an old client is not needed, deleting the items in the
  first bullet removes the whole route from the app (one accessor, one model, one test, one
  fixture, one smoke call).

### GET /ranking

Public, `{success: true, data: [...]}`. Checked live on 2026-10-26: api-dev now has one reader
(earlier rounds saw an empty list): `{"id":"f0411d0b-…","name":"test","avatar":null,"points":13,
"level":2,"rank":1}`, 130 bytes. The app's own repository parses it
(`tool/catalog_api_smoke_test.dart`). The Rank tab asks for `limit=50`, reloads on
pull-to-refresh and has a retry button. `bootstrap()` installs the repository unconditionally,
so the tab is live even with `DOLLS_MOCK_CATALOG=true`.

- **HIGH**: the parser is strict. Any invalid row (empty name, negative points or level,
  non-integer rank or level), a duplicate id, or a duplicate rank (a tie) fails the whole
  leaderboard. Confirm how the backend ranks ties; the spec only says `rank=1` is first. An
  account whose `name` can be empty (question 38) would blank the tab for everyone.
- **HIGH**: with one reader, ties, the order of several rows and a real-sized list have still
  never been seen. Many readers with equal points is the normal case in real data.
- **MEDIUM**: the envelope is `{success, data}`, unlike the other endpoints. The app also
  requires `success == true`.
- **MEDIUM**: the server never validates `limit`, and the Swagger lists no 400. `0`, `-1`,
  `101`, `abc`, `1.5`, `1e2`, an empty value, a repeated key and an unsafe-integer value all
  return 200 with the reader. `0` and `-1` still return the reader, so they are replaced, not
  honoured. With one reader nothing shows whether `limit=1` truncates or `101` is capped; the
  smoke test asserts the cap once there are more readers. The app enforces 1–100 itself and
  rejects anything else without sending a request.
- **MEDIUM**: the list is not paged and the app asks for the top 50 (the Swagger's maximum is
  100). A reader below that never sees their neighbours. The footer card then comes from
  `GET /user/me` (points, level, rank) when the account snapshot has them, or from the row with
  the same `id` in this list. Two endpoints feed the screen, so rank and points can disagree,
  and the list fallback assumes ranking ids equal account ids, which was never checked (no
  login). With neither, the footer says "Таны байр энэ жагсаалтад алга."
- **MEDIUM**: the endpoint is public and returns reader UUIDs, names and avatars. Confirm
  that is intended.
- **LOW**: the Swagger types `avatar` as a string; the live row has `null`. Null, a relative
  path or anything that is not an absolute http(s) URL becomes the placeholder. `points` is an
  integer live; the app keeps a double and shows the floor, so a fractional score would be cut.
- **LOW**: a failure (no answer, 429, 5xx, an unreadable body) shows the server's message and a
  retry button; nothing retries by itself, and pull-to-refresh asks again. An empty list shows
  "Эрэмбийн мэдээлэл одоогоор алга." and never falls back to demo data.
- **LOW**: a garbage bearer still gets 200, and a trailing slash resolves. A browser origin that
  is not allow-listed gets 403 `CORS_DENIED`. The weak `ETag` answers an empty 304 to a
  conditional request, there is no `Cache-Control`, and a POST is an HTML 404. Every request
  spends one of the shared 500 per 15 min.
- **Verified live (2026-10-26)**: 200 and the envelope, the row types above, `rank` 1 first and
  the app's strict parser accepting the real row. Re-run with
  `flutter test --no-pub tool/catalog_api_smoke_test.dart --plain-name "reader ranking"`.
- **Unverified**: ties, several rows, the `limit` cap, whether `/user/me` and this list agree,
  that ranking ids are account ids, deleted or blocked accounts, and the 429 body.

### GET /schedule

Public, `?days=7` (7–30). Checked live on 2026-10-25 for 7, 8 and 30 days: consecutive dates
and `to` is the last day. `from` follows Ulaanbaatar, not UTC: at 16:00:21 UTC, while UTC
was still 2026-10-25, it was already 2026-10-26 (the exact second of the flip was not
captured). The app's own repository parsed the real 7- and 30-day responses
(`tool/catalog_api_smoke_test.dart`).

- **HIGH**: api-dev has no schedule rows. Every day of the 7-, 8- and 30-day responses has
  `items: []`, so the row shape (`id`, `description`, `series` with `id`, `title`,
  `thumbnail`, `isAdult`, `isAvailable`), the order, `isAvailable: false` announcements and
  the form of `thumbnail` come from the spec and have never been seen live. The app drops a
  row it cannot read (no id or title, a flag that is not a boolean) instead of failing the
  schedule, so a contract mismatch shows as missing tiles, not as an error.
- **HIGH (fixed)**: Calendar → Schedule never called this API. It grouped
  `Manga.nextRelease` by weekday, and the live mapper never sets `nextRelease`, so on the
  live catalogue every weekday was empty. Anything else that reads `nextRelease` still gets
  nothing from the API.
- **MEDIUM**: `days` is checked hard. The server needs `^[1-9]\d*$` and then 7–30. `days=`,
  a bare `days`, `07`, `+7`, `7.0`, `7.5`, `1e1`, `0x10`, a padded ` 7`, `NaN`, `Infinity`,
  a number above the safe integer range and a repeated `days=7&days=8` are all 400, and an
  empty `days=` does not fall back to the default 7. The app always sends one integer it has
  checked itself and requires exactly that many days back.
- **MEDIUM**: any other query key is a 400 (`unrecognized_keys`), and keys are
  case-sensitive: `from`, `limit`, `DAYS` and `days[]` all failed. Do not add cache-busting
  or tracking parameters. They are not needed: the response is `Cache-Control: no-store` and
  Cloudflare does not cache it (`cf-cache-status: DYNAMIC`). A lone empty key (`?&`) passed.
- **MEDIUM**: dates are Asia/Ulaanbaatar calendar days (UTC+8, no daylight saving). `from`
  is today there, so it can differ from the device's date; against UTC it is a day ahead
  from 16:00 to 24:00 UTC. The app keeps each date as a UTC-midnight value and labels the chips from it.
  Never parse a date-only string with `DateTime.parse` (that gives a device-local midnight)
  and never compare it with `DateTime.now()`. For the same reason there is no "today"
  marker: the device clock cannot tell which chip is today. The app ignores `timezone`.
- **MEDIUM**: the first day goes stale. The Calendar branch stays mounted while the user
  visits other tabs, so a schedule fetched yesterday still shows yesterday as its first chip
  until the user pulls to refresh, leaves and re-enters the Schedule section, or restarts.
  Nothing refreshes on app resume or at midnight.
- **MEDIUM**: order. Items come back by `sortOrder`, then id. The response carries neither,
  so the client cannot re-sort and must not: a title sort would undo the admin's order. Ties
  fall back to the id, which is arbitrary but stable.
- **MEDIUM**: `isAvailable: false` announces an unpublished series. The tile says "Тун
  удахгүй" and does not open the detail; if it did, `GET /series/{id}` would probably answer
  the English 404 "Series not found" (not tested). `isAvailable: true` is no promise of
  access either: the detail opens, but the Reader API answers premium and age with its own
  403, which has never been seen.
- **MEDIUM**: one series can be scheduled several times, on one day or across days.
  `item.id` is the row and `series.id` the series, so tiles are keyed by the row id.
- **MEDIUM**: the rate budget is shared with the other public reads (see "Across all APIs"
  #7). The section loads once per visit and on pull-to-refresh; nothing polls or retries by
  itself. A 429 shows the server text with a retry button. The 429 body was never seen.
- **LOW**: the response has `Cache-Control: no-store` and a weak `ETag`. A conditional GET
  with `If-None-Match` answers 304 with an empty body, and Dio treats 304 as an error with
  its default settings. The app never sends validators, so it never sees one; an HTTP cache
  layer added later must handle it.
- **LOW**: a garbage or non-Bearer `Authorization` header is ignored (200), unlike the
  optional-bearer endpoints that answer 401. The app uses the public client and sends no
  token anyway.
- **LOW**: the 400 body is the zod style: a Mongolian generic `message` and English
  `details.issues[].message`, for example "Too small: expected number to be >=7". Users
  cannot reach it because the app checks `days` first.
- **LOW**: `POST` and `PUT` give a non-JSON HTML 404 ("Cannot POST /api/schedule"). `HEAD`
  works, and a trailing slash or `/Schedule` also resolves. The app only sends `GET
  schedule`.
- **LOW**: `thumbnail` is used only when it is an absolute http(s) URL; anything else, a
  relative path included, becomes the placeholder. `description` is free text, shown on one
  line with an ellipsis, and blank counts as none. `isAdult` shows an "18+" badge. The
  public endpoint would return adult announcements to anonymous and under-age readers;
  confirm that is intended.
- **Unverified**: any real row, the 429 body, a signed-in difference, the size of a full
  30-day schedule, and that an admin change shows on the next GET (no admin access).

### GET /series/trending

Public, no parameters, no envelope: `{period: "7d", windowStart, windowEnd, generatedAt, items,
total, page, limit, totalPages}`. Checked live on 2026-10-26: the 3 test series came back with
1–4 views each, `windowEnd` equal to `generatedAt` and the window exactly 7 days. The app's own
repository parsed the real response (`tool/catalog_api_smoke_test.dart`). It feeds Home's
"Долоо хоногийн шилдэг 5 манга" strip.

- **HIGH (fixed)**: the strip never used this API. `rankingsProvider` served the bundled demo
  list, whose ids (`cloud-guardian`, `golden-crown` and so on) the live catalogue does not
  have, so on the live catalogue the strip and the weekly intro overlay were always empty. The
  week now comes from this endpoint; the bundled demo keeps its own list.
- **HIGH**: no backfill. `SeriesViewEvent` data starts when the feature went live, and a view
  counts once per user (or guest) per chapter, so the 7-day list is thin or empty for the first
  week. An empty list hides the strip (question 44).
- **MEDIUM**: Home keeps only the ids the catalogue snapshot holds (`GET /series`, the curated
  sections and the latest episodes), then takes the first five. A series that snapshot lacks,
  such as one `GET /series` does not list, is dropped and the next one moves up; fewer than
  five usable ids means a shorter strip. All 3 api-dev ids were in `GET /series` with the same
  title and thumbnail, and the smoke test asserts it. The card shows the catalogue's own title
  and cover, not the row's, so it matches the page it opens.
- **MEDIUM**: every query key is ignored, with no 400. `?period=30d&limit=1&page=2&x=1` and
  `?limit=abc&period=bogus` both answered 200 with `period: "7d"`, `limit: 10`, `page: 1` and
  the whole list, unlike `/schedule`, which rejects unknown keys. The app sends none. It also
  rejects any `period` other than `7d`, so a future server that honours the key cannot turn the
  "weekly" strip into a monthly one.
- **MEDIUM**: the Swagger example is slimmer than the endpoint. It shows `limit: 20` and rows of
  `id`, `title`, `thumbnail`, `banner`, `views`, `rank`, `periodViews`; the server answers
  `limit: 10` and whole series records (`description`, `status`, `genres`, `episodes`, `author`,
  `creatorId` and more), about 1.6 KB each, so about 16 KB uncompressed for 10 rows when Home
  reads three fields (question 43). Each row embeds an `episodes` array: one chapter per series
  here, and whether it is capped is unknown.
- **MEDIUM**: the server keeps its answer for 60 s: a request 2 s later returned the same
  `generatedAt` and `ETag`, and one 64 s later a new pair. There is no `Cache-Control` header, so
  only the Swagger says so. The app asks when Home is first built, on pull-to-refresh and on the
  retry button, and not again when the user leaves Home and returns; pulling twice within a
  minute gives the same list.
- **MEDIUM**: any failure (no answer, 429, 5xx, an unreadable body) hides the strip, and no
  message says why. A list that was already showing stays, because Riverpod keeps the previous
  value while a reload fails. Nothing retries by itself, so after a failure the strip stays away
  until the next pull-to-refresh, the Home retry button (shown only when the whole feed failed)
  or a restart. The request spends one of the 500 per 15 min of the shared public-read counter
  (see "Across all APIs" #7); a 403 from CORS does not.
- **MEDIUM**: the weekly intro overlay (the top 3 as a dialog) is decided on Home's first frame,
  before this request can finish, so after a cold start with live data it is skipped and only
  the strip shows. Switching tabs does not bring it back. The demo catalogue still shows it.
  Showing it late would open a dialog over whatever the user is doing; bringing it back needs a
  loading step first.
- **LOW**: the response carries a weak `ETag`. A conditional GET with the same tag answers 304
  with an empty body, and Dio treats 304 as an error with its default settings. The app never
  sends validators; an HTTP cache layer added later must handle it.
- **LOW**: a garbage `Bearer` and a non-Bearer `Authorization` header are ignored (200). A
  foreign `Origin` gets 403 `CORS_DENIED`; `https://dev.dollsmanga.mn` gets its origin echoed
  with credentials allowed. A trailing slash and `/series/Trending` also resolve.
- **LOW**: rows carry `isAdult`, and the endpoint is public, so adult series could reach
  anonymous and under-age readers if `GET /series` does not hide them. The cards do not read the
  flag; the reader route is said to enforce age with its own 403, which was never seen
  (questions 15 and 42).
- **LOW**: `rank`, `periodViews`, `views`, the window times and the counts are not read. Cards
  are numbered by position and the server's order is kept, so an unsorted answer would show a
  wrong order and not an error. A row without an id or a title is dropped, not the list. The
  row's `thumbnail` is parsed (an absolute http(s) URL, else empty) only because the ranking
  model needs a cover; the catalogue's cover is what shows.
- **Unverified**: a week with 10 or more series (only 3 exist, so the cap, the tie order by
  series id and a tie of `periodViews` were never seen), an adult row, the exact `periodViews`
  rule for guests against users, that unpublished and deleted chapters are left out, the 429
  body for this route, and a build of `bootstrap()` itself (it needs Firebase, so the
  `trendingRepositoryProvider` override is covered only by reading it).

### GET /series/ranking

Public, no envelope: `{period, windowStart, windowEnd, generatedAt, items, total, page, limit,
totalPages}`. Checked live on 2026-10-26 with the 3 test series. **The app does not call it.**
Home's weekly strip uses `GET /series/trending`, which is this endpoint with `period=7d`,
`page=1`, `limit=10` fixed: `trending` and `ranking?limit=10` returned the same `generatedAt`,
so they share one cached answer. `tool/catalog_api_smoke_test.dart` pins the contract below so a
future screen can rely on it.

- **MEDIUM**: no screen needs it yet. Home shows only the weekly top 5, and
  `RankingPeriod.month` / `.all` exist in the domain but are never rendered. A monthly or paged
  list needs a new repository (the trending one rejects any `period` other than `7d` on
  purpose) and a screen.
- **MEDIUM**: validation is strict, unlike `trending`, which ignores every key. `period` must be
  exactly `7d` or `30d` (`7D`, `1d`, `90d` and an empty value are 400). `page` and `limit` must
  match `^[1-9]\d*$`: `0`, `-1`, `1.5`, `abc` and an empty value are 400. `limit` has a maximum
  of **50** that the Swagger does not state (`limit=51` is 400; the default is 20). The offset
  `(page - 1) * limit` must be a safe integer: `page=9007199254740991` answers "Pagination
  offset is too large" and `9007199254740992` fails the integer check. Unknown keys are ignored
  (`?x=1` is 200). A client should validate before sending, as the genre route's does.
- **MEDIUM**: every 400 has the same body, whatever the cause: `{"status":"error","message":
  "Оруулсан мэдээллийг шалгана уу","code":"VALIDATION_ERROR","details":{"issues":[...]}}`. The
  `message` is a generic Mongolian line with no field name, and each `issues[]` entry
  (`path`, `code`, an English `message`) is a validator dump, not text for a user. `ApiFailure`
  already keeps `message`, `code` and `details`, so a screen can read `details.issues[].path`
  to tell which field failed.
- **MEDIUM**: the 30-day list will look like the 7-day list for a month. There is no backfill:
  on api-dev `7d` and `30d` returned the same 3 rows with the same `periodViews` (4, 2, 1). A
  "30 days" tab would show a week's data until `SeriesViewEvent` has 30 days behind it
  (question 44).
- **MEDIUM**: a page past the end is a 200 with `items: []`, `page` echoed as asked, and `total`
  and `totalPages` unchanged (`limit=1&page=4`: `total` 3, `totalPages` 3). Stop paging at
  `totalPages`, not on an empty page.
- **MEDIUM**: the answer is cached for 60 s, per query. Two requests 2 s apart returned the same
  `generatedAt`; `limit=2` and `period=30d` each got their own, and `?period=7d` shared the
  default entry. So page 1 and page 2 of one scroll can be computed up to a minute apart, and
  `generatedAt` differs between them. There is no `Cache-Control`; only the Swagger says 60 s.
- **MEDIUM**: rows are whole series records (about 1.6 KB each, with `genres`, `episodes`,
  `status` and `creatorId`), not the Swagger's `id, title, thumbnail, banner, views, rank,
  periodViews`: 4858 bytes for 3 rows, so `limit=50` is about 80 KB (question 43).
- **LOW**: the windows are as documented. `7d` is exactly 168 h and `30d` exactly 720 h, both
  ending at `generatedAt` (= `windowEnd`), in UTC with milliseconds. `windowEnd` is exclusive.
- **LOW**: order and `rank` are as documented on 3 rows: `periodViews` descending (4, 2, 1),
  `rank` 1, 2, 3, and `rank` continues across pages (`limit=1&page=2` is rank 2). `views` is the
  all-time counter (7, 2, 1) and is not the sort key.
- **LOW**: every ranked id is also in `GET /series` (the smoke test asserts the id; the title
  and cover were not compared).
- **LOW**: public like the other catalog GETs. A garbage bearer still gets 200; a browser origin
  that is not allow-listed gets 403 `CORS_DENIED`; a trailing slash resolves; a POST is an HTML
  404. The weak `ETag` answers an empty 304 to a conditional GET. Every request, including a 400,
  carries the shared `ratelimit-*` headers (500 per 15 min).
- **Unverified**: the tie order (series id ascending) and the exclusion of drafts, deleted
  chapters, future posts and series with no views, because api-dev has only 3 published series
  and no ties; the one-view-per-reader-per-chapter rule and the separate guest and user
  identities (reading a chapter would add a real view event to staging, so it was not done); the
  429 body; the exact largest `page` the offset check allows; and a page of real size.

---

## Home comments

### GET /comments/home

Checked on 2026-10-26 using public GETs only. The endpoint and the real adapter return
`{"status":"success","data":{"comments":[],"nextCursor":null}}` on staging, including with
`limit=1`, `limit=50` and an invalid bearer. No comment, reaction or admin selection was
created or changed.

- **HIGH: no selected rows were available live.** The documented selection rules exclude
  replies, deleted comments/chapters, unpublished content and adult series. The response
  projection does not carry enough flags to independently verify all those rules in the app;
  the server must enforce them. Nonempty rows, order preservation and defensive row checks
  are tested with fakes, not the server's full filtering. An empty selection hides Home's reader
  notes and never falls back to general comments or demo content.
- **MEDIUM**: `cursor` must be a nonempty UUID. An empty or malformed value is 400
  `VALIDATION_ERROR`; a valid UUID naming no comment is 400 with
  `message: "Cursor comment олдсонгүй"` and no `code`. If a cursor comment disappears while
  paging, Retry starts from page one. Other failed next pages retain the confirmed notes and
  cursor, and retry that page. Repeated cursors and cursor cycles are rejected locally.
- **MEDIUM**: the accepted `limit` range is 1–50. Zero, 51 and `abc` return 400 with the generic
  Mongolian validation message and English `details.issues` text. The app asks for 20, checks
  the range and UUID before sending, and leaves out the first-page cursor entirely. An
  unknown query key was ignored, so it cannot be used as an extra filter.
- **MEDIUM (web)**: `Origin: http://localhost:8080` returns 403 `CORS_DENIED` without rate-limit
  headers. `https://dev.dollsmanga.mn` returns 200 with its origin echoed; a request without
  `Origin` also returns 200. Local browser development needs an allow-listed origin.
- **MEDIUM**: `user.id` is an identity, not a public profile response. Home retains the real
  ID, name and avatar, but tapping a live note's avatar shows the existing availability
  message rather than opening a mock profile. A separate public-profile API is still needed.
- **LOW**: this endpoint requires the `status: success` / `data` envelope, a comments array
  and an explicit nullable UUID `nextCursor`. A malformed envelope is an error, not an empty
  success. A malformed display row is skipped while usable rows keep server order. Pages
  deduplicate comment IDs; `nextCursor: null` stops paging. The app does not re-sort by ID or
  fetch all pages automatically.
- **LOW**: `user.avatar` is the profile image and `series.posterImage` is the series cover.
  Both remain null when absent, and invalid/non-absolute image URLs use the existing missing
  image UI. Home uses this endpoint's title and cover even when its series is absent from
  the catalog snapshot. Series targets open Detail's comments tab; episode targets open the
  exact Reader chapter. It does not scroll to or highlight the selected comment.
- **LOW**: ISO `createdAt` values are kept as UTC instants. The existing Mongolian formatter
  computes relative time when the note renders; after seven days it shows a local calendar
  date. There is no separate timer to keep labels ticking while the screen stays still.
- **LOW**: a garbage bearer is ignored (200). The app uses a public client with no bearer,
  so reading this feed cannot trigger token refresh or sign-out. It loads when Home is built,
  on explicit retry/pull-to-refresh and when the user asks for another page; it does not poll.
  Responses advertise the shared `500;w=900` counter. A 429 message is shown without an
  automatic retry. Comment loading/errors do not replace loaded catalog cards with skeletons
  or fail the catalog. A failed reload keeps the previous notes with an error; a successful
  empty selection clears them.
- **LOW**: the anonymous 200 has a weak `ETag` and no `Cache-Control`. A matching
  `If-None-Match` returns 304 with no body, which the current Dio defaults treat as an error.
  The app sends no validators.
- **Unverified**: a nonempty live selection, real next-page cursors, ties in `createdAt`, all
  publication/deletion/age filters, non-null live image URLs, and a real 429 for this route.
  Physical-device behavior and an actual Firebase startup were not run; widget tests and
  source inspection cover Home and its bootstrap provider wiring.

---

## Account

### GET /user/me (profile)

Bearer required. Checked live on 2026-10-26 **without a token or with garbage ones only**: no
account exists, so no profile was ever read, and `PATCH` was not tried with a valid token.
**The app does not call it by default.** `AppConfig.useMockAccountData` defaults to `true`, and
`.github/workflows/staging.yml` sets `DOLLS_MOCK_ACCOUNT_DATA: "true"` itself, so builds show local
sample data (labelled "Жишээ өгөгдөл · өөрчлөлтүүд серверт илгээгдэхгүй.") and send no profile,
bookmark, avatar or age request. The live adapter, `ApiAccountRepository`, is written and tested
against provisional fixtures; the README says to switch it on with `DOLLS_MOCK_ACCOUNT_DATA=false`
only after the GET fixtures are confirmed. Profile fields are `name`, `avatar`, `points`, `level`,
`rank`, `premiumUntil`, `premiumDaysLeft`, `ageConfirmedAt`, `bookmarkPreview`, `historyPreview`.

- **HIGH**: the real response has never been seen. The Swagger names the fields but shows no schema,
  example or types, so the parser rests on fixtures. Turning the flag on without a real sample is
  the main risk of this endpoint.
- **HIGH**: the parser is strict, and one bad value fails the whole profile. Checked on 2026-10-26
  with the real `AccountProfile.fromJson`. These throw: a blank or `null` `name`; `rank` of `0`,
  below 1 or a double (`1.0`); `level` below 0; `premiumDaysLeft` negative or fractional; `points`
  that is not a number (`"13"`); `premiumUntil` or `ageConfirmedAt` that is an empty string or a
  number; a preview that is a map without `items` (`{data: []}`); a preview row with no valid
  series UUID (a deleted series, `series: null`) or a negative history `number`. These pass: `null`
  for `rank`, `level`, `points`, `premiumUntil`, `premiumDaysLeft`, `ageConfirmedAt` and both
  previews, a fractional `points`, `{items: [...]}` previews, and any extra key. Likely real-data
  hits: an unranked reader (`rank: 0`?), expired premium (negative days?), an account with an empty
  name (question 38), a bookmark of a removed series.
- **MEDIUM**: a failure shows only "Серверийн хариуг уншиж чадсангүй." with a "Дахин ачаалах" button;
  no field is named. The profile then stays empty, the Rank footer falls back to the row in the
  list, and the chat user keeps the `/auth/mobile/me` name with no avatar.
- **MEDIUM**: the profile `id` must equal the signed-in account's id, or it is rejected ("Profile
  identity mismatch"). That `/user/me`, `/auth/mobile/me` and the `/ranking` row all use the same
  id was never checked, and the Rank footer's list fallback relies on it.
- **MEDIUM**: the profile loads once per session, when the account is bound at launch or on a user
  change, and again only from the retry button after a failure. There is no pull-to-refresh and no
  polling, so points, level, rank and the server-computed `premiumDaysLeft` stay as first loaded
  until the app restarts or the user signs in again. If a reload shows a different `premiumUntil`
  or `ageConfirmedAt`, the catalog and Reader caches are reset so access is checked again.
- **MEDIUM**: renaming (`PATCH /user/me`) has its own section below.
- **LOW**: the credential is checked first. No token is a 401 `AUTH_REQUIRED`; a garbage bearer, a
  `Basic` scheme and a lower-case `bearer` are a 401 `ACCESS_TOKEN_INVALID`; neither body has a
  `status` key. A trailing slash still reaches the auth check, `POST` and `DELETE` are HTML 404
  ("Cannot POST"), malformed JSON on `PATCH` is a 500 `Серверийн алдаа гарлаа`, and the CORS
  preflight for `PATCH` from `https://dev.dollsmanga.mn` is a 204.
- **LOW**: the 401s are `cache-control: private, no-store` and each spends one of the shared 500
  per 15 min requests.
- **Unverified**: everything behind the login: the 200 body and its types, `rank` and
  `premiumDaysLeft` for an unranked reader or an expired plan, the preview row shapes, whether
  `bookmarkPreview` agrees with `GET /user/bookmarks`, the `PATCH` 400 and its length rule, and the
  429 body.

### PATCH /user/me (rename)

Bearer required. Checked live on 2026-10-26 **without a valid token only**: a rename needs a login
and would change staging data, so none was sent and the 200 body was never seen. **Default builds
never send it.** With `DOLLS_MOCK_ACCOUNT_DATA` at its default of `true`, `MockAccountRepository`
changes only the local profile row, so the name the server holds (and shows in comments, the
ranking and `/auth/mobile/me`) does not change. The live path, `ApiAccountRepository.rename`, runs
only with `DOLLS_MOCK_ACCOUNT_DATA=false`. The Swagger documents just a 200 "Profile updated" for
a `{name}` body, with no response schema and no 400, 401 or 409.

- **MEDIUM**: the 2 to 50 rule is applied by the app before any request, in the controller, the
  repository and the mock, as `trim()` and then `runes.length`. The server's unit and trimming
  are unknown, so the two can disagree in either direction. By UTF-16 units 26 emoji count 52 and
  the server could answer 400 for a name the app accepts; by grapheme clusters a flag or a
  family emoji counts 1 where the app counts several, so the server could reject a name the app
  accepts, or accept one the app refuses. The server's `message` is shown as it is. The app does
  no normalisation: it sends the trimmed text, with inner spaces, newlines and combining marks
  kept.
- **MEDIUM**: whether a name must be unique, may contain markup or control characters, is
  filtered, or can be changed only so often is unknown. A 400, 409 or 429 would show the server's
  own message in the Studio and keep the editor open; nothing in the app branches on `code`.
- **MEDIUM**: the response is trusted only if its `id` equals the signed-in account's id
  ("Account identity mismatch" otherwise) and `name` is a non-blank string; `avatar` may be missing.
  After success `account.data.identity` is replaced, and Settings, the profile page and the chat
  user all prefer that name over the older one from `/auth/mobile/me`, which is read only at launch.
- **MEDIUM**: all account changes (rename, avatar, age) run in one queue, so a rename waits behind
  an avatar upload. Profile Studio's Save renames first, then uploads the avatar. If the upload
  fails the name is already saved, the editor stays open, and a second Save does not send the name
  again because it now equals the account's name.
- **LOW**: a rename acknowledged while the first profile GET is still in flight makes the app
  discard that GET entirely (checked with a throwaway test on 2026-10-26). The profile then has only
  `id`, `name` and `avatar`: points, level, rank, premium and the previews are `null`, `error` stays
  empty so no retry button appears, and they stay empty until the app restarts or the user signs
  in again. It needs a save within about the first second of a session.
- **LOW**: a 401 makes the shared client refresh the token once and send the same PATCH again;
  that is safe for a rename because it sets the same name. A request queued before an account
  switch is refused with "Нэвтрэх төлөв өөрчлөгдсөн".
- **LOW**: the credential is checked before the body, so a garbage token with `{"name":"a"}` is a
  401 `ACCESS_TOKEN_INVALID`, and with no token a 401 `AUTH_REQUIRED`; the name 400 was never seen.
  Malformed JSON is a 500 `Серверийн алдаа гарлаа`. The CORS preflight for `PATCH` from
  `https://dev.dollsmanga.mn` is a 204. Each request, including a 401, spends one of the shared
  500 per 15 min requests.
- **Unverified**: the 200 body, the rename's length unit and trimming, uniqueness and content
  rules, any rename limit, the 400, 409 and 429 bodies, and whether a rename also changes the
  author name on comments already posted.

### POST /user/me/avatar/presign (avatar upload ticket)

Bearer required. Step 1 of three: this call returns `{uploadUrl, url, objectKey}`; step 2 is a
binary `PUT` to `uploadUrl` with `Content-Type` equal to the `mimeType`, with no API bearer; step 3
is `PATCH /user/me/avatar` with `avatarUrl` set to the presign `url`. The ticket is valid for 5
minutes. Checked live on 2026-10-26 **without a valid token only**: no ticket was issued and no
file was uploaded, so the whole chain has never run against a server. Default builds do not send
it: with `DOLLS_MOCK_ACCOUNT_DATA=true` the mock repository hands out fake
`storage.mock.invalid` tickets and keeps the picked image on the device. The live path,
`ApiAccountRepository`, runs only with `DOLLS_MOCK_ACCOUNT_DATA=false`.

- **HIGH**: nothing behind the login is verified. The Swagger gives only three strings back, and
  its own example pairs `avatar.png` with `image/jpeg`. It does not say which MIME types are
  allowed, whether the name must match the type, or any size limit.
- **MEDIUM**: the app decides the type itself, from the file's first bytes: JPEG, PNG, WEBP and GIF
  pass and anything else is refused with "JPEG, PNG, WEBP эсвэл GIF зураг сонгоно уу.". It sends
  `fileName: avatar.<jpg|png|webp|gif>` (never the real file name) and the matching `image/*` type.
  If the server allows fewer types (for example no GIF), the app has already accepted the file and
  the 400's `message` is shown as it is.
- **MEDIUM**: the app has no size limit of its own. The picker caps dimensions and quality
  (2048 px at quality 88 on a device, 1024 px at 75 on the web), the presign request carries no
  size, and whether the picker shrinks a GIF was not tested. Any non-2xx reply from storage (an
  expired URL, a file that is too large, a `Content-Type` that does not match what was signed)
  becomes the same message, "Аватар зургийг байршуулж чадсангүй. Дахин оролдоно уу.", so the
  user and the logs cannot tell them apart.
- **MEDIUM**: the ticket's clock is the app's. `expiresAt` is the moment the request started plus 5
  minutes, so it is a little early, and it is checked only before the PUT ("Зураг байршуулах
  хугацаа дууссан"). A slow upload that starts near the end is not cut off by the app; whether
  storage checks the expiry when the request starts or ends is unknown.
- **MEDIUM**: every attempt asks for a new ticket. If the PUT works and the final PATCH fails,
  the uploaded file stays in storage unreferenced and a retry uploads it again. The app ignores
  `objectKey`, and no cleanup route is documented.
- **MEDIUM**: the signed URLs are credentials, and the app treats them as such: both must be
  `https` with a host and no user info; `AvatarTicket.toString()` is redacted; error text never
  contains a URL; the storage request goes through a separate Dio client that refuses to start if
  it carries an `Authorization` header; redirects are off; and the body is sent with the exact
  `Content-Type` and an explicit `Content-Length`. A PATCH is sent only after a successful PUT, and
  sign-out during the upload stops it (both covered by tests). Keep request and response logging off.
- **LOW**: the API's CSP lists `https://*.r2.cloudflarestorage.com` for images and connections, so
  the storage is probably Cloudflare R2 (a guess). If so, a web build needs CORS rules on the bucket
  that allow `PUT` with a `Content-Type` header from the app's origin, and a browser cannot set
  `Content-Length` itself. Mobile builds are not affected. Not testable without a ticket.
- **LOW**: the credential is checked first. No token is a 401 `AUTH_REQUIRED`; a garbage bearer is
  a 401 `ACCESS_TOKEN_INVALID`, even with a non-image `mimeType` or no body, so the 400 for a bad
  `fileName` or `mimeType` was never seen. Malformed JSON is a 500 `Серверийн алдаа гарлаа`. `GET`
  and `PUT` are HTML 404s, a trailing slash reaches the auth check, and the CORS preflight for
  `POST` from `https://dev.dollsmanga.mn` is a 204.
- **LOW**: after a 401 the shared client refreshes the token and sends the same request once more,
  which is what the Swagger asks for and is harmless here, because a ticket has no side effect
  until it is used. An avatar costs two API requests from the shared 500 per 15 min counter (the
  401s count too), and each retry costs two more.
- **Unverified**: the 200 body and the ticket's real lifetime, allowed types and size, whether
  storage accepts the app's PUT (headers, CORS, signed `Content-Type`), the 400, 429 and storage
  error bodies, whether the `url` is on the same host as the other media, and whether unused uploads
  are ever deleted.

### PATCH /user/me/avatar (save the uploaded avatar)

Bearer required. Step 3 of the avatar flow: the app sends `{"avatarUrl": <the presign "url">}`
unchanged after the storage PUT succeeded, and expects `{id, name, avatar}` back. The Swagger says
only a URL under the caller's own avatar storage path is accepted. Checked live on 2026-10-26
**without a valid token only**, so nothing was saved. Default builds do not send it: the mock
`saveAvatar` just maps the fake URL back to the locally picked image. The live path runs only with
`DOLLS_MOCK_ACCOUNT_DATA=false`.

- **HIGH**: nothing behind the login is verified: the ownership rule, whether the server checks that
  the file exists, the 200 body and the 400 text. The app never builds the URL itself, it only
  forwards the one the server issued, so a correct server should accept every URL the app sends.
- **MEDIUM**: the app trusts the 200 loosely (checked with the real controller on 2026-10-26). It
  never compares `avatar` with the URL it sent. A `null`, missing or empty `avatar` is reported as
  success with an empty avatar and leaves `identity.avatar` null; a different URL is stored as it
  is, and so is non-URL text. So a server that silently ignores the URL would look like a success.
- **MEDIUM**: the same 200 is rejected with "Серверийн хариуг уншиж чадсангүй." if `id` is not the
  signed-in account's or `name` is blank, although the server may already have saved the avatar.
  The user sees a failure and the next try uploads the image again. An account with an empty name
  (question 38) could never finish an avatar change without that error.
- **MEDIUM**: an avatar can be replaced but never removed. The Swagger has no clear or delete call,
  `DELETE`, `POST`, `PUT` and `GET` on this path are HTML 404s, and the Studio only offers picking a
  new image. What `avatarUrl: null` or an empty string does is unknown.
- **MEDIUM**: a reused URL would keep the old picture. The CDN serves page images with
  `cache-control: public, max-age=31536000, immutable` and Flutter caches images by URL. If a new
  upload ever gets the same `url` as the old one, clients and the CDN keep showing the old image,
  and the app cannot tell. Every presign `url` has to be unique per upload (the mock numbers them).
  The avatar host and its headers were not seen.
- **MEDIUM**: a failure here repeats the whole sequence. The Studio remembers finished uploads only
  after this PATCH succeeds, so after a 429 or a 5xx on this step the next Save asks for a new
  ticket and uploads the image again, even though the old ticket would still be valid for a few
  minutes, and each try leaves an unused file in storage.
- **LOW**: a 401 makes the shared client refresh the token and send the same body once more, which
  is safe because it sets the same URL. A sign-out or user switch during the upload stops this
  PATCH from being sent (covered by a test), and the PATCH carries the expected user id so a late
  token for another account is refused.
- **LOW**: the credential is checked before the body. No token is a 401 `AUTH_REQUIRED`; a garbage
  bearer is a 401 `ACCESS_TOKEN_INVALID`, even with a foreign host (`https://evil.example/x.png`) or
  `avatarUrl: null`, so the 400 for a URL outside the user's storage path was never seen. Malformed
  JSON is a 500 `Серверийн алдаа гарлаа`. The CORS preflight for `PATCH` is a 204, the 401s are
  `cache-control: private, no-store`, and each request spends one of the shared 500 per 15 min.
- **Unverified**: the 200 body, the ownership and existence checks, the 400, 429 and error codes,
  what `avatarUrl: null` does, whether the saved `avatar` equals the sent URL, whether a new
  upload gets a new URL, and how soon the saved avatar shows in `GET /ranking`, comments and chat.

### POST /user/me/confirm-age (18+ confirmation)

Bearer required, no body; it answers `{"ageConfirmedAt": <timestamp>}`. The app calls it only after
the user taps "Би 18 нас хүрсэн" in a dialog that asks "Та 18 нас хүрсэн гэдгээ баталж байна уу?":
`AccountController.setAgeConfirmed(true)` throws without `consent: true`, and a test checks that no
request goes out without it. Checked live on 2026-10-26 **without a valid token only**, so the 200
body and what the confirmation unlocks were never seen. Default builds do not send it: the mock
stores a device-clock timestamp locally, and the docs note that this cannot unlock anything the real
Reader server restricts. The live path runs only with `DOLLS_MOCK_ACCOUNT_DATA=false`.

- **HIGH**: the gating itself is unverified. Every series on api-dev has `isAdult: false` and every
  chapter is free, so what a confirmation unlocks, and what the Reader's 403
  `AGE_CONFIRMATION_REQUIRED` looks like, were never seen. The app takes the new timestamp from this
  response, not from a reload of the profile.
- **MEDIUM**: the Swagger says the database field may not be migrated yet, in which case a 200 can
  carry `"ageConfirmedAt": null`. The app treats that as not saved ("Насны баталгаажуулалт
  хадгалагдаагүй байна. Дахин оролдоно уу.") and leaves the switch off, which is right, but every
  retry gets the same answer and nothing tells the user that the server is not ready. The catalog
  and Reader caches are also reset after such a call, because the access-changed hook runs on every
  successful response, so a null costs a full catalog reload for no change.
- **MEDIUM**: the response check is strict. The key `ageConfirmedAt` must be present (`{}` is an
  error) and be `null` or an ISO date string; an empty string or a number gives "Серверийн хариуг
  уншиж чадсангүй." even though the server may already have recorded the confirmation.
- **MEDIUM**: the Reader is not wired to this flow. A 403 `AGE_CONFIRMATION_REQUIRED` there shows the
  server's message and a retry button, with no link to the confirmation. The user has to find the
  "18+ насны баталгаажуулалт" switch in the Profile or Settings account panel, confirm, and open the
  chapter again. Nothing outside the profile code reads `ageConfirmedAt`; the server decides access.
  After a successful confirm or revoke the catalog and Reader caches are reset, so that retry asks
  the server again.
- **MEDIUM**: the confirmation belongs to the account, and it is a one-tap self-declaration with no
  check, which is a product and legal question. Other devices keep their cached chapters and their
  profile (loaded once per session) until they restart, so they can show the old state for a while.
- **LOW**: a repeated call is untested: whether a second confirm overwrites the timestamp is
  unknown. The app sends it only when the switch is off and disables the switch while a change is
  in flight, but a profile that is out of date (confirmed on another device) would send it again.
- **LOW**: the app sends no body, and the shared client still sets `Content-Type: application/json`.
  An empty body like that reaches the auth check (401), but a JSON body of `null` or malformed JSON
  is a 500 `Серверийн алдаа гарлаа`, although this route reads no body. `{}` passes.
- **LOW**: the credential is checked first: no token is a 401 `AUTH_REQUIRED`, a garbage bearer is a
  401 `ACCESS_TOKEN_INVALID`. The 400 in the Swagger cannot happen for a request with no input.
  `GET` and `PUT` are HTML 404s, a trailing slash reaches the auth check, the CORS preflight for
  `POST` is a 204, and the 401s are `cache-control: private, no-store` and count toward the shared
  500 per 15 min. After a 401 the shared client refreshes and sends the call once more, which is safe
  because it repeats the same declaration.
- **Unverified**: the 200 body, when `ageConfirmedAt` is null in practice, what a repeat call does,
  the 429 body, how adult content behaves in lists and search before a confirmation, and whether
  the confirmation survives a password change or a sign-in on another device.

### POST /user/me/revoke-age (cancel the 18+ confirmation)

Bearer required, no body. The description says it answers `ageConfirmedAt: null`, and that the
server checks access again when restricted content is opened. The app asks first ("Насны
баталгаажуулалтаа цуцлах уу?", button "Цуцлах"), then sends it from the same account panel switch
that confirms. Checked live on 2026-10-26 **without a valid token only**: nothing was revoked and no
200 body was seen. Default builds do not send it: the mock just clears the stored timestamp. The
live path runs only with `DOLLS_MOCK_ACCOUNT_DATA=false`.

- **HIGH**: the Swagger contradicts itself. The text says `null` comes back, but the example shows a
  timestamp (`"2026-10-25T21:17:42.581Z"`). The app follows the text and refuses a non-null answer
  so that it never claims access was cleared when it may not have been. Checked with the real
  controller on 2026-10-26: `null` succeeds (the switch goes off and the catalog and Reader caches
  are reset); a timestamp throws "Насны баталгаажуулалтыг цуцалж чадсангүй.", the switch stays on and
  **the caches are not reset**; a missing key or an empty string throws "Серверийн хариуг уншиж
  чадсангүй." with the same result. So if the real server answers like the example (the revoke time
  or the old time) while having revoked, the app shows a failure and keeps the chapters it already
  cached as unlocked, until the app restarts or the session changes.
- **MEDIUM**: after a successful revoke the catalog and Reader caches are reset, but a chapter that
  is already open stays readable: the server only checks again when content is opened, as the
  Swagger says. Images already loaded stay in memory, and the media URLs on api-dev are public with
  no signature, so the age gate is in the API and not in the CDN.
- **MEDIUM**: the switch is per account on the server, so other devices keep their cached chapters
  and their once-loaded profile (still showing a confirmed age) until they restart.
- **LOW**: revoking when nothing is confirmed is untested (a 200 with `null`, or a 400). The app
  enables the revoke side of the switch only when its profile shows a timestamp. Confirm and revoke
  go through the account queue, so they run in order.
- **LOW**: the app sends no body. An empty body with `Content-Type: application/json` reaches the auth
  check, and `{}` does too, but a JSON body of `null` or malformed JSON is a 500 `Серверийн алдаа
  гарлаа` although this route reads no body.
- **LOW**: the credential is checked first: no token is a 401 `AUTH_REQUIRED`, a garbage bearer is a
  401 `ACCESS_TOKEN_INVALID`. The 400 in the Swagger cannot happen for a request with no input.
  `GET` and `DELETE` are HTML 404s, a trailing slash reaches the auth check, the CORS preflight for
  `POST` is a 204, the 401s are `cache-control: private, no-store`, and each call spends one of the
  shared 500 per 15 min. After a 401 the shared client refreshes and repeats it once, which is safe
  because it asks for the same end state.
- **Unverified**: the 200 body (null or a timestamp), what a revoke does when nothing is confirmed,
  the 429 body, and how soon previously unlocked chapters are refused after a revoke.

### GET /user/bookmarks (list)

Bearer required; the answer is a direct array of the saved series. Checked live on 2026-10-26
**without a valid token only**, so no row was ever seen. Default builds do not send it: with
`DOLLS_MOCK_ACCOUNT_DATA=true` the bookmarks live in a local mock, labelled as sample data. The
live path runs only with `DOLLS_MOCK_ACCOUNT_DATA=false`. The GET is the last step of every sync, so
the app calls it at sign-in and after each add or remove (`POST /user/bookmarks` or
`DELETE /user/bookmarks/{seriesId}`, then this GET).

- **HIGH**: the row shape has never been seen; the Swagger says only "a direct array of the saved
  manga". The parser needs, per row, a series UUID taken from `seriesId`, else from `series.id`, else
  from `id` when the row also has a string `title`. Anything else throws. `title` and `thumbnail`
  are optional and come from `series` or from the row itself.
- **MEDIUM**: a failed GET makes a successful toggle look like an error (checked with the real
  controller on 2026-10-26). After the POST or DELETE went through, the sync loop reads the list; if
  that read fails (a body that is not an array, a row with no usable series id, a 429 or a 5xx),
  `setSaved` throws, the bookmark is already saved and shown, nothing is left pending, and the
  panel's `loaded` stays false with a "Дахин синк хийх" button. No POST is sent twice. One
  permanently bad row on the server would make every bookmark action report a failure. A row with a
  valid `seriesId` and `series: null` is accepted.
- **MEDIUM**: the list is not paged and is read whole after every toggle, so each add or remove costs
  two requests from the shared 500 per 15 min (the 401s count too), plus one at sign-in. Nothing in
  the Swagger caps the size or documents `page` and `limit`. Under a garbage token a query string is
  ignored (401), so paging cannot be probed without an account.
- **MEDIUM**: the server's list replaces the app's confirmed set at each sync, with pending changes
  laid over it, so a bookmark removed on another device disappears here at the next sync. A sync runs
  only at sign-in, after a toggle and from the retry button; there is no pull-to-refresh or timer,
  so a long session can show an old list.
- **LOW**: the panel shows the row's title, else the catalogue snapshot's title for that series, else
  "Манга". It keeps the server's order and shows six rows until expanded. Whether the server leaves
  out unpublished, deleted or adult series, and what order it returns, is unknown; the app filters
  nothing.
- **LOW**: the credential is checked first: no token is a 401 `AUTH_REQUIRED`; a garbage bearer or a
  `Basic` scheme is a 401 `ACCESS_TOKEN_INVALID`. A trailing slash reaches the auth check, `PUT` and
  `DELETE` on the collection are HTML 404s (`POST` and `DELETE /{seriesId}` exist and are 401), the
  CORS preflight is a 204, and the 401s are `cache-control: private, no-store`.
- **Unverified**: the 200 body and row fields, ordering, paging or a size cap, how removed or
  unpublished series appear, whether the answer is cached, and the 429 body.

### POST /user/bookmarks (add)

Bearer required. Body `{"seriesId": <uuid>}`; a new bookmark answers 201 and one already saved
answers 200, both with a bookmark object. The app uses it only when exactly one addition is pending
and no legacy merge is running; two or more pending additions go to `POST /user/sync/bookmarks`
instead. Checked live on 2026-10-26 **without a valid token only**, so no bookmark was added and no
200 or 201 body was seen. Default builds do not send it: bookmarks are a local mock. The live path
runs only with `DOLLS_MOCK_ACCOUNT_DATA=false`.

- **HIGH**: nothing behind the login is verified: the 200 and 201 bodies, the 400 or 404 for a bad,
  unknown, unpublished or adult series, and any per-user cap. The app sends only series ids it
  got from the catalogue or from the account, and checks that the id is a UUID (any case) before a
  request ("Манганы ID буруу байна.").
- **MEDIUM**: a refused add stays on screen as saved (checked with the real controller on
  2026-10-26). The intent is stored on the device first, so the bookmark shows at once. If the server
  answers 404, for example for a series that was removed, it stays shown, the pending count stays
  at 1, the server's message is displayed, and the "Дахин синк хийх" button resends the same POST with
  no limit and no back-off. A permanent refusal therefore leaves a phantom bookmark until the user
  un-saves it. Additions are also sent before removals and before the list is re-read, so a
  refused add blocks every removal and the refresh for as long as it stays pending (see the
  `POST /user/sync/bookmarks` section).
- **MEDIUM**: adding a second series changes the route. With two additions pending the app sends both
  ids to `POST /user/sync/bookmarks`, so an add that this route refused can pass or fail under the
  batch route's rules. Whether the batch skips an unknown id or rejects the whole batch (blocking the
  valid ones) is unknown.
- **MEDIUM**: only 200 and 201 count as success, and the body must be a JSON object (its fields are
  not read). A 202, a 204, or a 201 with an empty body is treated as a failure
  ("Серверийн хариуг уншиж чадсангүй."), the add stays pending and is sent again. That is harmless
  for the data, since a repeat is an upsert that answers 200, but the user sees an error for a
  bookmark that was saved.
- **LOW**: the returned object is ignored. The app records the id and then re-reads the whole list
  with `GET /user/bookmarks`, so the response's title and thumbnail are never used.
- **LOW**: the call is idempotent, so the shared client's single resend after a 401 refresh and the
  app's own retries cannot create a duplicate.
- **LOW**: the credential is checked first: no token is a 401 `AUTH_REQUIRED`; a garbage bearer is a
  401 `ACCESS_TOKEN_INVALID`, even with `seriesId: "nope"`, `{}`, `[]`, no body or a form-encoded
  body, so the validation 400 was never seen. A JSON body of `null` and malformed JSON are a 500
  `Серверийн алдаа гарлаа`. A trailing slash reaches the auth check, the CORS preflight is a 204,
  and the 401s are `cache-control: private, no-store` and count toward the shared 500 per 15 min.
- **Unverified**: the 200 and 201 bodies, the 400 and 404 codes, a per-user limit, whether an
  adult series can be saved before the age confirmation, and the 429 body.

### DELETE /user/bookmarks/{seriesId} (remove)

Bearer required; the success answer is an empty 204, which the app does not read as JSON. The app
sends it when the user removes a saved series, after any pending additions, one request per series,
and re-reads the list afterwards. Checked live on 2026-10-26 **without a valid token only**, so no
bookmark was removed and no 204 was seen. Default builds do not send it: bookmarks are a local mock.
The live path runs only with `DOLLS_MOCK_ACCOUNT_DATA=false`.

- **HIGH (fixed)**: a refused delete used to stall the whole queue (checked with the real controller
  on 2026-10-26). Removals are sent one by one before the list is re-read, and a failure stops the
  loop. With a 404 for a bookmark that was already gone (removed on another device, or deleted with
  its series), the pending delete stayed, the next removal was never sent, and the list was never
  refreshed, while the screen already showed every removed series as gone. The pending state is kept
  on the device, so it survived a restart. `ApiAccountRepository.removeBookmark` now treats a 404 as
  success, because the series is not bookmarked, which is what was asked; the following GET shows the
  server's real list, so a wrong 404 cannot hide a bookmark for long. A test fails without the fix.
- **MEDIUM**: only a 204 and, since the fix, a 404 count as success. Any other answer is a failure
  that stays pending and blocks the queue in the same way: a 200 with a body (the Swagger says 204),
  a 400, a 403, a 429 or a 5xx. A permanent 4xx other than 404 would still stall removals and the
  list refresh until it is fixed on the server.
- **MEDIUM**: whether the server answers 204 or 404 for a series that is not bookmarked is unknown.
  The Swagger documents only the 204. If it is a 204, nothing changes; if it is a 404, the fix above
  is what keeps the queue moving.
- **LOW**: the series id must be a UUID (any case) or the app refuses it before a request ("Манганы ID
  буруу байна."). The path is encoded with `Uri.encodeComponent`. The server's own ids are lower
  case, and an upper-case id on this route was only seen to reach the auth check (a 401).
- **LOW**: the call is idempotent in effect, so the shared client's single resend after a 401 refresh
  and the app's retries are safe.
- **LOW**: the credential is checked first: no token is a 401 `AUTH_REQUIRED`; a garbage bearer is a
  401 `ACCESS_TOKEN_INVALID`, even with `nope` or an upper-case id, so the 404 or 400 for an unknown id
  was never seen. A JSON body of `null` is a 500 `Серверийн алдаа гарлаа` (the shared body parser; the
  app sends no body). A trailing slash reaches the auth check, `GET`, `POST` and `PUT` on the item
  are HTML 404s, the CORS preflight is a 204, and the 401s are `cache-control: private, no-store` and
  count toward the shared 500 per 15 min.
- **Unverified**: the 204 itself, what a delete of a series that is not saved returns, a 403 or 429
  body, and whether deleting a series removes its bookmarks (and so makes this route answer 404).

### POST /user/sync/bookmarks (merge a batch)

Bearer required. Body `{"seriesIds": [1 to 100 UUIDs]}`; the answer is `{"message": "Bookmarks
synchronized"}`. The app uses it for the first-sign-in migration of the device's old saved and
favourite lists (only UUID-shaped ids, demo ids left out, claimed by the first account that signs in
on the device, original lists kept), 100 ids per request, and also whenever two or more additions are
pending or the migration flag is still set. Checked live on 2026-10-26 **without a valid token
only**, so no merge ran and no 200 body was seen. Default builds do not send it: bookmarks are a
local mock. The live path runs only with `DOLLS_MOCK_ACCOUNT_DATA=false`.

- **HIGH**: "merge" is unverified, and ordinary use depends on it. Two bookmarks added offline are sent
  here together, not only the old lists at first sign-in. If the server replaced the user's saved set
  with the batch instead of adding to it, every server-only bookmark would be deleted; the follow-up
  list read would show that but not undo it. The Swagger says the local ids are merged with the
  server's.
- **HIGH**: one refused batch stalls everything behind it (checked with the real controller on
  2026-10-26). Additions are sent first, 100 at a time, then removals, then the list is re-read, and
  a failure stops the loop. When the server rejects a batch with a 400 (for example because one id is
  unknown), the ids stay pending and are saved on the device. The list is never re-read, and later
  actions make it worse: after removing an unrelated bookmark and adding another, no DELETE was sent
  and the same failing batch went out again each time, now carrying the new id as well. One stale id
  from an old local list can therefore freeze all bookmark changes for the account, and the user has
  no way to see which id it is.
- **MEDIUM**: the 200 body must be a JSON object with a non-blank string `message`. A 200 that lacks
  it, such as `{"synced": 3}`, is treated as a failure ("Серверийн хариуг уншиж чадсангүй.") even
  though the server merged, and the same stall follows. Resending is harmless, since a merge repeats
  safely, but it never ends.
- **MEDIUM**: a server that skips unknown ids and still answers 200 makes bookmarks vanish quietly.
  The app marks every id in the batch as confirmed, then the list read replaces its set with the
  server's, so the skipped ones disappear without a message (the old local lists are kept).
- **LOW**: the app checks the count (1 to 100) and that every id is a UUID before a request, and
  sends the first 100 pending additions in order. A migration of 205 bookmarks is three syncs plus one
  list read. Its largest body, 100 ids, is about 4 KB.
- **LOW**: the server's JSON body limit is about 100 KB: a 150 KB body is a 500
  `Серверийн алдаа гарлаа` and not a 413, even with a garbage token. The app cannot reach it.
- **LOW**: the credential is checked first: no token is a 401 `AUTH_REQUIRED`; a garbage bearer is a
  401 `ACCESS_TOKEN_INVALID` for every odd body (a non-UUID id, an empty array, 101 ids, a string
  instead of an array, the wrong key, no body), so the validation 400 was never seen. A JSON body of
  `null`, malformed JSON and an oversized body are a 500 before the auth check. `GET` and `PUT` are
  HTML 404s, a trailing slash reaches the auth check, the CORS preflight is a 204, and the 401s are
  `cache-control: private, no-store` and count toward the shared 500 per 15 min.
- **Not done**: the app has no way around a refused batch. Two cheap options if the server rejects the
  whole batch: carry on to the removals and the list read after a failed addition and report the error
  at the end, or resend a refused batch one id at a time through `POST /user/bookmarks` to isolate the
  bad id. Neither was built because the server's behaviour is unknown (question 59).
- **Unverified**: the 200 body, merge versus replace, what a batch with an unknown, unpublished or
  adult id returns, a per-user cap, and the 400 and 429 bodies.

### GET /user/history (reading history)

Bearer required; the answer is a direct array of read positions. Checked live on 2026-10-26
**without a valid token only**, so no GET row was ever seen. The 200 of `POST /user/history` does
return a full history row, and the app's parser reads it correctly (see that section). Unlike the
account endpoints, **this one runs in default and staging builds**: it needs the live catalogue
(`DOLLS_MOCK_CATALOG=false`, the default), not the account switch, so any signed-in user already
triggers it. `ReadingHistorySync.pull()` sends it once whenever an account is bound (launch with a
saved session, or a fresh sign-in; a token refresh does not count), after which Detail can resume a
series from where the account stopped on another device. Its companions are `POST /user/history`
(one position, optional bearer) and `POST /user/sync/history` (1 to 50 rows, bearer required); the
app sends only real, whole-percent progress through them. Opening a chapter reports where the viewer
is, not 100 (the reader reports the viewport's bottom edge against the chapter; 100 only when the
artwork's end has been reached).

- **LOW (checked in the backend source)**: a row of `GET /user/history` is the stored history row (`id`, `userId`,
  `episodeId`, `progress`, `readAt`, `completionRewardGrantedAt`) with `episode` (and its `seriesId`) and the
  episode's `series`, exactly what `HistoryEntry.fromJson` reads. There is **one row per series, the latest read,
  newest first** (`DISTINCT ON seriesId ... ORDER BY readAt DESC`), and rows of deleted episodes are left out.
  Still unseen on api-dev (no account).
- **LOW**: the answer is a bare JSON array (`res.json(history)`), as the Swagger says, so the envelope case is not
  expected; a wrapped body would still fail the whole read and look like an empty history.
- **MEDIUM**: one read per sign-in, never retried. A failed read (offline at launch, 5xx, 429) is kept
  as `error` and the previous result stays; there is no timer, no pull-to-refresh and no retry on
  resume. A device that was offline at launch will not learn the account's position until the next
  launch or sign-in.
- **LOW (checked in the backend source)**: the answer is bounded by the number of series the reader has read, one row
  each, with no `page`, `limit` or `cursor`, so it is small and cannot be paged.
- **LOW (checked in the backend source)**: rows come newest `readAt` first, so even a row without a date would be
  ordered right; `latestFor(seriesId)` finds the single row of that series. A progress of 99.6 rounds to 100, which
  Detail treats as finished and moves on from.
- **MEDIUM**: the save's side effects and failure handling (a permanent drop on a 400, 403, 404, 409 or
  422; the guest identity when no token is sent; a server that keeps only the highest progress) are
  under `POST /user/history` below. They decide what this GET can return.
- **MEDIUM**: the shared 500 per 15 min counter (`ratelimit-policy: 500;w=900`) is spent by every
  history call, 400s, 401s and 404s included, together with the catalogue reads. Reading is throttled
  to one send per 15 seconds (first send after 2), so continuous reading costs up to 60 per
  15 min per reader on top of the browsing, and a rate limit is waited out for `Retry-After`
  (default 1 minute).
- **LOW**: the credential is checked first: no token is a 401 `{"message":"Нэвтрэх шаардлагатай",
  "code":"AUTH_REQUIRED"}`; a garbage bearer, a `Basic` scheme and a lower-case `bearer` are a 401
  `{"message":"Токен хүчингүй байна","code":"ACCESS_TOKEN_INVALID"}`. Neither body has a `status`
  key. The 401s are `cache-control: private, no-store`, a trailing slash still reaches the auth check,
  `PUT` and `DELETE` on `/user/history` and `GET` on `/user/sync/history` are HTML 404s, the CORS
  preflight from `https://dev.dollsmanga.mn` is a 204 (`GET,POST,PUT,DELETE,PATCH,OPTIONS`), and a
  `localhost` origin is a 403 `CORS_DENIED` (web builds only). A guest cookie alone is still a 401.
- **LOW**: the app reads the row's date as UTC, so an offset such as `+08:00` is converted correctly
  (checked). A row with no date resumes with an `updatedAt` of 1970, so this device's own newer
  position wins over it, and among undated rows only the first can win `latestFor`.
- **Unverified**: the GET row fields, its order, paging and any cap, whether deleted, unpublished or
  adult episodes are left out, whether a guest history is merged into the account at sign-in, and the
  429 body.

### POST /user/history (save one position)

Bearer optional ("affects content entitlement"); body `{"episodeId": <uuid>, "progress": 0-100}` or
`seriesId` + `number`. The Swagger documents a 200 "History updated" and a 400. The app sends only
`episodeId` and `progress`, through the optional-bearer client, for a lone, freshly read position:
first 2 s after the position settles, then at most once per 15 s while reading, and when the reader
closes or the app is paused. A backlog, and any retry after a failure, goes through
`POST /user/sync/history` instead. A 200, 201 or 204 counts as success and the body is ignored.
Checked live on 2026-10-26: every error path with an all-zero episode id, and **three guest saves of
one real test episode** (episode 12 of `test3` on api-dev), which is the only success ever seen. A
signed-in save was not, because no account exists. Those saves left a mark on api-dev (see the History
round).

- **MEDIUM**: the server keeps the **highest** progress. After a save of 2, a save of 1 answered
  `progress: 2` (with a newer `readAt`). Reading a chapter again, or scrolling back up, never lowers
  it, and a finished chapter stays at 100. The app still sends the lower value, since it compares only
  with the last value it sent: a wasted request, capped by the throttle. Detail's resume from another
  device shows the best position, not the latest one; which series entry is "latest" follows `readAt`,
  which moves with every save.
- **MEDIUM**: a save is more than a bookmark. The first save of an episode by a new reader raised the
  `views` of the episode and of its series from 1 to 2 and moved the `updatedAt` of both to the time of
  the save (confirmed afterwards by `GET /episodes/latest` and `GET /series/{id}`); the second and third
  saves changed neither. Anything ordered by `updatedAt` moves when someone reads. Whether a signed-in
  reader counts once per episode, and whether the first-sign-in migration through the sync route counts
  a view for every old chapter, is unknown.
- **MEDIUM**: the 200 body is a full history row plus game data, and the app drops all of it. It has `id`
  (stable per reader and episode: three saves, one row), `readAt` (server time, set at every save),
  `progress`, `completionRewardGrantedAt` (null; by its name set when the episode is finished, never
  tried), `userId` (null for a guest) and `guestId`, `episodeId`, the whole `episode` with its
  `series` (about 1.5 KB), and `gamification: {pointsEarned, isLevelUp, newLevel}` (0, false and 1 for a
  guest). So a level-up or the points for finishing a chapter never show, and the profile's points stay as
  loaded at sign-in (it loads once per session). The Swagger shows no body.
- **MEDIUM**: the finish reward fires at **80**, not 100 (checked in the backend source on 2026-10-26: a signed-in
  reader whose stored progress reaches 80 for the first time gets 1 to 2 points, a `totalReads` +1 and a possible
  level-up; guests get nothing). The reader sends 100 only at the very end and floors everything else to 99, so
  the reward is reached on the way, by the same real progress; a chapter that opens fully visible still sends 100
  at once. The answer's `gamification` block and `completionRewardGrantedAt` are dropped by the app.
- **MEDIUM**: a retry is safe. The same reader and episode give the same row, updated in place, so a
  response lost in flight and then resent (the app does so after any failure, and replays once after a
  401) cannot make a duplicate. Seen for a guest, not for a signed-in reader.
- **MEDIUM**: no token is not an error. Without `Authorization` the server accepts the save as a guest
  (`userId: null`, a `guestId`) and sets `Set-Cookie: guest_session=<JWT>; Max-Age=2592000; Path=/api;
  HttpOnly; Secure; SameSite=Lax` (30 days). It sets one on the 404 for an unknown episode too, and
  not on the 400s and 401s, because validation and the credential check run first. Sent back, the
  cookie keeps the same guest (the same row); the app's Dio keeps no cookies, so each tokenless call
  would be a new guest. Since a missing token is a 200, a bug that dropped the bearer would look like
  success while the position went to a guest nobody can read (a `GET /user/history` with the cookie alone
  is a 401). The app guards it: `ReadingHistoryApi` throws a local 401 when there is no account, and
  the interceptor sends the real token whenever a session exists. One narrow gap: the optional
  interceptor skips its account check when the session has just ended, so a save that races a sign-out
  could go out as a guest; the sync then drops the answer, because its epoch has moved on.
- **MEDIUM**: the app removes a queued position for good on any 400, 403, 404, 409 or 422 (a
  "permanent rejection"). That includes an HTML 404 from a bad deploy (`Cannot POST
  /api/user/history`, which the server really answers for an unknown route) and a 403 from the edge
  (`CORS_DENIED`, Cloudflare). The reader's own device copy stays and is queued again when that
  chapter is read next, but a chapter that was already finished, and the whole first-sign-in migration
  of old local history, would be lost to the account. The refresh code deliberately avoids this exact
  trap (see Across all APIs, 6). Cheap fix, not built: treat a 403 or 404 as permanent only when the
  body is the API's JSON error. The 403 the Swagger hints at ("affects content entitlement") for a
  locked or adult chapter was never seen.
- **LOW**: a bad bearer is a 401 `ACCESS_TOKEN_INVALID` even though the token is optional, so the app
  relies on its refresh and replay-once, which is safe here because of the in-place update. The shared
  500 per 15 min counter is spent by every call, 400s and 404s included.
- **LOW**: what the server validates, and in what order (validation, then guest cookie, then lookup).
  `progress` must be an integer from 0 to 100: `45.5` ("expected int"), `101`, `-1`, `"45"`, `null` and
  `99999999999999999999` are 400 `VALIDATION_ERROR` with `details.issues[0].message` (the 101 and -1
  texts are in Mongolian), while `45.0` and `1e2` pass. The body must be an object (`[]` is a 400; a JSON
  string, `null` and non-JSON are a 500 `Серверийн алдаа гарлаа`). A body with neither `episodeId` nor
  `seriesId + number` is a 400 "episodeId эсвэл (seriesId + number) шаардлагатай"; `episodeId: null` is a
  400. Unknown keys are ignored. `seriesId + number` is accepted (a 404 for an unknown series), `number`
  0 passes, -1 is a 400, `1.5` passes, and `episodeId` together with `seriesId + number` is accepted.
  The app uses only `episodeId`.
- **LOW**: the UUID check is strict. `11111111-1111-1111-1111-111111111111` is a 400 "Invalid UUID"
  (version and variant bits are checked), while the app's `isUuid` accepts any 8-4-4-4-12 hex string.
  Real ids are version 4, so this only bites an id that was made up, and the server's answer would be
  a permanent drop.
- **LOW**: `progress` can be left out: the server's schema defaults it to **0** (an omitted progress stores 0 and,
  because the server keeps the highest value, changes nothing). The app always sends it.
- **LOW**: the unknown-episode answer is `{"status":"error","message":"Episode not found"}`: English,
  no `code`. The app keeps that text in `ReadingHistorySync.error`, which nothing displays. The Swagger
  lists only 200 and 400; the server also answers 401, 404 and 500.
- **Unverified**: the signed-in 200 (`userId`, `pointsEarned`), whether views count once per signed-in
  reader, `completionRewardGrantedAt` and the points at 100, the stored value for an omitted
  `progress`, a 403 for a locked chapter, a `seriesId + number` success, and the 429 body.

### POST /user/sync/history (merge a batch of positions)

Bearer required. Body `{"items": [1 to 50 rows]}`, each row `episodeId` or `seriesId` + `number`, with
`progress` and `readAt` optional; the answer is `{"message": "History synchronized"}`. The Swagger
also documents a 400 (show `message` to the user), a 401 (refresh and repeat once) and a 429 (wait).
The app sends only `episodeId`, `progress` and `readAt`, through the signed-in client. It uses the
route for the **first-sign-in migration** (every old reading position of the device with a UUID
chapter id, claimed by the first account that signs in there, 50 per request, back to back), and for
any backlog: a position that already failed once, what was left in the queue when the app was
closed, and two or more positions waiting together. A lone fresh position goes to
`POST /user/history` instead. Checked live on 2026-10-26 **without a valid token only**, so no batch
ever ran and no 200 was seen. The app's handling of each documented answer was run offline with the
real classes.

- **HIGH**: nothing past the auth check has been seen: the 200 body, the validation (the 50-row cap,
  the item shape, the `readAt` format) and, above all, what "sync" does to a row that already exists.
  The single route keeps the **highest** progress (seen). If this route is a plain overwrite, the
  migration would lower the progress an account already has from another device, and an old `readAt`
  could replace a newer one. The Swagger says only "sync".
- **MEDIUM**: a refused batch is retried row by row through `POST /user/history`, and that route has
  **no `readAt`**. Checked with the real code: the batch carried `readAt: 2026-10-01...` and
  `2026-10-20...`, the two single saves carried only `episodeId` and `progress`. The server stamps its
  own clock, in the order of the device's storage, so after one bad row the account's "latest
  position per series" (which Detail uses to resume) is whichever chapter was saved last, not the one
  read last. Every first save also adds a view (see the single route). The fallback is a real safety
  net, though: if the server rejects the `readAt` format itself, every batch is a 400 and every row
  is rescued, undated, by the single route.
- **MEDIUM**: `readAt` precision is untested. On a phone `DateTime.now()` has microseconds and the app
  sends them: `2026-10-24T12:00:00.123456Z` (checked with the real code; the web build has
  milliseconds). The Swagger example is `2026-10-15T08:00:00Z`. The auth check comes first, so whether
  the validator accepts six fraction digits could not be probed.
- **MEDIUM**: a 429 with `Retry-After: 0` was a request loop, and is fixed. The wait is now at least
  the first-send delay (2 s). Before, the app sent 300 requests in 2 simulated seconds (checked; the
  new test `a Retry-After of zero does not become a request loop` fails without the fix). A value in
  seconds is honoured (`7` gave 6 requests in 40 s), an HTTP date is ignored and the default of one
  minute applies (1 request in 40 s). The 429 headers and body of this route were never seen; the
  shared 500 per 15 min counter (`ratelimit-policy: 500;w=900`) is the only limit known.
- **MEDIUM**: only a plain 200 is success, and the body is not read (unlike the bookmarks sync, which
  needs `message`): `{"message": ...}`, `{}` and an empty body all pass. A **201 or 204 is a failure**
  ("Серверийн хариуг уншиж чадсангүй.", no status code), which the app treats as an outage: it keeps
  the batch and sends it again after 30 s, 60 s, 2 min up to 10 min, without end. The Swagger says
  200, so this only matters if the server ever changes it.
- **MEDIUM**: the side effects of a migration are unknown. The single route adds a view and moves
  `updatedAt` on the first save of an episode, and its answer carries `completionRewardGrantedAt` and
  `gamification`. If the sync does the same, the first sign-in could add a view to every chapter ever
  opened on the device and grant the finish reward for every chapter read to the end before accounts
  existed. The migration also sends chapters that were only opened (a small progress).
- **MEDIUM**: what the app does with each answer. A 400, 403, 404, 409 or 422 on a batch of two or more
  starts the row-by-row fallback; on a single row it drops that row for good (see the single route for
  the risk of an HTML 404 or an edge 403). A 401 is refreshed and replayed once by the shared client,
  as the Swagger says; a second 401 clears the session and the queue stays under the account. A 429
  waits. Offline and 5xx keep everything and back off 30 s doubling to 10 min. Nothing is shown to the
  user: the Swagger asks for the 400 `message` to be displayed, but reading history is silent by design
  (`ReadingHistorySync.error` is only diagnostic).
- **LOW**: bursts. A migration of N chapters is ceil(N/50) requests back to back with no pause, so 1,000
  chapters are 20 requests from the shared 500 per 15 min counter, plus any fallback saves. A 50-row
  body is about 5 KB, far below the server's JSON limit of about 100 KB (a 150 KB body is a 500 here
  too, before the auth check).
- **LOW**: a device's old positions go to the **first** account that signs in. If that is a test
  account, a real account that signs in later gets none of them; only what it reads afterwards syncs
  (the existing test `a second account does not adopt the first account's history`).
- **LOW**: each episode is in a batch at most once, so duplicate rows are impossible. The app never
  uses the `seriesId` + `number` form, and demo chapter ids (not UUIDs) are never sent.
- **LOW**: the credential is checked first, before any validation: an empty `items`, `{}`,
  `"items": "x"`, a valid body and a form-encoded body all answer 401 for a garbage token. No token is
  a 401 `AUTH_REQUIRED`; a garbage bearer, a `Basic` scheme and a bare `Bearer` are a 401
  `ACCESS_TOKEN_INVALID`. A body that is not JSON, and one over about 100 KB, are a 500
  `Серверийн алдаа гарлаа` before the auth check. A trailing slash reaches the auth check; `GET`,
  `PUT`, `PATCH` and `DELETE` are HTML 404s; the preflight is a 204; the 401s are
  `cache-control: private, no-store` and count toward the shared counter.
- **Unverified**: the 200 body, validation and its error codes, merge versus overwrite, `readAt` formats
  and limits, what an unknown, deleted or adult episode does to the batch, any per-user cap, views and
  rewards from a sync, and the 429 body.

### GET /short-videos/feed (the Reel feed)

Optional bearer (the 18+ filter and `hasLiked` depend on the viewer); guests may read. The first
request has no `cursor`; `limit` defaults to 10. The server shuffles up to the 500 latest videos
once, keeps that order for 30 minutes, and later pages follow it; `nextCursor: null` is the end. The
answer is `{"status": "success", "data": {"videos": [...], "nextCursor": ...}}`, a video being `id`,
`description`, `playbackUrl` (public R2, no token), `durationSeconds`, `width`, `height`, `likeCount`,
`viewCount`, `hasLiked` and `series: {id, title, thumbnail}`. The Swagger documents 400
(`VALIDATION_ERROR`, `VIDEO_CURSOR_INVALID`, `VIDEO_WATCH_TOO_SHORT`), 401, 404, 410
`FEED_SESSION_EXPIRED` ("ask again without a cursor"), 429 and 503 `SHORT_VIDEO_DISABLED`.
Checked live on 2026-10-26, and **the feed is switched off on api-dev**: every request answers
`503 {"status":"error","message":"Богино видео идэвхгүй байна.","code":"SHORT_VIDEO_DISABLED"}`. No video
was ever returned, so the payload below is the Swagger example and nothing more.

**Status in the app: connected to the Reel tab (2026-10-26), untested against a real payload.**
`ShortVideosApi.feed({cursor, limit})` (`lib/features/reels/data/short_videos_api.dart`) feeds
`ShortVideoFeed` (`lib/features/reels/application/short_video_feed.dart`), which `CommunityServices`
builds for the live catalogue only and keeps on the signed-in account. `ReelsScreen` asks for the first
page when the tab is first built, shows the server's videos in the server's order when it has any, and
asks for the next page when the viewer is within three reels of the end. A 410 or a
`VIDEO_CURSOR_INVALID` restarts the feed from its first page without an error screen. A failed first page
shows the reason and a "Дахин оролдох" button; a switched-off feed (503 `SHORT_VIDEO_DISABLED`) shows the
ordinary empty state, which is what staging shows today. Without a feed (the demo catalogue, widget
tests) the screen keeps the bundled demo reel and its device-only likes exactly as before. Tests: 18 for the
API, 15 for the feed service, 2 for the watch meter, 6 for the screen and one for the composition root; a read-only live check in
`tool/community_api_smoke_test.dart` passes while the feed is off and starts checking the real payload
(https URLs, `hasLiked` false for a guest, a second page) the day it is switched on.

- **HIGH**: the whole `/short-videos/*` router sits behind the switch. Not only the feed: `limit=0`,
  `limit=1000`, `limit=abc`, `cursor=garbage`, an empty cursor, an unknown query key, a garbage bearer,
  a `Basic` scheme, a trailing slash, `POST`, `PUT` and `DELETE`, and even `/short-videos`,
  `/short-videos/<uuid>`, `/short-videos/<uuid>/like` and `/short-videos/<uuid>/view` are the same 503.
  So the check comes before routing, auth and validation, and **nothing behind it could be probed**:
  the limit range, the cursor format, the 401, 404, 410 and 429 bodies, the 18+ filter and the real
  video fields are all unseen. The like and unlike routes are documented (`PUT` and `DELETE /short-videos/{id}/like`, below). The view route (`POST /short-videos/{id}/views`, below) is documented
  now, and the Reel tab reports views through it.
- **MEDIUM**: how it is wired decides what a viewer sees. The Reel scene needs a manga for every reel
  (`catalog.find(reel.mangaId)`), and reels without one are left out; a video names a series, which must
  also be in the catalogue snapshot. `ApiMangaRepository` lists everything it is given, so a video of an
  unlisted series shows nothing. The next page is asked for only when the viewer changes page, so a page
  whose videos are all left out adds nothing to swipe to and the viewer meets the end of the feed early,
  although the server still has pages. A video is a network URL (`MediaRef(url, asset: false)`). The source row shows the
  manga's own cover, title and description, so the video's `description` is used only as the optional
  `ReelItem.caption`, which the scene hides at large text. No `likeCount` or `viewCount` is shown ("no
  server counts are fabricated"). For a server video the heart is the account's `hasLiked`, never the
  device's `reels.likes.v1`; a device like on a bundled reel is not sent anywhere, and the demo reel's id
  is not a UUID.
- **MEDIUM**: the 30-minute session ends in a 410. A reader who pauses, backgrounds the app or just
  scrolls slowly past 30 minutes gets `FEED_SESSION_EXPIRED` on the next page, and the feed has to be
  requested again with no cursor, which **reshuffles** it: the position is lost and videos already
  watched can come back. The Swagger says this is the expected recovery, so the client has to do it
  without an error screen. `ShortVideosApi` returns the failure with `statusCode` 410 and the `code`; the
  feed service restarts from the first page, replaces the list and keeps the screen on the same video when
  it is still in the new order (otherwise on the same position). A restart that fails keeps the loaded
  videos, and the next swipe near the end tries again.
- **MEDIUM**: a page is not a full page. Videos the app cannot play (no http(s) `playbackUrl`, a
  non-UUID id, a missing series id or title) are dropped, so a page can hold fewer than `limit`
  videos, or none, with a `nextCursor` still set. A caller must page on `nextCursor`, not on the count,
  or it will stop early. A missing `nextCursor` key, a non-string one and an empty string fail the
  whole answer on purpose, so a malformed answer cannot read as "the end".
- **MEDIUM**: playback URLs are public R2 links with no token and, as far as the Swagger says, no
  expiry; neither is checked. The app never sends the bearer to the CDN (the media player loads the
  URL itself). A video whose file was removed after the feed was built is a 404 from the CDN at play
  time, not a 404 from the API; the Swagger's feed 404 ("not published, hidden, deleted, 18+ or not
  found") has no obvious cause on a list route.
- **LOW**: counts are `null` when absent and `hasLiked` is false for anything but a boolean `true`; a
  guest always gets `false`. `description`, `durationSeconds`, `width`, `height` and `publishedAt` are
  optional here, though the Swagger shows them all. Width and height are read but not required, so a
  portrait/landscape decision has to cope with their absence.
- **LOW**: the request is guarded like the other account-shaped reads: if the session changes while it
  is in flight, the answer is refused instead of showing one account's `hasLiked` to another.
- **LOW**: the feed shares the 500 per 15 min counter (the 503s count too: `ratelimit-remaining`
  fell on every probe), and the 503 is `cache-control: private, no-store`. A localhost browser origin
  is a 403 `CORS_DENIED`; `https://dev.dollsmanga.mn` is allowed (web builds only).
- **Unverified**: everything past the switch: the real payload and its optional fields, `limit` range
  and default, cursor format and lifetime, whether `nextCursor` can be set with an empty page, the 18+
  and hidden-series filter for guests, ordering and repeats across pages, a second cursor use after
  410, and the 429 headers.

### GET /short-videos/{id} (one video)

Optional bearer ("affects content entitlement"). Only a video of a published, ready, non-18+ manga is
returned; a premium manga's intro is public. `series.id` opens the manga detail. The 200 is
`{"status": "success", "data": <the same video object as a feed row>}`. The Swagger documents 400, 401,
404 ("not published, hidden, deleted, 18+ or not found"), 429 and 503. Checked live on 2026-10-26, and
it is behind the **same switch as the feed**: `/short-videos/<uuid>`, a non-UUID id, a trailing slash,
a query string and a garbage bearer are all `503 SHORT_VIDEO_DISABLED`. No video came back and none of
the other documented answers could be reached.

**Status in the app: a data layer only, used by nothing.** `ShortVideosApi.video(id)` shares the feed's
client, parser and failure handling. It refuses a non-UUID id before sending anything (the id goes
into the path; `../feed` was tried), requires `status: success` and an object, and refuses an answer
whose `id` is another video's. Unlike the feed it does not skip a bad video: an unplayable one is a
failure. Three more offline tests in `test/features/reels/short_videos_api_test.dart` cover it, and the
live check in `tool/community_api_smoke_test.dart` now expects the same 503 from this route (or reads
the first feed video through it once the feed is on). The Reel tab has no route that opens a reel by id
(`/reels` only), so nothing could call it today.

- **HIGH**: the payload, the 401, 404, 429 bodies and the 18+ rule are all unseen, as for the feed.
  The only evidence for the shape is the Swagger example, the same one the feed uses.
- **MEDIUM**: the 404 is one answer for five causes, so the app cannot tell a deleted video from a hidden
  or an 18+ one, and cannot offer "confirm your age" for the last. Whether `POST /user/me/confirm-age`
  makes 18+ videos appear is not said ("non-18+ only" suggests it never does).
- **MEDIUM**: the 400 line copies the feed's codes. `VIDEO_CURSOR_INVALID` cannot happen on a route with
  no cursor, and `VIDEO_WATCH_TOO_SHORT` belongs to a view route, so only `VALIDATION_ERROR` (a bad
  UUID) is plausible; the app never sends one, because it checks the id first.
- **MEDIUM**: a video can disappear between the feed and this route, since it is hidden or unpublished at
  any time. A link or a reel opened from a list earlier can therefore end in a 404 with no reason.
- **LOW**: a premium manga's intro video is public, but its chapters are not; opening the detail from a
  reel is a `GET /series/{id}`, which was a 200 for guests on api-dev. What a premium series detail
  shows a guest was not checked here.
- **LOW**: counts and `hasLiked` may be live here and cached in the feed's 30-minute session, or the
  other way round; not known. Whether this GET itself counts a view (a history save does) is not known
  either; the Swagger puts views on a separate route.
- **Unverified**: all of it past the switch.

### PUT /short-videos/{id}/like (add a like)

Bearer required, no body. Idempotent: a repeat does not raise the count. The 200 is
`{"status": "success", "data": {"videoId", "hasLiked": true, "likeCount": 6}}`. The Swagger documents 400,
401, 404 ("not published, hidden, deleted, 18+ or not found"), 429 and 503. Checked live on 2026-10-26,
and it is behind the **same switch as the feed**: `PUT` without a token, with a garbage bearer, with a
non-UUID id, with a stray body (`{"liked": true}`) and every other method on the path are all
`503 SHORT_VIDEO_DISABLED`. The one exception is a body that is not JSON: that is a 500
`Серверийн алдаа гарлаа`, because the body parser runs before the switch (as on the episode like). The
preflight from `https://dev.dollsmanga.mn` is a 204 with `PUT` allowed. **No like was ever sent**, and none
could be: the switch refuses first, and a real one would need an account.

**Status in the app: wired to the Reel heart for server videos (2026-10-26).** `ShortVideosApi.like(id)`
sends a bodyless PUT through the required-bearer client and returns the server's `likeCount`. It refuses
a non-UUID id before sending anything, raises a local 401 when the account the call was made for has
gone, and (like the episode like) accepts only an exact acknowledgement: `videoId` equal to the request,
`hasLiked` true and `likeCount` an integer of 0 or more; anything else is "Серверийн хариуг уншиж
чадсангүй." `ShortVideoFeed.setLiked` shows the heart at once, sends the request, keeps the server's
count, and puts the heart back, returning the server's message (shown in a snackbar), on a refusal. One
request per video is in flight; a tap meanwhile is ignored. A double-tap only ever sends a like, and on an
already-liked video only shows the pink feedback. The live check expects the same 503 from this route
while the feed is off.

- **MEDIUM**: the app throws away a 200 that does not match. If the server answered with `hasLiked` false,
  a string count or another id, the heart would roll back although the like may be saved. A second tap is a
  safe resend because the PUT is idempotent. Counts must come from this answer; the feed's `likeCount`
  (built from a 30-minute session) may be older.
- **MEDIUM**: a refusal has no special handling beyond the rollback and the message. A 404 may arrive for a
  video that was visible a minute ago (hidden, unpublished or deleted since); it stays in the list, so
  every later tap shows the same message until the feed restarts. A 401 that the shared client cannot
  mend ends the session and the app returns to the login screen. The heart has no "pending" look: for a
  moment it shows the new state, which may then flip back.
- **MEDIUM**: a 401 on a request that carried a bearer makes the shared client refresh the token and send
  the PUT once more; a second 401 rejects the token. Safe for a PUT.
- **LOW**: guests may read the feed but cannot like, and in live mode a signed-out session is sent to the
  login screen, so a guest never reaches the Reel tab at all. The "guests may watch" rule matters only
  for another client.
- **LOW**: the 400 line is copied from the feed again (`VIDEO_CURSOR_INVALID`, `VIDEO_WATCH_TOO_SHORT`);
  only `VALIDATION_ERROR` for a bad UUID is plausible here, and the app never sends one.
- **LOW**: each like spends one of the shared 500 per 15 min requests; the 503s count too.
- **Unverified**: the whole success path, `likeCount` semantics, what a hidden or 18+
  video returns, whether liking changes `viewCount`, the 429 body and the 401 bodies (the switch comes
  before the auth check, so they are probably the usual `AUTH_REQUIRED` and `ACCESS_TOKEN_INVALID`).

### DELETE /short-videos/{id}/like (take a like back)

Bearer required, no body. Idempotent: a repeat does not lower the count again. The 200 is
`{"status": "success", "data": {"videoId", "hasLiked": false, "likeCount": 5}}`. The Swagger documents 400,
401, 404 ("not published, hidden, deleted, 18+ or not found"), 429 and 503, the same list as the like.
Checked live on 2026-10-26, and it is behind the **same switch as the feed**: a `DELETE` without a token, with
a garbage bearer and with a non-UUID id is `503 SHORT_VIDEO_DISABLED`, like every other method under
`/short-videos`; the preflight allows `DELETE`. **No unlike was ever sent**, and none could be.

**Status in the app: wired to the Reel heart (2026-10-26).** `ShortVideosApi.unlike(id)` shares the like's
code (`_setLiked`): the same bodyless call with `DELETE`, the same id check and local 401, and the same
exact acknowledgement, here `videoId` equal to the request, `hasLiked` **false** and `likeCount` an integer
of 0 or more. It is the heart's second tap on a liked server video: `ShortVideoFeed.setLiked(id, false)`
shows the empty heart at once, keeps the server's count, and restores the filled heart with the server's
message on a refusal. Tests: one for the API, two for the feed service (the DELETE with one request per
video in flight, and the rollback), one for the screen (a like and then an unlike through the API) and the
live check, which expects the same 503.

- **MEDIUM**: the app throws away a 200 that does not match. `hasLiked` still true after a DELETE, a
  string count or another id rolls the heart back to filled although the like may be gone; the next tap
  resends, which is safe for an idempotent DELETE. Counts come from this answer, and the feed's
  (a 30-minute session) may be older.
- **MEDIUM**: taking a like back on a video that was never liked is not described. It may be a 200 with
  `hasLiked: false` (the app handles that: nothing sent when the heart is already empty, and a 200 is
  accepted) or a 404; a 404 here would roll the heart back to filled and show the server's message.
- **MEDIUM**: the delete spends the same shared 500 per 15 min as the like. A viewer who flips a heart
  repeatedly sends one request per tap; the app does not debounce beyond one request in flight per video.
- **LOW**: the 400 line is copied from the feed again; only `VALIDATION_ERROR` for a bad UUID is plausible,
  and the app never sends one.
- **LOW**: a 401 on a request that carried a bearer is refreshed and the DELETE sent once more; a second 401
  rejects the token. Safe because the DELETE is idempotent.
- **Unverified**: the whole success path, the repeated-delete count, a 404 for a never-liked video, whether
  unliking changes `viewCount`, the 429 body and the 401 bodies.

### POST /short-videos/{id}/views (report a view)

Bearer required. Body `{"watchedMs": 3000}`. The viewer reports the playing time after **3 seconds**; a video
shorter than that needs its whole length. The server counts one view per user, video and UTC day, never a
guest's, and the number does not touch the manga ranking or the reader points. The 200 is
`{"status": "success", "data": {"videoId", "counted": true, "viewCount": 101}}`; `counted` is false for a
repeat the same day. The Swagger documents 400 (`VIDEO_WATCH_TOO_SHORT` is this route's own code), 401, 404,
429 and 503. Checked live on 2026-10-26, and it is behind the **same switch as the feed**: a `POST` with a
valid body, a garbage bearer, no body, a negative time and a non-UUID id is `503 SHORT_VIDEO_DISABLED`,
and so are the other methods; a body that is not JSON, or JSON `null`, is a 500 `Серверийн алдаа гарлаа`
(the body parser runs first); the preflight is a 204. **No view was ever sent**, and none could be.

**Status in the app: wired to the Reel tab (2026-10-26).** `ShortVideosApi.view(id, watchedMs:)` posts the
body through the required-bearer client, refuses a non-UUID id or a negative time before sending, raises a
local 401 when the account has gone, and accepts only a result for this video with a boolean `counted` and
an integer `viewCount` of 0 or more. `WatchMeter` (`lib/features/reels/presentation/watch_meter.dart`) wraps
the player of the active **server** video and, every 250 ms, adds 250 ms if the player is playing and not
buffering. `ShortVideoFeed.addWatchTime` sums it per video and reports once the sum reaches 3000 ms, or the
video's `durationSeconds` when that is below 3 s, with the sum as `watchedMs`. Time is counted only while
the video is on screen and playing: a pause, the app in the background, another tab, the manga detail
opened over the reel, or a swipe away all stop it. A bundled reel is never reported. Tests: 4 for the API,
5 for the feed service, 2 for the meter, and the live check, which expects the same 503.

- **MEDIUM**: a view is best effort and nobody is told. One attempt per video per feed session. A refusal
  that will not change (400, 404, 429) is dropped for good; only offline or a 5xx earns another try, and only
  after another full 3 seconds of playing, so a failing server costs at most one request per 3 s of
  watching. A lost view is a lost count, with no message. A new sign-in starts over.
- **MEDIUM**: the number is the app's own clock. Ticks of 250 ms are counted, not measured, so a slow frame
  under-counts a little and the sum is a few hundred ms over 3000 when it is sent. A looping video keeps
  adding past its length, which is why a short video can reach its threshold on the second pass. If the
  server's rule for "the whole video" uses a length that differs from `durationSeconds` (a rounded value),
  a short video might be a 400 `VIDEO_WATCH_TOO_SHORT` at the threshold; that one is not retried.
- **MEDIUM**: the threshold comes from `durationSeconds`, which is optional and an integer. A video without
  it, or with 0, waits for 3 s. A video of 2.6 s stored as 3 would need 3 s while the file is shorter, and
  one stored as 2 would need 2 s; the loop covers both.
- **MEDIUM**: the 200 is not used. `counted` and `viewCount` are read and checked, then thrown away; the
  list keeps the `viewCount` it was loaded with, and no count is shown anyway. A result for another video
  or without a boolean `counted` is "Серверийн хариуг уншиж чадсангүй." and is treated like any refusal.
- **LOW**: guests are never counted, and in live mode a signed-out session is sent to the login screen, so
  only a signed-in viewer is reported. The local 401 in `view` stops a request for an account that has gone.
- **LOW**: a repeat the same UTC day is a 200 with `counted: false`, which is success. The app sends again
  after a restart, since it forgets what it sent; the server answers `counted: false`. That costs one
  request of the shared 500 per 15 min per video watched.
- **LOW**: the 400 line copies the feed's codes; `VIDEO_WATCH_TOO_SHORT` and `VALIDATION_ERROR` are the
  plausible ones, and `watchedMs` limits (a maximum, zero, a fraction) are not documented. The app sends a
  whole number of milliseconds of at least the threshold.
- **LOW**: a 401 on a request that carried a bearer is refreshed and the POST sent once more; a second 401
  rejects the token. A repeated POST is harmless because the server counts once per day.
- **Unverified**: the whole success path, `watchedMs` limits and validation, whether `counted` is true for a
  video the viewer saw yesterday, how the 3 s rule treats a video whose length is not a whole second, the
  429 body and the 401 bodies, and whether the server compares `watchedMs` with the video's real length.

### GET /episodes/audio-config (reader audio switch)

Public, no bearer. The answer is `{"status": "success", "data": {"enabled": true}}` with
`cache-control: no-store`: the runtime `AUDIO_ENABLED` value. `enabled: false` means the Reader shows no
audio control. **This one has a real response**, checked live on 2026-10-26: `200
{"status":"success","data":{"enabled":true}}` five times in a row. On 2026-10-24 the same route said audio was
switched off on staging, so **audio is now on in api-dev**. One chapter (episode 12 of `test3`) was asked
for its audio and answered `{"audio": null}`, so the controls will show "Энэ бүлэгт дуу байхгүй" there; no
chapter with audio was seen, and that endpoint (`GET /episodes/{id}/audio`) is not checked here.

**Status in the app: integrated, and unchanged except for one fix.** `ReaderAudioApi.enabled()` (public
client, no bearer) feeds `ReaderAudioService`, which `CommunityServices` builds for the live catalogue
and resets for each account. The Reader asks for it when a chapter is opened or the active chapter
changes, and on later rebuilds once the 5 minutes are up (`ensureChapter`), and shows the audio button only while the flag is `true`: unread (`null`),
`false` and unreadable all hide it. The demo catalogue and widget tests, which hold no service, keep the
catalogue's own audio button.

- **MEDIUM**: the flag is trusted for 5 minutes (`configTtl`) although the server says `no-store`. Switching
  audio off or on takes up to 5 minutes to reach a reader who stays on the same chapter: the Reader asks
  `ensureChapter` on every rebuild, so the first rebuild after the 5 minutes re-reads it. An open audio
  sheet keeps working until it is closed.
- **MEDIUM**: an unreadable flag means "off". A failed read (offline, 5xx, 429, a body whose `enabled` is not
  a boolean such as `"yes"`) hides the controls and is asked again after 1 minute. Nothing says why, so a
  reader who opened the chapter offline sees no audio button at all. The body must be an object with a
  boolean `enabled`; a missing flag is a failure, not "off by default".
- **MEDIUM**: "on" does not mean a chapter has sound. The server gives `audio: null` both for a chapter
  without audio and for the feature being off, so the flag is the only way to tell them apart. With the
  flag on and `audio: null` (the case seen today) the button stays visible but greyed, with the tooltip "Энэ
  бүлэгт дуу байхгүй", and tapping it says "Одоогоор дуу байхгүй."
- **MEDIUM (fixed)**: after an account change (`reset()`) while the flag was being read, the old request
  finishing cleared the *new* request's handle, so the next `ensureConfig` sent a duplicate. The answer was
  never wrong (a generation counter drops the old one), only the request count. Now only the current
  request can clear itself; one new test in `test/core/audio/reader_audio_service_test.dart` fails without
  the fix.
- **LOW**: the route ignores everything but the method: a query string (`?enabled=false`), a trailing slash,
  a garbage bearer and a `Basic` scheme are all the same 200, and `HEAD` is a 200 with the same length. The
  app sends none of them.
- **LOW**: a matching ETag (`If-None-Match`) is answered with an empty `304` that still says `no-store`.
  The app sends no validators, so it never meets one; a proxy that added them would, and Dio's default
  treats a 304 as an error, which would read as an unreadable flag.
- **LOW**: the path is also an episode id to the router. `PUT /episodes/audio-config` and
  `DELETE /episodes/audio-config` are 401 `AUTH_REQUIRED` from the by-id episode routes (no token was ever
  sent), while `POST` and `PATCH` are HTML 404s. Harmless for a GET, but it shows `audio-config` would be
  taken for an id if the route order ever changed.
- **LOW**: the call shares the 500 per 15 min counter (`ratelimit-policy: 500;w=900`); at most one read per 5
  minutes per reader. A localhost browser origin is a 403 `CORS_DENIED`; `https://dev.dollsmanga.mn` is allowed
  (web builds only).
- **Unverified**: how the flag flips while a reader is open (only the TTL was reasoned from), the 429 body,
  and what `GET /episodes/{id}/audio` returns for a chapter that really has audio.

### GET /episodes/{id}/audio (a chapter's background audio)

Optional bearer (ownership, premium and age shape the answer). The 200 is
`{"status": "success", "data": {"audio": null | {assetId, version, durationSeconds, sizeBytes, mimeType, loop,
defaultVolume, playbackUrl, expiresAt}}}`, `cache-control: private, no-store`. `audio: null` is a chapter
without audio **or** the feature being off. `playbackUrl` is a private R2 signed link, valid for at most 5
minutes and to be treated as opaque; `expiresAt` says when. The Swagger documents 400, 401, 403 (series
ownership, premium or age gate), 404, 409 (not READY, expired session or revision conflict), 429 and 503
(audio disabled or unavailable). Checked live on 2026-10-26 with the app's own `ReaderAudioApi`: **all 7
published chapters on api-dev answer `audio: null`** (their `audioAssetId` is null too), with the switch on.
A made-up chapter id is a 404. **No audio object was ever returned.**

**Status in the app: integrated and tested, never run against real audio.** `ReaderAudioApi.audio` (the
optional-bearer client) feeds `ReaderAudioService` (`ensureChapter` for the active chapter once the switch
is on, `load`, `refresh`), the Reader's button, and the sheet's `ReaderAudioSession` / `ReaderAudioPanel`
over `just_audio`. It applies `loop`, `defaultVolume` (kept within 0 to 1) and `playbackUrl`, and uses
`durationSeconds` until the player knows the length; `assetId`, `version`, `sizeBytes` and `mimeType` are read
and unused. A held link is reused until 30 s before `expiresAt`; a new one is fetched when play is pressed
near the end of its life, and up to twice more after a playback error, per press. The link goes to the
player unchanged (checked with the Swagger example: a percent-encoded signature came back byte for byte),
is never shown or logged, and no bearer is sent to R2. 61 tests cover the API, the service, the session and the
UI; a new read-only live check in `tool/community_api_smoke_test.dart` asks every chapter of up to 3 series
(7 chapters, 0 with audio today) and checks a link, an https scheme, a future expiry and a volume of 0 to 1 the
day one has audio, plus the 404 of an unknown chapter.

- **HIGH**: the success path was never seen. With no audio on api-dev, nothing is known about a real
  signed URL (its length, query, whether R2 allows range requests and the player's seeking), the real
  `expiresAt` format, `mimeType` values, a loop of a few seconds, or playback on a device. The Swagger example
  has `playbackUrl: "string"`.
- **MEDIUM**: expiry is judged by the device clock against the server's `expiresAt`. Checked with the real
  service: a clock 4 minutes ahead still reuses a link (1 request for 2 loads), 5 minutes ahead never does (2
  for 2), because the 30 s margin leaves 4.5 minutes of a 5 minute link. A fast clock costs one extra request
  per sheet opening and per play press, with no loop. A clock behind trusts a dead link: the first play fails,
  the engine error renews it (up to 2 renewals per press) and one `playback-error` metric is sent. The fix
  would take the response's `Date` header into account; it is not built.
- **MEDIUM**: a chapter that answered `audio: null` is `none` for the rest of the session. It is asked again
  only after an account change or a restart (an existing test pins it), so audio added to a chapter, or a
  premium or age change that unlocks one, is not seen until then. A `failed` chapter (401, 403, 409, 429, 503,
  offline) stays failed until the viewer taps the button or "Дахин оролдох"; nothing retries by itself.
- **MEDIUM**: a 409 has three causes in one code (not READY, an expired session, a revision conflict), and the
  app words all of them as "Дуу бэлэн болоогүй байна. Түр хүлээгээд дахин оролдоно уу." The retry fetches
  again, which mends the last two. The app does not compare `version` or `assetId` between fetches, so if an
  admin replaces the audio while it plays, the renewed link resumes the new file at the old position.
- **MEDIUM**: a bad bearer is a 401 `ACCESS_TOKEN_INVALID` even though the token is optional (checked, also
  with a `Basic` scheme), so a guest session with a stale token depends on the shared client's refresh and one
  replay; a GET is safe to replay. What a guest gets for a premium, owned or 18+ series (a 403, or `null`)
  was not seen.
- **LOW**: the unknown-chapter 404 is `{"status":"error","message":"Бүлэг олдсонгүй."}` (Mongolian, no `code`).
  A non-UUID id and an upper-case UUID are also 404s, not the Swagger's 400. The app sends the id it was
  given, percent-encoded; chapter ids come from the server in lower case.
- **LOW**: if `loop` or `defaultVolume` is missing the app assumes no loop and full volume, while the
  chapter's stored defaults, seen in the nested episode of the history save, are `audioLoop: true` and
  `audioDefaultVolume: 0.3`. The Swagger example always has both, so this matters only if one is omitted. A
  `durationSeconds` of 0 (the Swagger example) is handled: the slider stays disabled until the player reports
  a length.
- **LOW**: the route ignores a query string, accepts a trailing slash, and `POST`, `PUT`, `PATCH` and `DELETE`
  are HTML 404s. A matching ETag gets an empty 304 with `private, no-store`; the app sends no validators, and
  Dio would read a 304 as an error. Each call is one of the shared 500 per 15 min. A localhost browser origin
  is a 403 `CORS_DENIED` (web builds only).
- **Unverified**: everything with real audio (see the first item), the 403, 409, 400 and 429 bodies, what
  `audio: null` versus 503 means when the switch is flipped, and `GET` with a token for a premium or 18+ series.

### POST /episodes/{id}/audio/metrics (playback metrics)

Public, no bearer (a garbage one is ignored: the 400 below came back instead of a 401). Body
`{"event": "playback-start" | "buffering" | "playback-error", "durationMs": 0 to 120000}`; the answer is `204`
with no body, which the app must not parse. The Swagger documents 400 (show `message`) and 429. Checked live
on 2026-10-26 with raw requests: **a metric was accepted for the all-zero episode id**, so the server does not
check that the episode exists; a 204 says only that the body was valid.

- `event` must be one of the three names, exactly (`PLAYBACK-START` is a 400). `durationMs` is optional, a
  **number** from 0 to 120000: `-1`, `120001`, `"5"` and `null` are 400s, and **`1.5` is accepted**, so the
  app's whole milliseconds are fine. An unknown key (`"extra": 1`) is a 400 "Unrecognized key". An empty
  body, a form-encoded body and `{}` are 400s (`expected object, received undefined`, and for `{}` the
  `event` list). A non-UUID id is a 400 on `params.id` ("Invalid UUID"), unlike the 404 of `GET .../audio`.
  All 400s are `VALIDATION_ERROR` with `details.issues`, and validation runs before anything else.
- A body that is not JSON, JSON `null`, and one of about 150 KB are a 500 `Серверийн алдаа гарлаа`; `GET`, `PUT`
  and `DELETE` on the path are HTML 404s; the preflight from `https://dev.dollsmanga.mn` is a 204 and a
  `localhost` origin is a 403 `CORS_DENIED` (web builds only). The 204 is `cache-control: no-store`.
- The route has **its own budget**: `ratelimit-policy: 2000;w=900`, separate from the 500 per 15 min
  that the catalogue, history, short video and audio-flag reads share (that counter kept falling by one
  per call while this one started at 1999). Validation failures count.

**Status in the app: integrated and tested, never run against a player on a device.** `ReaderAudioApi.metric`
(the public client, no bearer, `200` or `204` accepted, the body never read) is called through
`ReaderAudioService.report`, fire and forget, by `ReaderAudioSession`: one `playback-start` per session (when
sound is really coming out after the viewer asked; `durationMs` is the time from the press to that moment),
one `buffering` per stall of at least 500 ms (at most one per 10 s; `durationMs` is the stall), and up to 3
`playback-error` per session (no `durationMs`). `durationMs` is clamped to 0 to 120000 before sending, which
matches the limits just seen. A 429 stops all metrics for the `Retry-After` the server sent (one minute if
none). Every other failure is dropped without a message. No user, URL or token is sent. Existing tests cover
the API, the service and the session's rules; a new read-only live check in `tool/community_api_smoke_test.dart` sends an
empty body and expects the `VALIDATION_ERROR` 400, which records nothing (the check never sends a valid
metric, as the file promises).

- **LOW (checked in the backend source)**: `durationMs` of a `playback-start` is the **time to start**, kept for a p95 in the
  API process; that is what the app sends (press to sound). For `buffering` it is the stall length, and nothing is kept for
  `playback-error`. The Swagger example's 120000 is just the maximum.
- **LOW (checked in the backend source)**: any UUID is accepted and nothing is written to the database; the route only adds to
  in-memory counters, which reset when the API restarts, so a junk or lost metric costs nothing and also proves nothing.
- **MEDIUM**: metrics are lossy by design. Offline, a 5xx, a 400 and a 429 all drop the event, with no retry
  and no log. After a 429 every metric of every chapter waits for `Retry-After`; a `Retry-After` of 0 stops
  nothing, which is harmless here because a metric is sent only on an event, never in a loop. The Swagger asks
  to show the 400's `message` to the user; the app shows nothing, on purpose, so that a metric can never
  interrupt a listen.
- **LOW**: the session's counts are small: a `playback-start` per sheet opening (each opening is a new
  session), so a viewer who opens and closes the sheet ten times sends ten. Stalls are capped by the 10 s gap
  and errors by 3 per session.
- **LOW**: a future field (a position, the asset version) would be a 400 for the whole metric, because unknown
  keys are refused. The app sends only `event` and `durationMs`.
- **Unverified**: that metrics are stored or read anywhere, what `durationMs` means for each event, the 429
  headers and body, and the 204 under a real player's stall and error events.

### GET /comments (comments of a series or a chapter)

Optional bearer (`hasHearted` is the viewer's own). Query: `targetType` (`SERIES` or `EPISODE`), `targetId`,
`cursor`, `limit` (default 20). The answer is `{"status": "success", "data": {"comments", "nextCursor"}}`:
top-level comments, newest first; each has `replies`, its first 2, oldest first, and `replyCount`, the total;
`nextCursor: null` ends the list. The Swagger documents 400, 401, 403, 404 and 429. Checked live on
2026-10-26 through the app's own `CommentsApi`: of 3 series and 7 chapters, **one thread has comments**
(episode 1 of `test`: one comment with 2 replies, written on 2026-10-12 and 2026-10-14 by the `Test` user);
the other 9 are `{"comments":[],"nextCursor":null}`. That one real thread parses, and it keeps the
documented order and counts (newest first, replies oldest first, `replyCount` 2, a reply's `parentId` equal to
its comment).

**Status in the app: integrated and tested.** `CommentsApi.list` (the optional-bearer client) feeds
`CommentsService` (threads per target, cursor paging, replies completed from `GET /comments/{id}/replies`,
a silent refresh after 2 minutes, an epoch per load so a late page never overwrites a newer one, duplicate
ids dropped, a cursor that repeats ends the list) and the comment sheet, the Reader and the Detail page. The
app clamps `limit` to 1 to 50 (the server's range) instead of sending a value it would refuse. The live check
in `tool/community_api_smoke_test.dart` now reads the series thread and every chapter thread of up to 3 series
(10 threads today) and asserts the documented order and counts for whatever comments exist.

Seen live and not in the Swagger:
- **Validation**: `targetType` is exact (`series` and `BOOK` are 400s); a missing `targetType` or `targetId` is a
  400 with `details.issues`. `limit` is an integer from 1 to 50: `0`, `-1`, `51`, `abc`, `1.5` and an empty value
  are 400s. `targetId` is any string: an unknown id, a non-UUID, and an episode id sent as `SERIES` (or the
  reverse) are 404s.
- **Cursor**: it is the id of the last comment of the page, and it must name an existing comment. A made-up
  one, even a valid UUID, is a 400 `{"status":"error","message":"Cursor comment олдсонгүй"}` with no `code`.
  The server reads one row more than `limit` to decide: `limit=1` on a thread with exactly one comment gave
  `nextCursor: null`. The replies route works the same way (`limit=1` returned the first reply and its id as
  `nextCursor`).
- **Extra field**: every comment and reply has `isHomeFeatured` (the Home selection flag); the app ignores it.
- **Headers**: the 200 has **no `cache-control`**, `vary: Origin` only, a weak ETag (a matching `If-None-Match`
  is a 304) and `cf-cache-status: DYNAMIC`; the 401s are `private, no-store`. A garbage bearer is a 401
  `ACCESS_TOKEN_INVALID` even though the token is optional; an unknown query key and a trailing slash are
  ignored; a `localhost` browser origin is a 403 `CORS_DENIED`; the call spends the shared 500 per 15 min.

- **MEDIUM**: one malformed row fails the whole page. Every comment and every nested reply needs `id`,
  `targetType` (`SERIES` or `EPISODE`), `targetId` and a parsable `createdAt`; anything missing gives "Серверийн
  хариуг уншиж чадсангүй." and a retry button, and the other rows are lost with it (a test pins this). Missing
  optional fields are fine: no `user` is read as "Хэрэглэгч", no `replyCount` falls back to the preview's size.
  Only one real comment exists on api-dev, so real data's variety is untested.
- **MEDIUM**: the cursor names a comment. If that comment is gone when the next page is asked, every retry is
  the same 400 until the thread is reloaded (the footer's retry resends the same cursor; the silent refresh
  after 2 minutes or leaving and re-opening mends it). Whether a soft-deleted comment (`isDeleted: true`) stays
  findable as a cursor was not seen.
- **MEDIUM**: the answer depends on the viewer (`hasHearted`) but is `Vary: Origin` only and has no
  `Cache-Control`. Cloudflare marks it `DYNAMIC` today, so nothing is shared; a cache rule that keyed on the
  URL would give one viewer's `hasHearted` to everyone. Worth `Cache-Control: private` or `Vary: Authorization`
  on the server.
- **MEDIUM**: a loaded thread is trusted for 2 minutes. A heart set on another device, a new comment or a
  deletion shows after the next silent refresh (when the screen is opened again after that), not before. Hearts
  and posts made in this app update the list at once.
- **LOW**: a parent's `updatedAt` moves when someone replies (it was 3 ms after the second reply's
  `createdAt`), so it is not an "edited" marker. The app does not use it as one.
- **LOW**: the 404 text reads "Коммент бичих цуврал олдсонгүй" (no series to comment on) and "... анги ..."
  (no episode), even on a read, and has no `code`. The app shows the server's wording.
- **LOW**: a missing `nextCursor` key, or an empty string, ends the list; unlike the short video feed, which
  treats a missing key as a failure. The server always sent the key.
- **Unverified**: any page after the first (only one root comment exists, so list paging was never seen; only
  the replies paging with `limit=1` was), the 403 on a read, `hasHearted: true` for a signed-in viewer, hidden or
  deleted rows inside a list, and the 429 body.

### POST /comments (write a comment or a reply)

Bearer required. A new comment sends `content`, `targetType` and `targetId`. A **reply** also sends `parentId`
(a top-level comment of the same target; a reply to a reply goes to its thread's top-level comment) **and**
`replyToUserId`, both together; `replyToUserId` without `parentId` is refused. The 201 is
`{"status": "success", "data": <the created comment>}` with `user`, `replyToUser` (null for a top-level
comment) and zero counts. The Swagger allows **5 writes a minute per IP**, and documents 400, 401, 403, 404 and
429. Checked live on 2026-10-26 **without a valid token only**: no comment was written and no account
exists, so the 201 body and everything behind the auth check are unverified.

- The credential is checked first, before any validation: no token is a 401 `AUTH_REQUIRED`, a garbage bearer
  is a 401 `ACCESS_TOKEN_INVALID`, and an empty body, a blank text, an unknown `targetType`, a 5,000
  character text, a lone `parentId` and a lone `replyToUserId` are all that same 401. So the 400 bodies, the
  content limit, the duplicate and spam rules and the 403 were never seen. A body that is not JSON, JSON
  `null` and a 150 KB body are a 500 `Серверийн алдаа гарлаа` before the auth check; a trailing slash reaches the
  auth check; `PUT`, `PATCH` and `DELETE` on `/comments` are 401s too; the preflight is a 204.
- The 401 spends the shared 500 per 15 min (`ratelimit-policy: 500;w=900`, `cache-control: private, no-store`).
  The 5 per minute write limit sits behind the auth check and was not reached.

**Status in the app: integrated and tested, never run with a real account.** `CommentsApi.create` (the
required-bearer client, bound to the signed-in account, a 200 or a 201 accepted) is called by
`CommentsService.post` and `reply` from the comment composer. The text is trimmed and a blank one is not sent;
the composer limits the box to 1,000 characters, a number the Swagger never gives; one post per target and one
reply per thread are in flight at a time; a failure keeps the draft and shows the server's message; a 401 is
refreshed and the POST sent once more (safe, the 401 comes before anything is created). A new top-level comment is
shown first and a new reply is added to its thread with the count raised. **Two changes in this round:**
- `create` now refuses a half reply (only `parentId`, or only `replyToUserId`) before sending. The service sends
  no `replyToUserId` when the answered comment's author has no id (checked with the real code before the
  change: only `parentId` went out), which the server would refuse and which would have spent one of the 5
  writes a minute. The viewer now sees "Хариу бичих хэрэглэгч тодорхойгүй байна." and nothing is sent.
- A post or reply that got **no answer** (a dropped connection, a 5xx, or a 201 whose body could not be read)
  now refreshes the thread in the background. Before, the viewer saw only "failed", kept the draft, and a second
  tap posted a duplicate if the first had been saved (checked: a 201 with an unreadable body, and a dropped
  connection, both gave a plain failure with no refresh). A refusal that saved nothing (a 4xx) does not refresh.
  Tests: one in the API for the pairing, three in the service (the refresh, no refresh on a refusal, the half
  reply), and a no-write live check that an anonymous post or edit is a 401 `AUTH_REQUIRED`.

- **HIGH**: no success was ever seen: the 201 body (`replyToUser`, `userId`, counts), the validation messages,
  the content limit, whether `targetId` must exist (a 404 on a read says so), and the 403 (who may not write)
  are all unverified. The parser reads the Swagger's example shape and needs `id`, `targetType`, `targetId` and
  `createdAt`; anything else missing is "Серверийн хариуг уншиж чадсангүй." even though the server saved the
  comment, which is the unreadable-201 case above.
- **MEDIUM**: the 5 writes a minute are **per IP**, not per account. Many phones behind one mobile network or
  one office router share it, so a viewer can get a 429 without having written anything. The app shows the
  server's message and keeps the draft; it does not read `Retry-After`, has no countdown and does not slow the
  sender, so every tap past the limit is another refused request.
- **MEDIUM**: a duplicate is still possible. No request carries an idempotency key, so a POST that is saved and
  whose answer is lost is shown as failed. The refresh above lets the viewer see it; a viewer who retries
  before it arrives posts twice, and the server's own duplicate rule (if any) was not seen. A `Idempotency-Key`
  or a duplicate check on the server would close it.
- **MEDIUM**: the 1,000 character box limit is a guess. If the server's limit is lower, a long text is a 400 whose
  message the app shows; if it counts differently (bytes, UTF-16 units) a Mongolian text may hit it earlier than
  the box suggests.
- **LOW**: a reply is added to the replies on screen after the preview, which may hold only 2 of N, so a new
  reply can sit right after the preview with older ones not yet loaded between them, until the replies are
  fetched. Its count is raised by one.
- **LOW**: the app can send a reply whose `replyToUserId` is the viewer's own id (answering oneself, as the
  seeded thread does); whether the server accepts that was not seen.
- **Unverified**: the whole success path, the 400 and 403 bodies, the limits, the 429 body, and a post to a
  premium, 18+ or hidden series.

### GET /comments/{parentId}/replies (the replies of one comment)

Optional bearer (`hasHearted`). Query `cursor` and `limit` (default 20). `data.replies` are the replies
oldest first, with their own paging, separate from the 2-reply preview that comes with the comment list;
`nextCursor: null` ends it. The Swagger documents 400, 401, 403, 404 and 429. Checked live on 2026-10-26
through the app's own `CommentsApi`, on the one real thread of api-dev (episode 1 of `test`, a comment with 2
replies from 2026-10-12 and 2026-10-14): the replies come oldest first, the first 2 of the list's preview are
the start of this list, and walking them with `limit=1` gives the same two ids as one request for all, with
the last page's `nextCursor` null. Raw requests showed what the cursor is: the id of the **last reply of the
page**, present only when more exist (`limit=1` gave the first reply's id, the second page gave `null`), and a
cursor naming the last reply gives an empty page.

**Status in the app: integrated and tested.** `CommentsApi.replies` (the optional-bearer client, the id
percent-encoded, `limit` kept within 1 to 50) feeds `CommentsService.loadReplies`: the first page replaces
the preview but keeps replies written in this session, later pages follow `nextCursor`, duplicates are
dropped, and a page that adds nothing or repeats its cursor ends the list. The comment card loads them when it
is expanded with more replies than it holds, and offers "Бусад хариултыг харах" for the rest. The live check
in `tool/community_api_smoke_test.dart` now also compares the preview with the start of the list and walks the
replies one at a time against one request for all of them. No app code changed.

- **MEDIUM**: the cursor is a reply id. If that reply is gone when the next page is asked, the answer is a 400
  `{"status":"error","message":"Cursor comment олдсонгүй"}` (no `code`) on every retry, because the footer's
  retry resends the same cursor; only a reload of the thread mends it. A cursor that belongs to another thread
  (the parent's own id, say) is a 400 "Reply cursor өөр parent comment-д хамаарч байна". The app never mixes
  cursors between threads, since each thread keeps its own.
- **MEDIUM**: a parent that disappears while its card is open is a 404 `Parent comment олдсонгүй`: English, no
  `code`, shown to the viewer as the server wrote it, with a retry that cannot succeed until the list is
  reloaded. The same text is the answer for a non-UUID and for an upper-case UUID (the ids the app holds are
  the server's lower case).
- **LOW**: a **reply's** id used as `parentId` is an empty `200` (`"replies": []`), not a 404 or a 400, so a
  caller that mixed up its ids would silently see "no replies". The app asks only with top-level ids.
- **LOW**: `limit` is an integer from 1 to 50 (`0`, `51`, `abc` and `1.5` are 400s); the app asks with the
  default 20 and clamps what it is given. A garbage bearer is a 401 `ACCESS_TOKEN_INVALID` even though the
  token is optional; an unknown query key and a trailing slash are ignored; `POST`, `PUT`, `PATCH` and `DELETE`
  on the path are 401s (the credential is checked first).
- **LOW**: like the list, the 200 has no `cache-control` and `vary: Origin` only, while `hasHearted` depends on
  the viewer; Cloudflare reports `DYNAMIC` today (see `GET /comments`).
- **Unverified**: a thread with more than 20 replies (the default page and a real `nextCursor` after a full page),
  `hasHearted: true` for a signed-in viewer, a deleted placeholder inside the list (`isDeleted`), the 403 and the
  429 body.

### PATCH /comments/{id} (edit your own comment)

Bearer required. Body `{"content": ...}`; only the author may change it; `data` is the updated comment. The
Swagger documents 400, 401, 403, 404 and 429. Checked live on 2026-10-26 **without a valid token only**: no
comment was edited, and none could be, so the 200 body and everything behind the auth check are unverified.

- The credential is checked first, before the id and the body: no token is a 401 `AUTH_REQUIRED`; a garbage
  bearer and a `Basic` scheme are a 401 `ACCESS_TOKEN_INVALID`; and a real comment id, an unknown UUID, a
  non-UUID, `{}`, an empty text all give that same 401, so the 400, 403 and 404 bodies were never seen. A body
  that is not JSON, or JSON `null`, is a 500 `Серверийн алдаа гарлаа` before the auth check. A trailing slash
  reaches the auth check. **Every method on `/comments/{id}` is a 401 without a token, `GET` and `PUT` too**
  (there is no public read of a single comment), and the 401s are `cache-control: private, no-store` and
  spend the shared 500 per 15 min. The preflight is a 204 (`PATCH` allowed); a `localhost` origin is a 403
  `CORS_DENIED`.

**Status in the app: integrated and tested, never run with a real account.** `CommentsApi.update` (the
required-bearer client, bound to the signed-in account; the id percent-encoded; only the trimmed `content` is
sent; a blank text is refused before sending) is called by `CommentsService.edit` from the composer, and only
on the viewer's own text (ownership is decided by the author's id, since the API does not say who may edit).
The answer's text, `updatedAt`, `reactionCount` and `hasHearted` replace the card's; the reply count and the
reply preview, which the answer may not repeat, are kept. One edit per comment at a time; a failure keeps the
editor open with the server's message; a 401 is refreshed and the PATCH sent once more (safe: an edit sets the
text, it does not add to it). **Two changes in this round:**
- An edit whose text equals the comment's (after trimming) is **not sent**. The editor opens with the current text,
  so an accidental "save" would have spent a write and moved `updatedAt`. It closes as a success.
- An edit that got **no answer** (a dropped connection, a 5xx, an unreadable 200) now refreshes the thread in the
  background, like a post. Before, the card kept the old text while the server may have the new one, and the
  viewer could not tell. A resend is harmless (an edit is idempotent), but the stale card was misleading; a
  refusal that changed nothing (a 4xx) does not refresh. Two new tests; the live check for anonymous writes
  now covers the edit.

- **HIGH**: no success was ever seen. The 200 body, the 400 messages, the content limit (the same unknown as the
  post), whether an edit has a time window, whether an edited comment is marked, and the 403 for another's
  comment are all unverified. The parser needs `id`, `targetType`, `targetId` and `createdAt` in the answer;
  without them an edit that was saved is shown as "Серверийн хариуг уншиж чадсангүй."
- **MEDIUM**: ownership is judged by the app, not asked of the server. The edit button shows on a comment whose
  author id equals the signed-in account's. A comment with no author id cannot be edited from here, and an
  account whose id differs between `/auth/mobile/me`, `/user/me` and the comment `userId` would not see its
  own button. The server's 403 is the real check.
- **MEDIUM**: the edit competes with the shared write budget. The Swagger documents 5 writes a minute per IP for
  posting and a 429 here too; whether an edit shares that counter, and whether it is per IP, was not seen. The
  app does not read `Retry-After`.
- **LOW**: an edit moves the comment's `updatedAt`, as does a reply to it (seen on the real thread: the parent's
  `updatedAt` was 3 ms after its second reply). The app does not show an "edited" mark, so `updatedAt` is not used
  as one; if the server later marks edits, it will not appear until the UI reads it.
- **LOW**: the edit of a reply or of a comment the thread no longer holds replaces what is on screen, if
  anything; a comment deleted by someone else meanwhile is a 404 shown as the server wrote it.
- **Unverified**: the whole success path, the 400, 403, 404 and 429 bodies, an edit window, and an edit of a
  deleted placeholder (`isDeleted`).

### DELETE /comments/{id} (delete your own comment)

Bearer required, no body; the answer is `204` with nothing to parse. The viewer deletes their own comment;
**a comment that has replies may become a soft-deleted placeholder** so the thread stays readable. The Swagger
documents 400, 401, 403, 404 and 429. Checked live on 2026-10-26 **without a valid token only**, and the real
thread on api-dev was read again afterwards and was intact: no comment was deleted, and none could be.

- The credential is checked first, before the id: no token is a 401 `AUTH_REQUIRED`; a garbage bearer and a
  `Basic` scheme are a 401 `ACCESS_TOKEN_INVALID`; a real id, an unknown UUID, a non-UUID and a stray body are the
  same 401. So the 204, the 400, 403 and 404 bodies, and the soft-delete answer were never seen. A body that is
  not JSON is a 500 before the auth check; a trailing slash, `/replies` and `/reactions/heart` under the id are
  401s for `DELETE` as well. The 401s are `cache-control: private, no-store` and spend the shared 500 per 15
  min; the preflight is a 204; a `localhost` origin is a 403 `CORS_DENIED`.

**Status in the app: integrated and tested, never run with a real account.** `CommentsApi.delete` (the
required-bearer client, bound to the signed-in account, the id percent-encoded, a 200 or 204 accepted, the body
never read) is called by `CommentsService.delete` after the viewer confirms, and only on their own text. The
card is then updated from what the app knows: a reply is removed and its parent's count lowered; a top-level
comment with replies (by the app's own `replyCount`) becomes a "deleted" placeholder with its replies kept; one
without replies disappears. One delete per comment at a time; a refusal changes nothing and shows the server's
message; a 401 is refreshed and the DELETE sent once more. **Two changes in this round:**
- A **404 on a delete counts as done**: the comment is already gone (a lost 204 sent again, or removed from another
  device), so it leaves the screen instead of staying with an error that the viewer cannot clear. The
  bookmarks code does the same.
- A delete that got **no answer** (a dropped connection, a 5xx) refreshes the thread in the background, so the card
  shows whether it went; a refusal (403, 429, 400) changes nothing and does not refresh.
Two new tests, and the live check for anonymous writes now covers the delete.

- **HIGH**: no success was ever seen: the 204, the soft-delete behaviour, the 403 for another's comment and the 404
  are all unverified.
- **MEDIUM**: the app guesses between a placeholder and a removal from its own `replyCount`. If the server soft-deletes
  by another rule (say, when any reply exists, deleted ones included), the card is wrong until the next refresh (2
  minutes at most when the screen is opened again): a placeholder where the server removed the comment, or a removed
  card where the server kept a placeholder. A reply count that includes deleted replies has the same effect.
- **MEDIUM**: whether a soft-deleted comment keeps counting in its parent's `replyCount`, and whether a deleted reply
  still appears in the replies list as `isDeleted`, was not seen. The app lowers the parent's count by one on a
  deleted reply and drops the reply from view, so a server that still counts or lists it disagrees until a refresh.
- **MEDIUM**: a deleted comment may remain a valid cursor, or not (see `GET /comments`); a hard-deleted comment that is
  the cursor of the next page makes the next request a 400 on every retry until the thread is reloaded.
- **LOW**: a delete is final from the viewer's side: the confirmation dialog is the only guard, and there is no undo.
  Hearts on it are lost with it (a soft delete keeps `reactionCount`).
- **LOW**: the delete spends one of the shared 500 per 15 min, and the 429 is not read for `Retry-After`; whether a
  delete shares the 5 writes a minute of a post was not seen.
- **Unverified**: the whole success path, the soft-delete answer for a comment with replies, the 400, 403, 404 and 429
  bodies, and a delete of someone else's comment by staff.

### POST /comments/{id}/reactions/heart (toggle a heart)

Bearer required, no body. A toggle: a heart that is there is removed, one that is not is added, so **a repeated
request flips the state again**. The answer is `{"status": "success", "data": {"commentId", "targetId",
"parentId", "reactionCount", "hasHearted"}}`. The Swagger documents 400, 401, 403, 404 and 429. Checked live on
2026-10-26 **without a valid token only**: nothing was toggled (the real comment still showed `reactionCount` 0)
and the 200 body is unverified.

- The credential is checked first, before the id: no token is a 401 `AUTH_REQUIRED`; a garbage bearer is a 401
  `ACCESS_TOKEN_INVALID`; a real comment id, a reply's id, an unknown UUID, a non-UUID and a stray body are the same
  401, so the 400, 403 and 404 bodies were never seen. A body that is not JSON, or JSON `null`, is a 500
  `Серверийн алдаа гарлаа` before the auth check. A trailing slash reaches the auth check; `GET`, `PUT`, `PATCH`
  and `DELETE` on the path are 401s too; the 401s are `cache-control: private, no-store` and spend the shared 500 per
  15 min; the preflight is a 204; a `localhost` origin is a 403 `CORS_DENIED`.

**Status in the app: integrated and tested, never run with a real account.** `CommentsApi.toggleHeart` (the
required-bearer client, bound to the signed-in account, 200 or 201 accepted) is called by
`CommentsService.toggleHeart` from the heart on a comment or a reply. It shows the new state at once, takes the
server's `hasHearted` and `reactionCount` from the answer, and puts the old state back if the request is refused
(the server's message is shown). One request per comment is in flight; a tap meanwhile does nothing. **It is
never repeated by the app**: not after a refusal, a 5xx or a dropped connection. The only automatic repeat is
the shared client's single replay after a 401, which is safe because that 401 comes before anything is
toggled. When the outcome is unknown (no answer, a 5xx), the thread is refreshed in the background so the heart
shows what the server holds. **One change in this round:** the answer is now applied only if its `commentId` is the
comment that was tapped (case-insensitive); an answer about another comment is an unreadable result, so the heart
goes back and the thread refreshes instead of the wrong comment being updated. A test covers it, and the live
check for anonymous writes now includes the heart.

- **HIGH**: no success was ever seen: the 200 body, the 403 (a heart on one's own comment, a hidden or deleted one),
  the 404 and the 400 are unverified. The parser needs a boolean `hasHearted`, an integer `reactionCount` of 0 or
  more and a `commentId`; `targetId` and `parentId` are read and unused.
- **MEDIUM**: a toggle can invert the viewer's intent. The app decides what to show from its own copy of the heart; the
  server decides from its own. If the heart was set on another device after this list loaded, a tap meant to add it
  removes it: the screen first shows a filled heart, then the server's answer turns it empty. Nothing fetches the
  state first, and the list is trusted for 2 minutes.
- **MEDIUM**: after an answer that may be lost, a heart on a **reply** may stay wrong. The refresh reloads the top-level
  list, which marks the replies as stale but only fetches them again if their count exceeds what is held, so a fully
  loaded reply keeps the rolled-back heart until its replies are fetched again (leaving and re-opening the thread). A
  heart on a top-level comment is corrected by the refresh.
- **MEDIUM**: each tap is one request of the shared 500 per 15 min, and a viewer who hearts many comments quickly
  sends one for each; a 429 puts that heart back and shows the message. The app does not read `Retry-After` and has
  no spacing between taps on different comments.
- **LOW**: the heart's own request cannot be made idempotent from the client. A proxy, a mobile stack or a future retry
  layer that repeats a POST would undo the toggle. The app's HTTP client (`dart:io`) does not retry, and Dio has
  no retry interceptor here; the Swagger asks for exactly this care.
- **LOW**: whether `reactionCount` includes the viewer's heart on a soft-deleted comment, and whether a deleted
  comment can be hearted (the app offers no heart on one), was not seen.
- **Unverified**: the whole success path, `reactionCount` after a remove, the 403 and 404 bodies, and the 429 body.

### GET /chat/series (the chat rooms)

Bearer required, and the viewer must be **Premium or staff** with chat switched on. `data` is an array of
rooms; the unified room has the id `global`; a `thumbnail` that is a relative `/images/...` path is joined to the
**web frontend** origin, never to the API's. The Swagger documents 400, 401, 403 ("no Premium or staff, or not
allowed"), 404, 429 and 503 (`CHAT_DISABLED`), and the 200 schema is only `[{"additionalProp1": {}}]`. Checked
live on 2026-10-26 **without a valid token only**: no account exists, so no room was ever listed.

- The credential is checked first: no token is a 401 `AUTH_REQUIRED`; a garbage bearer and a `Basic` scheme are a 401
  `ACCESS_TOKEN_INVALID`; neither body has a `status` key (as on every chat route). So neither the 503 `CHAT_DISABLED`
  nor the 403 was reached: it is not known whether chat is switched on in api-dev, nor whether the switch is checked
  before or after the credential. A query string and a trailing slash still reach the auth check; `POST`, `PUT`, `PATCH`
  and `DELETE` on the path, `/chat/global` and `/chat/series/global` are 401s too. The 401s are `cache-control:
  private, no-store`, spend the shared 500 per 15 min, the preflight is a 204, and a `localhost` origin is a 403
  `CORS_DENIED` (web builds only).
- **A Socket.IO server answers on the API host**: `GET /socket.io/?EIO=4&transport=polling` is a 200 with the
  Engine.IO handshake (`upgrades: ["websocket"]`, `pingInterval` 25000, `pingTimeout` 20000, `maxPayload`
  1000000). Nothing was connected to it. Its namespaces, authentication and events are still undocumented
  (`docs/community-api.md`, question 4), so new messages reach the app only when a room is loaded again.

**Status in the app: integrated and tested, never run with a Premium or staff account.** `ChatApi.rooms` (the
required-bearer client, bound to the signed-in account, relative thumbnails joined to `WEB_BASE_URL` and dropped
when it is unset) feeds `ApiChatRepository.loadRooms`; the chat list shows a spinner, then the rooms (a room's title is
the server's `title` or `name` when sent, else the catalogue's name for that series id, with the unified room called
"Нэгдсэн чат"), pull-to-refresh, an empty state with a refresh button, and, on a failure, the server's message with a
retry. A refresh that fails keeps the list. Duplicate ids are listed once. Rooms are never marked premium by the app:
the server decides. The live check in `tool/community_api_smoke_test.dart` confirms an anonymous call is a 401
`AUTH_REQUIRED`. No app code changed.

- **HIGH**: the room shape was never seen. The Swagger gives no fields; the parser takes `id` (required), `title` or
  `name`, `thumbnail` and `memberCount`. A room with a different key for any of them still lists, with no title or
  picture, but **one row without an `id` fails the whole list** ("Серверийн хариуг уншиж чадсангүй."), as does a
  `null` or non-object row or a `data` that is not an array (a test pins it). Chat would then show an error for
  everyone while the server is only odd in one row.
- **HIGH (staging)**: staging builds set `DOLLS_MOCK_DATA=false`, so the Chat tab is live for every account, and
  chat needs Premium or staff. An ordinary account meets the 403 in the list: a lock icon and the title "Захиалагчдад
  нээлттэй", the server's words (or "Чатад Premium эсвэл staff эрхтэй хэрэглэгч оролцох боломжтой.") and a "Дахин
  оролдох" button that cannot succeed. There is no preview of chat and no link to become Premium. A switched-off chat is
  the same screen titled "Чат түр хаалттай" for a 503.
- **MEDIUM**: the list is read when the tab opens (once per account and again on refresh or retry); an account that
  becomes Premium meanwhile does not see rooms until it pulls to refresh or retries. A sign-out or another account
  starts from nothing.
- **MEDIUM**: relative thumbnails need `WEB_BASE_URL`. It is empty by default, the staging workflow reads the
  `WEB_BASE_URL` repository variable (empty is allowed), and without it every relative `/images/...` thumbnail is
  left out and the room shows the catalogue's cover or none. The origin api-dev allows for browsers is
  `https://dev.dollsmanga.mn`; whether that serves `/images/...` was not checked.
- **MEDIUM**: a room is named by the catalogue when the server sends no title, by the room's id. A room whose id is
  not a series the catalogue holds, other than `global`, would have no name or cover from that source.
- **LOW**: members, unread counts, typing and new messages are not in these routes; only the Socket.IO server
  could carry them.
- **Unverified**: the whole 200, the room fields (`title` or `name`, the thumbnail form, `memberCount`), whether
  `global` is always listed and first, the 403 and 503 bodies and order, and the 429 body.

### GET /chat/series/{seriesId} (one chat room)

Bearer required, Premium or staff, chat switched on. `data` is the room's information with `memberCount`;
`seriesId=global` is the unified chat. The Swagger documents 400, 401, 403, 404, 429 and 503 (`CHAT_DISABLED`), and
the 200 is only `{"additionalProp1": {}}`. Checked live on 2026-10-26 **without a valid token only**, so no room
was ever read.

- The credential is checked first, before the id: no token is a 401 `AUTH_REQUIRED`; a garbage bearer is a 401
  `ACCESS_TOKEN_INVALID`. The same 401 answers `global`, a real series id, the all-zero UUID, a non-UUID, `GLOBAL`,
  an encoded slash (`a%2Fb`), a traversal (`..%2Fseries`) and a padded id, so a 400, 403, 404 or 503 was never
  seen, and whether the id is case-sensitive is not known. A trailing slash and a query string reach the auth
  check, `POST`, `PUT`, `PATCH` and `DELETE` on the path are 401s, and the 401s are `cache-control: private,
  no-store` and spend the shared 500 per 15 min. A `localhost` origin is a 403 `CORS_DENIED`.

**Status in the app: integrated and tested, never run with a Premium or staff account.** `ChatApi.room` (the
required-bearer client, the id trimmed and percent-encoded so a `/` or `..` cannot change the route) is asked by
`ApiChatRepository` **beside** the first page of messages every time a room is opened or reloaded. It supplies
only the member count, a name and a picture; the messages alone decide whether the room opens, so a failure of
the details is dropped without a trace. **One change in this round:** the answer is now always the room that was
asked for. Before, the body's own `id` became the room's key; a server whose room `id` differs from the
`seriesId` in the path (a room's own id, say) would have stored a room under one key that opens another. A test
covers it.

- **HIGH**: the shape was never seen: the app reads `id` (optional here), `title` or `name`, `thumbnail` (a relative
  `/images/...` is joined to `WEB_BASE_URL`, else dropped) and `memberCount` (an integer, kept at 0 or more). The
  Swagger says only "room information and `memberCount`". Anything else in it is ignored.
- **MEDIUM**: its failures are invisible. A 403, a 429, a 503 or a bad body on the details leaves the room opening
  from the messages with no member count and no name from the server, and nothing tells the viewer or the log.
  Only the messages' own failure is shown.
- **MEDIUM**: every room open and every refresh is **two** requests of the shared 500 per 15 min, the details and the
  messages, in parallel. When the viewer lacks Premium both are 403s, so the details request is a certain waste.
  Asking for the details only after the messages succeeded would halve that, at the cost of a slower first
  member count.
- **MEDIUM**: `memberCount` is read once per load and is not live: without Socket.IO nothing updates it while the room
  is open. Whether it means members of the room or people online is not said.
- **LOW**: the details' `title` or `name`, when sent, replaces the list's for the same room, so a room whose two
  names differ is renamed when it is opened. The member count and the picture are kept from an earlier read when
  a later one lacks them.
- **LOW**: `global` is the unified room's id and is used as is (lower case). Whether `GLOBAL` or an id with
  other whitespace is accepted was not seen.
- **Unverified**: the whole 200, the 400, 403, 404, 429 and 503 bodies and their order against the credential, and
  whether the details change while the room is open.

### GET /chat/series/{seriesId}/messages (a room's message history)

Bearer required, Premium or staff, chat on. `data.messages` and `data.nextCursor` (`null` ends the history); the
`cursor` query is a message id (a UUID) and `limit` defaults to 30. A message is `id`, `content`, `createdAt`,
`user` and `replyTo` (the last two documented only as "an object"). The Swagger documents 400, 401, 403, 404, 429
and 503 (`CHAT_DISABLED`), and notes that new messages in real time need a **separate Socket.IO connection**.
Checked live on 2026-10-26 **without a valid token only**: no message was ever read.

- The credential is checked first, before the room, the cursor and the limit: no token is a 401 `AUTH_REQUIRED`; a
  garbage bearer is a 401 `ACCESS_TOKEN_INVALID`; `global`, a series id, a non-UUID room, a UUID cursor, a
  non-UUID cursor, `limit=0` and `limit=1000` all give that same 401. So the 400s (the UUID cursor, the limit
  range), the 403, 404 and 503, and the maximum `limit` were never seen. A trailing slash reaches the auth check;
  `POST`, `PUT`, `PATCH` and `DELETE` on the path are 401s, and a non-JSON body to the `POST` is a 500 before the
  auth check. The 401s are `cache-control: private, no-store` and spend the shared 500 per 15 min; the
  preflight is a 204; a `localhost` origin is a 403 `CORS_DENIED`.

**Status in the app: integrated and tested, never run with a Premium or staff account.** `ChatApi.messages` (the
required-bearer client, the room id percent-encoded, no `limit` sent so the server's 30 applies, `limit` kept within 1
to 50 if a caller sets one) feeds `ApiChatRepository.loadRoom` and `loadOlder`. A room opens from its first page; the
messages are held in time order whatever order the server sends them in (by `createdAt`, ties by arrival); a
**reload** that overlaps what is held adds what is new, drops the held messages that its span covers but no longer
lists (deleted, see `DELETE /chat/messages/{id}`) and keeps the cursor to older messages, while one with no overlap
replaces the room (there may be a gap); "older" follows `nextCursor` and stops at `null`, at a page that
adds nothing and at a repeated cursor. Authors come from `user` (an unknown author stays "Хэрэглэгч"), a reply's
quote from `replyTo`, and only an absolute `http(s)` avatar is used. Pull-to-refresh and the retry button are the
only things that reload a room. No app code changed this round.

Checked with the real page parser (a throwaway test, not kept):
- one message without `createdAt`, with an unparsable date, without an `id`, or a `null` row fails the **whole page**;
- a message with no `content` is an empty message; a missing `nextCursor` key, `null` and `""` end the history; a
  cursor that is a string is passed on unchanged whatever it looks like; a non-string cursor is a failure.

- **HIGH**: no message was ever seen. The `user` and `replyTo` shapes are guesses, the page order and the meaning of
  `nextCursor` are assumed (the app calls it "older"; if it led to newer messages the "older" loader would fetch
  the wrong side), and `content`, the unit of `createdAt` and soft-deleted messages are all unverified.
- **MEDIUM**: one malformed message fails the page. If it is on the first page the room does not open at all
  ("Серверийн хариуг уншиж чадсангүй." with a retry that fails again); if it is on an older page, "older" fails the
  same way each time. The room stays unreadable for everyone until the row is fixed on the server. Skipping unusable
  rows (as the short video feed does) would keep the room open at the cost of a silent gap.
- **MEDIUM**: chat is not live. Other people's messages appear only when the room is loaded again (pull to
  refresh, retry, reopening); nothing polls. The API host answers a Socket.IO handshake
  (`GET /socket.io/?EIO=4&transport=polling` is a 200), but its namespaces, authentication and events are not
  documented, so nothing is connected to it (`GET /chat/series` section).
- **MEDIUM**: a reload that does not overlap what is held replaces the room, so a viewer scrolled into old messages
  who pulls to refresh loses their place and the older pages they had loaded; one that does overlap keeps them. With
  a busy room the first page (30) may never overlap a long-open screen.
- **LOW**: the room's `limit` maximum is not known (the app uses 30 and, when asked, up to 50); an avatar given as a
  relative `/images/...` path is dropped, although a room thumbnail in the same API is joined to the web origin.
- **LOW**: each load of a room is also one details request (see `GET /chat/series/{seriesId}`), so two requests of
  the shared 500 per 15 min.
- **Unverified**: everything past the credential: the 200, the order of messages and meaning of the cursor, the 400
  for a bad cursor or limit, the 403, 404, 429 and 503 bodies.

### POST /chat/series/{seriesId}/messages (send a chat message)

Bearer required, Premium or staff, chat on. Body `{"content": 1 to 500 characters, "replyToId": <message id>}`
(the second only to answer); the 201 is the saved message in `data`. The Swagger warns that **sending the POST
again can create a second message**. It documents 400, 401, 403, 404, 429 and 503 (`CHAT_DISABLED`). Checked live on
2026-10-26 **without a valid token only**: nothing was posted, and the 201 body is unverified.

- The credential is checked first, before the room, the text and the reply id: no token is a 401 `AUTH_REQUIRED`; a
  garbage bearer is a 401 `ACCESS_TOKEN_INVALID`; an empty body, a 501 character text, a valid `replyToId`, a
  non-UUID `replyToId` and a non-UUID room all give that 401. So the 400 messages (the length rule, the reply
  rule), the 403, 404, 429 and 503, and the rate limit were never seen. A body that is not JSON, JSON `null` and a
  150 KB body are a 500 before the auth check; a trailing slash reaches the auth check. The 401s are `cache-control:
  private, no-store`, spend the shared 500 per 15 min, the preflight is a 204 and a `localhost` origin is a 403.

**Status in the app: integrated and tested, never run with a Premium or staff account.** `ChatApi.send` (the
required-bearer client, bound to the signed-in account, 200 or 201 accepted) is called by `ApiChatRepository.sendMessage`
from the room's composer. The text is trimmed, a blank one and one over 500 are refused before sending, and a
`replyToId` that is not a UUID is refused too; one send per room is in flight at a time. **It is never repeated on its
own**, not after a 5xx, a dropped connection or a rate limit; the only automatic repeat is the shared client's single
replay after a 401, which is safe because that 401 comes before the message could be saved. A saved message joins the
room at its server time, with the viewer as author if the answer omits `user`. When a failure may still have saved the
message (no answer, an unreadable 201, a gateway fault; not a 503 from chat itself, which means it is off) the room
is **loaded again** and the viewer is told "Мессеж илгээгдсэн эсэх тодорхойгүй. Түүхийг шалгаад дахин илгээнэ үү."; in
every failure the typed text and the reply target go back into the field. The live check that an anonymous chat call is
a 401 now includes the send. No app code changed this round.

- **HIGH**: no success was ever seen: the saved message's fields, the real 400 for a bad text or reply id, the 403 (and its
  difference from a missing Premium), the 404 for a deleted room or reply, and the rate limit are unverified. The parser
  needs `id` and `createdAt` in the answer; without them a message that was saved looks unreadable, and the room
  reload above is what shows it.
- **MEDIUM**: the 500 limit is counted in UTF-16 units, as a JavaScript `length` would (Dart's `String.length`). Emoji and
  other characters outside the basic plane count as two, so 251 emoji are refused locally ("Мессеж 500 тэмдэгтээс ихгүй
  байна.") although they are 251 characters. If the server counts something else (code points, or bytes, which would
  hit Cyrillic text at 250 letters), the app and the server disagree. The text box has **no counter and no limit**: the
  viewer learns of the limit only after pressing send, and the words come back into the field.
- **MEDIUM**: a duplicate is still possible. Nothing identifies a send, so a message that was saved while its answer was lost
  can be sent again by a viewer who does not check the history first. The reload and the warning make that unlikely, not
  impossible; an idempotency key on the server would close it.
- **MEDIUM**: the rate limit of chat posts is unknown (the comments allow 5 writes a minute per IP). The app does not read
  `Retry-After`, shows the server's message on a 429 and leaves the words in the field.
- **LOW**: the message appears only after the server answers; there is no local echo, so on a slow network the field is
  disabled until the answer or a timeout (20 s receive timeout).
- **LOW (checked in the backend source)**: a `replyToId` that names no message in the room is **not an error**: the server
  sends the message without a quote. A reply to a message from another room is the same. The quote in the saved message
  (`replyTo.id`, `content`, `userName`) is a snapshot taken when it was sent.
- **Unverified**: the whole success path, the unit of the 500 limit, the 400, 403, 404, 429 bodies, whether staff and
  Premium share one rate limit, and whether the server filters or trims text.

### DELETE /chat/messages/{id} (delete your own chat message)

Bearer required, Premium or staff, chat on. The viewer deletes their own message, and **admins have an additional
right**; the answer is `204` with nothing to parse. The Swagger documents 400, 401, 403, 404, 429 and 503
(`CHAT_DISABLED`). Checked live on 2026-10-26 **without a valid token only**: nothing was deleted, and none could be.

- The credential is checked first, before the id: no token is a 401 `AUTH_REQUIRED`; a garbage bearer is a 401
  `ACCESS_TOKEN_INVALID`; a UUID, the all-zero UUID, a non-UUID and a stray body give that 401, so the 204, 400, 403
  and 404 were never seen. A body that is not JSON is a 500 before the auth check; a trailing slash and
  `/chat/messages` without an id reach the auth check; `GET`, `POST`, `PUT` and `PATCH` on `/chat/messages/{id}` are
  401s. The 401s are `cache-control: private, no-store` and spend the shared 500 per 15 min; the preflight is a 204; a
  `localhost` origin is a 403 `CORS_DENIED`.

**Status in the app: integrated and tested, never run with a Premium or staff account.** `ChatApi.deleteMessage` (the
required-bearer client, bound to the signed-in account; a non-UUID id refused before sending; a 200 or 204 accepted,
the body never read) is called by `ApiChatRepository.deleteMessage` after the viewer confirms ("Мессежийг устгах уу?").
It is offered only on a message whose author is the signed-in account, so an admin's right to delete others'
messages is **not used**: no role is exposed to the app (`docs/community-api.md`, question 6). One delete per message
at a time; a refusal shows the server's message; a **404 counts as gone** (the message leaves the screen); a 401 is
refreshed and the DELETE sent once more. **Two changes in this round:**
- A delete that got **no answer** (a dropped connection, a 5xx) now reads the room again, so the screen shows whether the
  message went. Before, it stayed on screen until a retry found it missing.
- A reload of a room (pull to refresh, retry) now **drops a held message that the fresh page covers but no longer
  lists**. Before, a reload that overlapped what was held only added new messages, so a message deleted by someone
  else (an admin removing spam, say, or the viewer on another device) stayed visible until the room was replaced by a
  reload with no overlap, which only happens after 30 or more new messages. The rule keeps older messages (the page does
  not reach them), ignores a message sent while the request was in flight, and keeps the boundary message. Three new tests.
  The live check that an anonymous chat call is a 401 now includes the delete.

- **HIGH**: no success was ever seen: the 204, the 403 (someone else's message, a missing Premium) and the 404 are
  unverified, and so is what a deleted message looks like to others (removed, or `content` blanked with a flag).
- **MEDIUM**: the rule for dropping deleted messages assumes the server **removes** them from the history. If it keeps a
  placeholder (a row with a flag or empty `content`), nothing is dropped and the placeholder is shown as an empty message;
  if the page lists messages in an order other than by time, the span is judged by `createdAt` and still holds.
- **MEDIUM**: another message may **quote** the deleted one. Its quote is kept as it was loaded; after a reload the server
  decides (a `replyTo: null`, or the same quote). The deleted text can stay visible inside the quote.
- **MEDIUM**: chat is not live, so a deletion by someone else shows only after a reload (pull to refresh or retry), and
  then only inside the 30 newest messages' span; a deleted message older than the held newest page stays until the
  room is replaced.
- **LOW**: an admin cannot delete another's message from the app, and a viewer who is no longer Premium or staff sees a 403 for
  their own delete.
- **LOW**: each delete spends one of the shared 500 per 15 min, and the 429 is shown as the server wrote it; whether a
  delete shares the send's rate limit was not seen.
- **Unverified**: the whole success path, the 403 and 404 bodies, the admin right, and the 429 body.

---

## Questions for the backend

1. Can an issued reset code start with 0? The validator rejects such codes.
2. Does a real reset challenge lock after repeated wrong codes? 8 in a row were accepted on a
   throwaway challenge, and the only limit seen is 20 per 15 min per client address.
3. How are ties ranked in `/ranking`? The app fails on duplicate ranks.
4. Does `curation/home` hide rows outside `startsAt`/`endsAt`? The app now also filters them
   on fetch, but every live row still had null dates.
5. Can list rows (`/series`, genre pages, home) include `_count.episodes`?
6. Can series and episode 404s be in Mongolian, with a `code`?
7. Should `q` escape `%` and `_`?
8. Is `sort` honoured on `/genres`? (On `/genres/{slug}/series` it is: `popular` is views
   descending and `latest` is `publishedAt` descending; how ties are ordered is open.)
9. Are the rate-limit counters meant to be per server instance?
10. Does the Swagger list example's `heroArtwork` belong on list rows?
11. Is email matched case-insensitively on signin and signup?
12. Should `/ranking` expose user ids, names and avatars publicly?
13. Should the legacy chapter array and the paginated chapter object agree on field set and
    order? Today the array lacks the access flags and `hasLiked`, and the object lacks
    `isDeleted`.
14. Does the paginated chapter list exclude soft-deleted chapters? The field that would show it
    is not in those rows.
15. For an adult or premium chapter, does the reader route really return 403 to an anonymous or
    under-age user, and with what body and `code`? The app relies on it and never reads
    `isAdult`.
16. Does `thumbnail` in a schedule row come as an absolute URL, can it be empty or null, and
    can `description` be null? The spec example always has strings.
17. Should the public `/schedule` return `isAdult: true` announcements to anonymous and
    under-age readers?
18. Does `isAvailable: true` mean `GET /series/{id}` answers 200 for an anonymous reader?
19. Can the CORS allow-list include the origin of the Flutter web staging bundle (and
    `localhost` for development)? Today only `https://dev.dollsmanga.mn` was accepted.
20. Are the rate-limit counters meant to be shared by every public endpoint, and are they keyed
    by the real client address behind Cloudflare? Mobile carriers share NAT addresses.
21. When will Google sign-in be enabled on api-dev, and which OAuth client ID(s) does it accept
    as the token's audience: the web client (the SDK's `serverClientId`) or per-platform
    Android and iOS clients?
22. What status and `code` answer an invalid or expired Google token? The Swagger only says
    400 for a bad token and 401 for a bad session.
23. Does a Google sign-in end the user's other mobile sessions, like password signin does?
24. If the response to an accepted Google token is lost, can the client recover (the same
    token within a short window), or is a new token the only way?
25. `GOOGLE_ACCOUNT_LINK_REQUIRED`: how does a user link accounts, and should the app point
    them somewhere? Can the 200 example stop showing `isNewUser: true`?
26. What answers a wrong `currentPassword` on `/google/link`, a 401 or a 400, and with which
    `code`? (The app keeps the session either way.)
27. Do repeated wrong passwords on `/google/link` lock the account like signin's 10 per hour,
    or is the shared 120 per 15 min all there is?
28. What answers a Google email that differs from the account's email, and does a failed
    attempt spend the Google token?
29. What does signup answer for an email that is already registered? The Swagger lists no 409.
30. Can the Swagger state the rules api-dev really enforces: name 2–50, digits 0–9 only, length
    in UTF-16 units, and an email such as `a@b.c` being refused?
31. Are the signin and forgot-password limits keyed by email alone or by email and client
    address? If by email alone, anyone can lock a victim out of signing in for an hour, or out
    of requesting a code, with ten tries. Is there also a per-address limit across many emails
    (credential stuffing)? Only the per-email counters are visible.
32. After another device signs in, how long does the old mobile session's access token keep
    working, and what does its next refresh answer (`REFRESH_TOKEN_INVALID` or
    `REFRESH_TOKEN_REUSED`)?
33. Does refresh ever answer a status other than 200, 400, 401 and 429, for example a 403 for a
    suspended account? The app signs out only on 400 and 401.
34. How long does a refresh token live, and does a refresh extend `refreshExpiresAt` (sliding)
    or keep a fixed deadline?
35. Can the server accept a retry of the same refresh token for a few seconds, so a lost
    response does not end the session?
36. When does logout answer 401, given that an unknown token is a 204? Does a reused (already
    rotated) token answer `REFRESH_TOKEN_REUSED` there, and does that revoke the session?
37. Can a request body that is not valid JSON answer 400 instead of 500 on the auth routes?
38. Can `name` be empty for an account (for example one created by Google sign-in)? The app
    refuses a sign-in or a `/me` whose user has a blank name.
39. Does a new forgot-password request invalidate the previous challenge on the server, and is
    there a cooldown between sends? Anyone can trigger 10 codes per 15 minutes to a registered
    address.
40. Can an expired, replaced or unknown challenge answer with its own code instead of
    `RESET_CODE_INVALID`? The challenge ids are random UUIDs, so this would not reveal
    registration, and today the app cannot tell a dead challenge from a typo.
41. Does a rejected password (a validation 400 with a valid reset token) leave the token
    usable? The app assumes it does and lets the user retry.
42. Should the public `/series/trending` hide `isAdult: true` series from anonymous and
    under-age readers? Its rows carry the flag and Home shows no badge on them.
43. The Swagger example shows `limit: 20` and slim rows; the endpoint answers `limit: 10` and
    whole series records of about 1.6 KB each (with `episodes` and `genres`). Which is intended?
    Home reads only `id`, `title` and `thumbnail`.
44. With no backfill of old views, the 7-day list is thin or empty for the first week, and an
    empty list hides Home's strip. Is that the intended launch behaviour, or should the list
    fall back to all-time views?
45. Can staging include selected series and chapter comments so the `/comments/home` ordering,
    next-page cursors and publication/deletion/age filters can be verified with real rows?
46. Can a missing or removed home-comment cursor have a stable error `code`? It currently
    returns 400 without one; the app restarts that selection on Retry after a paging 400.
47. `/series/trending` ignores every query key while `/series/ranking` rejects bad ones with a 400,
    and trending is exactly `ranking?period=7d&page=1&limit=10`. Will trending stay a fixed
    preview, or should the app move Home to `ranking` and drop it?
48. Can the Swagger state `limit`'s maximum of 50, the 400 `VALIDATION_ERROR` body with
    `details.issues`, and the full series row that `/series/ranking` really returns?
49. Can `PUT /episodes/{id}/like` document its 400 (non-boolean `liked`), 404 (unknown chapter) and
    403 (locked or premium chapter) with stable codes, and can staging have a test account so the
    200 body, idempotence and `likeCount` can be checked without touching real data?
50. Can `GET /user/me` get a full schema and example in the Swagger? For an unranked reader and an
    expired plan, are `rank` and `premiumDaysLeft` null, 0 or negative, and does the `PATCH` name
    limit of 2 to 50 count code points or UTF-16 units?
51. For `PATCH /user/me`: does the 2 to 50 limit count code points, UTF-16 units or grapheme
    clusters, are names trimmed or normalised, must they be unique, and which codes and messages
    come back for 400, 409 and 429? Does a rename update the author name on old comments?
52. For `POST /user/me/avatar/presign`: which MIME types and sizes are allowed, must `fileName` match
    the type, what do 400 and 429 look like, can the presign take the file size, and are uploaded
    files that never get an `avatarUrl` PATCH deleted? Is the storage on Cloudflare R2, and does its
    CORS allow web builds?
53. For `PATCH /user/me/avatar`: does the saved `avatar` always equal the `avatarUrl` sent, is every new
    upload given a new URL (the CDN caches media for a year), and how can a user remove an avatar:
    `avatarUrl: null`, an empty string or a delete call? What are the 400 codes for a URL outside the
    user's storage path and for a file that was never uploaded?
54. For `POST /user/me/confirm-age`: when does a 200 carry `ageConfirmedAt: null` (is the migration
    done), does a second confirm change the timestamp, does the Reader's 403 `AGE_CONFIRMATION_REQUIRED`
    name the action in `code` or `details`, and do series lists and search hide adult series from an
    unconfirmed reader?
55. Does `POST /user/me/revoke-age` answer `ageConfirmedAt: null`, as its description says, or a
    timestamp, as its example shows? What does it return when no confirmation exists, and how soon
    are chapters that were unlocked by the confirmation refused again?
56. For `GET /user/bookmarks`: which fields does a row have (`seriesId`, `series` with title and
    thumbnail?), in what order, is it paged or capped, and are unpublished or deleted series left out?
    Do `POST` and `DELETE` already return enough to skip the full re-read after every toggle?
57. For `POST /user/bookmarks`: what do 400 and 404 return for a bad, unknown or unpublished series, is
    there a per-user cap, and does `POST /user/sync/bookmarks` skip unknown ids or reject the whole
    batch? Can an adult series be saved before the age confirmation?
58. For `DELETE /user/bookmarks/{seriesId}`: is it a 204 or a 404 when the series is not bookmarked,
    does deleting a series cascade to its bookmarks, and which codes can a delete return besides 204?
59. For `POST /user/sync/bookmarks`: does it add to the user's set or replace it, what does it do with an
    unknown, unpublished or adult id (skip it, or reject the whole batch with which code), is there a
    per-user cap, and can the 200 body always be relied on to contain `message`?
60. For `GET /user/history`: is a row the same object `POST /user/history` answers with (`id`, `readAt`,
    `progress`, `episodeId`, nested `episode` and `series`), in what order, one row per episode, is it
    paged or capped, and are deleted, unpublished or adult episodes left out? Is a guest history (the
    `guest_session` cookie) merged into the account at sign-in, and by which call?
61. For `POST /user/history`: why does a save of 1 after 2 keep 2 (is the maximum kept by design, and can
    a reader reset a chapter)? What is stored when `progress` is left out? Does the first save add a
    view and touch `updatedAt` of the episode and series on purpose, for a signed-in reader too? When is
    `completionRewardGrantedAt` set, how many points does `gamification.pointsEarned` give, and is the
    reward once per episode? Does a locked or adult episode answer 403 with a `code`, and can the 404
    "Episode not found" get a Mongolian message and a `code`?
62. For `POST /user/sync/history`: does it keep the highest progress and the newest `readAt` like the
    single save, or overwrite? Which `readAt` formats does it accept (six fraction digits, offsets,
    future dates)? Does one unknown, deleted or adult episode skip that row or reject the whole batch, and
    with which `code`? Does a sync count views or grant completion rewards, and what do its 429 headers
    and body look like? Can the single save take `readAt` too, so a row-by-row retry keeps its date?
63. For `GET /short-videos/feed`: when will the feed be switched on for api-dev, and can the view and unlike
    routes be added to the Swagger (`VIDEO_WATCH_TOO_SHORT` implies a view route with a minimum watch
    time)? What are the `limit` range and the cursor lifetime; does a 410 mean the whole 30-minute session
    is gone (is the reshuffle after it expected)? Can a page be empty with a `nextCursor`? Which
    videos does a guest not get (18+, hidden series) and why can the feed itself answer 404? Do
    `playbackUrl` links ever expire, and is `description` meant as the reel's caption?
64. For `GET /short-videos/{id}`: can the 404 carry a `code` that tells unpublished, hidden, deleted and
    18+ apart? Does an age-confirmed viewer get 18+ videos? Is the 400 list copied from the feed, and
    does this GET count a view? Are the counts and `hasLiked` live here, and the same as the feed's?
65. For `PUT /short-videos/{id}/like`: is `likeCount` the live total, and is it the same number as the feed's?
    What does a hidden or 18+ video answer, and does a like change `viewCount`? Is the 400 list copied from
    the feed?
66. For `DELETE /short-videos/{id}/like`: what does a video that was never liked answer (a 200 with
    `hasLiked: false` or a 404)? Does a repeat leave `likeCount` alone, and does the delete change
    `viewCount`? Is there a limit on how fast a viewer can flip a like?
67. For `POST /short-videos/{id}/views`: what are the limits of `watchedMs` (a maximum, zero, a value above the
    video's length), and which length does "the whole video" use for a video under 3 seconds (the stored
    `durationSeconds`, or the file)? Is `counted` false for a repeat on the same UTC day only, and does the
    `viewCount` here equal the feed's? Can the 400 `VIDEO_WATCH_TOO_SHORT` carry the needed milliseconds in
    `details`, so the client can wait the right time?
68. For `GET /episodes/audio-config`: is `no-store` meant to make clients ask on every Reader open (the app
    asks at most every 5 minutes), and how soon after a flip should a reader lose the audio? Does the flag
    also gate `GET /episodes/{id}/audio` and the metrics route, and which chapters on api-dev have audio?
69. For `GET /episodes/{id}/audio`: which chapter on api-dev has audio, so playback can be tried? Can the answer
    carry the link's life in seconds (or a server time) so a client with a wrong clock still renews at the right
    moment? Which `code` tells the three 409 causes apart, and does `version` change when audio is replaced
    during a listen? Is a non-UUID id meant to be the 400 of the Swagger, and what does a guest get for a
    premium, owned or 18+ series (403 or `null`)? When the switch is off, is it a 200 `null` or a 503?
70. For `POST /episodes/{id}/audio/metrics`: what does `durationMs` mean for each event (the Swagger example
    sends 120000 with `playback-start`; the app sends elapsed milliseconds)? Should an unknown episode be a 404
    instead of a 204? Is a fractional `durationMs` meant to pass? Are the metrics stored per episode, and how
    soon are they visible?
71. For `GET /comments`: can the 200 carry `Cache-Control: private` or `Vary: Authorization`, since `hasHearted`
    depends on the viewer? Can a deleted comment still be used as a cursor, and can a stale cursor give a code
    the client can recognise (today a 400 with no `code`) so it can restart the list? Can `isHomeFeatured` be
    documented, and when does the 403 on a read happen? Should the 404 wording stop saying "to comment on"?
72. For `POST /comments`: what is the longest `content` (characters, UTF-16 units or bytes) and is it trimmed? Is
    the 5 writes a minute per IP, per account or both, and can the 429 carry `Retry-After`? Can a request carry
    an idempotency key, or a repeat of the same text on the same target within seconds be refused, so a lost
    answer does not become a duplicate? Who gets the 403? May a viewer answer their own comment? Is a `replyToUserId`
    that is not in the thread refused?
73. For `GET /comments/{parentId}/replies`: can a stale or foreign cursor, and a missing parent, get a `code` (today
    English text, no `code`) so a client can restart the list instead of retrying a request that cannot work? Should
    a reply's id as `parentId` be a 404 or a 400 instead of an empty 200? Can the answer say how many replies
    remain, so "show more" can be exact?
74. For `PATCH /comments/{id}`: who gets the 403, is there a time window or an edit count, and is an edited
    comment marked in the answer (a field the client could show)? Does an edit share the 5 writes a minute with a
    post, per IP or per account? Is the longest `content` the same as for a post? What does an edit of a deleted
    placeholder answer?
75. For `DELETE /comments/{id}`: by which rule is a comment soft-deleted rather than removed (any reply, or any
    visible reply), does a deleted comment keep counting in `replyCount` and does it stay in the replies list as
    `isDeleted`, and may it still be used as a cursor? What does a second delete of the same comment answer (404 or
    204)? Who gets the 403, and can staff delete others' comments? Does a delete share the post's 5 writes a
    minute?
76. For `POST /comments/{id}/reactions/heart`: could the route take the wanted state (`{"hearted": true}`, or a `PUT`
    and a `DELETE`), so a repeat, a retry or a stale screen cannot undo the viewer's choice? Who gets the 403 (one's
    own comment, a deleted placeholder), and what does a heart on a deleted comment answer? Is `reactionCount` the
    live total, and does it match the list's?
77. For `GET /chat/series`: what is a room (`id`, `title` or `name`, `thumbnail`, `memberCount`, anything else)? Is `global`
    always first? Is `CHAT_DISABLED` checked before the credential, and is chat on in api-dev? Can the 403 carry a `code`
    (for example `PREMIUM_REQUIRED`) so the app can offer the upgrade instead of a retry? What are the Socket.IO
    namespaces, the authentication of a connection and the events for new messages, so chat can be live?
78. For `GET /chat/series/{seriesId}`: what does the answer contain (is `id` the series id or the room's own id, a
    `title`, a `thumbnail`, `memberCount` of members or of people online)? Can the room list carry `memberCount`
    so the app need not ask for each room? Is `global` case-sensitive, and does an unknown series id give a 404?
79. For `GET /chat/series/{seriesId}/messages`: in which order does a page come (newest first?) and does `nextCursor`
    lead to older messages? What are the `user` (`id`, `name`, `avatar` absolute or relative?) and `replyTo` shapes, and
    what does a deleted message look like (`content`, a flag)? What is the largest `limit`? Could the app have the
    Socket.IO namespace, the way a connection is authenticated and the event names for new messages, so history
    need not be polled?
80. For `POST /chat/series/{seriesId}/messages`: what exactly is counted in the 500 (UTF-16 units, code points, bytes) and is
    the text trimmed? What is the rate limit and can the 429 carry `Retry-After`? Can a send carry an idempotency key
    (or a repeat of the same text in the same room within seconds be refused), so a lost answer cannot become a second
    message? Which `code` tells a missing Premium from a deleted room or a deleted reply target? What does the 201
    contain (`user`, `replyTo`)?
81. For `DELETE /chat/messages/{id}`: is a deleted message removed from the history or kept as a placeholder (and how is it
    marked)? What happens to a reply that quotes it? How does a client learn it is an admin, so the app can offer the
    extra right? Who gets the 403, and does a delete share the post's rate limit? When another person's message is deleted,
    is there a Socket.IO event?

---

## What changed in the app during these checks

Uncommitted; 1,269 tests pass after the Latest episodes round.

- Password policy: Latin-only upper and lower case. The checklist labels say "латин".
- Signup name: at least 2 characters, in the register page and the controller.
- Auth errors: a validation 400 shows `details.issues[0].message` instead of the generic text.
- Refresh: an outage or a 429 keeps the session; only a refusal clears it.
- Verify reset code: `RESET_CODE_INVALID` maps to `false`.
- Catalog cards: no chapter total derived from a latest-only array, no "★ 0.0", and the
  backend status name instead of the legacy label.
- Docs updated: `docs/mobile-auth.md` and `docs/catalog-api.md`.

### Schedule round (2026-10-25)

Uncommitted.

- `GET /schedule` adapter: `ApiScheduleRepository` (public client, explicit `days`, strict
  envelope, unreadable rows dropped), `scheduleProvider`, wired in `bootstrap()` for the live
  catalogue only. `ApiMessages.schedule` holds its wording.
- Calendar → Schedule reads it: one chip per API date (weekday and `MM-DD`), a spinner, an
  error state with retry, pull-to-refresh, "Тун удахгүй" tiles that do not open, an "18+" badge.
  The bundled demo keeps its weekday filter.
- Tests: 37 for the repository, 12 for the screen. A read-only live check was added to
  `tool/catalog_api_smoke_test.dart`. Docs: `docs/catalog-api.md`.

### Google round (2026-10-26)

Uncommitted.

- `POST /auth/mobile/google` adapter: `MobileAuthApi.google` (200 or 201),
  `MobileAuthController.signInWithGoogle`, and `AuthModule.connected(auth, googleIdToken:)`.
  Signin and signup now share `_availablePlatform` and `_startSession`; their behaviour and
  the order of their checks are unchanged (the 80 existing auth tests pass untouched).
- No Google SDK yet, so the button still says "not connected" until `bootstrap()` passes a
  token source.
- Tests: 16 for the controller (the persist-before-retry order and `REFRESH_TOKEN_REUSED`
  included) and 4 for the UI flow. Docs: `docs/mobile-auth.md`.

### Google link round (2026-10-26)

Uncommitted.

- `MobileAuthController.linkGoogle`: the bearer through the authenticated client, exactly one
  204, no change to the session. New shared option `apiKeepSessionOn401Key` in
  `api_client.dart`, used only by this call.
- No screen yet: it needs the Google SDK token source and a password prompt.
- Tests: 17 for the controller. Docs: `docs/mobile-auth.md`.

### Signup round (2026-10-26)

Uncommitted.

- `PasswordPolicy` now counts only ASCII 0–9 as digits and measures the 8–100 length in UTF-16
  units, as api-dev does. This is shared with reset-password, which uses the same schema.
- `AuthValidators.isValidName` takes 2–50 and the register form shows the server's own wording
  for a name that is too long.
- Tests: 8 new (name limits at the controller and the form, digits, UTF-16 length, a device id
  that cannot be stored). Docs: `docs/mobile-auth.md`.

### Signin round (2026-10-26)

Uncommitted.

- No code change: the signin call, its error handling and the session replacement already
  matched the contract. One new test pins the real code-less 401 shape and that it is never
  repeated. Docs: `docs/mobile-auth.md`.

### Refresh round (2026-10-26)

Uncommitted.

- `MobileAuthController` clears the session after a failed refresh only for a 400 or 401. Every
  other answer keeps the pair (the old rule cleared on any 4xx except 429).
- Tests: 4 new cases (403, 404, 408, 409) in the keep-the-pair loop. Docs:
  `docs/mobile-auth.md`, which also stops grouping refresh with google's counter.

### Logout round (2026-10-26)

Uncommitted.

- No code change: logout already waited for a pending rotation, sent only the freshest token
  and kept the session on every failure but a 401. Tests: 6 new cases pin the failure matrix
  (400, 403, 500, 503, offline) and the stale-token 401 (`REFRESH_TOKEN_REUSED`). Docs:
  `docs/mobile-auth.md`.

### /me round (2026-10-26)

Uncommitted.

- No code change. 7 new tests pin the launch semantics: `/me` answering 429, 500, 503, nothing
  or an unreadable body keeps the cached account, a revoked session signs out, and a rejected
  `/me` is retried once with the rotated token. Docs: `docs/mobile-auth.md`.

### Forgot-password round (2026-10-26)

Uncommitted.

- No code change. 9 new tests pin the request (only the trimmed email, no bearer, an unsendable
  address never leaves the app), the fail-closed discard of the pending challenge on 400, 429,
  503 and offline, and that a 200 without a usable `challengeId` stores nothing. Docs:
  `docs/mobile-auth.md`.

### Verify-code round (2026-10-26)

Uncommitted.

- No code change. 13 new tests pin the code guard (four ASCII digits only), that a 429, a 5xx or
  no answer keeps the challenge, and that a 200 that is not a usable token opens nothing. The
  leading-zero rejection still reproduces and is a backend question (question 1). Docs:
  `docs/mobile-auth.md`.

### Reset-password round (2026-10-26)

Uncommitted.

- `MobileAuthController.updatePassword` no longer reports a finished reset as failed when
  deleting the stored pair throws; the harness got a delete-failure hook. 6 new tests: the
  failure matrix (a rejected password, a dead token, 429, 503, offline all keep the token and
  the session) and the storage case. Docs: `docs/mobile-auth.md`.

### Trending round (2026-10-26)

Uncommitted.

- `GET /series/trending` adapter: `ApiTrendingRepository` (public client, no query, `period`
  must be `7d`, unreadable rows dropped), `trendingProvider`, wired in `bootstrap()` for the live
  catalogue only. `rankingsProvider` serves the week from it, or the demo list when no
  repository is installed. Before, Home's weekly strip held only series the live catalogue never
  had, so it was empty.
- Home's pull-to-refresh and the retry button reload the weekly list together with the
  catalogue. A shared `apiImageUrl` now validates image URLs for the schedule and trending rows.
- Tests: 20 for the repository, 10 for Home (order, empty, failed, reload, retry, revisit,
  intro overlay). A live check was added to `tool/catalog_api_smoke_test.dart`. Docs:
  `docs/catalog-api.md`.

### Home curation round (2026-10-26)

Uncommitted.

- The existing `GET /curation/home` integration now merges its smaller series projection
  into fresh catalog records, preserving omitted fields. Unusable curation rows are skipped;
  active windows, position order and unique series per section are honored. A failed refresh
  cannot publish partially parsed records or replace the last successful home sections.
- Tests: 15 endpoint regressions in `test/features/home/home_curation_api_test.dart`, including
  the direct object contract, guest/authenticated requests, one-token rotation, coalesced
  refreshes, malformed rows, active windows, errors and late previous-session responses.
  Five failed before their fixes and now pass. Nested catalog metadata is validated before
  commit so that snapshot parsing cannot fail after a successful home refresh. Existing
  Home-to-Reader navigation also passes.
- Verification: all 1,173 tests pass, `flutter analyze --no-pub` reports no issues, and the
  focused live `home curation parses live and retains catalog metadata` smoke test passes.
  Anonymous success, invalid auth, CORS, ignored query keys and ETag/304 behavior were checked
  live. A real signed-in/premium response and physical-device behavior remain unverified.
- Docs: the endpoint watch-outs above and `docs/catalog-api.md`. The code graph was updated
  with `graphify update .` (AST only).

### Home comments round (2026-10-26)

Uncommitted.

- Connected `GET /comments/home` through `ApiHomeCommentsRepository` and
  `HomeCommentsController`; bootstrap supplies its public client for the live catalog.
  Home previously supplied no live reader notes. The demo keeps its own fixture notes.
- The feed preserves the admin selection, server ordering, nullable profile/cover images and
  chapter targets. Relative labels reuse the existing comment formatter. Remote avatars now
  use a network image provider. Live author IDs no longer open unknown mock profiles.
- Paging is explicit, deduplicated and ends on a null cursor. Errors retain confirmed notes
  with an independent retry control; a cursor 400 restarts from page one. Concurrent requests,
  old pages after refresh, disposal and cursor cycles are guarded. Notes loading no longer
  makes the other Home rows display skeletons.
- Verification: 52 new tests (25 adapter/date, 13 controller, 14 Home flows); all 1,225 tests
  pass and `flutter analyze --no-pub` is clean. The focused public smoke test in
  `tool/community_api_smoke_test.dart` passes. Ready/error layouts were inspected at 390 and
  1024 pixels, including 200% text. Existing goldens pass without updates.
- Live checks covered the empty 200, limits, malformed/missing cursors, ignored bearer and
  query keys, CORS and ETag/304. Nonempty selections and server filtering remain unverified.
  Details are in the endpoint section above and `docs/community-api.md`.

### Series list round (2026-10-26)

Uncommitted.

- `ApiMangaRepository.search` fully converts returned rows before publishing cache updates,
  preventing malformed nested metadata from corrupting a failed search's shared snapshot.
- The catalog route follows `catalogScopeProvider`, replacing the page/controller after a
  session or account-access change. Old results and pending searches cannot survive that
  change; ordinary cache notifications leave the current query and scroll state alone.
- Tests: 12 new regressions (7 repository/schema/auth/error cases, 5 catalog flows). Five
  failed before the fixes. The 72 focused catalog/genre/Reader tests and all 1,237 tests pass;
  the analyzer is clean. The focused `series list and combined search filters parse live`
  smoke test in `tool/catalog_api_smoke_test.dart` also passes. Existing goldens pass unchanged.
- Live checks covered direct-array parsing, text/genre/status and combined filters, ignored
  pagination keys, wildcard and whitespace behavior, invalid bearer, CORS and ETag/304.
  Signed-in/premium/age-dependent results remain unverified. Docs: the endpoint section above
  and `docs/catalog-api.md`.

### Series detail round (2026-10-26)

Uncommitted.

- `ApiMangaRepository._fetchDetail` now fully builds the detail before publishing series,
  detail or chapter cache updates. Malformed nested metadata cannot replace a confirmed
  detail or notify snapshot readers with unusable data.
- Tests: 17 new cases (14 repository cases, 3 screen flows). Two metadata-cache regressions
  failed before the fix. Coverage includes direct objects, wrong identities, separate/empty
  chapter responses, concurrent 401 rotation, 403/404/429/503, failed chapter dependencies,
  old-session answers, explicit retry and the actual chapter-card-to-Reader UUID.
- All 1,254 tests pass, the analyzer is clean, and the focused `series detail and separate
  chapters parse live` smoke test in `tool/catalog_api_smoke_test.dart` passes for the 3 live
  series and a missing ID. Existing goldens pass without updates.
- Live probes covered invalid/uppercase IDs, English 404s without codes, invalid bearer,
  CORS and ETag/304. The endpoint section above records the remaining cache-freshness,
  chapter dependency and preview-request watch-outs. Docs: `docs/catalog-api.md`.

### Latest episodes round (2026-10-26)

Uncommitted.

- `ApiMangaRepository._refresh` excludes explicitly deleted latest episodes, verifies flat
  and embedded series identities, and derives an omitted flat ID from the embedded series.
  Failed validation preserves the last confirmed catalog and Home data together.
- The latest “More” grid retains each chapter UUID and label, supports multiple chapters
  of one series with distinct keys, opens the selected episode in Reader and returns to
  the latest section. Existing chapterless curation cards still open detail.
- Tests: 15 new cases (13 repository cases, 2 screen flows). Four regressions failed before
  their fixes. Coverage includes public requests while signed in, direct arrays, deleted/
  draft rows, identity conflicts, missing seriesId, deduplication, zero/fractional numbers,
  curation priority, empty responses, malformed bodies, 429/503 retry and old-session races.
  The screen tests cover a different series and all 30 rows through Home's “More” button,
  selecting the last chapter and returning from Reader.
- All 1,269 tests pass, the analyzer is clean and the focused `latest episodes parse live
  and keep Reader identities` smoke test passes. Existing goldens pass. Graphify was updated.
- Live probes confirmed 7 published rows across 3 series, publication order, ignored query
  parameters and invalid bearer, CORS restrictions and an empty ETag/304. The endpoint
  section above records the remaining strict-row, curation-order, access and freshness
  watch-outs. Docs: `docs/catalog-api.md`.

### Catalog options rounds (2026-10-26)

Uncommitted. No app code changed in these rounds.

- Checked `GET /series-statuses`, `GET /genres`, `GET /genres/{slug}/series`, `GET /series/genres`
  and `GET /series/ranking` against api-dev and against the app's repository and controller code.
  Their sections above record the findings. `GET /series/ranking` has no caller in the app.
- `tool/catalog_api_smoke_test.dart` gained live, read-only tests: series statuses (shape,
  order, usable as a `series?status=` filter), genres (shape, counts equal both slug routes,
  legacy route agrees), genre pages (a walk without overlap, 404 for an unknown slug), and series
  ranking (windows, order, paging, 400s). All pass against api-dev.
- A test for `GET /episodes/series/{id}` checks that the paginated pages, the legacy array and
  `GET /series/{id}`'s `_count.episodes` list the same chapters.
- A test for `GET /episodes/series/{id}/reader/{episodeNo}` and `GET /episodes/{id}` opens up to 9
  chapters by number and checks identity, page order and sizes, a future `mediaExpiresAt` if one
  ever appears, and that both routes return the same pages and `readerRevision`. It also checks
  that an unknown episode id is a 404 through the app's repository. It never prints a media URL.
- `POST /user/sync/bookmarks` was checked only without a login, plus the app's sync loop against four
  answers (merged, a 400, a 200 without `message`, a 200 that skips everything; a throwaway test, not
  kept). No app change: the stall after a refused batch is documented, not fixed.
- `DELETE /user/bookmarks/{seriesId}` was checked only without a login. **One app change:**
  `ApiAccountRepository.removeBookmark` treats a 404 as already removed, so a refused delete no
  longer stalls the sync queue (one new test in `test/features/profile/bookmarks_controller_test.dart`).
  The same rule is noted in `docs/account-api.md`.
- `POST /user/bookmarks` was checked only without a login too, plus the app's handling of a refused add
  and of 200, 201, 202 and 204 answers (a throwaway test, not kept).
- `GET /user/bookmarks` was checked only without a login, plus the app's sync loop against five odd
  list answers (a throwaway test, not kept).
- `POST /user/me/revoke-age` was checked only without a login as well, plus the app's handling of
  four response shapes (a throwaway test, not kept); its non-null case is already covered by a test.
- `POST /user/me/confirm-age` was checked only without a login too; its consent requirement, the
  null response and the cache reset are already covered by the existing account controller tests.
- `PATCH /user/me/avatar` was checked only without a login as well, plus the app's handling of odd 200
  bodies (a throwaway test, not kept).
- `POST /user/me/avatar/presign` was checked only without a login too; the existing avatar tests
  (separate credentials, expired ticket, failed upload, sign-out mid-upload) already cover the app side.
- `GET /user/me` and `PATCH /user/me` were checked only without a login, plus the real profile parser
  and the rename-during-first-load flow (throwaway tests, not kept). Nothing changed in the app: the live adapter stays off by default.
- `PUT /episodes/{id}/like` and `POST /episodes/{id}/like` were checked only on their unauthenticated paths; the app calls only the PUT. One offline test was
  added (a like without a session sends no request); the existing 6 like tests and the widget test
  already cover the rest of the flow.
- A fifth test covers `GET /ranking` (readers): the envelope, that the app's strict parser
  accepts the real row, `rank` 1 first, points descending and the `limit` cap. Its section
  above corrects the old note that the list was empty: api-dev now has one reader.

### History round (2026-10-26)

One app change, in the sync's 429 handling (last bullet).

- `GET /user/history` was checked live without a valid token (401 `AUTH_REQUIRED` and
  `ACCESS_TOKEN_INVALID`, the unsupported methods, a trailing slash, the preflight and a `localhost`
  origin), plus the app's real `ReadingHistoryApi` and `HistoryEntry` parser against odd answers (a
  `{status, data}` envelope, renamed fields, a string `progress`, `99.6`, an offset `readAt`, rows
  without dates; a throwaway test, not kept). The 52 existing tests in `test/core/history` and
  `test/app/community_services_test.dart` already cover the happy path, skipped rows, the 401
  replay, per-account queues and resume, and still pass.
- `POST /user/history`: one live call through the app's real `ReadingHistoryApi.save` with an
  all-zero episode id (the body passes validation, the 404 maps to a permanent rejection), plus raw
  probes of the validation rules, the auth paths and the guest cookie. Then **three guest saves of
  episode 12 of series `test3`** (`caaac534-9215-4132-8d04-84b5f2ea6dfb`) with progress 1, 2 and 1, to see
  the success path. **That changed data on api-dev:** the first save raised the views of the episode and
  of the series from 1 to 2 and moved their `updatedAt` to about 2026-10-26 08:00 UTC; the three
  saves also left one guest history row (progress 2) that nobody can read or delete. No account was
  created, no progress of 100 was sent, and no other episode was written.
- The captured 200 body went through the app's real `HistoryEntry` parser and `save()` offline (a
  throwaway test, not kept): episode, series, progress and `readAt` came out right, and `save()`
  sent `{"episodeId", "progress"}` as JSON with an integer progress. The sync route could not be probed
  past its auth check.
- `POST /user/sync/history` was checked only without a login (the auth order, the methods, the body
  limit, the preflight), plus the app's real sync code against odd answers offline (200 with and
  without a body, 201, 204, a 429 with `Retry-After` of `0`, `7` and an HTTP date, a 400 on a batch;
  a throwaway test, not kept).
- **One app change:** `ReadingHistorySync._recover` waits at least the first-send delay after a 429, so
  `Retry-After: 0` no longer makes a request loop. One new test in
  `test/core/history/reading_history_sync_test.dart` (fails without the fix); the 53 tests in
  `test/core/history` and `test/app/community_services_test.dart` pass.

### Short video feed round (2026-10-26)

`GET /short-videos/feed` is off on api-dev, so only its refusals could be checked (the same 503 for
every request under `/short-videos`, see its section). **New code, not wired into any screen:**
`ShortVideosApi` and `ShortVideo` (`lib/features/reels/data/short_videos_api.dart`),
`ApiMessages.shortVideos`, 6 tests in `test/features/reels/short_videos_api_test.dart` (the Swagger
example as a guest and signed in, paging in server order, dropped videos, answers that could end the feed
by accident, the 400, 410 and 503 codes, and a request refused before it is sent) and one live,
read-only check in `tool/community_api_smoke_test.dart`. The Reel tab, the router and `bootstrap()` are
unchanged. No write was sent to api-dev.
- `GET /short-videos/{id}` is behind the same switch (checked again on 2026-10-26: still 503 for the
  feed and for this route). **New code, still unused:** `ShortVideosApi.video(id)`, 3 tests in the same
  test file and one extra assertion in the live check. The feed code now shares one `_data` envelope
  reader; its behaviour and tests are unchanged.
- `PUT /short-videos/{id}/like` is behind the same switch (still 503 for the feed, the video and the like
  on 2026-10-26; only a non-JSON body gets past it, as a 500). **New code, still unused:**
  `ShortVideosApi.like(id)` and a second required-bearer client in its constructor (`authenticated`), 4 tests
  in `test/features/reels/short_videos_api_test.dart` (13 in all) and one more assertion in the live check.
  No like was sent to api-dev.

### Short video like and Reel integration round (2026-10-26)

`DELETE /short-videos/{id}/like` is behind the same switch (still 503 for the feed, the video, the like and
the unlike on 2026-10-26). The Swagger now documents both like routes, so the data layer was **integrated
into the Reel tab** instead of left unused: `ShortVideosApi.unlike`, `ShortVideoFeed`
(`lib/features/reels/application/short_video_feed.dart`: first page, paging, restart after a 410,
optimistic likes with rollback, follows the signed-in account), `shortVideoFeedProvider` supplied by
`CommunityServices` for the live catalogue (`videos`), `ReelsScreen` (server videos when there are any,
the catalogue's own reels otherwise, loading, retry and empty states, the account's like on server videos)
and `ReelsEmptyState` (an optional message and retry button; unchanged without them, so the golden stays).
New tests: 1 API (unlike), 10 feed service, 6 screen, 1 composition root; the whole suite is 1,303 tests. Nothing was
written to api-dev, and nothing about the feed's real payload could be checked while it is switched off.
`ShortVideosApi.video(id)` is still called by nothing.

### Short video views round (2026-10-26)

`POST /short-videos/{id}/views` is behind the same switch (503 for everything under `/short-videos`,
checked again on 2026-10-26). The Swagger fixes the rule (3 seconds, or the whole video, once per user,
video and UTC day), so the Reel tab now reports views: `ShortVideosApi.view`, `ShortVideoFeed.addWatchTime`
(sum per video, one attempt per feed session, a retry only after offline or a 5xx and another full
stretch), `WatchMeter` around the active server video's player, and one more assertion in the live check.
New tests: 4 API, 5 feed service, 2 meter; the screen's player cannot run in widget tests (no
`video_player` fake exists), so the wrapper in `ReelsScreen` is covered by reading, not by a test. Nothing was
sent to api-dev.

### Audio switch round (2026-10-26)

`GET /episodes/audio-config` was already integrated (`ReaderAudioApi.enabled`, `ReaderAudioService`, the
Reader's button) and tested (the API, the service's time-to-live, retry, sharing and reset, and the UI); the
live check only printed the value, and it is `true` now. **One app change:**
`ReaderAudioService.ensureConfig` no longer lets an old request clear a newer one after `reset()`, with one
new test. Nothing was written to api-dev.

### Chapter audio round (2026-10-26)

`GET /episodes/{id}/audio` was already integrated and tested. No app code changed. Checked every error path
that can be reached, all 7 chapters through the app's real `ReaderAudioApi` (all `audio: null`), the Swagger
example through the real parser, and the device-clock behaviour with the real service (throwaway tests, not
kept). New: the live check `chapter audio is null or well formed live`. Nothing was written to api-dev.

### Audio metrics round (2026-10-26)

`POST /episodes/{id}/audio/metrics` was already integrated and tested. No app code changed. Checked the
validation rules, the budget and the headers with raw requests; the ranges the app clamps to (0 to 120000) are
the ones the server enforces. New: the no-write live check `the audio metric route is public and refuses an
empty body`. **Probing left data on api-dev, by mistake:** `{"event":"playback-start","durationMs":1.5}` for
episode 12 of `test3` (I had expected a 400 for the fraction and got a 204), and the all-zero episode id with
`{"event":"buffering"}` twice (the same request sent once for its headers and once for its body). Three junk
metrics at most; no account, no other write. (The backend source later showed that the route only adds to in-memory
counters, so nothing was stored.)

### Comments list round (2026-10-26)

`GET /comments` was already integrated and tested. No app code changed. Checked every series and chapter on
api-dev through the real `CommentsApi` (10 threads, one with comments), the validation and cursor rules and
the headers with raw requests. The live comment check was widened from "parses" to the documented order and
counts, over the series thread and every chapter thread of up to 3 series. Nothing was written to api-dev.


### Comment write round (2026-10-26)

`POST /comments` was integrated and tested. Checked live without a login only (the auth-first order, the
body parser, the methods, the preflight), plus the app's real code on a reply to an author without an id and on
a 201 or a dropped connection with no usable answer (a throwaway test, not kept). **Two app changes**, both in
`lib/core/comments`: `CommentsApi.create` refuses a reply that has only one of `parentId` and `replyToUserId`,
and `CommentsService.post` and `reply` refresh the thread after an answer that may be lost. Four new tests,
plus the live check `writing, editing, deleting or hearting refuses an anonymous caller`. Nothing was written to api-dev.

### Replies list round (2026-10-26)

`GET /comments/{parentId}/replies` was already integrated and tested. No app code changed. Checked on the
one real thread (2 replies) through the real `CommentsApi`, plus the cursor, `limit` and id rules with raw
requests. The live comment check now compares the preview with the start of the list and walks the replies
one at a time against one request for all. Nothing was written to api-dev.

### Comment edit round (2026-10-26)

`PATCH /comments/{id}` was integrated and tested. Checked live without a login only (the auth-first order, the
methods, the body parser, the preflight). **Two app changes** in `CommentsService.edit`: an unchanged text is not
sent, and an answer that may be lost refreshes the thread. Two new tests, and the live check for anonymous writes
now covers the edit. Nothing was written to api-dev.

### Comment delete round (2026-10-26)

`DELETE /comments/{id}` was integrated and tested. Checked live without a login only (the auth-first order, the
id, the body parser, the sub-paths, the preflight), and the real thread was read again to confirm nothing was
deleted. **Two app changes** in `CommentsService.delete`: a 404 counts as gone, and an answer that may be lost
refreshes the thread. Two new tests (both fail without the change), and the live check for anonymous writes now
covers the delete. Nothing was written to api-dev.

### Comment heart round (2026-10-26)

`POST /comments/{id}/reactions/heart` was integrated and tested, and already refuses to repeat a toggle. Checked
live without a login only (the auth-first order, the id, the body parser, the methods, the preflight), and the real
comment's heart count was read again to confirm nothing was toggled. **One app change** in `CommentsApi.toggleHeart`:
an answer about another comment is refused. One new test, and the live check for anonymous writes now includes the
heart. Nothing was written to api-dev.

### Chat rooms round (2026-10-26)

`GET /chat/series` was integrated and tested (the API class, the repository's states and the chat list). No app
code changed. Checked live without a login only (the auth-first order, the methods, the sibling paths, the
preflight), and found that the API host answers the Socket.IO handshake; nothing was connected to it. Nothing was
written to api-dev.

### Chat room details round (2026-10-26)

`GET /chat/series/{seriesId}` was integrated and tested. Checked live without a login only (the auth-first order
over every id form that could matter, the methods, the headers). **One app change** in `ChatApi.room`: the answer
is always the room asked for, whatever `id` it carries. One new test (it fails without the change). Nothing was
written to api-dev.

### Chat history round (2026-10-26)

`GET /chat/series/{seriesId}/messages` was integrated and tested. No behaviour changed (one stale code comment about the
Reel tab was corrected). Checked live without a login only (the auth-first order over every cursor and limit form, the
methods, the headers), and the page parser was run on odd messages and cursors. Nothing was written to api-dev.

### Chat send round (2026-10-26)

`POST /chat/series/{seriesId}/messages` was integrated and tested, and already refused to repeat a send and reloaded the
room after an answer that may be lost. No app code changed. Checked live without a login only (the auth-first order
over a long text, a reply id and a bad room, the body parser, the headers); the anonymous live check now covers the
send. Nothing was written to api-dev.

### Chat delete round (2026-10-26)

`DELETE /chat/messages/{id}` was integrated and tested. Checked live without a login only (the auth-first order, the id forms,
the body parser, the sibling paths, the headers). **Two app changes** in `ApiChatRepository`: a delete with no answer reads the
room again, and a reload now drops held messages that its span covers but no longer lists. Three new tests (the mutation
that would drop a message sent during a reload fails one of them); the anonymous live check now covers the delete. Nothing
was written to api-dev.

### Backend comparison round (2026-10-26)

The app was compared with the backend repository (see "Backend source check"). **Seven app fixes**: `rank: 0` in the profile,
`episodeNo` in the history preview, the chat quote's `userName`, `&lt;` and `&gt;` shown as `<` and `>`, the placeholder of a
deleted comment leaving with its last reply, the short video view threshold (fractional length) and feed page limit, and a
repeated bookmark delete (a 500 on the server). New tests: 4 for the profile shape, 2 for the bookmark delete, 1 each for the
chat quote, the comment text, the Home comment text, 2 for the delete cascade, 1 for the view rounding and 1 for the page
limit. No write was sent to api-dev. Not built: Socket.IO, notifications, offline, payments and mobile push (see "Still open").

