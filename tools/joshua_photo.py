"""Reading the selfie for tools/joshua.py: face landmarks, the picture cleaned of glasses and glare, and a pinhole camera fitted to it.
The pixel constants are for one photo, which stays out of the repo: retrace them for another."""
import io, json, struct, subprocess, sys
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw, ImageFilter
rng = np.random.default_rng(4)

def step(a, b, x): t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)

# The rest is about this one photo (which stays out of the repo): pixels of it. Frames are traced on a 2x crop from (260, 1070).
def crop(pts): return [(260 + x / 2, 1070 + y / 2) for x, y in pts]

LENS_L = crop([(250,250),(330,212),(430,195),(560,205),(660,230),(730,268),(765,305),(778,355),(768,430),(745,500),(708,562),(660,610),(590,645),(490,665),(400,660),(320,625),(262,565),(225,490),(200,400),(198,320),(212,272)])

LENS_R = crop([(975,265),(1050,215),(1150,190),(1270,190),(1380,200),(1460,225),(1505,262),(1520,325),(1505,420),(1470,510),(1420,575),(1350,625),(1250,645),(1150,635),(1080,600),(1020,540),(975,470),(950,390),(945,318),(950,290)])

BRIDGE = crop([(768,292),(810,280),(860,275),(910,280),(948,292)])

ENDS = [crop([(212,288),(178,290),(148,290)]), crop([(1510,250),(1540,248),(1575,246)])]

DOTS = crop([(165,290),(193,291),(1519,250),(1546,248)])

FACE = [(400,1125),(455,1035),(540,975),(670,955),(820,962),(895,1015),(945,1125)]  # forehead, under the hairline

NOSE_SIDES = [crop([(690,262),(805,272),(800,420),(770,520),(720,545),(690,420),(670,325)]), crop([(915,268),(1040,250),(1085,330),(1065,525),(990,525),(940,420),(920,330)])]  # lens rims beside the nose

GLARE = [(566,1232,636,1354),(748,1244,810,1326),(315,1340,392,1490),(962,1340,1045,1490)]  # reflections in the lenses, earbuds

def vision(photo):
    swift = Path(__file__).resolve().parent / 'landmarks.swift'; return json.loads(subprocess.run(['swift', str(swift), photo], capture_output=True, text=True, check=True).stdout)

def fill(a, hole):
    """Holes take the colour round them, found at coarser and coarser sizes."""
    if not hole.any() or max(hole.shape) < 2: return a
    h, w = hole.shape; a2 = np.pad(a, ((0, h % 2), (0, w % 2), (0, 0)), 'edge'); k = np.pad((~hole).astype(float), ((0, h % 2), (0, w % 2))); H, W = k.shape
    s = (a2 * k[..., None]).reshape(H // 2, 2, W // 2, 2, 3).sum((1, 3)); n = k.reshape(H // 2, 2, W // 2, 2).sum((1, 3)); low = fill(s / np.maximum(n, 1)[..., None], n == 0)
    out = a.copy(); out[hole] = low.repeat(2, 0).repeat(2, 1)[:h, :w][hole]
    for _ in range(12): g = (np.roll(out, 1, 0) + np.roll(out, -1, 0) + np.roll(out, 1, 1) + np.roll(out, -1, 1)) / 4; out[hole] = g[hole]
    return out

def shape(size, polys, grow=0, soft=0):
    m = Image.new('L', size); d = ImageDraw.Draw(m)
    for p in polys: d.polygon([tuple(q) for q in p], fill=255)
    if grow: m = m.filter((ImageFilter.MaxFilter if grow > 0 else ImageFilter.MinFilter)(abs(grow) * 2 + 1))
    return m.filter(ImageFilter.GaussianBlur(soft)) if soft else m

def soft_mean(x, w, by):
    """x blurred over about `by` pixels, counting only where w."""
    w = w + 1e-3  # never nothing: a feature-sized hole in the weights would read as black
    size = (x.shape[1], x.shape[0]); small = (max(1, size[0] // by), max(1, size[1] // by))
    f = lambda a: np.asarray(Image.fromarray(a.astype('f4'), 'F').resize(small, Image.BOX).resize(size, Image.BILINEAR), float)
    return f(x * w) / np.maximum(f(w), 1e-3)

def clean(im, marks):
    """The photo without its glasses, glare and earbuds, lit evenly, the chin shaved and the raised-brow creases eased."""
    m = Image.new('L', im.size); d = ImageDraw.Draw(m)
    for loop in (LENS_L, LENS_R): d.line(loop + loop[:2], fill=255, width=46, joint='curve')
    d.line(BRIDGE, fill=255, width=40, joint='curve')
    for e in ENDS: d.line(e, fill=255, width=40)
    for poly in NOSE_SIDES: d.polygon(poly, fill=255)
    for box in GLARE: d.rectangle(box, fill=255)
    hole = np.asarray(m) > 0; raw = np.asarray(im, float); a = fill(raw, hole)
    pores = rng.normal(0, 3.0, a.shape[:2])[..., None]; a = a + pores * hole[..., None]  # grain where paint would be too smooth
    # even light: the flash fades toward the sides, and that would paint shadows on him that turn with the head
    face_m = np.asarray(shape(im.size, [marks['contour'] + FACE], grow=-9), float) / 255; keep = 1 - np.asarray(shape(im.size, [marks[k] for k in ('eyeL', 'eyeR', 'browL', 'browR', 'outer', 'nose')], grow=9), float) / 255
    lum = a @ [.3, .6, .1]; want = np.median(lum[1370:1440, 430:520]); a = a * np.clip((want / np.maximum(soft_mean(lum, face_m * (.1 + .9 * keep), 55), 1)) ** .5, .88, 1.35)[..., None]
    low = np.stack([soft_mean(a[..., c], face_m * (.1 + .9 * keep), 9) for c in range(3)], 2); wide = np.stack([soft_mean(a[..., c], face_m * (.1 + .9 * keep), 48) for c in range(3)], 2) + pores
    chin = np.asarray(shape(im.size, [[(400,1450),(600,1462),(770,1462),(960,1450)] + [tuple(p) for p in marks['contour'][4:13]]], soft=14), float) / 255; lips = np.asarray(shape(im.size, [marks['outer']], grow=5, soft=5), float) / 255
    brow = np.asarray(shape(im.size, [[(380,900),(980,900),(980,1072),(380,1072)]], soft=20), float) / 255
    k = (.9 * chin * (1 - lips))[..., None]; a = a * (1 - k) + (.3 * low + .7 * wide) * k; k = (.85 * brow)[..., None]; return np.clip(a * (1 - k) + wide * k, 0, 255)

def sample(a, q):
    """a at the points q (x, y), between pixels."""
    x = np.clip(q[..., 0], 0, a.shape[1] - 1.001); y = np.clip(q[..., 1], 0, a.shape[0] - 1.001); i, j = x.astype(int), y.astype(int); fx, fy = x - i, y - j
    if a.ndim == 3: fx, fy = fx[..., None], fy[..., None]
    return (a[j, i] * (1 - fx) + a[j, i + 1] * fx) * (1 - fy) + (a[j + 1, i] * (1 - fx) + a[j + 1, i + 1] * fx) * fy

class Camera:
    """The phone, as a pinhole: how far off, how much it looks up, fitted so the model's eyes, nose and mouth land on his."""
    def __init__(s, pts3, pts2):
        best = None; s.eye = np.array([0, 1.66, float(np.median(pts3[:, 2]))])
        for dist in (.36, .40, .45, .52):
            for tilt in np.radians(np.arange(-16, 17, 2)):
                s.pose(dist, tilt); n = s.flat(pts3); m = np.zeros((len(n) * 2, 3)); m[0::2, 0] = n[:, 0]; m[0::2, 1] = 1; m[1::2, 0] = n[:, 1]; m[1::2, 2] = 1
                sol = np.linalg.lstsq(m, pts2.ravel(), rcond=None)[0]; err = np.abs(m @ sol - pts2.ravel()).mean()
                if best is None or err < best[0]: best = (err, dist, tilt, sol)
        s.pose(best[1], best[2]); s.f, s.u, s.v = best[3]; s.fit = best[:3]
    def pose(s, dist, tilt):
        c, n = np.cos(tilt), np.sin(tilt); s.R = np.array([[1, 0, 0], [0, c, n], [0, -n, c]]); s.C = s.eye + [0, -dist * n, dist * c]
    def flat(s, p): q = (p - s.C) @ s.R.T; return np.stack([q[..., 0] / -q[..., 2], -q[..., 1] / -q[..., 2]], -1)
    def px(s, p): return s.flat(p) * s.f + [s.u, s.v]
    def depth(s, p): return -((p - s.C) @ s.R.T)[..., 2]
    def at_z(s, q, z):
        """The 3D point that shows at pixel q, on the plane z (which may bend: z a function of x)."""
        d = np.stack([(q[:, 0] - s.u) / s.f, -(q[:, 1] - s.v) / s.f, -np.ones(len(q))], 1) @ s.R; t = (z(0) - s.C[2]) / d[:, 2]
        for _ in range(4): t = (z((s.C + d * t[:, None])[:, 0]) - s.C[2]) / d[:, 2]
        return s.C + d * t[:, None]

class Spline:
    """A thin-plate spline: the smooth field that takes the value v at each point p (pixels)."""
    def __init__(s, p, v, give=.02):
        s.p = p / 500; n = len(p); K = s.k(s.p) + give * np.eye(n); P = np.c_[np.ones(n), s.p]; M = np.block([[K, P], [P.T, np.zeros((3, 3))]]); s.w = np.linalg.solve(M, np.r_[v, np.zeros((3, 2))])
    def k(s, q): r2 = ((q[:, None] - s.p[None]) ** 2).sum(2); return .5 * r2 * np.log(r2 + 1e-12)
    def __call__(s, q):
        q = q.reshape(-1, 2) / 500; out = [np.c_[s.k(c), np.ones(len(c)), c] @ s.w for c in np.array_split(q, len(q) // 20000 + 1)]; return np.concatenate(out)
