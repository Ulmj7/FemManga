# Reels: discover a manga through its video

A reel is a preview of one manga. Its cover, title and description remain one
borderless destination row that opens that manga's detail page, where readers
choose a chapter. The video occupies the full scene, centered at its original
aspect ratio, with independent interface overlays above the shared tab bar.

## Research and original design decisions

Official product descriptions checked on 2026-10-17:

| Official source | Documented product behavior | DollsManga decision |
| --- | --- | --- |
| [WEBTOON Video Episodes](https://about.webtoon.com/press-release/195) | The same webcomic can be watched or read. | Keep the source manga's cover, title and description together in one persistent destination row. |
| [TikTok Book Links](https://newsroom.tiktok.com/a-new-way-to-tap-into-the-booktok-community?lang=en) | A book linked in a video opens a dedicated book page with a summary and other related videos. | A reel's manga is directly identifiable and opens in one tap, without a separate search. |
| [LINE Manga and dAnime Store](https://www.docomo.ne.jp/info/news_release/2026/08/05_01.html) | Reading original manga and watching anime are available within one app. | Preserve the source-story identity and playback context through the detail round trip. This is a cross-format example, not a short-video feed. |
| [Netflix Clips](https://help.netflix.com/en/node/575087423404644) | Short clips lead to the full title or My List; Clips shares the app's bottom navigation. | Connect video discovery to manga detail and the app's common tab bar. |
| [Disney+ Verts](https://thewaltdisneycompany.com/news/verts-disney-plus/) | A navigation-bar destination opens a vertical feed whose clips lead to playback or Watchlist. | Preserve vertical paging, a prominent source-story destination and familiar app navigation. |
| [Prime Video Clips](https://press.aboutamazon.com/prime-video/2026/5/prime-video-delivers-a-new-way-to-discover-entertainment-with-clips) | A vertical feed connects clips to full titles, watchlist and likes. | Treat liking the reel and saving its manga as separate actions. |

WEBTOON and LINE Manga connect video with comics; TikTok connects video with
books. The streaming services are adjacent discovery examples. Their official
descriptions establish interaction patterns, not pixel-level screenshots of their
current UI. The neutral palette, layout, borderless row and motion below are an
original DollsManga synthesis rather than a claim of visual parity.

## Layout

- The header shows “Танд зориулсан” in centered 16 px semibold white text without
  an icon. Mirrored side slots keep the title centered even when the count or
  compact actions occupy the right side. It sits 16 px below the top safe area with
  20 px side margins. Its height is the larger of 48 px and the scaled title line
  height; footer and compact calculations use the same measurement. The title
  stays on one line with ellipsis. For multiple reels, the real item position/count
  remains plain text without a capsule. Screens shorter than 600 px, or with
  insufficient room for the 108 px action rail above the source row, put like and
  sound in the header instead of the count.
- The video fills the scene with no horizontal padding or separate action column.
  Playback uses `BoxFit.contain` and the original aspect ratio, centered on both
  axes. The header, source row, caption, actions and timeline overlay the canvas;
  they never subtract width or height from the video. This restores the video
  geometry that the previous bounded-column layout had reduced and shifted.
- The canvas, source footer and Reel navigation share `AppColors.reelBackground`
  (`#050508`). Soft dark gradients support the header and actions; the timeline
  paints its white track above its own opaque backdrop. The source and navigation
  backdrops occupy separate rectangles outside the 24 px Reel timeline area; scene
  gradients stay above the source row. They cannot cover or dim the timeline.
  Behind the player, the manga's cover fills a clipped top backdrop at 42% of
  scene height, capped at 360 px. The artwork uses grayscale, 24 px blur and 28%
  opacity, then fades vertically into `reelBackground`. Missing or failed images
  leave the black base visible without a placeholder icon. The decorative layer
  ignores pointer input and is excluded from semantics. It is painted before the
  player: its blur and grayscale never wrap or alter the video.
  The background image decodes within 256 × 256 pixels with aspect ratio preserved.
  Separate repaint boundaries isolate the static filtered backdrop from player
  updates, avoiding repeated recording of the background when the timeline changes.
  White and gray replace gold borders and interaction colors; the selected heart
  stays pink. The 48 px action
  targets have faint black backgrounds without visible outline rings.
- Only a supplied, nonempty reel caption appears, normalized to one text paragraph
  with a two-line limit. Manga descriptions and summary leads are not substitutes.
  It sits to the left of the action rail; compact layouts and enlarged text hide it.
- The source row has a 64 × 88 px cover with an 8 px radius, a 16 px gap, a two-line
  18 px bold title, a 6 px gap and two lines of 13 px gray description at 1.4 line
  height. The description comes from `manga.description`, the same field used on
  detail. Whitespace is normalized to one paragraph; missing or blank copy uses
  detail's “Мэдээлэл оруулаагүй.” fallback. Long copy uses `TextOverflow.ellipsis`.
  It never takes text from `summaryLead` or `reel.caption`.
  `ReelFooterLayout` reserves two scaled title and description lines, or the cover
  height if greater, plus 8 px vertical padding: 104 px at standard text and 185 px
  at 2× text. Title/description length cannot change the reserved row height.
  The reserved 16 px padding is placed above the content. The cover and the actual
  title/description block share a vertical center. Enlarged text can be taller
  than the cover; the row keeps its reserved height and existing bottom position,
  24 px above the progress track. Seeking uses this 24 px strip; its touch area
  does not overlap the manga destination or navigation.
  Genre/chapter metadata and the chevron are removed; text uses their width.
  The row has no resting background, border, shadow, contextual heading,
  “Түүхийг нээх” label or second action row. Press/focus feedback stays neutral.
- The scene is centered at up to 600 px and the source row at up to 440 px, with
  20 px side margins. The cover/title/description row has no
  extra gap before the 24 px Reel timeline
  target ending at the tab bar's top edge, without the shell's usual 16 px content
  gap. The idle track sits at the bottom of this target, meeting the tab bar while
  the full touch area stays above navigation. Source content can
  scroll internally at extreme text sizes; blank space beside the rail remains
  video-tappable.
- Reel uses the common 64 px navigation component, geometry and safe-area inset,
  with an opaque `reelBackground` surface and no blur, border, shadow or glass
  highlight. Its selected icon is white and other icons are white at 60% opacity;
  the moving selection background is 8% white. Feedback stays neutral. Other
  pages retain the glass surface; returning Home restores its existing appearance.

## Interactions and playback

The complete cover/title/description row opens
`MangaDetailRoutes.location('/reels', manga.id)`. Its accessible button label and
semantic action announce and open manga detail. Manga data comes from
`catalog.find(reel.mangaId)`; reels without a matching manga are omitted. The
current bridge maps reel `farewell-eri` to manga `time-whisper`; the source row
uses that catalog manga's actual identity, title and cover.

Like toggles `reels.likes.v1[reel.id]`. Double-tap adds the like and shows brief pink
feedback without removing an existing like. Reel no longer has a bookmark button;
existing saved manga remain unchanged, and manga detail retains its save action.
The action rail has two 48 px targets separated by 12 px, or a 4 px horizontal gap
in the compact header. No server counts are fabricated.
Single-tap toggles video play/pause; sound toggles the per-reel mute
state. Row press and like feedback respect reduced motion.

`MediaPreview.showPlaybackProgress` defaults to `false` for compatibility and is
enabled on Reel. `playbackProgressOverlayBottom` defaults to `null`, preserving
the standard reserved progress row for other callers. Reel sets it from the shared
`ReelFooterLayout`: the shell's navigation content inset minus its 16 px content
gap, aligning the target's bottom with the navigation surface's top. The source row sits
24 px above that inset. The action rail sits just above the cover/title/description
row, with its lower sound button 12 px above that row. Its position follows the
reserved source height, keeping the controls clear of enlarged text. Insufficient
space still moves the two actions into the compact header.
The timeline overlays the full video canvas below the source row without shifting or shrinking
the picture. For initialized native media with a positive duration, a 2 px white
track has a 24 px touch area on Reel. `playbackProgressOverlayHeight` defaults to
48 px for other callers; embedded players also retain 48 px. Its value
follows the real player position, with a hidden idle thumb, 5 px dragging thumb
and time feedback while dragging. The overlay track rises 4 px during a drag to
keep the 5 px thumb inside the touch area, with the time preview above it.
Reel uses a 12 px preview height so it fits above the thumb in the compact strip.
Embedded players keep their centered track. The drag pauses playback; release seeks once
and resumes only if playback was previously
running and the player remains eligible. Loading, failed, zero-duration and
external-provider media have no seek track.

Opening manga detail pauses playback and awaits the route's return. In-memory
`VideoSession` state retains position, mute and explicit user pause per reel ID.
Return can resume only the previously playing reel while its page, route and app
are active. Seeking and overlay-return operations are invalidated by intervening
focus/lifecycle changes; a manual pause is never undone. Playback position is not
persisted across app restarts.

Feed selection uses the reel ID, not only the page index. Catalog reorder keeps
the same reel visible and updates its page position; deleting it selects the
nearest surviving page, clamped to the new list. An empty catalog shows the neutral
empty state. These updates cannot retarget a pending detail return to another reel.

## Verification scope

Regression assertions cover full-canvas scene geometry, the borderless source row,
enlarged cover/title/description, long-copy ellipsis and blank-copy fallback,
timeline/source/action separation, removed genre/chapter/chevron labels,
neutral interaction colors, absent bookmark controls, 48 px actions and 2× text,
correct source-manga routing, saved-state persistence, caption-only rendering,
feed reorder/deletion and detail-return identity/mute. They also cover the new
header, centered source text, the backdrop's placement behind the video, and
black fallback for absent or failed artwork.

A fake implementation of the installed video-player platform adds native-player
regressions for centered square/portrait/landscape pictures with unchanged bounds
when the overlay timeline appears or disappears, real duration/position,
release-only seeking, user-pause/focus and background guards, absent timelines
for unsupported states, playback errors,
and detail-return playback position/sound/manual pause for square, portrait and
landscape videos at standard and 2× text. It introduces no package
dependency or native runtime requirement. Navigation assertions cover the opaque
Reel surface, icon colors, unchanged geometry and restoration of glass on Home.
Native-player footer assertions at standard and 2× text also check that source and
navigation backdrops never overlap the timeline's touch area. Track assertions
cover its idle bottom alignment and the dragging thumb remaining above navigation.

These tests are authored but **not executed**. The requested validation limit is
only `git diff --check`; no formatter, analyzer, build, test, golden or emulator
run is part of this change. Runtime layout and native-device behavior therefore
remain unverified by execution.

## Resource limits

Android Gradle is capped at a 4 GB heap, 1 GB metaspace and two workers, replacing
the previous 8 GB heap/4 GB metaspace limits with unrestricted worker count. This
reduces potential build resource contention with Flutter and an emulator; it is
not a measurement or confirmation of the reported build freeze. No build or
runtime profiling was performed under the diff-only validation restriction.

## Server videos

With the live catalogue the tab reads `GET /short-videos/feed` through `ShortVideoFeed`
(`lib/features/reels/application/short_video_feed.dart`); the demo catalogue keeps the bundled reel and
the rules above unchanged.

- The first page is requested when the tab is first built, later pages when the viewer is within three
  reels of the end. The server's order is kept. A 410 `FEED_SESSION_EXPIRED` restarts the feed from its first
  page without an error screen; the selected video stays selected when it is still in the new order.
- A video appears only if the catalogue has its series (`series.id`), the same rule as for bundled reels.
  The video's `description` is the optional reel caption; the source row is still the manga's.
- For a server video the heart is the account's like: `PUT` to like and `DELETE` to take it back
  (`/short-videos/{id}/like`). It changes at once and goes back, with the server's message in a snackbar,
  when refused. One request per video is in flight. A double-tap only likes. The device-only
  `reels.likes.v1` is used for bundled reels alone. No `likeCount` or `viewCount` is shown.
- Loading shows a spinner. A failed first page shows the reason and a "Дахин оролдох" button. A feed the
  server has switched off (503 `SHORT_VIDEO_DISABLED`, the state of api-dev) shows the ordinary empty state.
- A server video is reported as viewed after 3 seconds of real playing, or its whole length when it is
  shorter (`POST /short-videos/{id}/views`). Only time on screen, playing and not buffering counts; a pause,
  another tab, the manga detail over the reel and a swipe away stop it. It is sent once per video per
  session, never shown, and a refusal is not retried (offline and server faults are, after another 3 s).
- Not built: opening a reel by id (`ShortVideosApi.video`), and reading counts from the like and view
  answers into the UI.

See `api_watchouts/api_watchouts.md` for what is unverified while the feed is off.
