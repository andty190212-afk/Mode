"""composite: burst backdrop, outline glow, eye bloom, grade"""
import numpy as np, sys
from PIL import Image
from scipy.ndimage import gaussian_filter as G


def burst(W, H, cx=.50, cy=.50, seed=4, top=(92, 40, 14), mid=(176, 108, 40), bot=(228, 186, 98), power=1.0):
    r = np.random.default_rng(seed); y, x = np.mgrid[0:H, 0:W].astype(np.float32); s = max(W, H)
    dx = (x - cx * W) / s; dy = (y - cy * H) / s; th = np.arctan2(dy, dx); rad = np.hypot(dx, dy); v = (y / H)
    n = 4096; ti = (th + np.pi) / (2 * np.pi) * n
    def ring(sig):
        a = r.normal(size=n); k = np.fft.rfftfreq(n) * n; f = np.fft.rfft(a) * np.exp(-(k * sig / n * 2 * np.pi) ** 2 / 2); a = np.fft.irfft(f, n); a = a / a.std()
        i = ti.astype(int) % n; f1 = ti - np.floor(ti); return a[i] * (1 - f1) + a[(i + 1) % n] * f1
    t, m, b = [np.array(c, np.float32) / 255 for c in (top, mid, bot)]
    k = np.clip(v * 1.05 - .02, 0, 1)[..., None]
    base = np.where(k < .5, t + (m - t) * (k * 2), m + (b - m) * (k * 2 - 1))
    fade = np.clip(rad * 3.2, 0, 1)
    ray = .55 * ring(26) + .55 * ring(9) + .42 * ring(3.2)
    thin = np.clip(ring(1.7) - 1.25, 0, 2); dark = np.clip(ring(2.4) - 1.2, 0, 2)
    img = base * (1 + .17 * power * (ray * fade)[..., None]) + (thin * fade)[..., None] * np.array([.42, .30, .13]) * power * (.45 + .55 * k) - (dark * fade)[..., None] * np.array([.20, .16, .09]) * power
    img *= (1.10 - .42 * np.clip(rad * 1.25 - .28, 0, 1))[..., None]
    return np.clip(img, 0, 1)


def load(p):
    im = Image.open(p); a = np.asarray(im).astype(np.float32); a /= 65535. if a.max() > 255 else 255.
    return a[..., :3], a[..., 3:4]


def comp(png, out, bg, halo=.85, bloom=1.0, shadow=0.0, sat=1.08, contrast=1.06, gain=1.0):
    c, a = load(png); H, W = a.shape[:2]; s = max(W, H) / 1000
    img = bg.copy()
    if shadow: img *= 1 - shadow * G(a[..., 0], 26 * s)[..., None]
    if halo:       # bright rim around the silhouette, like in the picture
        h = np.clip(G(a[..., 0], 3.2 * s) * 1.6, 0, 1) * .85 + G(a[..., 0], 16 * s) * .55
        img = img + (1 - img) * (np.clip(h, 0, 1)[..., None] * np.array([1.0, .90, .60]) * halo * .72)
    c = c * gain; g = c.mean(-1, keepdims=True); c = np.clip(g + (c - g) * sat, 0, 1); c = np.clip((c - .42) * contrast + .42, 0, 1)
    img = img * (1 - a) + c * a
    import os
    ep = png.replace('.png', '_eye.png'); E = None
    if os.path.exists(ep):          # pure glowing yellow, hot in the middle
        fc, ea = load(ep); fc = fc[..., :1]; hot = np.clip(1 - fc * 1.5, 0, 1); lum = np.clip(c.max(-1, keepdims=True) * .55 + .50, .6, 1.05)
        ec = np.array([1.0, .90, .05]) * hot + np.array([.93, .66, .0]) * (1 - hot); ec = np.clip(ec * lum + hot ** 3 * np.array([.1, .16, .20]), 0, 1); img = img * (1 - ea) + ec * ea; E = ec * ea
    if bloom:
        e = E if E is not None else c * 0; b = sum(np.stack([G(e[..., i], q * s) for i in range(3)], -1) * w for q, w in ((4, .55), (13, .75), (36, .9)))
        img = 1 - (1 - np.clip(img, 0, 1)) * (1 - np.clip(b * bloom, 0, 1))
    yy, xx = np.mgrid[0:H, 0:W]; vg = 1 - .20 * np.clip(np.hypot((xx - W / 2) / W, (yy - H / 2) / H) * 1.6 - .45, 0, 1); img = img * vg[..., None]
    Image.fromarray((np.clip(img, 0, 1) * 255 + .5).astype(np.uint8)).save(out, quality=95); print('saved', out)


def studio(W, H, cx=.5, cy=.46, inner=(.46, .31, .19), outer=(.055, .048, .052), floor=.90):
    """dark warm backdrop with a glow behind the figure and a soft floor"""
    y, x = np.mgrid[0:H, 0:W].astype(np.float32); s = max(W, H)
    r = np.hypot((x - cx * W) / s, (y - cy * H) / s * .92); g = np.exp(-(r / .33) ** 2)[..., None]
    img = np.array(outer) * (1 - g) + np.array(inner) * g
    f = 1 / (1 + np.exp(-(y / H - floor) * 60)); img *= (1 - .35 * f * (1 - g[..., 0]))[..., None]
    n = np.random.default_rng(1).normal(0, .004, (H, W, 1)); return np.clip(img + n, 0, 1).astype(np.float32)


def ground_shadow(bg, cx, cy, rx, ry, k=.75):
    H, W = bg.shape[:2]; y, x = np.mgrid[0:H, 0:W]; d = ((x / W - cx) / rx) ** 2 + ((y / H - cy) / ry) ** 2
    return bg * (1 - k * np.exp(-d * 1.6))[..., None]
