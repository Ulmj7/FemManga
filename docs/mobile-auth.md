# Mobile authentication

Android and iOS use the supplied /api/auth/mobile contract. The production
bootstrap always installs a real mobile session; the old device-local demo flag
cannot unlock authenticated routes.

## API configuration

The default API_BASE_URL is https://api-dev.dollsmanga.mn/api.
The base URL includes /api; endpoint paths are appended without another /api.

Run the staging app with:

    flutter run --flavor staging \
      --dart-define=APP_ENV=staging \
      --dart-define=API_BASE_URL=https://api-dev.dollsmanga.mn/api

APP_ENV=production still requires a non-staging HTTPS API URL.
DOLLS_MOCK_CATALOG=true explicitly selects the manga demo; DOLLS_MOCK_DATA=true
selects the chat samples instead of the chat API. Neither bypasses mobile
authentication.

The mobile signin, signup and Google contract only accepts ANDROID or IOS.
Browser and desktop builds remain compilable but do not pretend to be Android
devices. A separate web authentication contract is needed for browser sign-in.

## Requests and session lifecycle

- POST auth/mobile/signup sends email, password, name, a persisted installation
  UUID, and platform. It requires 201 before committing a session.
- POST auth/mobile/signin sends email, password, the same UUID, and platform.
- POST auth/mobile/google sends the Google idToken, the same UUID and platform
  (see Google sign-in below). It requires 200 or 201.
- POST auth/mobile/google/link adds Google to the signed-in account. It needs the
  bearer token and answers an empty 204 (see below).
- POST auth/mobile/refresh sends only the current refreshToken.
- POST auth/mobile/logout sends only the current refreshToken and accepts an
  empty 204 response. Successful logout deletes session credentials while
  keeping the installation UUID and reading/preferences data.
- GET auth/mobile/me uses Authorization: Bearer accessToken and parses the
  unwrapped user object.

The public auth client has no bearer interceptor. Other protected API requests
use core/network/api_client.dart through apiDioProvider. This client refuses
authenticated requests to a different origin or outside the configured API path.

The access/refresh pair, expiries, and basic user are kept as one JSON value in
FlutterSecureStorage under dolls.mobile.auth.v1. The device UUID is generated
using Random.secure with UUID v4 bits and kept separately under
dolls.mobile.device.v1. Passwords, reset codes, challenges, and reset tokens
are not persisted.

Expired access tokens are refreshed before requests. Parallel refreshes share
one future; a delayed 401 for an old token reuses the newly rotated pair. A
protected request retries once. Another 401 or a refresh answered 400 or 401,
the two refusals the contract documents, clears the session and returns
navigation to Login; that includes `REFRESH_TOKEN_REUSED`, which revokes the
whole mobile session on the server. Every other answer keeps the pair and fails
only that request: no response, a 5xx, a 429 and any other 4xx (a 403 from the
edge, a 404 from a bad deploy), so a launch while offline stays signed in and a
mistake of ours cannot sign everyone out. The refresh body is `refreshToken`, 1
to 512 characters; any other string answers 401 `REFRESH_TOKEN_INVALID` with
`status` and `code`. Logout waits for a pending rotation before revoking its
returned refresh token. A failed logout (a 400, a 403, a 429, a 5xx or no
answer) leaves the user signed in with the same token so it can be retried; 401,
even `REFRESH_TOKEN_REUSED`, already denotes an ended session and signs out
locally. Nothing queues a revoke, so signing out offline fails with an error.

Credential writes and in-memory updates are serialized. Revisions prevent
responses from a previous login or logout from restoring stale credentials.
An overlapping /me update preserves whichever token pair is current when its
write is committed.

Startup restores secure credentials and validates the basic user. A /me that is
unavailable, answers 429 or a 5xx, or cannot be read keeps a still-valid cached
session, so a launch while offline stays signed in; a 401 triggers one refresh
and one retry, and only an expired or refused refresh signs out. The call is
made once, at launch, and the first frame waits for it. api-dev counts it, 401s
included, against the same 500 per 15 minutes as the catalog reads.

## Password recovery

1. POST auth/mobile/forgot-password sends email and keeps challengeId in memory.
   The confirmation remains generic and does not disclose account existence:
   api-dev answers an unregistered address with the same 200, message and UUID
   challengeId. The body is only the trimmed email. Every try, answered or not,
   forgets the pending challenge first, so a failed resend leaves the verify
   page saying the code expired until a new request succeeds. api-dev limits it
   to 10 per 15 minutes per email (case-insensitive, and a malformed email
   counts too) and refuses a malformed address with a Mongolian 400; `a@b.c` is
   refused although the app's own check accepts it.
2. POST auth/mobile/verify-reset-code sends that challengeId and the four-digit
   code as a string, preserving leading zeros. Codes have a ten-minute lifetime.
   A wrong code answers 400 `RESET_CODE_INVALID`, which the controller reports
   as `false` so the page clears the field. api-dev's validator also rejects a
   code that starts with 0 (`VALIDATION_ERROR`, "4 оронтой код оруулна уу"):
   ask the backend whether issued codes can start with 0, and whether a
   challenge locks after repeated wrong codes (8 in a row did not). An unknown
   or dead challenge answers the same `RESET_CODE_INVALID`, and the 20 per 15
   minutes limit counts the client address, not the challenge. The app sends
   only four ASCII digits. A 429, a 5xx or no answer keeps the challenge so the
   same code can be tried again, and a 200 that is not a non-empty resetToken
   with a positive integer expiresIn opens nothing.
3. The returned resetToken is separate from accessToken and is used only for
   POST auth/mobile/reset-password with password and confirmPassword. It is a
   string of 1 to 512 characters, kept in memory only. api-dev applies the
   signup password rules there (checked live: Latin-only casing, digits 0-9
   only, 8-100 characters counted in UTF-16 units), requires both passwords to
   match, and answers an unknown token with 400 `RESET_TOKEN_INVALID` (not
   401). Verification and reset share one limit of 20 requests per 15 minutes
   per client address. A failed reset keeps the token and any signed-in
   session so it can be retried; a dead token leaves the page on screen with
   the server's message.
4. Successful reset clears the local session and returns to Login because the
   backend invalidates all sessions. A failure to delete the stored pair
   afterwards is not reported: the pair is already gone from memory and dies at
   the next launch.

Resending replaces the challenge and invalidates an earlier reset token. A
late verification response from before resend cannot unlock the reset form.
Reset-token expiry follows expiresIn. Deep links cannot bypass a missing
challenge or missing/expired reset token. Neither credential appears in URLs.
Disconnected handlers cannot claim verification or password-reset success.

New passwords require 8–100 characters (api-dev counts UTF-16 units, so an emoji
counts twice), Latin upper and lower case letters (api-dev ignores Cyrillic
casing), a digit 0–9 (digits of other scripts do not count), and a special
character (`_`, a space and `№` count too). A signup name needs 2–50 characters.
api-dev's email check is stricter than the app's: `a@b.c` is refused with a
Mongolian message. A validation 400 has a generic `message` and its reasons in
`details.issues`, so the first issue's message is shown. Backend validation and
rate-limit messages are shown without logging credentials. api-dev limits signup
to 20 requests per hour for the whole client address (a rejected signup counts
like an accepted one) and signin to 10 per hour per email, case-insensitively
(`ratelimit-policy: N;w=3600`): a wrong password and even a malformed body
count, and other accounts are not affected. Both are easy to hit while testing.
It limits forgot-password to 10, verify-reset-code and reset-password to 20,
refresh and logout (a counter each) and google with google/link (one shared
counter) to 120 and /me to 500 per 15 minutes. The counters look per server
instance (the same failing verify request showed 16, then 18 remaining), so the
headers are only a rough guide. Signin has no password-strength rule, so the
signup policy must never be applied to it. A signin with bad credentials answers
401 `{status, message}` ("И-мэйл эсвэл нууц үг буруу байна") without a `code`,
and the app shows that message; the public client never repeats it. A refresh
with an unknown token answers 401 `REFRESH_TOKEN_INVALID` without `details`;
logout answers 204 for any token it does not know (1 to 512 characters, like
refresh's), so a dead session can always be signed out. /me without a valid
bearer answers 401 `AUTH_REQUIRED` or `ACCESS_TOKEN_INVALID`, which the
refresh-and-retry relies on; those bodies have no `status` key.

## Google sign-in

POST auth/mobile/google needs no bearer. It sends the idToken from the native
Google SDK, the installation UUID and the platform, and returns the signin
credentials plus `isNewUser`: 200 for an existing user, 201 for a new one. The
app accepts both, commits the session and reads neither the status nor the flag.
`MobileAuthController.signInWithGoogle` shares its guards (one sign-in at a time,
Android or iOS only) and its commit with signin and signup. The optional
`deviceName` (up to 100 characters) and `appVersion` (up to 40) are not sent,
and the server rejects a null for either.

The server takes each Google token once (409 `GOOGLE_TOKEN_REUSED`), so nothing
retries a Google request. Every button press asks the SDK for a new token, and a
lost response leaves the user to tap again. A refused attempt shows the server's
text: 409 `GOOGLE_ACCOUNT_LINK_REQUIRED` (an existing address that is not Gmail
or a verified Workspace one; the app has no linking flow), 409
`GOOGLE_IDENTITY_CONFLICT`, and 503 `GOOGLE_AUTH_DISABLED` or
`GOOGLE_AUTH_UNAVAILABLE`.

Not connected yet. `AuthModule.connected(auth, googleIdToken: ...)` takes the SDK
call, and `bootstrap()` passes none, so the button still says the service is not
connected. Missing: the `google_sign_in` plugin, the OAuth client ID the backend
verifies tokens against (the SDK's `serverClientId`; on iOS the client ID and URL
scheme; on Android the signing fingerprints), and a backend with Google sign-in
enabled. On 2026-10-25 api-dev answered every valid request with 503
`GOOGLE_AUTH_DISABLED`. The token function must throw an `AuthFailure` when the
user cancels: returning normally means success and opens Home.

Linking Google to an existing account is POST auth/mobile/google/link. It
needs the account's bearer token (the authenticated client, which refreshes an
expiring token first) and sends a fresh idToken with the account's
currentPassword; the Google email has to match. The answer is an empty 204: no
new session, so the stored pair is untouched and nothing is parsed.
`MobileAuthController.linkGoogle` sends the request with
`apiKeepSessionOn401Key`. A wrong password may come back as a 401, and the
shared client would otherwise rotate the refresh token, resend the single-use
Google token and then sign the user out. So a 401 is never retried here,
whatever its code. A forgotten password goes through the existing reset flow,
which ends every session, so the user signs in again before linking. No screen
offers linking yet: it needs the same Google SDK token source as sign-in, and
api-dev has Google switched off.

## Identity and remaining data services

The authenticated ID, email and creation date drive the current account.
The profile link resolves to that account rather than the demo "you" record.
Detailed profile, avatar, age and bookmark adapters are now implemented; they
temporarily use isolated local mock data as requested. See
[account APIs](account-api.md) for DOLLS_MOCK_ACCOUNT_DATA, response fixtures
and live-mode validation. Confirmed account name/avatar drive the current-user
UI. The [catalog APIs](catalog-api.md) supply live Home, search, detail and
chapter data. [Reading history, audio, comments and chat](community-api.md) use
the same session and its single token refresh.

## Verification

    flutter analyze --no-pub
    flutter test --no-pub test/features/auth
    flutter test --no-pub
    flutter build apk --debug --flavor staging --no-pub

Contract tests use a fake Dio adapter and in-memory secure-store substitute.
They do not create live accounts, revoke real sessions, or send password-reset
emails. Tests cover rotation, concurrency, stale responses, storage failures,
expiry, real-session routing, signup/signin, recovery, logout, and error messages.
A successful device login against the live backend still requires a test account.
