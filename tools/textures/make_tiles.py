"""Turn generated texture images into small seamless tiles for the game.

usage: python make_tiles.py IN_DIR OUT_DIR [size]
For each IN_DIR/<name>.png: find the crop whose opposite edges match best (so bricks,
planks and checker tiles line up across the wrap), feather what is left of the seam,
and save OUT_DIR/<name>.png at size x size (default 256).
"""
import sys, os
import numpy as np
from PIL import Image


def best_span(g, axis, lo, hi, k=12):
    """Start and length along `axis` where the window straddling the start looks most like the one straddling the end."""
    a = g if axis == 1 else g.T
    n = a.shape[1]
    best = (1e9, k, lo)
    for length in range(lo, min(hi, n - 2 * k) + 1, 2):
        for start in range(k, n - length - k + 1, 4):
            d = np.abs(a[:, start - k:start + k] - a[:, start + length - k:start + length + k]).mean()
            if d < best[0]:
                best = (d, start, length)
    return best


def feather(img, frac=0.12):
    """Blend the borders with the half-rolled image so the wrap carries no hard line."""
    h, w = img.shape[:2]
    rolled = np.roll(np.roll(img, h // 2, 0), w // 2, 1)
    def ramp(n):
        t = np.minimum(np.arange(n), np.arange(n)[::-1]) / (n * frac)
        t = np.clip(t, 0, 1)
        return t * t * (3 - 2 * t)
    m = np.minimum(ramp(h)[:, None], ramp(w)[None, :])[..., None]
    return img * m + rolled * (1 - m)


def levels(img, lo=10, hi=200):
    """Stretch so the 2nd-98th percentile of brightness spans lo..hi: the game's lighting can only darken a texel."""
    g = img.mean(2)
    p2, p98 = np.percentile(g, 2), np.percentile(g, 98)
    return (img - p2) * (hi - lo) / max(p98 - p2, 1) + lo


def main(src, dst, size=256):
    os.makedirs(dst, exist_ok=True)
    for f in sorted(os.listdir(src)):
        if not f.endswith(".png"):
            continue
        rgb = np.asarray(Image.open(os.path.join(src, f)).convert("RGB"), dtype=np.float32)
        g = rgb.mean(2)[::2, ::2]  # half-res grey for the search
        H, W = g.shape
        dx, x0, w = best_span(g, 1, int(H * 0.75), H)   # roughly square crops
        dy, y0, h = best_span(g, 0, int(H * 0.75), H)
        crop = rgb[y0 * 2:(y0 + h) * 2, x0 * 2:(x0 + w) * 2]
        tile = levels(feather(crop))
        out = Image.fromarray(np.clip(tile, 0, 255).astype(np.uint8)).resize((size, size), Image.LANCZOS)
        out.save(os.path.join(dst, f))
        print(f"{f}: crop {w*2}x{h*2} at ({x0*2},{y0*2}), edge mismatch x {dx:.1f} y {dy:.1f} -> {size}px")


if __name__ == "__main__":
    # self-check: a periodic image must come back with matching opposite edges
    p = np.tile(np.random.default_rng(0).random((60, 80)) * 255, (1, 5))  # periodic noise, period 80
    d, s, n = best_span(p.astype(np.float32), 1, 100, 180)
    assert d < 1e-6 and n % 80 == 0, (d, s, n)
    main(sys.argv[1], sys.argv[2], int(sys.argv[3]) if len(sys.argv) > 3 else 256)
