# Theater Home

The Home theater follows the mobile theater on [Dollsmanga](https://www.dollsmanga.mn/):
a red curtain and scalloped valance, warm spotlights, a framed center poster,
angled side posters, a wooden stage, and compact pagination beneath the posters.

The mobile stage height remains `clamp(viewportHeight * .42, 360, 460)`;
tablet and desktop heights are 520 and 600 logical pixels. The Home header is
80 logical pixels high. The mobile center poster uses 34% of the viewport width,
capped at 132 by 174 logical pixels including its 3-pixel frame. The artwork
inside keeps a 3:4 aspect ratio.

## Interaction

Tapping a side poster brings it to the center. Tapping the center poster opens
the selected manga through `onItemSelected`. Horizontal swipes and pagination
change selection without opening a manga. Selection wraps in both directions;
desktop also provides arrow buttons and keyboard navigation.

Autoplay advances every five seconds. It pauses for reduced motion, background
lifecycle states, Home overlays, and when the theater is outside the visible
area. A single poster has no pagination or autoplay; an empty list collapses
the theater.

## Artwork and integration

`CatalogHome` in `lib/features/home/presentation/home_page.dart` resolves the
first eight available `catalog.featuredIds` in their supplied order and maps
their manga IDs, titles, and cover locations to `TheaterItem` records. This
keeps the pagination to at most eight 24-pixel targets (192 logical pixels),
centered inside the mobile stage. Its selection callback opens the existing
manga detail route.
Cover locations can reference bundled assets or network images through the
shared cover image provider. Missing or failed artwork retains the frame and
dark gradient.

`HomeScreen` still accepts explicit `items`, `feed`, and navigation callbacks.
Its three neutral `homeTheaterItems` and `homePreviewFeed` are preview fallbacks;
they do not replace the catalog data supplied by `CatalogHome`. The remaining
Home feed is resolved by `resolveHomeFeed` in
`lib/features/home/application/catalog_home_feed.dart`.

`TheaterStage` remains independent of navigation. Its `onItemSelected` callback
lets the caller choose what opening the center poster does. The stage preloads
only visible and nearby artwork. Curtains, spotlights, valance, and floor are
drawn with Flutter painters; no new package or generated image is required.

## Verification for this change

The only permitted verification command for this task is `git diff --check`.
Formatter, analyze, build, test, golden, and emulator commands are not run.
The existing interaction test now describes side-poster selection followed by
center-poster navigation. Golden baselines have not been regenerated.
