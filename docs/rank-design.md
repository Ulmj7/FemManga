# Rank mobile reference

Reference: https://www.dollsmanga.mn/ranking, inspected at 390 × 844 on
2026-10-18. This is a user points leaderboard, separate from Home's manga ranks.

`RankModule` replaces the former fourth tab. Its only root route is `/ranking`.
The supplied `ranking.svg` and `ranking (1).svg` are bundled unchanged as the
outline and filled tab icons. The previous feature, history/download pages,
reserved manga-list tab, obsolete golden baselines and unused save tab are removed.
Existing stored bookmarks, reading checkpoints, favourites and offline references
are retained so removing a screen does not erase device data.

The runtime screen uses public `GET /api/ranking?limit=50` through
`ApiRankRepository`. Server IDs, rank, points, level and avatar URLs are preserved;
empty/error responses do not switch to sample readers. The own-rank card only
uses an account actually present in the response, without inventing an unseen
account's global rank or points. `MockRankData` remains an explicit presentation
fixture. See [API integration](catalog-api.md).

Reference measurements and native adaptations in `rank_widgets.dart` and
`rank_style.dart`:

| Element | Mobile reference |
| --- | --- |
| Header | 72 high; centered 20/28 bold title with 2 tracking; no back button |
| Main | 16 side padding, maximum width 768 |
| Podium | 2–1–3 order, 8 gap, 48 top padding; winner raised 24 |
| Avatars | 64 / 80 / 64; 3 / 4 / 3 borders; badges 24 / 32 / 24 |
| Podium cards | 16 radius, 16 below avatars, 12 / 16 / 12 padding |
| Table heading | 10/15 black text, 1 tracking, 16 side inset, 8 below |
| Rows | 22 radius, 14 padding, 44 avatar, 16 gaps, 12 between rows |
| Points | Floor fractional values; 15 monospace in rows; gradient star |
| Own card | 24 radius, 16 padding, 48 avatar; 10 labels / 20 values |
| Type | Bundled Noto Sans; site's imported maximum weight is 800 |
| Background | #10141B → #161B23 at 38% → #0B0F15, blurred gold/blue glows |

Tailwind 4 OKLCH accents were converted to sRGB rather than using Tailwind 3
approximations: points #F0B100, silver #CAD5E2, bronze #FF8904. The site's exact
points-star SVG uses its original #D97706 / #FCDC51 / #FDE68A gradient.
One shared two-second animation drives all star glows; reduced motion stops it.
Rank text specifies its own spacing and even line leading so Material typography
does not add letter spacing. Avatars use centered cover cropping.

The original Rank layout uses a full-height scroll view with its backdrop inside
the scroll content. The title is the first item in that content, so it scrolls
away with the list instead of staying pinned. Only the own-rank card overlays it
in a `Stack`. The card has its original gradient, gold border, rounded corners, backdrop
blur and shadow, with 48 top / 24 bottom outer padding.

The card sits above the floating tab bar using `FloatingTabLayout` geometry. The
scroll content has trailing clearance of the navigation extent plus 170 so the
final rows remain reachable. Rank uses Home's shared glass tab-bar surface,
border, highlight and selection treatment. There is no separate opaque footer,
reserved footer column or scroll alpha fade.

Validation is limited to `git diff --check` by user instruction. No formatter,
analyzer, build, tests, golden generation or emulator was run. Source/reference
comparison does not prove pixel-identical Flutter rendering on a device.
