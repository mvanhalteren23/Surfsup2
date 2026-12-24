#!/usr/bin/env python3
"""Sculpts the playable characters. Every body is a set of soft shapes (signed distance fields) laid over
the surfer skeleton's rest pose, turned into a mesh and weighted to the bones.
  godot --headless --script tools/dump_rig.gd -- build/rig.json
  python3 tools/make_characters.py build/rig.json build/chars
  godot --headless --script tools/pack_characters.gd -- build/chars
Rest pose: metres, y up, facing +z, arms straight out along x, ankles at y 0.087."""
import json, os, sys
import numpy as np
from skimage.measure import marching_cubes

RIG = json.load(open(sys.argv[1]))["bones"]
OUT = sys.argv[2]; os.makedirs(OUT, exist_ok=True)
IDX = {k.replace("mixamorig_", ""): v[0] for k, v in RIG.items()}
NB = len(RIG)
TAIL = [[0, 0.99, -0.06], [0, 0.97, -0.24], [0, 0.95, -0.42], [0, 0.93, -0.60], [0, 0.92, -0.78], [0, 0.915, -0.96]]
for i in range(5): IDX["Tail%d" % i] = NB + i
A = np.array

def rot(e):
    x, y, z = e
    X = A([[1,0,0],[0,np.cos(x),-np.sin(x)],[0,np.sin(x),np.cos(x)]]); Y = A([[np.cos(y),0,np.sin(y)],[0,1,0],[-np.sin(y),0,np.cos(y)]]); Z = A([[np.cos(z),-np.sin(z),0],[np.sin(z),np.cos(z),0],[0,0,1]])
    return Y @ X @ Z

class P:
    """One soft shape. g: which limb it moves with. k: how softly it melts into its neighbours."""
    def __init__(s, f, lo, hi, g, k, cut=False): s.f, s.lo, s.hi, s.g, s.k, s.cut = f, A(lo, float), A(hi, float), g, k, cut
def E(c, r, g="torso", k=.03, e=None, cut=False):
    c, r = A(c, float), A(r, float); R = rot(e) if e is not None else np.eye(3); m = r.max()
    def f(p):
        q = (p - c) @ R
        a = np.linalg.norm(q / r, axis=-1); b = np.linalg.norm(q / (r * r), axis=-1)
        return a * (a - 1) / np.maximum(b, 1e-9)
    return P(f, c - m, c + m, g, k, cut)
def C(a, b, ra, rb, g="torso", k=.03, cut=False):
    a, b = A(a, float), A(b, float); d = b - a; L = max(d @ d, 1e-9); m = max(ra, rb)
    def f(p):
        t = np.clip(((p - a) @ d) / L, 0, 1)
        return np.linalg.norm(p - a - t[..., None] * d, axis=-1) - (ra + (rb - ra) * t)
    return P(f, np.minimum(a, b) - m, np.maximum(a, b) + m, g, k, cut)
def mir(*prims_fn):
    """Build shapes for both sides: fn(side, 'L'/'R')."""
    out = []
    for fn in prims_fn:
        for s, n in ((1, "L"), (-1, "R")): r = fn(s, n); out += r if isinstance(r, list) else [r]
    return out
def field(ps, p):
    d = None
    for q in ps:
        v = q.f(p)
        if d is None: d = v; continue
        if q.cut: h = np.clip(.5 - .5 * (d + v) / q.k, 0, 1); d = d + (-v - d) * h + q.k * h * (1 - h)
        else: h = np.clip(.5 + .5 * (d - v) / q.k, 0, 1); d = d + (v - d) * h - q.k * h * (1 - h)
    return d

def ramp(v, ks):
    """v along a chain with joints at ks -> weights for len(ks)+1 bones. ks: (position, blend half-width)."""
    ws = []; left = np.ones_like(v)
    for pos, w in ks:
        t = np.clip((v - pos) / (2 * w) + .5, 0, 1); t = t * t * (3 - 2 * t)
        ws.append(left * (1 - t)); left = left * t
    return ws + [left]
def chain(g, v):
    """(bone, weight) pairs for a limb group."""
    y = v[:, 1]
    if g == "torso": return zip(("Hips", "Spine", "Spine1", "Spine2"), ramp(y, [(1.12, .05), (1.235, .045), (1.335, .05)]))
    if g == "neck": return zip(("Spine2", "Neck", "Head"), ramp(y, [(1.50, .04), (1.60, .035)]))
    if g == "head": return [("Head", np.ones(len(v)))]
    if g == "hips": return [("Hips", np.ones(len(v)))]
    if g == "tail": return zip(["Hips"] + ["Tail%d" % i for i in range(5)], ramp(-v[:, 2], [(.08, .05), (.24, .06), (.42, .06), (.60, .06), (.78, .05)]))
    sd = {"L": "Left", "R": "Right"}[g[-1]]
    if g[:3] == "arm": return zip([sd + n for n in ("Shoulder", "Arm", "ForeArm", "Hand")], ramp(np.abs(v[:, 0]), [(.15, .035), (.43, .045), (.713, .02)]))
    if g[:3] == "leg": return zip([sd + n for n in ("Foot", "Leg", "UpLeg")], ramp(y, [(.095, .025), (.532, .06)]))
    raise KeyError(g)
def weigh(ps, v, soft):
    gs = sorted({q.g for q in ps if not q.cut}); ds = A([np.min([q.f(v) for q in ps if q.g == g and not q.cut], axis=0) for g in gs])
    W = np.exp(-(ds - ds.min(0)) / soft); W /= W.sum(0)
    M = np.zeros((len(v), NB + 5))
    for g, w in zip(gs, W):
        for b, x in chain(g, v): M[:, IDX[b]] += w * x
    ix = np.argsort(-M, axis=1)[:, :4]; wt = np.take_along_axis(M, ix, 1); wt /= wt.sum(1, keepdims=True)
    return ix, wt

class Body:
    def __init__(s): s.v, s.n, s.c, s.f, s.b, s.w, s.o = [], [], [], [], [], [], 0
    def add(s, ps, color, res=.010, soft=.018, warp=None):
        lo = np.min([q.lo for q in ps if not q.cut], 0) - 3 * res; hi = np.max([q.hi for q in ps if not q.cut], 0) + 3 * res
        ax = [np.arange(lo[i], hi[i] + res, res) for i in range(3)]
        fn = (lambda p: field(ps, p) + warp(p)) if warp else (lambda p: field(ps, p))
        g = np.stack(np.meshgrid(*ax, indexing="ij"), -1)
        vol = np.concatenate([fn(x) for x in np.array_split(g, 12, 0)], 0).astype(np.float32)
        v, f, _, _ = marching_cubes(vol, 0.0, spacing=(res,) * 3); v = v + lo
        e = res * .35; n = np.stack([fn(v + e * d) - fn(v - e * d) for d in np.eye(3)], -1); n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)
        # Clockwise from outside, which is what Godot draws.
        fc = np.cross(v[f[:, 1]] - v[f[:, 0]], v[f[:, 2]] - v[f[:, 0]]); flip = np.einsum("ij,ij->i", fc, n[f[:, 0]]) > 0
        f = f.copy(); f[flip] = f[flip][:, ::-1]
        col = color(v, n) if callable(color) else np.tile(A(color, float), (len(v), 1))
        ix, wt = weigh(ps, v, soft)
        for a, b in ((s.v, v), (s.n, n), (s.c, col), (s.b, ix), (s.w, wt), (s.f, f + s.o)): a.append(b)
        s.o += len(v)
    def save(s, name, meta):
        v, n, c, b, w, f = [np.concatenate(x) for x in (s.v, s.n, s.c, s.b, s.w, s.f)]
        with open("%s/%s.bin" % (OUT, name), "wb") as fh:
            fh.write(A([len(v), len(f)], np.int32).tobytes())
            for a, t in ((v, np.float32), (n, np.float32), (np.clip(c, 0, 1), np.float32), (b, np.int32), (w, np.float32), (f, np.int32)): fh.write(a.astype(t).tobytes())
        print(name, len(v), "verts", len(f), "tris")

def hx(h): return A([int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)])
def mix(a, b, t): t = np.clip(t, 0, 1)[:, None]; return a * (1 - t) + b * t
def step(a, b, x): t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)
def front(ps, x, y, z0=.3):
    """Where the front surface is at (x, y)."""
    z = np.arange(z0, -.2, -.0005); d = field(ps, np.stack([np.full_like(z, x), np.full_like(z, y), z], -1)); return z[np.argmax(d < 0)]

ARMY, ARMZ = 1.441, -.055
def eyes(b, x, y, z, r, iris, look=(0, 0), white="fbfaf5", g="head"):
    for s in (1, -1):
        c = A([s * x, y, z]); b.add([E(c, [r] * 3, g)], hx(white), r / 5)
        i = c + A([s * -look[0], look[1], r * .62]); b.add([E(i, [r * .56, r * .60, r * .46], g)], hx(iris), r / 6)
        b.add([E(i + A([0, 0, r * .22]), [r * .32, r * .34, r * .32], g)], hx("0d0c10"), r / 8)
        b.add([E(i + A([r * .22, r * .24, r * .46]), [r * .13] * 3, g)], hx("ffffff"), r / 14)

# ------------------------------------------------------------------ Kai: sun-bleached, shirtless, abs
def kai():
    b = Body(); skin, tan = hx("e3a878"), hx("b9744a")
    leg = lambda s, n: [C([s*.082, .95, 0], [s*.082, .54, .004], .076, .050, "leg"+n, .03), E([s*.090, .77, .024], [.045, .13, .045], "leg"+n, .03), E([s*.082, .535, .016], [.046, .05, .044], "leg"+n, .02),
        C([s*.082, .52, 0], [s*.082, .10, -.027], .048, .031, "leg"+n, .03), E([s*.086, .39, -.034], [.043, .095, .040], "leg"+n, .03),
        E([s*.084, .050, -.050], [.031, .040, .036], "leg"+n, .03), E([s*.086, .036, .045], [.041, .030, .085], "leg"+n, .03), E([s*.088, .022, .115], [.043, .019, .038], "leg"+n, .02)]
    arm = lambda s, n: [E([s*.176, 1.437, -.050], [.062, .064, .060], "arm"+n, .03), C([s*.19, ARMY, ARMZ], [s*.42, ARMY, ARMZ], .047, .037, "arm"+n, .03), E([s*.295, ARMY-.002, -.030], [.075, .034, .034], "arm"+n, .02), E([s*.29, ARMY, -.082], [.080, .034, .028], "arm"+n, .02),
        C([s*.43, ARMY, ARMZ], [s*.70, ARMY, ARMZ], .038, .025, "arm"+n, .03), E([s*.50, ARMY, ARMZ], [.080, .041, .041], "arm"+n, .025),
        E([s*.755, ARMY, ARMZ], [.048, .017, .036], "arm"+n, .02)] + [C([s*.785, ARMY, ARMZ+.030-.020*i], [s*(.862-.012*abs(i-1.3)), ARMY-.008, ARMZ+.036-.023*i], .0105, .0085, "arm"+n, .008) for i in range(4)] + [C([s*.735, ARMY, ARMZ+.028], [s*.785, ARMY-.008, ARMZ+.064], .0125, .010, "arm"+n, .012)]
    t = [E([0, 1.00, -.002], [.142, .115, .098]), E([0, 1.13, .000], [.122, .13, .083], k=.05), E([0, 1.315, -.012], [.158, .155, .104], k=.05), C([-.135, 1.425, -.045], [.135, 1.425, -.045], .058, .058, k=.05)]
    t += mir(lambda s, n: E([s*.105, 1.335, -.055], [.070, .110, .062], k=.04), lambda s, n: C([s*.115, 1.455, -.050], [s*.025, 1.525, -.040], .034, .034, k=.04))
    t += [C([0, 1.44, -.037], [0, 1.62, -.012], .052, .050, "neck", .035)]
    base = list(t)
    for s in (1, -1):
        t.append(E([s*.070, 1.372, front(base, s*.07, 1.372) - .010], [.071, .052, .034], k=.012, e=[0, s*.25, s*.12]))
    for y, w, hgt in ((1.262, .030, .025), (1.206, .031, .025), (1.150, .030, .026), (1.088, .027, .034)):
        for s in (1, -1): t.append(E([s*.0335, y, front(base, s*.034, y) - .0098], [w, hgt, .0175], k=.0085))
    for i in range(3):
        for s in (1, -1): t.append(E([s*.098, 1.255 - .046*i, front(base, s*.098, 1.255 - .046*i) - .009], [.026, .015, .018], k=.007, e=[0, s*.5, s*.55]))
    body = t + mir(arm, leg)
    lines = lambda v: np.maximum(np.exp(-(v[:, 0] / .0075) ** 2) * step(1.05, 1.08, v[:, 1]) * step(1.35, 1.29, v[:, 1]), .9 * np.max([np.exp(-((v[:, 1] - y) / .0065) ** 2) for y in (1.234, 1.178, 1.122)], 0) * step(.068, .056, np.abs(v[:, 0])))
    def col(v, n):
        c = np.tile(skin, (len(v), 1)); fr = step(.2, .6, n[:, 2]) * (np.abs(v[:, 0]) < .16)
        c = mix(c, tan, .55 * lines(v) * fr); pec = np.exp(-((v[:, 1] - (1.322 + .12 * np.abs(np.abs(v[:, 0]) - .06))) / .010) ** 2) * (np.abs(v[:, 0]) < .125) * fr
        c = mix(c, tan, .5 * pec); nip = np.exp(-(((np.abs(v[:, 0]) - .082) / .010) ** 2 + ((v[:, 1] - 1.352) / .009) ** 2)); c = mix(c, hx("a85f45"), .8 * nip * fr)
        return c
    b.add(body, col, .0085)
    S = [E([0, .985, -.002], [.155, .115, .110], "hips"), *mir(lambda s, n: C([s*.084, .93, 0], [s*.094, .665, .004], .090, .084, "leg"+n, .035)), E([0, .66, 0], [.016, .215, .30], "hips", .012, cut=True), E([0, 1.17, 0], [.30, .115, .30], "hips", .006, cut=True)]
    S += mir(lambda s, n: E([s*.095, .545, 0], [.16, .095, .20], "hips", .006, cut=True))
    def sc(v, n):
        c = np.tile(hx("16576e"), (len(v), 1)); w = .02 * np.sin(v[:, 0] * 26 + 1.5 * v[:, 2] * 10)
        y = v[:, 1] + w; c[(y > .775) & (y < .835)] = hx("ff8a3d"); c[(y > .735) & (y < .757)] = hx("fdf3dc"); c[v[:, 1] > 1.035] = hx("fdf3dc"); return c
    b.add(S, sc, .008)
    # Head
    h = [E([0, 1.712, .002], [.083, .100, .098], "head"), E([0, 1.655, .034], [.062, .056, .066], "head", .04), E([0, 1.618, .066], [.030, .020, .024], "head", .025), C([0, 1.712, .096], [0, 1.682, .117], .009, .0145, "head", .014), C([0, 1.55, -.028], [0, 1.64, -.005], .049, .050, "neck", .03)]
    h += mir(lambda s, n: E([s*.050, 1.678, .066], [.026, .020, .024], "head", .02), lambda s, n: E([s*.085, 1.688, .002], [.011, .025, .017], "head", .008), lambda s, n: E([s*.034, 1.738, .086], [.026, .009, .014], "head", .012))
    b.add(h, lambda v, n: mix(np.tile(skin, (len(v), 1)), hx("d98058"), .55 * np.exp(-(((np.abs(v[:, 0]) - .052) / .022) ** 2 + ((v[:, 1] - 1.68) / .016) ** 2)) * step(0, .5, n[:, 2])), .0065)
    # A lopsided closed grin
    m = [A([x, 1.6485 + 7.5 * x * x + .06 * x, 0]) for x in np.linspace(-.034, .034, 9)]
    for q in m: q[2] = front(h, q[0], q[1]) + .0005
    b.add([C(m[i], m[i+1], .0042, .0042, "head", .002) for i in range(8)], hx("8f4338"), .0026)
    eyes(b, .034, 1.712, .078, .0165, "2f8fb0")
    blond, gold = hx("f7d980"), hx("c9963f")
    b.add(mir(lambda s, n: C([s*.018, 1.739, .101], [s*.052, 1.744, .086], .0055, .004, "head", .005)), gold, .003)
    H = [E([0, 1.752, -.014], [.096, .080, .105], "head", .02), E([0, 1.700, -.055], [.090, .085, .062], "head", .03)]
    rng = np.random.default_rng(4)
    for i in range(19):                       # shaggy locks round the sides and back, down to the collar
        a = -2.05 + 4.1 * i / 18; x, z = np.sin(a) * .092, -np.cos(a) * .096 - .008; L = .105 + .045 * np.cos(a * .6) + rng.uniform(-.016, .016)
        H.append(C([x, 1.745, z], [x * 1.13 + rng.uniform(-.006, .006), 1.745 - L, z * 1.13 + .006], .027, .006, "head", .022))
    for x0, x1, z1, y1 in ((-.02, .078, .092, 1.768), (-.025, .046, .112, 1.776), (-.03, -.010, .114, 1.785), (-.035, -.052, .103, 1.778), (-.04, -.086, .068, 1.750)): # swept fringe
        H.append(C([x0, 1.825, .030], [x1, y1, z1], .026, .010, "head", .010))
    H.append(E([0, 1.665, .115], [.076, .098, .075], "head", .012, cut=True))
    strand = lambda p: .0013 * np.sin(np.arctan2(p[..., 0], -p[..., 2] + .02) * 38 + p[..., 1] * 25)
    b.add(H, lambda v, n: mix(np.tile(gold, (len(v), 1)), blond, .35 + .65 * step(1.62, 1.80, v[:, 1]) - .28 * (np.sin(np.arctan2(v[:, 0], -v[:, 2] + .02) * 38 + v[:, 1] * 25) > .3)), .0060, warp=strand)
    b.add([E([0, 1.442, front(body, 0, 1.442) + .004], [.011, .014, .007])], hx("fff8e6"), .003) # shell necklace
    b.add([C([s*.012*i, 1.442 + .0016*i*i*.9, front(body, s*.012*i, 1.442 + .0016*i*i*.9) + .001], [s*.012*(i+1), 1.442 + .0016*(i+1)**2*.9, front(body, s*.012*(i+1), 1.442 + .0016*(i+1)**2*.9) + .001], .0032, .0032, "torso", .002) for i in range(5) for s in (1, -1)], hx("5a3a26"), .0028)
    b.save("kai", {})

# ------------------------------------------------------------------ Dot: a speckled hen in swim goggles
def dot():
    b = Body(); coal, chalk, comb, beak, leg_c = hx("3a3f4c"), hx("f1ede2"), hx("e8455a"), hx("ffb62e"), hx("f29a2c")
    T = [E([0, 1.12, .010], [.190, .205, .185]), E([0, 1.25, .035], [.165, .165, .165], k=.06), C([0, 1.36, 0], [0, 1.62, .002], .115, .080, "neck", .07), E([0, 1.03, -.10], [.13, .12, .13], "torso", .06)]
    thigh = lambda s, n: [E([s*.090, .88, .0], [.082, .135, .088], "leg"+n, .05), C([s*.084, .80, 0], [s*.082, .60, .003], .062, .034, "leg"+n, .04)]
    wing = lambda s, n: [C([s*.15, ARMY-.02, ARMZ], [s*.44, ARMY, ARMZ], .060, .044, "arm"+n, .05), C([s*.44, ARMY, ARMZ], [s*.74, ARMY, ARMZ], .044, .026, "arm"+n, .03)] + \
        [E([s*(.30+.075*i), ARMY-.004*i, ARMZ-.060-.006*i], [.052, .013, .098+.006*i], "arm"+n, .016, e=[0, -s*(.15+.10*i), 0]) for i in range(5)] + \
        [C([s*.72, ARMY, ARMZ-.022*i], [s*(.870-.030*i), ARMY, ARMZ-.010-.045*i], .020, .011, "arm"+n, .010) for i in range(3)]
    speck = lambda v: (np.sin(v[:, 1] * 125 + 2.2 * np.sin(v[:, 0] * 31) + 1.4 * np.sin(v[:, 2] * 37)) + .55 * np.sin(v[:, 0] * 71 + v[:, 2] * 53))
    def feathers(v, n):
        c = mix(np.tile(coal, (len(v), 1)), chalk, .85 * step(.55, .95, speck(v)))
        return mix(c, chalk, step(.86, .80, v[:, 1]) * .0)
    b.add(T + mir(thigh, wing), feathers, .0095, .022, warp=lambda p: .0018 * np.sin(p[..., 1] * 125 + 2.2 * np.sin(p[..., 0] * 31) + 1.4 * np.sin(p[..., 2] * 37)))
    # Rash vest
    V = [E([0, 1.12, .010], [.199, .214, .194]), E([0, 1.25, .035], [.174, .174, .174], k=.06), C([0, 1.36, 0], [0, 1.45, 0], .124, .108, "torso", .07), *mir(lambda s, n: C([s*.14, ARMY-.02, ARMZ], [s*.27, ARMY-.01, ARMZ], .072, .064, "arm"+n, .05)),
         E([0, 1.62, .02], [.30, .145, .30], "torso", .008, cut=True), E([0, .90, 0], [.40, .150, .40], "torso", .008, cut=True), *mir(lambda s, n: E([s*.385, ARMY, ARMZ], [.120, .2, .2], "torso", .006, cut=True))]
    def vest(v, n):
        c = np.tile(hx("ff6f61"), (len(v), 1)); y = v[:, 1]; ax = np.abs(v[:, 0])
        c[(y > 1.17) & (y < 1.235) & (ax < .21)] = hx("ffe9b8"); c[(y > 1.187) & (y < 1.218) & (ax < .21)] = hx("5b3f8c"); c[ax > .245] = hx("5b3f8c"); c[y < 1.066] = hx("5b3f8c"); return c
    b.add(V, vest, .009, .022)
    # Fan of tail feathers
    for i, a in enumerate((-.62, -.31, 0, .31, .62)):
        L = .21 - .05 * abs(a); d = A([np.sin(a) * .75, .78, -.62]); d /= np.linalg.norm(d); o = A([np.sin(a) * .05, 1.07, -.19])
        b.add([C(o, o + d * L, .030, .040, "hips"), C(o + d * L, o + d * (L + .035), .040, .018, "hips", .02)], coal * .8 if i % 2 else chalk, .009)
    # Head
    hd = [E([0, 1.700, .015], [.098, .100, .102], "head"), C([0, 1.55, 0], [0, 1.66, .008], .084, .088, "neck", .05)] + mir(lambda s, n: E([s*.052, 1.672, .062], [.048, .042, .045], "head", .03))
    b.add(hd, feathers, .0075)
    b.add([E([0, 1.690, .128], [.038, .019, .062], "head", .012, e=[.22, 0, 0]), E([0, 1.683, .175], [.016, .012, .022], "head", .015, e=[.7, 0, 0])], beak, .0045)
    b.add([E([0, 1.662, .118], [.029, .011, .044], "head", e=[-.12, 0, 0])], hx("dd8a1c"), .0045)
    b.add(mir(lambda s, n: E([s*.017, 1.628, .108], [.016, .034, .015], "head", .012, e=[0, 0, s*.15])), comb, .005)
    b.add([E([0, 1.800 + .017*np.sin(i*1.05+.5), .062 - .040*i], [.015, .042 - .004*abs(i-1.5), .026], "head", .014) for i in range(4)], comb, .0055)
    eyes(b, .054, 1.716, .089, .029, "d9822b", (.004, 0))
    b.add(mir(lambda s, n: C([s*.030, 1.748, .112], [s*.082, 1.752, .090], .008, .006, "head", .006)), coal * .65, .0045)
    # Goggles pushed up on her forehead
    b.add(mir(lambda s, n: E([s*.040, 1.785, .068], [.036, .025, .020], "head", e=[-.75, 0, 0])), hx("1fb7a6"), .0045)
    b.add(mir(lambda s, n: E([s*.040, 1.790, .078], [.028, .018, .016], "head", e=[-.75, 0, 0])), hx("bdf3ff"), .004)
    ring = [A([np.sin(a) * .101, 1.775 - .030 * (1 - np.cos(a)) * .5, .012 + np.cos(a) * .088]) for a in np.linspace(.55, 2*np.pi - .55, 17)]
    b.add([C(ring[i], ring[i+1], .0095, .0095, "head", .004) for i in range(16)], hx("5b3f8c"), .0055)
    # Scaly legs, three toes and a spur
    sh = lambda s, n: [C([s*.082, .62, .003], [s*.082, .085, -.027], .024, .020, "leg"+n, .02), E([s*.082, .53, .006], [.030, .032, .030], "leg"+n, .02), E([s*.082, .045, -.018], [.034, .036, .036], "leg"+n, .025)] + \
        [C([s*.082, .024, -.010], [s*.082 + .056*x, .018, .128 - .018*abs(x)], .020, .013, "leg"+n, .014) for x in (-1, 0, 1)] + [C([s*.082, .030, -.03], [s*.082, .018, -.100], .020, .012, "leg"+n, .014)]
    for s, n in ((1, 'L'), (-1, 'R')): b.add(sh(s, n), lambda v, n: mix(np.tile(leg_c, (len(v), 1)), hx("c96f16"), .6 * step(.5, .9, np.sin(v[:, 1] * 230)) * (v[:, 1] > .07)), .0062)
    for s, n in ((1, "L"), (-1, "R")): b.add([E([s*.082 + .060*x, .017, .146 - .018*abs(x)], [.010, .009, .018], "leg"+n) for x in (-1, 0, 1)], hx("5a4636"), .004)
    b.save("dot", {})

# ------------------------------------------------------------------ Chomp: a big friendly crocodile
def chomp():
    b = Body(); green, dark, belly = hx("5f9e4a"), hx("33683a"), hx("ecdf9f")
    T = [E([0, 1.00, .000], [.165, .130, .125]), E([0, 1.13, .022], [.165, .155, .138], k=.06), E([0, 1.315, -.005], [.170, .155, .120], k=.06), C([-.13, 1.425, -.045], [.13, 1.425, -.045], .066, .066, k=.05), C([0, 1.42, -.03], [0, 1.64, .0], .092, .078, "neck", .06)]
    legs = lambda s, n: [C([s*.090, .95, 0], [s*.084, .54, .004], .090, .056, "leg"+n, .04), C([s*.082, .53, 0], [s*.082, .10, -.022], .056, .042, "leg"+n, .03), E([s*.086, .39, -.028], [.050, .095, .046], "leg"+n, .03), E([s*.086, .042, .030], [.056, .038, .098], "leg"+n, .03)] + [C([s*.086 + .036*x, .028, .10], [s*.086 + .046*x, .022, .145], .022, .017, "leg"+n, .012) for x in (-1, 0, 1)]
    arms = lambda s, n: [E([s*.178, 1.435, -.050], [.070, .072, .068], "arm"+n, .035), C([s*.19, ARMY, ARMZ], [s*.42, ARMY, ARMZ], .054, .043, "arm"+n, .03), C([s*.43, ARMY, ARMZ], [s*.70, ARMY, ARMZ], .046, .033, "arm"+n, .03), E([s*.50, ARMY, ARMZ], [.085, .048, .048], "arm"+n, .025), E([s*.752, ARMY, ARMZ], [.050, .024, .042], "arm"+n, .02)] + [C([s*.78, ARMY, ARMZ+.028-.028*i], [s*.838, ARMY-.006, ARMZ+.034-.034*i], .0165, .013, "arm"+n, .010) for i in range(3)] + [C([s*.74, ARMY, ARMZ+.03], [s*.785, ARMY-.006, ARMZ+.066], .016, .012, "arm"+n, .012)]
    rad = [.105, .092, .074, .054, .034, .012]
    tail = [C(TAIL[i], TAIL[i+1], rad[i], rad[i+1], "tail", .03) for i in range(5)]
    scale = lambda p: -.0022 * np.maximum(0, np.sin(p[..., 1] * 150) * np.sin(p[..., 0] * 130 + 3 * np.floor(p[..., 1] * 23.9)))
    def hide(v, n):
        blot = .5 + .5 * np.sin(v[:, 0] * 33 + 2 * np.sin(v[:, 1] * 21)) * np.sin(v[:, 1] * 27 + v[:, 2] * 24)
        c = mix(np.tile(green, (len(v), 1)), dark, .55 * step(.60, .85, blot) + .45 * step(.2, -.6, n[:, 2]) * (np.abs(v[:, 0]) < .2))
        z = v[:, 2]; ax = np.abs(v[:, 0]); y = v[:, 1]
        fr = step(.25, .55, n[:, 2]) * step(.125, .095, ax) * step(.93, .96, y) * step(1.63, 1.57, y); under = step(-.35, -.7, n[:, 1]) * (z < -.12) * (ax < .14) * (y < 1.12)
        m = np.maximum(fr, under); band = .13 * (np.sin(np.where(z < -.12, z, y) * 150) > .55)
        return mix(c, belly * (1 - band[:, None]), m)
    b.add(T + mir(legs, arms) + tail, hide, .0095, warp=scale)
    # Ridge of scutes from the neck to the tip of the tail
    for i in range(7):
        y = 1.52 - .078 * i; q = np.arange(-.3, .1, .001); d = field(T, np.stack([q * 0, q * 0 + y, q], -1)); z = q[np.argmax(d < 0)]
        g = "neck" if y > 1.5 else "torso"
        b.add([C([0, y, z + .012], [0, y + .012, z - .032], .026, .007, g)], dark, .006)
    for i in range(11):
        t = i / 11 * 4.9; j = int(t); f = t - j; p = A(TAIL[j]) * (1 - f) + A(TAIL[j+1]) * f; r = rad[j] * (1 - f) + rad[j+1] * f
        b.add([C(p + [0, r * .8, 0], p + [0, r + .040 - .0018*i, -.020], .022 - .0010*i, .006, "tail")], dark, .006)
    S = [E([0, .985, .000], [.180, .125, .140], "hips"), E([0, 1.03, .02], [.172, .10, .140], "hips", .05), *mir(lambda s, n: C([s*.090, .93, 0], [s*.098, .700, .004], .104, .094, "leg"+n, .035)), E([0, .68, 0], [.016, .195, .30], "hips", .012, cut=True), E([0, 1.205, 0], [.32, .150, .32], "hips", .006, cut=True), *mir(lambda s, n: E([s*.10, .570, 0], [.17, .10, .21], "hips", .006, cut=True)), C([0, 1.02, -.10], [0, .97, -.30], .100, .098, "hips", .008, cut=True)]
    def sc(v, n):
        c = np.tile(hx("f7a823"), (len(v), 1)); u = np.stack([np.arctan2(v[:, 0] - .09 * np.sign(v[:, 0]) * (v[:, 1] < .92), v[:, 2]) * 2.3, v[:, 1] * 21], -1); cell = np.floor(u); q = u - cell - .5; q[:, 0] += .22 * np.sin(cell[:, 1] * 3)
        c[(q ** 2).sum(1) < .070] = hx("fff6df"); c[v[:, 1] > 1.035] = hx("d1432f"); c[v[:, 1] < .695] = hx("d1432f"); return c
    b.add(S, sc, .0075)
    # Head: long square snout, eye bumps on top, a grin full of teeth
    up = [E([0, 1.700, -.005], [.100, .076, .105], "head"), C([0, 1.690, .08], [0, 1.668, .300], .066, .048, "head", .05), E([0, 1.676, .315], [.060, .036, .040], "head", .03), C([0, 1.60, .0], [0, 1.67, .0], .080, .085, "neck", .04)] + mir(lambda s, n: E([s*.028, 1.708, .322], [.017, .016, .018], "head", .012), lambda s, n: E([s*.052, 1.762, .040], [.036, .036, .038], "head", .018), lambda s, n: C([s*.040, 1.690, .10], [s*.040, 1.668, .30], .036, .028, "head", .02))
    up += [E([0, 1.590, .24], [.20, .056, .185], "head", .006, cut=True)]
    b.add(up, lambda v, n: mix(np.tile(green, (len(v), 1)), dark, .5 * step(.55, .95, np.sin(v[:, 0] * 60 + 1) * np.sin(v[:, 2] * 52)) * step(0, .5, n[:, 1])), .0075, warp=scale)
    b.add([C([0, 1.622, .02], [0, 1.608, .285], .058, .042, "head"), *mir(lambda s, n: C([s*.030, 1.620, .06], [s*.032, 1.609, .285], .036, .027, "head", .02)), E([0, 1.688, .20], [.20, .060, .24], "head", .005, cut=True)], lambda v, n: mix(np.tile(belly, (len(v), 1)), green, step(.35, .8, np.abs(n[:, 0])) * .5), .0075)
    b.add([E([0, 1.640, .17], [.052, .016, .135], "head")], hx("a83a4a"), .007)
    T2 = []
    for i in range(7):
        z = .110 + .031 * i; w = .075 - .0014 * i - (.012 if i == 6 else 0)
        for s in (1, -1):
            T2.append(C([s*w, 1.650 - .001*i, z], [s*w, 1.624 - .001*i, z + .002], .0095, .0020, "head", .001))
            if i < 6: T2.append(C([s*(w-.006), 1.628, z + .015], [s*(w-.006), 1.650, z + .015], .0085, .0020, "head", .001))
    T2 += [C([s*x, 1.647, .338 - .4*x], [s*x, 1.622, .340 - .4*x], .0095, .002, "head", .001) for s in (1, -1) for x in (.014, .038)]
    b.add(T2, hx("fffdf2"), .0040)
    eyes(b, .054, 1.772, .058, .0285, "f2c230", (.003, 0))
    b.add(mir(lambda s, n: [E([s*.054, 1.783, .050], [.0335, .0270, .0335], "head", .01), E([s*.054, 1.748, .085], [.05, .0335, .05], "head", .004, cut=True)]), green * .85, .0045)
    b.save("chomp", {})

for f in (kai, dot, chomp): f()
json.dump({"tail": TAIL}, open(OUT + "/meta.json", "w"))
