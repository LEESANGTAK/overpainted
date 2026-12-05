"""Post-process an AI painting into the house style (docs/art-style.md section 9).

    python tools/paint-pass.py <in.png> <out.png> [--focus X,Y] [--red KEEP] [--dim D]

--focus  the painting's focal point, 0..1 of width and height (default 0.5,0.5): detail stays
         there and softens toward the edges.
--red    how much of the red accent to keep, 0..1 (default 1). Chapters 3-7 use less: the
         hidden person's red shows only under the overpaint then.
--dim    0..1 (default 0): darker values and closing edges, for the dangerous years (chapter 3 on,
         docs/story.md: the curtains close, the lamps go low, the rooms shrink).

Needs Pillow and numpy. Same input, same output (the paper grain is seeded).
"""
import argparse

import numpy as np
from PIL import Image, ImageFilter

# docs/art-style.md section 1
RAMP = [  # (luminance stop, colour)
    (0.00, "#2b2118"),  # ink
    (0.28, "#5c4b3b"),  # shade
    (0.55, "#9a8970"),  # mid
    (0.80, "#d6c8ab"),  # light
    (1.00, "#efe6d2"),  # paper
]
GREY_BLUE = "#6f7c86"
RED = "#9e3f2c"


def rgb(h):
    return np.array([int(h[i:i + 2], 16) for i in (1, 3, 5)], dtype=np.float32) / 255.0


def gradient_map(lum):
    stops = np.array([s for s, _ in RAMP], dtype=np.float32)
    cols = np.stack([rgb(c) for _, c in RAMP])
    out = np.empty(lum.shape + (3,), dtype=np.float32)
    for ch in range(3):
        out[..., ch] = np.interp(lum, stops, cols[:, ch])
    return out


def hsv(img):
    r, g, b = img[..., 0], img[..., 1], img[..., 2]
    mx = img.max(-1)
    mn = img.min(-1)
    d = mx - mn
    s = np.where(mx > 1e-5, d / np.maximum(mx, 1e-5), 0.0)
    h = np.zeros_like(mx)
    dd = np.maximum(d, 1e-5)
    h = np.where(mx == r, ((g - b) / dd) % 6.0, h)
    h = np.where(mx == g, (b - r) / dd + 2.0, h)
    h = np.where(mx == b, (r - g) / dd + 4.0, h)
    return (h / 6.0) % 1.0, s, mx


def smoothstep(a, b, x):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def paper(w, h, seed=20261205):
    rng = np.random.default_rng(seed)
    fine = rng.random((h, w), dtype=np.float32)
    # long fibres: noise stretched along x, a little along y
    fib = rng.random((max(1, h // 3), max(1, w // 24)), dtype=np.float32)
    fib = np.asarray(Image.fromarray((fib * 255).astype(np.uint8)).resize((w, h), Image.BICUBIC), dtype=np.float32) / 255.0
    blot = rng.random((max(1, h // 90), max(1, w // 90)), dtype=np.float32)
    blot = np.asarray(Image.fromarray((blot * 255).astype(np.uint8)).resize((w, h), Image.BICUBIC), dtype=np.float32) / 255.0
    return 1.0 + (fine - 0.5) * 0.05 + (fib - 0.5) * 0.04 + (blot - 0.5) * 0.06


def run(src, dst, focus=(0.5, 0.5), keep_red=1.0, dim=0.0):
    im = Image.open(src).convert("RGBA")
    alpha = im.getchannel("A")
    base = im.convert("RGB")
    w, h = base.size

    # 3. soften the uniform hatching away from the focal point
    soft = base.filter(ImageFilter.GaussianBlur(1.6)).filter(ImageFilter.MedianFilter(3))
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    dist = np.hypot((xx / w - focus[0]) * (w / h), yy / h - focus[1])
    fall = smoothstep(0.18, 0.75, dist)[..., None] * 0.85
    img = np.asarray(base, dtype=np.float32) / 255.0
    img = img * (1.0 - fall) + (np.asarray(soft, dtype=np.float32) / 255.0) * fall

    # 1. the value ramp
    lum = img @ np.array([0.2126, 0.7152, 0.0722], dtype=np.float32)
    lo, hi = np.percentile(lum, [1.0, 99.5])
    lum_n = np.clip((lum - lo) / max(hi - lo, 1e-3), 0.0, 1.0)
    lum_n = lum_n ** (1.0 + 0.8 * dim)  # dusk: the mid tones sink, the lights stay
    out = gradient_map(lum_n)

    # 2. colour: blues and greens to the grey-blue, reds to the one red, the rest absorbed
    hue, sat, _ = hsv(img)
    cool = smoothstep(0.12, 0.35, sat) * ((hue > 0.45) & (hue < 0.72)).astype(np.float32)
    gb = rgb(GREY_BLUE) * (0.55 + 0.75 * lum_n[..., None])
    out = out * (1.0 - cool[..., None] * 0.55) + gb * cool[..., None] * 0.55
    # the scarf's vermilion sits at hue 0.04-0.065, saturation 0.55-0.75 (measured 2026-12-05); wood and
    # skin are a little more orange and much less saturated
    red_hue = np.where(hue > 0.5, smoothstep(0.93, 0.97, hue), 1.0 - smoothstep(0.068, 0.085, hue))
    redness = smoothstep(0.42, 0.55, sat) * red_hue
    redness *= smoothstep(0.08, 0.25, lum_n)  # not in the ink
    red = rgb(RED) * (0.55 + 0.9 * lum_n[..., None])
    k = (redness * keep_red)[..., None]
    out = out * (1.0 - k) + red * k

    # the room closes in: the edges darken away from the focus
    out *= (1.0 - dim * (0.10 + 0.30 * smoothstep(0.30, 0.95, dist)))[..., None]

    # 4. one paper for every painting
    out *= paper(w, h)[..., None]
    out = np.clip(out, 0.0, 1.0)
    res = Image.fromarray((out * 255.0 + 0.5).astype(np.uint8), "RGB")
    res.putalpha(alpha)
    res.save(dst, optimize=True)


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("src")
    ap.add_argument("dst")
    ap.add_argument("--focus", default="0.5,0.5")
    ap.add_argument("--red", type=float, default=1.0)
    ap.add_argument("--dim", type=float, default=0.0)
    a = ap.parse_args()
    fx, fy = (float(v) for v in a.focus.split(","))
    run(a.src, a.dst, (fx, fy), a.red, a.dim)
