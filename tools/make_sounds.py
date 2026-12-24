#!/usr/bin/env python3
"""Synthesises every sound in the game from filtered noise. Needs numpy, scipy, ffmpeg."""
import numpy as np, subprocess, os
from scipy.signal import butter, sosfilt
SR = 32000
rng = np.random.default_rng(4)
OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "sfx")
def noise(s): return rng.standard_normal(int(s * SR))
def pink(s):
    n = int(s * SR); f = np.fft.rfftfreq(n, 1 / SR); f[0] = 1
    return np.fft.irfft(np.fft.rfft(rng.standard_normal(n)) / np.sqrt(f), n) * 12
def bp(x, lo, hi, o=2): return sosfilt(butter(o, [lo, hi], "band", fs=SR, output="sos"), x)
def lp(x, hi, o=2): return sosfilt(butter(o, hi, "low", fs=SR, output="sos"), x)
def hp(x, lo, o=2): return sosfilt(butter(o, lo, "high", fs=SR, output="sos"), x)
def t(s): return np.arange(int(s * SR)) / SR
def norm(x, p=0.8): return x / (np.abs(x).max() + 1e-9) * p
def loop(x, fade=1.0):
    n = int(fade * SR); a = np.sqrt(np.linspace(0, 1, n)); y = x[n:].copy()
    y[-n:] = y[-n:] * a[::-1] + x[:n] * a
    return y
def env(s, a, d, p=2.0):
    x = t(s); return np.minimum(1, x / a) * np.exp(-np.maximum(0, x - a) / d * p)
def save(name, x, q=4):
    x = np.clip(x, -1, 1); raw = (x * 32000).astype("<i2").tobytes()
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-f", "s16le", "-ar", str(SR), "-ac", "1", "-i", "-", "-c:a", "libvorbis", "-q:a", str(q), f"{OUT}/{name}.ogg"], input=raw, check=True)
def drops(s, n, lo=900, hi=3800):
    y = np.zeros(int(s * SR))
    for _ in range(n):
        d = 0.012 + rng.random() * 0.03; k = int(d * SR); i = rng.integers(0, len(y) - k); u = np.arange(k) / SR
        f = lo + rng.random() * (hi - lo)
        y[i:i + k] += np.sin(2 * np.pi * (f * u + f * 6 * u * u)) * np.exp(-u / d * 4) * rng.random()
    return y
os.makedirs(OUT, exist_ok=True)
# Ocean bed: slow surges of low rumble and surf hiss.
L = 17; x = t(L)
sw = 0.55 + 0.25 * np.sin(2 * np.pi * x / 8 + 1) + 0.2 * np.sin(2 * np.pi * x / 5.33)
save("ocean", norm(loop(lp(pink(L), 420) * 1.6 * sw + bp(noise(L), 700, 4200) * 0.10 * sw ** 2 + drops(L, 160) * 0.02), 0.6))
# Water rushing under the board.
L = 7; f = 1 + 0.25 * lp(noise(L), 9) * 20
save("rush", norm(loop(bp(noise(L), 900, 6500) * f + bp(noise(L), 250, 800) * 0.8 + drops(L, 500, 1500, 5000) * 0.25), 0.6))
# Inside the tube: hollow roar, resonant low mids.
L = 8; r = lp(pink(L), 260) * 1.4 + bp(noise(L), 170, 330, 3) * 1.5 + bp(noise(L), 520, 760, 3) * 0.5 + bp(noise(L), 2500, 6000) * 0.10
save("tube", norm(loop(np.tanh(r * 1.2)), 0.75))
L = 6; save("wind", norm(loop(bp(noise(L), 300, 1400) * (1 + 0.5 * np.sin(2 * np.pi * t(L) / 2.5))), 0.5))
# The wave breaking beside you.
L = 9; s = 0.7 + 0.3 * np.sin(2 * np.pi * t(L) / 4)
save("break", norm(loop((lp(pink(L), 180) * 2.0 + bp(noise(L), 350, 3000) * 0.55) * s), 0.75))
# One-shots.
for i in range(3):
    s = 0.55; save(f"paddle{i}", norm(bp(noise(s), 350 + i * 80, 2300) * env(s, 0.07, 0.22) + drops(s, 26) * 0.35 * env(s, 0.12, 0.3), 0.55))
s = 0.5; u = t(s); save("popup", norm(np.sin(2 * np.pi * (95 * u - 70 * u * u)) * env(s, 0.004, 0.09) + bp(noise(s), 500, 3500) * env(s, 0.03, 0.14) * 0.5, 0.7))
for i in range(3):
    s = 0.95; e = env(s, 0.16 + 0.03 * i, 0.38)
    save(f"carve{i}", norm(hp(noise(s), 1300 + 250 * i) * e * 0.55 + bp(noise(s), 380, 1500) * e * 0.8 + drops(s, 80, 1500, 5200) * 0.35 * env(s, 0.3, 0.35), 0.7))
s = 1.5; u = t(s); save("land", norm(np.sin(2 * np.pi * (75 * u - 22 * u * u)) * env(s, 0.004, 0.16) * 1.1 + bp(noise(s), 300, 4000) * env(s, 0.012, 0.32) + drops(s, 90) * 0.3 * env(s, 0.2, 0.5), 0.85))
s = 0.6; save("pop", norm(bp(noise(s), 600, 5200) * env(s, 0.02, 0.15) + np.sin(2 * np.pi * (150 * t(s) + 130 * t(s) ** 2)) * env(s, 0.01, 0.1) * 0.55, 0.6))
s = 3.4; u = t(s); mud = lp(noise(s), 420) * 3 * env(s, 0.05, 1.7)
save("wipeout", norm(np.tanh(bp(noise(s), 200, 3500) * env(s, 0.02, 0.5) * 1.6 + mud + drops(s, 200, 250, 900) * 0.6 * env(s, 0.5, 1.5) + np.sin(2 * np.pi * 48 * u) * env(s, 0.01, 0.5)), 0.85))
s = 2.4; save("spit", norm(hp(noise(s), 700) * env(s, 0.05, 0.6) + lp(pink(s), 300) * env(s, 0.03, 0.6), 0.75))
s = 1.0; save("dive", norm(lp(noise(s), 700) * 2 * env(s, 0.05, 0.4) + drops(s, 70, 300, 1100) * 0.6, 0.6))
s = 0.09; save("tick", norm(np.sin(2 * np.pi * 1250 * t(s)) * env(s, 0.002, 0.02), 0.35))
# The horn you hear when a set shows on the horizon: a soft two-note marimba.
s = 1.1; u = t(s); n = lambda f, d: np.where(u > d, np.sin(2 * np.pi * f * (u - d)) * np.exp(-(u - d) * 6) + 0.3 * np.sin(2 * np.pi * f * 4 * (u - d)) * np.exp(-(u - d) * 18), 0)
save("set", norm(n(523.25, 0) + n(783.99, 0.14), 0.4))
# Weather.
L = 9; save("rain", norm(loop(hp(noise(L), 2200) * 0.42 + bp(noise(L), 700, 2200) * 0.22 + drops(L, 2600, 1800, 6500) * 0.30), 0.55))
L = 12; x = t(L); g = 0.55 + 0.45 * np.sin(2 * np.pi * x / 4.0) * np.sin(2 * np.pi * x / 6.0 + 1)
save("gale", norm(loop(bp(noise(L), 180, 620, 3) * (0.6 + g) + bp(noise(L), 620, 980, 4) * g ** 2 * 1.3 + lp(pink(L), 140) * 0.8), 0.7))
s = 1.8; save("gust", norm(bp(noise(s), 260, 1900) * env(s, 0.45, 0.45) + bp(noise(s), 700, 1000, 4) * env(s, 0.55, 0.3) * 0.8, 0.7))
for i in range(2):
    s = 5.0; u = t(s); r = lp(pink(s), 110 + 40 * i) * 3.0 * env(s, 0.03, 1.5 + 0.4 * i)
    roll = sum(lp(noise(s), 160) * 2.2 * np.where(u > d, np.exp(-np.clip(u - d, 0, 9) * 2.6), 0) for d in (0.35 + 0.2 * i, 1.0, 1.75 + 0.3 * i))
    crack = bp(noise(s), 500, 5000) * env(s, 0.004, 0.10) * (1.1 if i else 0.4)
    save(f"thunder{i}", norm(np.tanh((r + roll + crack) * 1.3), 0.9))
