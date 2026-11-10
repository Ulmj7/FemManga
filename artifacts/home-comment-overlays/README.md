# Home comment skin overlays

Eight transparent foreground sheets created with built-in Imagegen from the
approved reader skin PNGs. Only the coloured pill was removed; each sheet keeps
the left chibi and right ornament cluster. The original reader files remain
unchanged. These are UI sprites, not new reader skin entries.

App assets are saved in `assets/images/reader_comments/`, alongside the original
reader images and covered by the existing pubspec directory registration.

| Overlay PNG | Native size |
| --- | --- |
| `home-kayena-simple-v4-overlay.png` | 1599 × 984 |
| `home-raphael-simple-v4-overlay.png` | 1599 × 984 |
| `home-siche-crystal-slipper-overlay.png` | 1598 × 984 |
| `home-siche-mint-butterfly-overlay.png` | 1599 × 984 |
| `home-ruby-bellflower-overlay.png` | 1599 × 984 |
| `home-juvelian-rose-ribbon-overlay.png` | 1599 × 984 |
| `home-max-ruby-sword-overlay.png` | 1599 × 984 |
| `home-regis-songbird-overlay.png` | 1599 × 984 |

Full prompts and generated-image provenance:

- [Kayena and Raphael](prompts-marionette.json)
- [Siché and Ruby](prompts-siche-ruby.json)
- [Juvelian, Max and Regis](prompts-father.json)

Crop metadata lives in `CommentSkin.homeAvatarBounds`, `homeOrnamentBounds` and
`homeOverlayWidth` in `lib/core/widgets/comment_skin_background.dart`. Rectangles
use native pixel coordinates and exclusive right and bottom bounds.
`homeAvatarBounds` tightly encloses pixels with alpha at least 4/255, without
changing the PNG files; ornament crops retain transparent edge padding. The UI
clips each crop before fitting it at 84% opacity.

The full-card gradient comes from each original skin's clean `textBounds`,
not these transparent sheets. The chibi uses its tightly cropped aspect ratio
without a square letterbox, inset 16px from the left and flush with the card
bottom. Its width is at most 128px and shrinks to keep its top at least 8px
below the measured paragraph bottom. Longer comments leave less room for the
chibi; shorter comments allow larger artwork.

The comment is a single native Text paragraph across the full content width,
with at most three lines. TextPainter measures the paragraph at the user's
text scale; the line limit is reduced as needed to fit the real body height.
Only the final visible line receives an ellipsis when needed, while semantics
preserves the full comment.
Ornaments occupy a 112px box over the cover at bottom-right, inset 8px.
The three added stars affect only the ornament; the background light sweep
does not affect text, profile avatar or manga cover. Both repeat every 2400ms
while the section is visible and active, after the field image is decoded.
Home uses a 26% sweep and 1.35x stars, with reduced-motion/lifecycle/route guards;
the reader's default effect settings remain unchanged. Artwork remains at 84%
opacity; card dimensions, cover, header, carousel and tap actions are unchanged.
