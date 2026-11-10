# Reader cover comment reference

Reference inspected on 2026-10-17:
https://m.kuaikanmanhua.com/mobile/comics/418724/

The desktop `/webs/comic-next/418724` page has a different reader. The canonical
`/web/comic/418724` link redirects to the above page with a mobile User-Agent.

## Appearance and motion

- Plain bubble: `rgba(0, 0, 0, .6)`, 40px high, 20px radius, 75px minimum width,
  12px horizontal padding, white 16px regular single-line text, no border/shadow.
- Decorated bubble: 50px high, image background, 50px left padding and 18px right
  padding. Source skins are 250 by 154px; the stretch column is at x=155. Local
  images retain the reference gradients, transparency and decorations.
- Each mount waits 300ms at scale zero, then scales around its centre over 300ms
  with `cubic-bezier(.175, .885, .32, 1.275)`.
- Consecutive mounts are separated by a random interval in [400, 700)ms.
- Stay time is `2 * stay_time` seconds, followed by a 300ms CSS-ease opacity fade.
  The cover's observed stay times were 1 or 1.5 seconds (2 or 3 seconds displayed).
- The player allows up to ten bubbles and defers bubbles that collide.
- Ordinary users' avatars are absent in the reference; its avatar branch is only
  for the comic creator. Local comment author/avatar metadata remains intact.

## Local adaptation

Playback follows a repeating highlight/plain/plain sequence. Exactly one of
every three successful arrivals has a chibi skin or coloured gradient; the other two use the
reference's 60%-opaque black fill without coloured effects. The next highlight
waits until any previous highlight has faded away, so two highlights cannot
occupy the three-bubble canvas together. Waiting for space never consumes a slot.

Highlighted arrivals rotate through the eight approved generated skins in the
table below and the six original blue, cyan, violet, pink, amber and jade
gradients. Gradient-only comments are interleaved between skins. The Marionette
set uses the smaller-character simple-v4 images.
This also works with small threads whose comments repeat. Each visible bubble
retains its appearance during edits and resizing. All seventeen former catalogue
PNGs have been removed from the app's asset directory, together with their skin
configuration and old icon fallbacks.

Skin artwork renders at 84% opacity for a softer appearance, retaining its
transparent silhouette without an underlying pill or extra border. The PNGs
remain unchanged. Text renders separately at full opacity: dark text on the pale
skins, white text on Raphael, Max and gradient-only comments. A 2400ms soft white
light sweep starts with the entrance animation; source-atop blending confines
it to the background's existing alpha, preserving transparent image margins.
Three small glowing stars twinkle near the right cap, away from the text.
Gradient-only comments use the same sweep and stars, plus a subtle 12% glow.
Up to three distinct real comments appear at
once; text is never fabricated. Stay time is 2 or 3 seconds.

Bubbles occupy at most 70% of the cover width, capped at 272px. Text is left
aligned and wraps to two lines; only text exceeding both lines is ellipsized.
Wrapped bubbles retain the exact maximum text width used for measurement, so
shrinking a measured line cannot trigger another wrap inside a fixed height.
Single-line bubbles still hug their text. The displayed paragraph fills its
measured content width, and its height respects the user's text scaling.

Each skin has its own safe text rectangle in native image coordinates, clear
of both illustrated caps and the transparent top/bottom margins. Height starts
at 72 logical pixels and grows to fit up to two text lines inside that rectangle,
including the user's text scale. Image caps and text insets scale with height.

Skin images render with `scale: 1` and an original-pixel `centerSlice` covering
only the empty middle field, inside a 984px-high canvas. All images are 1599px
wide except Ruby's bellflower skin, which is 1598px wide. The minimum width
reserves both fixed caps plus 48 logical pixels for text. Only the middle field
stretches horizontally; the chibi and right decoration retain their proportions.
A `FittedBox` scales the complete artwork to the measured bubble. Text height
does not change image-provider cache keys or slice coordinates.

The PNG is the only background for a successfully loaded skin. Its transparent
areas reveal the manga cover instead of a second, differently shaped gradient.
Only if the image fails to load does a simple light/dark pill matched to its
text colour replace it. Reduced motion retains the softened skin and its static
decoration, disabling the animated sweep and added sparkles entirely.

The first 32 image-relative positions seed placement; full bubble bounds,
including the spring overshoot, prevent overlaps. Positions adapt to the app's
cover aspect ratio with a 16px bottom inset. Cover comments are always enabled;
the former toggle and saved visibility preference are no longer used, including
while composing a comment. Reduced motion shows one still bubble. Visibility,
route and lifecycle cancellation remain active.

No reference comment text, user account data or runtime API dependency is bundled.
All eight active skins are local assets, already covered by the existing
`assets/images/reader_comments/` entry in `pubspec.yaml`. Source artwork and
earlier design iterations remain in `artifacts/`; those folders are not bundled.

## Shared rendering and Home cards

The eight-skin registry, native-size/stretch rendering, 84% artwork opacity and
2400ms sweep/star rendering live in
`lib/core/widgets/comment_skin_background.dart`. Reader bubble sizing and the
skin/gradient/plain playback sequence remain in the reader.

Home reader-note cards stretch only the skin's clean `textBounds` colour field
across the entire card, at 84% opacity, within the existing rounded Material.
There is no inner pill, transparent top/bottom band or dark scrim. A deterministic
rolling hash of the note ID selects a skin, so rebuilds and carousel duplicates
retain the same artwork. Text uses the skin foreground colour, with 72% opacity
for the timestamp. Font sizes, the header and original profile avatar remain
unchanged. The comment uses one native Text paragraph across the full content
width, with at most three lines. The line limit is reduced when necessary to
fit the real body height at the user's text scale. Only the final visible line
is ellipsized; semantics retains the full comment.
The manga cover fades through alpha into the skin colour instead of a black
overlay. Until the original field PNG is decoded, a dark card with white text
remains visible; a failed image retains that fallback.

Eight separate `home-*-overlay.png` assets contain only chibi/ornament artwork,
with no coloured pill. Native crop rectangles and overlay dimensions are stored
alongside each `CommentSkin`; `_CommentSkinCrop` clips before fitting so another
part of the sprite sheet cannot leak into a crop. `homeAvatarBounds` tightly
encloses source pixels with alpha at least 4/255; only crop metadata changes,
not the PNGs. The chibi retains that crop's actual aspect ratio without square
letterboxing, anchored 16px from the left and flush with the card bottom. Its
width is at most 128px, reduced as needed so its top stays at least 8px below
the measured paragraph bottom. A longer paragraph shrinks the artwork; a
shorter paragraph leaves room for a larger chibi. Text is measured with
TextPainter and never narrowed or moved beside the artwork. The ornament
paints above the manga cover in a 112px square, inset 8px from the right and
bottom. Three animated stars are
confined to this ornament layer. The field gets a light sweep but no extra
stars; text, profile avatar and cover are outside the effect layers. Decorative
layers ignore pointer/semantics input. No card dimension, carousel cadence,
content padding or tap callback changes.

Home sweeps and stars repeat every 2400ms after the field image is decoded.
The section's existing visibility/overlay/intro gate, app lifecycle, active Home
tab, route and TickerMode pause/resume the controller. Ordinary rebuilds do not
restart it. Home uses a 26% white sweep and 1.35x star size; reader defaults are
unchanged. Reduced motion disables the added sweep/stars. Loading skeletons
remain unchanged; missing skin images use the
existing dark card background. Overlay failures remain transparent. The eight
original reader skin PNGs and reader playback remain unchanged. Generation
prompts and overlay crop records are in `artifacts/home-comment-overlays/`.

## Source assets

App copies are byte-for-byte copies of the selected artwork, preserving native
resolution and transparent alpha. Paths below are relative to the repository;
local skin names are under `assets/images/reader_comments/`.

| Local skin | Selected artwork under `artifacts/` |
| --- | --- |
| kayena-simple-v4.png | villainess-marionette-comment-skins/01-kayena-simple-v4.png |
| raphael-simple-v4.png | villainess-marionette-comment-skins/02-raphael-simple-v4.png |
| siche-crystal-slipper.png | glass-slipper-comment-skins/01-siche-crystal-slipper.png |
| siche-mint-butterfly.png | glass-slipper-comment-skins/03-siche-mint-butterfly.png |
| ruby-bellflower.png | husband-over-comment-skins/01-ruby-bellflower.png |
| juvelian-rose-ribbon.png | father-marriage-comment-skins/01-juvelian-rose-ribbon.png |
| max-ruby-sword.png | father-marriage-comment-skins/02-max-ruby-sword.png |
| regis-songbird.png | father-marriage-comment-skins/03-regis-songbird.png |
