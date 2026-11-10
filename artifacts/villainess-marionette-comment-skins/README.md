# The Villainess Is a Marionette — comment skins

Current reader integration (2026-10-21): Kayena and Raphael simple-v4 are
bundled in `assets/images/reader_comments/` and enabled in the eight-skin
rotation. Rezef was removed from the app at the user's request. Earlier versions
and removed artwork below remain design history, outside the app bundle.
The reader uses native image dimensions and per-skin safe text rectangles.

## Simple v4 — smaller characters

Built-in `image_gen` edits reduce the three left-side chibi characters while
retaining their identities, palettes and the v3 right-side decorations. The edit
prompts target an approximately 15% linear reduction; generated scaling is visual,
not a deterministic measured resize. The center now has more open comment space.

- `01-kayena-simple-v4.png`
- `02-raphael-simple-v4.png`
- `03-rezef-simple-v4.png`

All three are transparent RGBA PNGs at 1599 × 984 native pixels. Full prompts are
in `prompts-simple-v4.json`. Previous versions remain available as design history.

![Kayena simple v4](01-kayena-simple-v4.png)

![Raphael simple v4](02-raphael-simple-v4.png)

![Rezef simple v4](03-rezef-simple-v4.png)

## Simple v3

Localized built-in `image_gen` edits of the approved simple-v2 PNGs. Character
appearance, palette and placement remain visually consistent with v2. New
decorations are concentrated in the rightmost fifth, leaving the center blank.
These are static illustrated effects baked into the PNG, not animations.

| File | Right-side decoration | Native PNG size |
| --- | --- | --- |
| `01-kayena-simple-v3.png` | Folded pink ribbon, sakura, two petals, two soft light dots | 1599 × 984 |
| `02-raphael-simple-v3.png` | Silver sword, pale-blue handle, short tassel, two star sparkles | 1599 × 984 |
| `03-rezef-simple-v3.png` | Double-fold ribbon, heart center, two floating hearts, faint sparkle | 1599 × 984 |

All three preserve transparent exterior alpha, a borderless pill, and a clear
comment field. No gold frame, heavy ornament or baked-in text. The edit tool
returned a one-pixel width difference for Kayena/Raphael versus v2; these retain
their native generated dimensions, approximately the same 250:154 proportion.
Existing images and reader integration remain unchanged. Full edit prompts are
in `prompts-simple-v3.json`.

![Kayena simple v3](01-kayena-simple-v3.png)

![Raphael simple v3](02-raphael-simple-v3.png)

![Rezef simple v3](03-rezef-simple-v3.png)

## Simple v2

Three simpler chibi skins, matching the compact Sakura Girl, Chibi Swordsman,
Little Demon and Peach catalogue references. Clean outlines, limited cel shading,
blank comment fields, one small right-side accent, and no gold frame, crown,
pearls, filigree or heavy decorations. Generated with built-in `image_gen`;
complete prompts are in `prompts-simple-v2.json`.

| File | Palette / accent | Native PNG size |
| --- | --- | --- |
| `01-kayena-simple-v2.png` | Peach–pink / flower | 1598 × 984 |
| `02-raphael-simple-v2.png` | Blue–violet / simple silver sword | 1598 × 984 |
| `03-rezef-simple-v2.png` | Dusty red–plum / ribbon | 1599 × 984 |

The requested canvas proportion is 250:154. Built-in generation returned native
ratios within 0.11% of that target; the PNGs retain their generated pixels and
alpha without external resizing. The files are not exact 250 × 154 exports.
Reader code, asset rotation and existing image files are unchanged.

![Kayena simple v2](01-kayena-simple-v2.png)

![Raphael simple v2](02-raphael-simple-v2.png)

![Rezef simple v2](03-rezef-simple-v2.png)

## Original ornate versions

Three new transparent PNG artworks generated with built-in `image_gen`.
The existing Sakura Girl and Chibi Swordsman skins were composition/style
references. Each new skin has a left-side chibi character, a blank comment field,
and ornamental right cap. No comment text is baked into the images.

| File | Character | Palette | Native size |
| --- | --- | --- | --- |
| `01-kayena-champagne.png` | Kayena / Cayena Hill | Champagne, gold, sapphire, pink roses | 1598 × 984 |
| `02-raphael-midnight.png` | Raphael / Raffaello Kedrey | Midnight blue, gold, ruby, white roses | 1599 × 984 |
| `03-rezef-burgundy.png` | Rezef / Regef Hill | Burgundy, gold, ruby, red roses | 1598 × 984 |

These are new fan-art interpretations, not official artwork or extracted comic panels.
Series reference: [official Tapas series](https://tapas.io/series/the-villainess-is-a-marionette).

Full prompts are saved in `prompts.json`. The PNGs preserve their original alpha
and generated resolution without resampling. Existing app skins are unchanged;
this deliverable is the three requested artwork files. Native dimensions differ
from the existing 250 × 154 skins, so these are not drop-in replacements for the
reader's current fixed-size center-slice configuration.

![Kayena](01-kayena-champagne.png)

![Raphael](02-raphael-midnight.png)

![Rezef](03-rezef-burgundy.png)
