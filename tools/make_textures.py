#!/usr/bin/env python3
"""Bakes the heavy natural detail offline so the phone only has to look it up. -> assets/tex/
  python3 tools/make_textures.py [water foam clouds skin ...]   (needs numpy, numba, pillow, scipy)
water:  RG = slope along the wave / along the flow, B = height. Random sea with a real wind spectrum.
foam:   R = lace (threshold it: coverage c shows where R > 1-c), G = whitewater lumps, BA = slope of G.
clouds: 360 deg x elevation (v = sqrt). R = cloud alpha, G = sunlight reaching it, B = sky light, A = high wisps.
hide:   RG = feather slope, BA = crocodile plate slope. skin: RG = pore slope, B = blotches, A = croc plate cracks."""
import sys
import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter, map_coordinates, zoom
from scipy.spatial import cKDTree
from numba import njit, prange
OUT = "assets/tex/"
rng = np.random.default_rng(12)

def save(name, *ch): Image.fromarray(np.stack([np.clip(c * 255 + .5, 0, 255).astype(np.uint8) for c in ch], -1)).save(OUT + name + ".png", optimize=True); print(name, len(ch), ch[0].shape)
def rank(x):
    """Flatten the histogram: value v means 'v of the picture is lower than this'."""
    o = np.empty(x.size); o[np.argsort(x, axis=None)] = np.linspace(0, 1, x.size); return o.reshape(x.shape)
def fft_noise(n, slope, lo=1, seed=0, stretch=1.0):
    r = np.random.default_rng(seed); kx = np.fft.fftfreq(n) * n; k = np.hypot(kx[None] * stretch, kx[:, None]); k[0, 0] = 1
    a = np.where(k < lo, 0, k ** -slope); x = np.fft.ifft2(a * np.exp(2j * np.pi * r.random((n, n)))).real; return x / x.std()
def worley(n, cells, seed, k=2, warp=None):
    r = np.random.default_rng(seed); g = (np.stack(np.meshgrid(np.arange(cells), np.arange(cells)), -1).reshape(-1, 2) + r.random((cells * cells, 2))) / cells
    yx = np.stack(np.meshgrid(np.arange(n), np.arange(n)), -1).reshape(-1, 2) / n
    if warp is not None: yx = (yx + warp.reshape(-1, 2)) % 1.0
    d, i = cKDTree(g % 1.0, boxsize=1.0).query(yx, k=k); return (d * cells).reshape(n, n, k), i.reshape(n, n, k), g
def slopes(h): return (np.roll(h, -1, 1) - np.roll(h, 1, 1)) / 2, (np.roll(h, -1, 0) - np.roll(h, 1, 0)) / 2

def water():
    n = 1024; k1 = np.fft.fftfreq(n) * n; kx, ky = np.meshgrid(k1, k1); k = np.hypot(kx, ky); k[0, 0] = 1
    th = np.cos(np.arctan2(ky, kx)); P = k ** -3.6 * np.exp(-(5.0 / k) ** 2) * (0.25 + th ** 2) * np.exp(-(k / 330) ** 2)
    amp = np.sqrt(P) * (rng.normal(size=(n, n)) + 1j * rng.normal(size=(n, n)))
    h = np.fft.ifft2(amp).real; sx = np.fft.ifft2(amp * 1j * kx).real; sy = np.fft.ifft2(amp * 1j * ky).real
    h /= h.std(); s = np.sqrt((sx ** 2 + sy ** 2).mean() / 2)
    save("water", .5 + sx / s * .15, .5 + sy / s * .15, .5 + h * .16)

def foam():
    n = 1024
    w = lambda a, s: np.stack([fft_noise(n, 1.9, 2, s), fft_noise(n, 1.9, 2, s + 1)], -1) * a
    web = lambda c, s, a, t: np.exp(-((lambda d: d[..., 1] - d[..., 0])(worley(n, c, s, 2, w(a, s))[0]) / t) ** 1.2)
    big, midw, small = web(9, 1, .022, .16), web(24, 2, .011, .20), web(60, 3, .005, .26)
    patch = rank(fft_noise(n, 1.7, 2, 9)); fine = rank(fft_noise(n, .9, 20, 10))
    lace = big * (.55 + .75 * patch) + midw * (.18 + .62 * patch) + small * (.05 + .42 * patch ** 1.5) + .16 * patch + .10 * fine
    lace = rank(gaussian_filter(lace, .7, mode="wrap"))
    lump = np.zeros((n, n))
    for c, a, s in ((7, 1.0, 20), (15, .55, 21), (34, .28, 22), (76, .13, 23), (150, .06, 24)):
        d = worley(n, c, s, 1, w(.014 * 7 / c, s))[0]; d = d[..., 0] if d.ndim == 3 else d
        lump += a * np.sqrt(np.clip(1 - (d / 1.05) ** 2, 0, 1))
    lump = gaussian_filter(lump, .8, mode="wrap"); gx, gy = slopes(lump); s = np.hypot(gx, gy).std() * 2.2
    save("foam", lace, rank(lump) * .5 + .5 * (lump - lump.min()) / np.ptp(lump), .5 + gx / s * .25, .5 + gy / s * .25)

@njit(parallel=True, fastmath=True, cache=True)
def march(W, H, N, vol, cov, sun, out):
    base, top = 1100.0, 2500.0; ns = vol.shape[0]; nc = cov.shape[0]
    def dens(x, y, z):
        f = (y - base) / (top - base)
        if f <= 0 or f >= 1: return 0.0
        u = (x / 21000.0) % 1 * nc; v = (z / 21000.0) % 1 * nc; i = int(u) % nc; j = int(v) % nc; fu = u - int(u); fv = v - int(v); i2 = (i + 1) % nc; j2 = (j + 1) % nc
        c = (cov[i, j] * (1 - fu) + cov[i2, j] * fu) * (1 - fv) + (cov[i, j2] * (1 - fu) + cov[i2, j2] * fu) * fv
        c = c - .70 * f ** 1.5 - .02
        if c <= 0: return 0.0
        d = 0.0; a = 1.0; sc = 1 / 1500.0
        for o in range(4):
            p = ((x * sc) % 1 * ns, (y * sc) % 1 * ns, (z * sc) % 1 * ns); a0 = int(p[0]) % ns; b0 = int(p[1]) % ns; c0 = int(p[2]) % ns; fa = p[0] - int(p[0]); fb = p[1] - int(p[1]); fc = p[2] - int(p[2]); a1 = (a0 + 1) % ns; b1 = (b0 + 1) % ns; c1 = (c0 + 1) % ns
            d += a * (((vol[a0, b0, c0] * (1 - fa) + vol[a1, b0, c0] * fa) * (1 - fb) + (vol[a0, b1, c0] * (1 - fa) + vol[a1, b1, c0] * fa) * fb) * (1 - fc) + ((vol[a0, b0, c1] * (1 - fa) + vol[a1, b0, c1] * fa) * (1 - fb) + (vol[a0, b1, c1] * (1 - fa) + vol[a1, b1, c1] * fa) * fb) * fc)
            a *= .46; sc *= 2.7
        d = min(max((d / 1.77 - .5) * 1.5 + .5, 0.0), 1.0)
        r = c * 1.25 - d * .98
        return min(max(r, 0.0) * min(f * 11, 1.0) * 4.0, 1.0)
    for py in prange(H):
        el = ((py + .5) / H) ** 2 * 1.45 + .012
        for px in range(W):
            az = (px + .5) / W * 2 * np.pi; ce = np.cos(el); dx = ce * np.sin(az); dy = np.sin(el); dz = ce * np.cos(az)
            R = 6.36e6; b = R * dy
            t0 = -b + np.sqrt(b * b + 2 * R * base + base * base); t1 = -b + np.sqrt(b * b + 2 * R * top + top * top)
            t1 = min(t1, t0 + 16000.0); st = (t1 - t0) / N; T = 1.0; L = 0.0; A = 0.0
            mu = dx * sun[0] + dy * sun[1] + dz * sun[2]
            ph = .55 * (1 - .75 ** 2) / (1 + .75 ** 2 - 1.5 * mu) ** 1.5 * .30 + .45 * .75
            jit = np.random.random()
            for i in range(N):
                t = t0 + (i + jit) * st; x = dx * t; z = dz * t; y = dy * t + (x * x + z * z) / (2 * R)
                d = dens(x, y, z)
                if d > .004:
                    od = 0.0; ls = 70.0; q = 0.0
                    for k in range(6):
                        q += ls; od += dens(x + sun[0] * q, y + sun[1] * q, z + sun[2] * q) * ls; ls *= 1.7
                    e = d * .011
                    lit = (np.exp(-od * .0085) + .55 * np.exp(-od * .0016)) * (1 - .75 * np.exp(-d * 9)) * ph
                    amb = .35 + .65 * (y - base) / (top - base)
                    a = 1 - np.exp(-e * st); L += T * a * lit; A += T * a * amb; T *= 1 - a
                    if T < .01: break
            out[py, px, 0] = 1 - T; o = max(1 - T, 1e-3); out[py, px, 1] = L / o; out[py, px, 2] = A / o
            # High wisps
            tc = -b + np.sqrt(b * b + 2 * R * 8500 + 8500.0 ** 2); out[py, px, 3] = dx * tc; out[py, px, 4] = dz * tc

def clouds():
    ns = 96; k = np.fft.fftfreq(ns) * ns; K = np.sqrt(k[:, None, None] ** 2 + k[None, :, None] ** 2 + k[None, None] ** 2); K[0, 0, 0] = 1
    v = np.fft.ifftn(np.where(K < 2, 0, K ** -2.3) * np.exp(2j * np.pi * rng.random((ns,) * 3))).real; v = rank(v)
    # billows: rounded cauliflower edges
    pts = rng.random((420, 3)); g = np.stack(np.meshgrid(*[np.arange(ns) / ns] * 3, indexing="ij"), -1).reshape(-1, 3); d = cKDTree(pts, boxsize=1.0).query(g)[0].reshape((ns,) * 3); d /= d.max()
    vol = (.45 * v + .55 * rank(d)).astype(np.float32)
    cov = rank(gaussian_filter(fft_noise(256, 1.9, 5, 31), 2.2, mode='wrap')); cov = (np.clip((cov - .80) / .20, 0, 1) ** .7).astype(np.float32)
    s = np.array([-.62, .36, .78]); s /= np.linalg.norm(s)
    W, H = 4096, 640; o = np.zeros((H, W, 5)); march(W, H, 220, vol, cov, s, o)
    A = gaussian_filter(o[..., 0], .8, mode=("nearest", "wrap"))
    wis = rank(fft_noise(1024, 1.5, 2, 40, 5.0)) ; wis2 = rank(fft_noise(1024, 1.3, 3, 41, 2.5))
    warp = fft_noise(1024, 2.2, 1, 42) * 30
    u = o[..., 3] / 52000 * 1024; w = o[..., 4] / 52000 * 1024
    ww = map_coordinates(warp, [u, w], order=1, mode="wrap"); sm = lambda t, s: map_coordinates(t, [(u + ww) * s, (w + ww * .6) * s], order=1, mode="wrap")
    c = np.clip(sm(wis, 1) * .65 + sm(wis2, 1.0) * .5 - .52, 0, 1) * 1.6
    fl = lambda x: x[::-1]   # top row = high in the sky
    blur = lambda x: gaussian_filter(x * np.maximum(A, 1e-3), 1.0, mode=("nearest", "wrap")) / np.maximum(gaussian_filter(np.maximum(A, 1e-3), 1.0, mode=("nearest", "wrap")), 1e-3)
    G = blur(o[..., 1]); print("lit max", np.percentile(G[A > .3], [5, 50, 95, 99.5]), "cover", (A > .5).mean()); np.save("/tmp/claude-0/s/192826811694/scratchpad/cl.npy", np.stack([A, G, o[..., 2], c]))
    save("clouds", fl(A), fl(np.clip(G / 1.0, 0, 1)), fl(blur(o[..., 2])), fl(c))

def spray():
    # Four bursts of real droplets hanging in their own mist.
    n = 256; S = 4; frames = []
    for k in range(4):
        r = np.random.default_rng(60 + k); im = np.zeros((n, n)); yy, xx = np.mgrid[0:n, 0:n]
        blobs = r.normal(size=(9, 2)) * .17; ang = r.uniform(0, 6.28)
        for i in range(2600):
            b = blobs[r.integers(9)] + r.normal(size=2) * r.choice([.05, .10, .19], p=[.45, .35, .2]); q = (b + .5) * n
            if min(q) < 4 or max(q) > n - 5: continue
            rad = r.pareto(2.6) * .55 + .6; rad = min(rad, 3.6); x0, y0 = q; a = int(rad * 2 + 2); ix, iy = int(x0), int(y0); sl = np.s_[max(iy - a, 0):iy + a + 1, max(ix - a, 0):ix + a + 1]
            im[sl] += np.exp(-((xx[sl] - x0) ** 2 + (yy[sl] - y0) ** 2) / rad ** 2) * r.uniform(.35, .9)
        mist = gaussian_filter(im, 13) * 2.1 + gaussian_filter(im, 5) * .8
        m = 1 - np.exp(-(im * .8 + mist * (.75 + .5 * rank(fft_noise(n, 1.7, 3, 70 + k)))))
        d = np.hypot(xx / n - .5, yy / n - .5); frames.append(m * np.clip((.5 - d) / .13, 0, 1) ** .8)
    A = np.block([[frames[0], frames[1]], [frames[2], frames[3]]]); one = np.ones_like(A)
    save("spray", one, one, one, np.clip(A, 0, 1))

def palm():
    from PIL import ImageDraw
    N = 1024; im = Image.new("RGBA", (N, N), (60, 80, 40, 0)); d = ImageDraw.Draw(im)
    for t in range(2):
        r = np.random.default_rng(80 + t); ox = 256 + t * 512; lean = [60, -85][t]; tp = np.array([ox + lean, 330 - 40 * t]); y = np.linspace(1010, tp[1], 70); x = ox - lean * .4 + (tp[0] - ox + lean * .4) * ((1010 - y) / (1010 - tp[1])) ** 1.7
        for i in range(69):
            w = 13 - 6 * i / 69 + (i % 3 == 0) * 1.5; c = 92 + int(r.integers(-14, 14)); d.line([x[i], y[i], x[i + 1], y[i + 1]], fill=(c, int(c * .84), int(c * .66), 255), width=int(w))
        for f in range(19):
            a = -np.pi / 2 + (f - 9) / 9 * 2.35 + r.uniform(-.1, .1); L = r.uniform(185, 235); p = tp.astype(float); v = np.array([np.cos(a), np.sin(a)]); g = r.uniform(.034, .052); sh = r.uniform(.6, 1.1)
            for k in range(26):
                p2 = p + v * L / 26; q = k / 26; ll = 62 * np.sin(np.pi * min(q * .92 + .1, 1)) ** .7
                for sgn in (1, -1):
                    nrm = np.array([-v[1], v[0]]) * sgn; e = p + (nrm * .62 + v * .55 + np.array([0, .42])) * ll * r.uniform(.8, 1.1); c = sh * (1.1 - .35 * (sgn * nrm[1] > 0)); d.line([*p, *e], fill=(int(62 * c), int(92 * c), int(38 * c), 255), width=3)
                d.line([*p, *p2], fill=(96, 112, 52, 255), width=3); p = p2; v = v + np.array([0, g]); v /= np.linalg.norm(v)
    a = np.array(im); al = a[..., 3] / 255.0; rgb = a[..., :3].astype(float); w = al[..., None]; bl = np.stack([gaussian_filter(rgb[..., i] * al, 6) for i in range(3)], -1) / np.maximum(gaussian_filter(al, 6), 1e-3)[..., None]; rgb = np.where(w > .5, rgb, np.clip(bl, 0, 110))
    im = Image.fromarray(np.dstack([rgb, a[..., 3]]).astype(np.uint8)).resize((512, 512), Image.LANCZOS); im.save(OUT + "palm.png", optimize=True)

def hide():
    n = 512; H = np.full((n, n), -9.0); yy, xx = np.mgrid[0:n, 0:n] / n
    R, C = 14, 11; r = np.random.default_rng(3)          # overlapping feathers, tips toward +v
    for row in range(R):
        for c in range(C):
            cx = (c + .5 * (row % 2) + r.uniform(-.1, .1)) / C; cy = (row + r.uniform(-.1, .1)) / R
            dx = (xx - cx + .5) % 1 - .5; dy = (yy - cy + .5) % 1 - .5; u = dx * C * .88; v = dy * R / 2.3
            m = (np.abs(v) < 1) & (np.abs(u) < 1); inside = u ** 2 + np.where(v > 0, v, v * .6) ** 2 < 1
            barb = .035 * np.sin((np.abs(u) * 9 - v * 12) * 3.3); shaft = .10 * np.exp(-(u / .06) ** 2)
            hh = .55 * v + .32 * np.sqrt(np.clip(1 - u ** 2, 0, 1)) + barb + shaft
            H = np.where(m & inside, np.maximum(H, hh), H)
    H = np.maximum(H, -.6); H = gaussian_filter(H, .7, mode="wrap"); fx, fy = slopes(H)
    d, i, g = worley(n, 15, 8, 2, np.stack([fft_noise(n, 2, 2, 5), fft_noise(n, 2, 2, 6)], -1) * .006); e = d[..., 1] - d[..., 0]
    P = np.sqrt(np.clip(e / .5, 0, 1)) + .05 * fft_noise(n, 1.2, 8, 7) * np.clip(e * 3, 0, 1); P = gaussian_filter(P, .9, mode="wrap"); px, py = slopes(P)
    q = lambda s, k: .5 + s * k
    save("hide", q(fx, 3.2), q(fy, 3.2), q(px, 3.6), q(py, 3.6))
    h = gaussian_filter(-np.exp(-(worley(n, 70, 13, 1)[0].reshape(n, n) / .33) ** 2) + .5 * fft_noise(n, 1.0, 24, 14) * .3, .6, mode="wrap"); sx, sy = slopes(h)
    save("skin", q(sx, 1.6), q(sy, 1.6), rank(fft_noise(n, 1.6, 3, 15)), np.clip(e / .30, 0, 1))

for f in sys.argv[1:] or ["water", "foam", "hide", "spray", "palm", "clouds"]: globals()[f]()
