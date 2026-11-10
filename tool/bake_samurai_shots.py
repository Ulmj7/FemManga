"""Bakes the four generated 9:16 shots of "Samurai's Fight" into the app's assets.

    python tool/bake_samurai_shots.py [source_dir]      (default: Images)

Reads  samurai_1_stance / _2_gate / _3_slash / _4_after (any extension),
writes assets/images/profile_effects/samurai/{plate,stance,slash,after}.webp
and prints the anchors for lib/.../effect_animations/samurai_shots.dart.

What it does to each shot:
  * resizes to 1080x1935;
  * bakes transparency from brightness, so the dark sky, mist and steps let the
    profile show through while the sun, the gate's glow and the blade stay
    solid, and keeps the samurai's dark body solid (found by differencing
    against the empty-gate plate: all four shots share one locked camera);
  * fades the bottom 14% to transparent, so the stage melts into the profile;
  * mirrors the slash and after shots, so the cut runs from the right (where
    the scabbard is) to the left.

Needs: pillow (with WebP), numpy, scipy, opencv-python.
"""

import glob
import os
import sys

import cv2
import numpy as np
from PIL import Image
from scipy import ndimage as ndi

W, H = 1080, 1935
OUT = 'assets/images/profile_effects/samurai'

SKY_ALPHA = 0.26      # how opaque the darkest areas stay
DARK, BRIGHT = 0.07, 0.56   # brightness range mapped to SKY_ALPHA..1
BODY_ALPHA = 0.96


def load(src, name):
    path = glob.glob(os.path.join(src, f'samurai_{name}*'))[0]
    return cv2.resize(cv2.imread(path), (W, H), interpolation=cv2.INTER_AREA)


def luma(img):
    return (0.0722 * img[..., 0] + 0.7152 * img[..., 1] + 0.2126 * img[..., 2]) / 255.0


def body_mask(shot, plate):
    """The samurai's dark body: strongly different from the plate and darker than it."""
    diff = cv2.GaussianBlur(np.abs(shot.astype(np.float32) - plate.astype(np.float32)).max(axis=2), (0, 0), 1.3)
    body = (diff > 40) & (luma(shot) < luma(plate) + 0.03)
    body = ndi.binary_opening(body, structure=np.ones((5, 5)))
    lab, n = ndi.label(body, structure=np.ones((3, 3)))
    sizes = ndi.sum(body, lab, range(1, n + 1))
    body = np.isin(lab, [i + 1 for i, s in enumerate(sizes) if s >= 6000])
    body = ndi.binary_fill_holes(ndi.binary_closing(body, structure=np.ones((15, 15))))
    return cv2.GaussianBlur(body.astype(np.float32), (0, 0), 3.0)


def alpha_of(shot, body=None):
    t = np.clip((luma(shot) - DARK) / (BRIGHT - DARK), 0, 1)
    a = SKY_ALPHA + (1 - SKY_ALPHA) * t * t * (3 - 2 * t)
    if body is not None:
        a = np.maximum(a, body * BODY_ALPHA)
    fade = np.ones(H, np.float32)
    start = int(H * 0.86)
    t = np.linspace(0, 1, H - start)
    fade[start:] = 1 - t * t * (3 - 2 * t)
    # A touch of blur: the film grain in the alpha plane would not compress.
    return cv2.GaussianBlur(a, (0, 0), 2.0) * fade[:, None]


def save(shot, alpha, name, mirror):
    if mirror:
        shot, alpha = shot[:, ::-1], alpha[:, ::-1]
    rgba = np.dstack([cv2.cvtColor(np.ascontiguousarray(shot), cv2.COLOR_BGR2RGB), np.round(alpha * 255).astype(np.uint8)])
    path = os.path.join(OUT, name + '.webp')
    Image.fromarray(rgba, 'RGBA').save(path, 'WEBP', quality=86, method=6, alpha_quality=60)
    print(f'{name:7s} {os.path.getsize(path) / 1024:5.0f} KB')


def main():
    src = sys.argv[1] if len(sys.argv) > 1 else 'Images'
    os.makedirs(OUT, exist_ok=True)
    plate = load(src, '2_gate')
    save(plate, alpha_of(plate), 'plate', mirror=False)
    for key, name in (('1_stance', 'stance'), ('3_slash', 'slash'), ('4_after', 'after')):
        shot = load(src, key)
        save(shot, alpha_of(shot, body_mask(shot, plate)), name, mirror=name != 'stance')


if __name__ == '__main__':
    main()
