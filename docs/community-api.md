# Reading history, chapter audio, comments and chat

These are the 17 endpoints of [API_INTEGRATION_AGENT_GUIDE.md](../API_INTEGRATION_AGENT_GUIDE.md).
Reading history, chapter audio and comments had been written and tested against
a fake backend, but nothing supplied them to the running app: their providers
held `null`, which means "offline" (history on the device only, the catalogue's
own audio, comments for the session). Chat had only a mock. All 17 are now
connected. Home also reads the public `GET /comments/home` endpoint through its
own adapter and controller.

`lib/app/community_services.dart` builds the services and keeps them on the
signed-in account; `lib/app/bootstrap.dart` calls it and supplies the providers.

## Endpoints

| Endpoint | Client | Code |
|---|---|---|
| `GET /user/history` | required bearer | `ReadingHistoryApi.fetch` |
| `POST /user/history` | optional bearer | `ReadingHistoryApi.save` |
| `POST /user/sync/history` | required bearer | `ReadingHistoryApi.sync` |
| `GET /episodes/audio-config` | public | `ReaderAudioApi.enabled` |
| `GET /episodes/{id}/audio` | optional bearer | `ReaderAudioApi.audio` |
| `POST /episodes/{id}/audio/metrics` | public | `ReaderAudioApi.metric` |
| `GET /comments`, `GET /comments/{id}/replies` | optional bearer | `CommentsApi.list`, `replies` |
| `GET /comments/home` | public, no bearer | `ApiHomeCommentsRepository.fetch` |
| `POST /comments`, `PATCH`, `DELETE /comments/{id}`, `POST …/reactions/heart` | required bearer | `CommentsApi` |
| `GET /chat/series`, `GET /chat/series/{id}` | required bearer | `ChatApi.rooms`, `room` |
| `GET`, `POST /chat/series/{id}/messages` | required bearer | `ChatApi.messages`, `send` |
| `DELETE /chat/messages/{id}` | required bearer | `ChatApi.deleteMessage` |

Every request that needs an account is bound to the one it was made for. If the
session changes while it is in flight it is refused rather than sent with
another account's token, and a late answer is dropped.

## Switches

| Define | Default | Effect |
|---|---|---|
| `DOLLS_MOCK_CATALOG` | `false` | `true` selects the bundled demo catalogue. Comments, history and audio refer to series and chapters by the server's ids, so with the demo they stay offline. |
| `DOLLS_MOCK_DATA` | `false` (was `true`) | `true` selects the bundled chat samples, including private groups and reactions. `false` uses the chat API, which needs a Premium or staff account. The staging workflow now sets it to `false`. |
| `WEB_BASE_URL` | empty | Origin of the web frontend, for chat room thumbnails the API serves relative to it (`/images/...`). Unset, such thumbnails are left out; they are never joined to the API origin. Set the `WEB_BASE_URL` repository variable for staging builds. |

## Behavior

**Reading history.** Only what was really read is sent, as whole percent; opening
a chapter does not send 100. A lone fresh position goes to `POST /user/history`,
a backlog to `POST /user/sync/history` in batches of 50. Positions are throttled,
flushed when reading stops or the app is paused, and queued per account on the
device. `GET /user/history` is read once when an account is bound, so a device
with no position of its own can resume where the account stopped.

**Chapter audio.** Controls appear only while `audio-config` says `enabled` and
the chapter's `audio` is not `null`. The playback URL lives five minutes and is
fetched again before `expiresAt`. Metrics are fire and forget.

**Comments.** Cursor paging stops on `nextCursor: null`. The heart toggle is not
repeated automatically, because repeating it flips it back.

**Home comments.** The live Home screen reads `comments/home?limit=20` using a
public client. Its response is `{status: "success", data: {comments, nextCursor}}`.
Each row contains the comment ID/content/time/target, `user: {id, name, avatar}`
and `series: {id, title, posterImage}`. The app preserves server order and uses
the supplied title and cover even for a series outside the catalog snapshot.
Null images stay null and use the existing missing-image UI. ISO timestamps are
kept as UTC instants; the shared comment formatter computes Mongolian relative
labels, or a local date after seven days, when the note renders.

The endpoint owns the admin selection and excludes replies, deleted/unpublished
content and adult series. An empty selection hides the section; it is never
filled from general comment threads or demo content. Invalid display rows are
skipped; invalid envelopes/cursors are reported as failures. The bundled demo
does not install this adapter and keeps its fixture notes.

Home fetches on first build, retry and pull-to-refresh. "Цааш үзэх" sends the
returned UUID cursor, appends unique comment IDs and disappears when nextCursor
is null. It does not poll or automatically download all pages. Failures retain
confirmed notes and show the backend message with a retry action; comment
loading/errors leave the catalog rows usable. A paging 400 restarts from page
one on Retry, because a cursor comment may have been removed. Other paging
failures retry the same cursor. A newer refresh or disposal discards a delayed
old page, and repeated cursor cycles fail instead of looping.

A series comment opens Detail's comments tab. An episode comment opens its
exact Reader chapter; the selected comment is not scrolled to or highlighted.
The public user ID has no profile API in this contract, so a live note's avatar
shows the existing availability message instead of opening a mock profile.

**Chat.**
- Rooms are the unified room (`global`) and one per series. A series' room is
  named and pictured from the catalogue, by the room's id, so it reads the same
  as on Home and Detail. A room the catalogue does not know uses the server's
  title and thumbnail if it sends them.
- `403` (no Premium or staff access) and `503` (`CHAT_DISABLED`) are shown in the
  server's own words, apart from a lost connection. Each can be retried.
- History is paged with `nextCursor`; earlier messages load when the viewer
  scrolls to the top or taps the control, and the view keeps its place.
- Sending is never repeated automatically (the guide warns a repeated POST can
  create a second message) and one message is in flight at a time. When no answer
  arrives the message may have been saved: the room is read again and the viewer
  is told so. A refusal puts the written text back.
- A viewer can delete only their own messages.
- New messages from other people appear when the room is loaded again (the
  refresh button). There is no realtime feed; see the questions below.

Chat has no documented endpoint for private groups, reactions, a member roster,
shared media, unread counts, typing or push. In a server-backed chat the room
menu therefore offers only search of the loaded history, the reaction palette is
not shown, the profile "message" button is hidden, and nothing is simulated: the
canned replies and typing indicator exist only for the mock.

## Questions for the backend

The guide documents these only as "an object" or not at all. The parsers read the
fields below and degrade gracefully when they are absent; please confirm them.

1. **Chat room fields.** Only `id`, `thumbnail` and (for `GET /chat/series/{id}`)
   `memberCount` are named. A `title` (or `name`) is read when present; otherwise
   the catalogue names the room, and the unified room is called "Нэгдсэн чат".
2. **Chat message `user` and `replyTo`.** Read as `user: {id, name, avatar}` (as
   comments) and `replyTo: {id, content, user: {name}}`. An author without an id
   is shown without a name and cannot be opened.
3. **Order and size of a history page.** Not documented. Pages are sorted by
   `createdAt` on the client. The default page size is 30; no maximum is known.
4. **Realtime.** The Socket.IO connection and events are not documented, so none
   are implemented. Please supply the contract.
5. **Web frontend origin** for staging, for `WEB_BASE_URL`.
6. **Roles.** Admins may delete others' messages, but no role is exposed, so only
   the viewer's own messages offer deletion.
7. **Length unit of the 500-character limit** (UTF-16 units are assumed).
8. **`GET /user/history` row fields** are documented only as "History". The
   parser accepts a flat row or nested `episode`/`series` and skips rows it cannot
   identify.
9. **Which endpoints replace the missing chat features** (private groups,
   reactions, members, unread).

## Verification

    dart format --output=none --set-exit-if-changed lib test
    flutter analyze --no-pub
    flutter test --no-pub
    flutter test --no-pub tool/community_api_smoke_test.dart

The ordinary tests use a fake HTTP backend: request shapes and clients, the 401
replay, error mapping, pagination, ordering, stale answers after an account
change, the composition root (`test/app/community_services_test.dart`) and the
chat screens.

The smoke test makes read-only requests without signing in and sends nothing that
writes. On 2026-10-24 it showed that the audio switch parses (audio was switched
off on staging), that comment threads of three series and a chapter parse, and
that `GET /user/history` and the chat endpoints refuse an anonymous caller with
`401 AUTH_REQUIRED`, as documented. Chat answers a missing token with a body that
has no `status` field; the error reader does not need it.

On 2026-10-26 the focused `public home comments selection parses live` smoke
test passed. Staging returned an empty selection for limits 1, 20 and 50, so
nonempty rows, actual cursor paging and the server's content filters are still
covered only by fakes. The API rejects limits outside 1–50, malformed cursors
and UUID cursors naming no comment. It ignores an invalid bearer and an unknown
query key. Localhost browser origins receive 403 CORS_DENIED;
`https://dev.dollsmanga.mn` is allowed. A matching ETag produces an empty 304;
the app sends no conditional validators. See `api_watchouts/api_watchouts.md`
for the detailed findings. The 52 new Home comments tests cover adapter/date
handling, paging state and Home navigation/error/refresh flows; all 1,225 tests
and the analyzer pass.

Not yet exercised against staging, because they need a test account (Premium or
staff for chat) or content: signed-in history and chat success paths, comment
writes, and audio playback. On 2026-10-26 `GET /episodes/audio-config` answered
`enabled: true`, so audio is no longer switched off on staging, but the one chapter
checked (`GET /episodes/{id}/audio`) had `audio: null`; no chapter with audio was seen.
