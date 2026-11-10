#!/usr/bin/env python3
"""Cut the supplied torii photo into the Shinto Shrine profile-frame artwork.

    python tool/build_shrine_frame.py [path/to/14-179959.webp]

Writes assets/images/profile_frames/shrine/{top,bottom,post_cap,post_base}.webp
(transparent WebP), prints what the Dart side needs (pixel size, aspect, test
probe points) and writes previews on the app background to build/shrine-preview/.
Needs pillow, numpy and scipy.

  top        sky and clouds behind the torii, tip to tip, with longer pillar legs
  bottom     the stone steps and path
  post_cap   the pillar's collar, the finial of the side posts
  post_base  the black base the side posts stand on

Only photo pixels are used. The top band is shown between the two posts, tips
tucked TUCK dp under them, and the bottom piece at BOTTOM_FACTOR of the profile
width, the same scale. The posts themselves are a gradient in Dart, sampled from
the real lacquer (POST_COLORS). Coordinates are px of the 720x480 photo.
"""
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage as ndi
from scipy.spatial import ConvexHull

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / 'assets/images/profile_frames/shrine'
PREVIEW = ROOT / 'build/shrine-preview'
BACKGROUND = (2, 6, 23)  # AppColors.background, #020617

# The gate's axis is x=364; the top band is symmetric about it.
AXIS = 364
TOP_BOX = (63, 8, 664, 176)  # 601x168: the torii tip to tip, nothing else
LEG_EXTRA = 24  # px added to the pillar legs, so the gate stands taller
LEG_STRIP = 12  # rows of plain shaft that get stretched into the extra
GLOW = .6  # strength of the photo's sky behind the gate

# Right foot (the left one is hidden behind a sign): red pillar, black base.
FOOT_BOX = (516, 296, 593, 466)
RED_BOX = (517, 296, 580, 404)  # the pillar, clear of the lamp and foliage
DARK_BOX = (526, 401, 590, 464)  # the base, clear of the gravel and sign
FOOT_FADE = 48

# The stone steps and path in the photo: steps on top, then a trapezoid between
# the path's curbs. The top edge fades out.
PATH = [(298, 384), (438, 384), (441, 410), (527, 480), (203, 480), (296, 410)]
PATH_FADE = (384, 402)  # photo rows over which the path fades in
PATH_BOX = (203, 384, 527, 480)

POST_WIDTH = 14  # dp; clear of the 16dp margin of the profile's content
TUCK = 3  # dp the top band slides under each post; the Dart registry copies it
POST_COLORS = ['#8E1003', '#D50C01', '#F60A03', '#FF3B1A', '#F60A03', '#E0200B']


def cut_sky(rgb):
    """Alpha and de-fringed colour for a crop whose background is sky.

    Sky and cloud are blue (b > 200), torii red and black are not (b < 60), so
    the blue channel separates them. Only sky connected to the border (or big)
    is removed, so highlights inside the lacquer stay opaque.
    """
    b = rgb[..., 2]
    lab, n = ndi.label(b > 150)
    sizes = ndi.sum(np.ones_like(b), lab, range(1, n + 1))
    border = set(np.concatenate([lab[0], lab[-1], lab[:, 0], lab[:, -1]]))
    sky = np.isin(lab, [i + 1 for i, s in enumerate(sizes) if s > 400 or i + 1 in border])
    d_sky = ndi.distance_transform_edt(sky)  # sky: distance to the torii
    d_torii = ndi.distance_transform_edt(~sky)  # torii: distance to the sky
    dist = np.where(sky, d_sky, d_torii)
    edge = dist <= 2.0
    deep = sky & (d_sky > 2.5)
    near = ndi.distance_transform_edt(~deep, return_indices=True)[1]
    bg = rgb[near[0], near[1]]  # nearest clean sky colour
    # Blue alone says how much sky an edge pixel holds (red/black have b ~ 25).
    a = np.clip((bg[..., 2] - b) / np.maximum(bg[..., 2] - 25, 1), 0, 1)
    alpha = np.where(edge, a, np.where(sky, 0.0, 1.0))
    # Take the sky back out of the edge pixels: C = a*F + (1-a)*bg.
    fg = np.clip((rgb - (1 - alpha)[..., None] * bg) / np.maximum(alpha, .2)[..., None], 0, 255)
    return alpha, np.where(edge[..., None], fg, rgb)


def hull(mask):
    """Filled convex hull of the biggest blob in mask (pillars and bases are convex)."""
    # Close the highlights, then open away thin slivers of foliage and gravel.
    mask = ndi.binary_opening(ndi.binary_fill_holes(ndi.binary_closing(mask, iterations=2)), iterations=3)
    lab, n = ndi.label(mask)
    mask = lab == 1 + int(np.argmax(ndi.sum(mask, lab, range(1, n + 1))))
    ys, xs = np.nonzero(mask)
    pts = np.c_[xs, ys]
    poly = Image.new('L', mask.shape[::-1], 0)
    ImageDraw.Draw(poly).polygon([tuple(p) for p in pts[ConvexHull(pts).vertices]], fill=255)
    return np.asarray(poly) > 0


def cut_foot(photo):
    """Right pillar stub and black base as RGBA, in FOOT_BOX coordinates."""
    x0, y0, x1, y1 = FOOT_BOX
    rgb = photo[y0:y1, x0:x1]
    r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
    row = np.arange(y0, y1)[:, None] + 0 * r
    col = np.arange(x0, x1)[None, :] + 0 * r

    def within(box):
        return (col >= box[0]) & (col < box[2]) & (row >= box[1]) & (row < box[3])

    red = (r > 150) & (g < 100) & (b < 100) & within(RED_BOX)  # not orange-lit foliage
    dark = (rgb.max(-1) < 90) & within(DARK_BOX)
    # The vertical closing bridges the seam where the pillar meets its base.
    mask = ndi.binary_closing(hull(red) | hull(dark), structure=np.ones((9, 1)))
    core = ndi.binary_erosion(mask, iterations=2)  # edge pixels hold background
    near = ndi.distance_transform_edt(~core, return_indices=True)[1]
    color = np.where(core[..., None], rgb, rgb[near[0], near[1]])
    alpha = ndi.gaussian_filter(mask.astype(float), .7)
    alpha *= np.clip((row - y0) / FOOT_FADE, 0, 1)
    return rgba(color, alpha)


def cut_path(photo):
    """The stone steps and path as RGBA over the whole photo (alpha 0 outside)."""
    k = 4  # supersample the polygon for a clean edge
    poly = Image.new('L', (photo.shape[1] * k, photo.shape[0] * k), 0)
    ImageDraw.Draw(poly).polygon([(x * k, y * k) for x, y in PATH], fill=255)
    alpha = np.asarray(poly.resize((photo.shape[1], photo.shape[0]), Image.LANCZOS)) / 255
    t = np.clip((np.arange(photo.shape[0])[:, None] - PATH_FADE[0]) / (PATH_FADE[1] - PATH_FADE[0]), 0, 1)
    return rgba(photo, alpha * t * t * (3 - 2 * t))  # smoothstep


def rgba(color, alpha):
    return Image.fromarray(np.dstack([np.clip(color, 0, 255), alpha * 255]).round().astype(np.uint8), 'RGBA')


def sky_glow(photo, size):
    """The photo's own sky and clouds behind the gate, faded at the top and sides.

    There is no fade at the bottom: the band ends on the cover there.
    """
    x0, y0, x1, y1 = TOP_BOX
    w, h = size
    # Below the photo's crop (the lengthened legs) the sky is mirrored: repeating
    # the last row instead would streak the clouds.
    patch = np.pad(photo[y0:y1, x0:x1], ((0, h - (y1 - y0)), (0, 0), (0, 0)), mode='reflect')
    xx, yy = np.meshgrid(np.arange(w), np.arange(h))
    ux = np.clip(np.minimum(xx, w - 1 - xx) / (w * .22), 0, 1)
    uy = np.clip(yy / (h * .4), 0, 1)
    smooth = lambda u: u * u * (3 - 2 * u)
    return rgba(patch, smooth(ux) * smooth(uy) * GLOW)


def lengthen_legs(img):
    """Longer pillar legs: the last rows are plain shaft, so stretch them."""
    w, h = img.size
    out = Image.new('RGBA', (w, h + LEG_EXTRA))
    out.paste(img.crop((0, 0, w, h - LEG_STRIP)), (0, 0))
    strip = img.crop((0, h - LEG_STRIP, w, h)).resize((w, LEG_STRIP + LEG_EXTRA), Image.BICUBIC)
    out.paste(strip, (0, h - LEG_STRIP))
    return out


def build_top(photo):
    x0, y0, x1, y1 = TOP_BOX
    alpha, color = cut_sky(photo[y0:y1, x0:x1])
    crown = lengthen_legs(rgba(color, alpha))
    canvas = sky_glow(photo, crown.size)
    canvas.alpha_composite(crown)
    return canvas, crown


def build_bottom(photo):
    return cut_path(photo).crop(PATH_BOX)


def post_parts(photo, crown):
    """Collar (the finial) and black base for the side posts."""
    cx0, cy0, _, _ = TOP_BOX
    cap = crown.crop((184 - cx0, 94 - cy0, 248 - cx0, 116 - cy0))
    foot = cut_foot(photo)
    below = foot.crop((0, FOOT_BOX[3] - FOOT_BOX[1] - 66, foot.width, foot.height))
    solid = below.split()[3].point(lambda v: 255 if v > 24 else 0)
    base = below.crop(solid.getbbox())
    return cap, base


def post_strip(width, height):
    """The post as the Dart gradient draws it, for the previews."""
    stops = [tuple(int(c[i:i + 2], 16) for i in (1, 3, 5)) for c in POST_COLORS]
    xs = np.linspace(0, len(stops) - 1, width)
    row = np.array([[np.interp(x, range(len(stops)), [s[k] for s in stops]) for k in range(3)] for x in xs])
    return Image.fromarray(np.repeat(row[None], height, 0).round().astype(np.uint8), 'RGB')


def preview(top, bottom, cap, base, width, height, scale=2):
    """Rough mock of the profile page: app bar, the frame, a stand-in cover and avatar."""
    shot = Image.new('RGBA', (width * scale, height * scale), BACKGROUND + (255,))
    draw = ImageDraw.Draw(shot)
    s = lambda v: round(v * scale)
    def art(img, w):
        return img.resize((s(w), s(w * img.height / img.width)), Image.LANCZOS)

    gate_w = min(width, 480) - 2 * (POST_WIDTH - TUCK)  # post to post, tips tucked under

    draw.line([(s(24), s(20)), (s(40), s(36))], fill=(248, 250, 252), width=s(2))
    draw.line([(s(40), s(20)), (s(24), s(36))], fill=(248, 250, 252), width=s(2))
    y = 56  # app bar
    t = art(top, gate_w)
    shot.alpha_composite(t, ((shot.width - t.width) // 2, s(y)))
    y += t.height / scale
    cover = round(min(max(height * .15, 108), 160))
    for i in range(s(cover)):  # stand-in cover: teal to plum
        u = i / s(cover)
        draw.line([(0, s(y) + i), (shot.width, s(y) + i)], fill=(round(40 + 70 * u), round(110 - 50 * u), round(150 - 30 * u)))
    av = 108
    ay = y + cover - av * .56
    draw.ellipse([s(38), s(ay), s(38 + av), s(ay + av)], fill=(120, 120, 135), outline=BACKGROUND, width=s(3))
    ty = ay + av + 18
    for lw, lh in [(160, 14), (240, 8), (200, 8)]:
        draw.rounded_rectangle([s(38), s(ty), s(38 + lw), s(ty + lh)], radius=s(4), fill=(70, 80, 100))
        ty += lh + 10
    bar = 62  # the shell's floating tab bar
    b = art(bottom, gate_w * bottom.width / top.width)  # the gate's scale
    shot.alpha_composite(b, ((shot.width - b.width) // 2, shot.height - s(bar) - b.height))
    draw.rounded_rectangle([s(16), s(height - 62), s(296), s(height - 12)], radius=s(25), fill=(10, 16, 36), outline=(57, 57, 57))
    draw.ellipse([s(308), s(height - 62), s(358), s(height - 12)], fill=(10, 16, 36), outline=(57, 57, 57))
    # Fixed posts down both edges, cap on top, base at the bottom.
    shaft = post_strip(s(POST_WIDTH), shot.height - s(56)).convert('RGBA')
    cap_w, base_w = s(POST_WIDTH * 1.45), s(POST_WIDTH * 1.95)
    cap_i = cap.resize((cap_w, round(cap.height * cap_w / cap.width)), Image.LANCZOS)
    base_i = base.resize((base_w, round(base.height * base_w / base.width)), Image.LANCZOS)
    for right in (False, True):
        x = shot.width - shaft.width if right else 0
        sh = shaft.transpose(Image.FLIP_LEFT_RIGHT) if right else shaft
        shot.alpha_composite(sh, (x, s(56)))
        shot.alpha_composite(cap_i, (max(0, min(shot.width - cap_w, x - (cap_w - shaft.width) // 2)), s(56)))
        shot.alpha_composite(base_i, (max(0, min(shot.width - base_w, x - (base_w - shaft.width) // 2)), shot.height - base_i.height))
    return shot.convert('RGB')


def main():
    src = Path(sys.argv[1]) if len(sys.argv) > 1 else ROOT / '14-179959.webp'
    photo = np.asarray(Image.open(src).convert('RGB'), dtype=np.float64)

    top, crown = build_top(photo)
    bottom = build_bottom(photo)
    cap, base = post_parts(photo, crown)

    OUT.mkdir(parents=True, exist_ok=True)
    PREVIEW.mkdir(parents=True, exist_ok=True)
    for name, img in (('top', top), ('bottom', bottom), ('post_cap', cap), ('post_base', base)):
        img.save(OUT / f'{name}.webp', 'WEBP', quality=90, alpha_quality=100, method=6)
        flat = Image.new('RGB', img.size, BACKGROUND)
        flat.paste(img, mask=img)
        flat.resize((img.width * 2, img.height * 2), Image.LANCZOS).save(PREVIEW / f'art-{name}.png')
        size = (OUT / f'{name}.webp').stat().st_size
        print(f'{name}.webp  {img.width}x{img.height}  aspect {img.width / img.height:.4f}  {size / 1024:.0f} KB')
    gate_390 = 390 - 2 * (POST_WIDTH - TUCK)
    print(f'TUCK {TUCK}  POST_WIDTH {POST_WIDTH}  BOTTOM_FACTOR {bottom.width * gate_390 / top.width / 390:.4f} (at 390dp)'
          f'  cap {cap.width}x{cap.height}  base {base.width}x{base.height}')
    px = lambda img, x, y: img.getpixel((x, y))[3]
    nuki = (AXIS - TOP_BOX[0], 135 - TOP_BOX[1])
    legs = [(208 - TOP_BOX[0], top.height - 8), (520 - TOP_BOX[0], top.height - 8)]  # in the lengthened legs
    print('probe top    (0,0)', px(top, 0, 0), ' nuki', nuki, px(top, *nuki), ' legs', legs, [px(top, *p) for p in legs])
    mid = (bottom.width // 2, bottom.height - 16)
    print('probe bottom (0,0)', px(bottom, 0, 0), ' path', mid, px(bottom, *mid))
    print('probe cap (0,0)', px(cap, 0, 0), ' centre', px(cap, cap.width // 2, cap.height // 2),
          ' base (0,0)', px(base, 0, 0), ' centre', px(base, base.width // 2, base.height // 2))
    for w, h in ((360, 740), (390, 844), (430, 932)):
        preview(top, bottom, cap, base, w, h).save(PREVIEW / f'page-{w}.png')


if __name__ == '__main__':
    main()
