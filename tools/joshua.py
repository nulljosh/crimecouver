"""Joshua's head: a clean human head (MakeHuman's base mesh, CC0) shaped to the landmarks of a photo of him, with his skin
baked on from that photo, hair cards and his frames. It replaces the head of the hero GLB; bones, body and clips stay.
Run: git show 16fb7e1:godot/assets/joshua.glb > /tmp/j.glb
     uvx --with pillow --with numpy python tools/joshua.py /tmp/j.glb <selfie.jpg> godot/assets/joshua.glb <mh dir> [--look]
<mh dir> holds base.obj and male.target.gz from github.com/makehumancommunity/mpfb2 (assets are CC0).
The photo stays out of the repo. Model space: metres, +y up, +z the way he faces."""
import gzip, sys
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw
from joshua_photo import BRIDGE, DOTS, ENDS, FACE, GLARE, LENS_L, LENS_R, Camera, Spline, clean, sample, shape, step, vision
from joshua_parts import Glb, curls, smoothed, strands, texels, tortoise, tube

rng = np.random.default_rng(4)
W, H = 2048, 1536          # the skin picture: the head unrolled in the top five sixths, the two eyes in a strip below
TOP, BOT = 1.82, 1.46      # metres the unrolled strip covers

def base_mesh(folder):
    """MakeHuman's mesh as a man, placed on the hero: decimetres to metres, eyes at 1.69, nose tip at z 0.137."""
    V, F, g = [], {}, None
    for line in open(folder / 'base.obj'):
        p = line.split()
        if not p: continue
        if p[0] == 'v': V.append(p[1:4])
        elif p[0] == 'g': g = p[1]
        elif p[0] == 'f':
            f = [int(c.split('/')[0]) - 1 for c in p[1:]]; F.setdefault(g, []).extend([f[0], f[i], f[i + 1]] for i in range(1, len(f) - 1))
    V = np.array(V, float)
    for line in gzip.open(folder / 'male.target.gz', 'rt'):
        p = line.split()
        if len(p) == 4: V[int(p[0])] += np.array(p[1:], float)
    F = {k: np.array(v) for k, v in F.items()}; V = (V - [0, 8.222, 1.76]) * .1 + [0, 1.69, .137]
    tri = F['body']; m = V[tri].mean(1); tri = tri[(m[:, 1] > 1.47) & (np.abs(m[:, 0]) < .14)]
    eyes = [F['helper-l-eye'], F['helper-r-eye']]
    wide = np.maximum(np.abs(V[:, 0]) - .058, 0) * (V[:, 1] < 1.60); V[:, 0] -= np.sign(V[:, 0]) * .92 * wide * step(1.60, 1.575, V[:, 1])  # shoulders fold into the neck, inside the sweater
    low = step(1.535, 1.50, V[:, 1])[:, None]; V = V - low * .12 * (V - [0, 0, -.02]) * [1, 0, 1]  # the foot of the neck tucks into the collar
    return V, tri, eyes

def normals(V, tri):
    n = np.zeros_like(V); f = np.cross(V[tri[:, 1]] - V[tri[:, 0]], V[tri[:, 2]] - V[tri[:, 0]])
    for k in range(3): np.add.at(n, tri[:, k], f)
    return n / np.maximum(np.linalg.norm(n, axis=1), 1e-12)[:, None]

def front_view(V, N, tri, eyes):
    """A plain head-on picture of the mesh, 3333.3 px to the metre, x 0 at column 500, y 1.66 at row 600: for the landmarks."""
    uv = np.stack([(500 + V[:, 0] * 3333.3) / 1000, (600 - (V[:, 1] - 1.66) * 3333.3) / 1200], 1)
    order = np.concatenate([tri, *eyes]); order = order[np.argsort(V[order][:, :, 2].mean(1))]
    P = texels(uv, order, V, (1000, 1200), slice(None)); n = texels(uv, order, N, (1000, 1200), slice(None)); ok = ~np.isnan(P[..., 0])
    lit = np.clip(n @ np.array([-.3, .45, .84]), 0, 1); im = np.full((1200, 1000, 3), 90.0); im[ok] = np.array([214, 164, 138]) * (.3 + .75 * lit[ok])[:, None]
    for e in eyes:
        c = V[np.unique(e)].mean(0); d = np.hypot(P[..., 0] - c[0], P[..., 1] - c[1]); ball = ok & (d < .016) & (P[..., 2] > c[2]) & (np.abs(P[..., 2] - c[2] - np.sqrt(np.maximum(.0148 ** 2 - d ** 2, 0))) < .0015)
        im[ball] = (215, 208, 204); im[ball & (d < .0062)] = (70, 45, 30); im[ball & (d < .0026)] = (8, 6, 5)
    return Image.fromarray(np.clip(im, 0, 255).astype('u1'))

def lift(pts, V, name):
    """Picture points of the front view as 3D points on the mesh."""
    out = []
    for u, v in pts:
        p = np.array([(u - 500) / 3333.3, 1.66 - (v - 600) / 3333.3])
        if name == 'contour': p = p + (np.array([0, 1.66]) - p) * .05
        near = np.hypot(*(V[:, :2] - p).T) < .005; out.append([*p, V[near, 2].max() if near.any() else .06])
    return np.array(out)

def fit(M, marks):
    """The phone's camera, then what is left between this face and his: one field for the picture, one for the shape."""
    P = {k: np.array(v, float) for k, v in marks.items()}; core = ['eyeL', 'eyeR', 'pupilL', 'pupilR', 'nose', 'outer', 'inner']
    cam = Camera(np.concatenate([M[k] for k in core]), np.concatenate([P[k] for k in core]))
    names = core + ['contour']; at = np.concatenate([cam.px(M[k]) for k in names]); off = np.concatenate([P[k] for k in names]) - at
    rim = cam.px(np.array([[-.12, 1.70, .0], [.12, 1.70, .0], [-.11, 1.55, -.02], [.11, 1.55, -.02], [0, 1.85, .02], [0, 1.45, .02], [-.08, 1.79, .06], [.08, 1.79, .06]]))
    geo = Spline(np.r_[at, rim], np.r_[off, np.zeros((len(rim), 2))], .004)
    eye = np.concatenate([P[k] - cam.px(M[k]) for k in ('eyeL', 'eyeR')]).mean(0); bp, bo = [], []
    for k in ('browL', 'browR'):  # his brows with half their arch
        b = P[k]; line = np.polyval(np.polyfit(b[:, 0], b[:, 1], 1), b[:, 0]); flat = np.c_[b[:, 0], line + .5 * (b[:, 1] - line)]; bp.append(flat - eye); bo.append(b - (flat - eye))
    pic = Spline(np.r_[at, rim, np.concatenate(bp)], np.r_[off, np.zeros((len(rim), 2)), np.concatenate(bo)], .004)
    print('camera: miss %.1f px, %.2f m off, tilt %.0f deg; face differs by %.1f px typical' % (cam.fit[0], cam.fit[1], np.degrees(cam.fit[2]), np.median(np.hypot(*off.T))))
    return cam, pic, geo

def warp(p, cam, geo):
    d = geo(cam.px(p)) * (cam.depth(p) / cam.f)[:, None]; d = np.stack([d[:, 0], -d[:, 1], np.zeros(len(d))], 1) @ cam.R
    w = step(-.045, .055, p[:, 2]) * step(1.50, 1.56, p[:, 1]) * (1 - step(1.775, 1.81, p[:, 1]))
    slim = (.020 * step(1.72, 1.66, p[:, 1]) + .135 * step(1.600, 1.560, p[:, 1])) * (1 - .75 * step(.07, .10, p[:, 2])) * step(-.09, .0, p[:, 2])  # close-up phones widen the middle of a face: his cheeks, jaw and neck are leaner
    p = p * np.stack([1 - slim, np.ones(len(p)), np.ones(len(p))], 1)
    thin = .17 * step(1.602, 1.535, p[:, 1]) * (1 - step(.035, .075, p[:, 2]) * step(1.555, 1.575, p[:, 1])); p = p.copy(); p[:, 0] *= 1 - thin; p[:, 2] = AXIS[2] + (p[:, 2] - AXIS[2]) * (1 - .6 * thin)  # the neck, all the way round, under a jaw that keeps its width
    d *= np.minimum(1, .016 / np.maximum(np.linalg.norm(d, axis=1), 1e-9))[:, None]; return p + d * w[:, None]

def broad(v):
    """A phone at arm's length makes a head look narrow. This gives the width back to all of it, glasses and hair too, and leaves the neck alone."""
    v = v.copy(); v[:, 0] *= 1 + .075 * step(1.560, 1.625, v[:, 1]); return v

def sculpt(p, n, eyes):
    """What a head-on photo can't measure: the hollow under his cheekbones, a firmer jaw and chin, and lids open as in life, not squinting at a flash."""
    q = p.copy(); blob = lambda c, r: np.exp(-(((np.abs(p[:, 0]) - c[0]) / r[0]) ** 2 + ((p[:, 1] - c[1]) / r[1]) ** 2)) * step(.0, .04, p[:, 2])
    q -= n * (.0022 * blob((.050, 1.628), (.015, .017)))[:, None]; q += n * (.0020 * blob((.056, 1.664), (.014, .009)) + .0016 * blob((.052, 1.594), (.013, .008)) + .0030 * blob((.011, 1.585), (.015, .011)))[:, None]
    q[:, 1] += .0022 * np.exp(-((np.abs(p[:, 0]) - .032) / .022) ** 2 - ((p[:, 1] - 1.713) / .009) ** 2) * step(.05, .08, p[:, 2])
    lip = np.exp(-(p[:, 0] / .030) ** 4) * step(.09, .105, p[:, 2]); gap = p[:, 1] - 1.6185; q[:, 1] -= .0011 * lip * step(-.0004, .0008, gap) * (1 - step(.006, .013, gap)); q[:, 1] += .0009 * lip * step(.0004, -.0008, gap) * (1 - step(-.006, -.013, gap))
    q[:, 1] += .20 * gap * lip * (1 - step(.008, .016, np.abs(gap)))  # full lips
    for c in eyes:
        d = p - c; up = np.exp(-(d[:, 0] / .0115) ** 2) * step(-.0005, .0022, d[:, 1]) * (1 - step(.006, .016, d[:, 1])) * (p[:, 2] > c[2]); down = np.exp(-(d[:, 0] / .0115) ** 2) * step(-.001, -.003, d[:, 1]) * (1 - step(-.006, -.014, d[:, 1])) * (p[:, 2] > c[2])
        q[:, 1] += .0017 * up - .0004 * down
    return q

def noise(w, h, cell): return np.asarray(Image.fromarray((rng.random((h // cell + 1, w // cell + 1)) * 255).astype('u1')).resize((w, h), Image.BICUBIC), float) / 255 - .5

def hairline(P, cam, pic):
    """How deep each point is in the hair: 0 bare skin, 1 hair. The forehead edge is traced from the photo."""
    q = np.array(FACE, float); base = q - pic(q); base = q - pic(base); edge = cam.at_z(base, lambda x: .112 - 3.5 * np.asarray(x) ** 2)
    order = np.argsort(edge[:, 0]); x, y, z = P[..., 0], P[..., 1], P[..., 2]
    ex, ey = edge[order, 0], edge[order, 1]; front = np.polyval(np.polyfit(ex, ey, 4), np.clip(x, ex[0], ex[-1])) + .006  # smooth: a traced wiggle left a stray tuft on his forehead
    back = np.interp(z, [-.09, -.045, -.02, .02, .04, .06, .075], [1.636, 1.65, 1.702, 1.703, 1.682, 1.70, 1.738])  # nape, over the ear, sideburn, temple
    t = step(.050, .072, z); line = back * (1 - t) + front * t; return step(-.004, .004, y - line)

def glasses(cam, pic, front, head):
    bend = lambda x: front - 1.9 * np.asarray(x) ** 2
    def at(q):
        q = np.array(q, float); base = q.copy()
        for _ in range(3): base = q - pic(base)
        return cam.at_z(base, bend)
    px = cam.depth(np.array([0, 1.69, front])) / cam.f; parts = []
    for loop in (LENS_L, LENS_R):
        path = at(smoothed(loop, 72, True)); wave = np.fft.fft(path, axis=0); wave[4:-3] = 0; path = np.fft.ifft(wave, axis=0).real; y = path[:, 1]; high = (y - y.min()) / np.ptp(y); parts.append(tube(path, [0, 0, 1.0], px * (9.5 + 4.5 * high ** 2), .0024, True))
    parts.append(tube(at(smoothed(BRIDGE, 16, False)), [0, 0, 1.0], px * 10, .002))
    for e, side in zip(ENDS, (-1, 1)):
        end = at(smoothed(e, 8, False)); parts.append(tube(end, [0, 0, 1.0], px * 14, .0023)); h = end[-1]
        skin = lambda y, z: (head[:, 0] * side)[(np.abs(head[:, 1] - y) < .004) & (np.abs(head[:, 2] - z) < .006) & (head[:, 0] * side > .03)].max() + .0017  # the side of his head there
        way = [h] + [[side * max(skin(y, z), x), y, z] for x, y, z in ((abs(h[0]) + .002, h[1] + .003, h[2] - .02), (0, 1.700, .046), (0, 1.7055, .012), (0, 1.698, -.009), (0, 1.683, -.017), (0, 1.664, -.022))]  # along the temple, over the top of the ear, down behind it
        arm = smoothed(way, 40, False); parts.append(tube(arm, [0, 1.0, 0], .0011, .0021))
    for d in DOTS:
        c = at([d, d])[0] + [0, 0, .0022]; path = np.stack([c + [0, 0, z] for z in (-.0006, -.0001, .0004, .0007)]); taper = np.array([1.0, .95, .7, .1]) * px * 4
        V, N, U, I = tube(path, [0, 1.0, 0], taper, taper, sides=8); parts.append((V, N, np.full_like(U, .97), I))
    V, N, U = [np.concatenate([p[i] for p in parts]) for i in range(3)]; first = np.cumsum([0] + [len(p[0]) for p in parts[:-1]]); return V, N, U, np.concatenate([p[3] + b for p, b in zip(parts, first)])

def unroll(V, tri):
    """One vertex per corner of the unrolled head: the seam runs down the back."""
    u = np.arctan2(V[:, 0], V[:, 2] - .01) / (2 * np.pi) + .5; tu = u[tri]; over = np.ptp(tu, axis=1) > .5; tu[over] += (tu[over] < .5)
    key = np.stack([tri.ravel(), np.round(tu.ravel(), 5)], 1); key, back = np.unique(key, axis=0, return_inverse=True)
    at = key[:, 0].astype(int); uv = np.stack([key[:, 1], (TOP - V[at, 1]) / (TOP - BOT) * (1280 / H)], 1); return at, uv, back.reshape(-1, 3)

AXIS = np.array([0, 0, -.03])  # the neck, seen from above
def round_neck(p): return np.hypot(p[:, 0], p[:, 2] - AXIS[2]), np.arctan2(p[:, 0], p[:, 2] - AXIS[2])

def drop(q, V, tri):
    """The height of the top-most cloth over each point q (x, z); nan where there is none."""
    a, b, c = [V[tri[:, k]][:, [0, 2]] for k in range(3)]; h = V[tri][:, :, 1]; d = (b[:, 1] - c[:, 1]) * (a[:, 0] - c[:, 0]) + (c[:, 0] - b[:, 0]) * (a[:, 1] - c[:, 1]); out = np.full(len(q), np.nan); d = np.where(np.abs(d) < 1e-12, 1e-12, d)
    for i, (x, z) in enumerate(q):
        u = ((b[:, 1] - c[:, 1]) * (x - c[:, 0]) + (c[:, 0] - b[:, 0]) * (z - c[:, 1])) / d; v = ((c[:, 1] - a[:, 1]) * (x - c[:, 0]) + (a[:, 0] - c[:, 0]) * (z - c[:, 1])) / d; w = 1 - u - v; hit = (u >= -1e-6) & (v >= -1e-6) & (w >= -1e-6)
        if hit.any(): out[i] = (u * h[:, 0] + v * h[:, 1] + w * h[:, 2])[hit].max()
    return out

def neckband(P, N, U, T, pos, btri, neck):
    """The top of the sweater, made new where the old neck was cut out: a ribbed band, and cloth from it that settles onto the old shoulders."""
    wave = lambda t: np.stack([np.cos(k * t) for k in range(4)], 1); t = np.linspace(0, 2 * np.pi, 96, endpoint=False); n = len(t)  # the same on both sides
    r, a = round_neck(neck); near = np.abs(neck[:, 1] - 1.53) < .02; R0 = wave(t) @ np.linalg.lstsq(np.r_[wave(a[near]), .5 * np.eye(4)[1:]], np.r_[r[near], 0, 0, 0], rcond=None)[0] + .008; Y0 = 1.532 - .016 * np.cos(t)
    ring = lambda R, Y: np.stack([R * np.sin(t), np.broadcast_to(Y, n), AXIS[2] + R * np.cos(t)], 1)
    m = pos[btri].mean(1); hi = pos[btri]; cloth = btri[(m[:, 1] > 1.25) & (hi[:, :, 1] < np.minimum(1.562, 1.60 - 1.6 * hi[:, :, 2])).all(1) & (np.hypot(m[:, 0], m[:, 2]) < .26)]; first = np.maximum(R0 + .022, .114); last = np.maximum(.128 + .042 * np.sin(t) ** 2, first + .01)
    lay = []
    for f in np.linspace(0, 1, 9):  # rows lying on the old cloth, a hair above it
        q = ring(first + (last - first) * f, 0.0); y = drop(q[:, [0, 2]], pos, cloth) + .0016; q[:, 1] = y; bad = np.isnan(y)
        if lay: q[bad] = lay[-1][bad]
        else: q[bad, 1] = np.interp(t[bad], t[~bad], y[~bad])
        if not lay: q[:, 1] = sum(np.roll(q[:, 1], k) for k in range(-3, 4)) / 7
        lay.append(q)
    top = ring(R0, Y0 - .004); rows = np.concatenate([[top + (lay[0] - top) * [f, .3 * f + .7 * f * f, f] for f in (0, .25, .5, .75)], lay]); K = len(rows); v = rows.reshape(-1, 3); band = tube(ring(R0, Y0), [0, 1.0, 0], .005, .011, True)
    tri = np.array([[i * n + q, (i + 1) * n + q, i * n + (q + 1) % n, i * n + (q + 1) % n, (i + 1) * n + q, (i + 1) * n + (q + 1) % n] for i in range(K - 1) for q in range(n)]).reshape(-1, 3)
    nn = normals(v, tri)
    if nn[:, 1].mean() < 0: tri = tri[:, ::-1]; nn = -nn
    print('sweater: band radius %.3f to %.3f, cloth down to %.3f' % (R0.min(), R0.max(), v[:, 1].min()))
    rib = np.stack([(520 + 240 * ((band[2][:, 0] * 6) % 1)) / W, np.full(len(band[2]), (H - 192) / H)], 1); plain = np.full((len(v), 2), [640 / W, (H - 64) / H])
    return np.r_[P, band[0], v], np.r_[N, band[1], nn], np.r_[U, rib, plain], np.r_[T, band[3].reshape(-1, 3) + len(P), tri + len(P) + len(band[0])]

def main(src, photo, dst, folder, look=None):
    V, tri, eyes = base_mesh(Path(folder)); N = normals(V, np.concatenate([tri, *eyes]))
    view = front_view(V, N, tri, eyes); shot = str(Path(dst).with_suffix('.front.png')); view.save(shot); theirs = vision(shot)
    if look:
        d = ImageDraw.Draw(view)
        for k, pts in theirs.items():
            for x, y in pts: d.ellipse((x - 3, y - 3, x + 3, y + 3), fill=(0, 255, 0) if k != 'contour' else (255, 255, 0))
        view.save(shot); print('LOOK', shot); return
    M = {k: lift(v, V[np.unique(tri)], k) for k, v in theirs.items()}; marks = vision(photo); cam, pic, geo = fit(M, marks)
    im = Image.open(photo).convert('RGB'); face_pic = np.clip(clean(im, marks) * 1.07, 0, 255)
    k = np.asarray(shape(im.size, [marks['browL'], marks['browR']], grow=11, soft=9), float)[..., None] / 255; lip = np.asarray(shape(im.size, [marks['outer']], grow=4, soft=5), float)[..., None] / 255; grey = (face_pic @ [.3, .6, .1])[..., None]; face_pic = face_pic * (1 - .1 * lip) + .1 * lip * (grey * [1.16, .96, .9]); skin_l = np.median(face_pic[1040:1090, 600:760].reshape(-1, 3), 0); face_pic = np.clip(face_pic + k * np.minimum(face_pic - skin_l, 0) * [.8, 1.15, 1.4], 0, 255)  # his brows are fair: a little deeper, or they vanish at game distance
    mask = np.asarray(shape(im.size, [marks['contour'] + FACE], grow=-12, soft=26), float) / 255
    mask *= 1 - np.asarray(shape(im.size, [[(x0, y0), (x1, y0), (x1, y1), (x0, y1)] for x0, y0, x1, y1 in GLARE[2:]], soft=10), float) / 255
    at, uv, faces = unroll(V, tri)
    # bake: every pixel of the unrolled skin finds its place in the photo, and takes a plain skin tone where the camera never saw
    P0, N0 = V[at], N[at]; out = np.hypot(P0[:, 0], P0[:, 2] - .01); layer = faces[np.argsort(out[faces].mean(1))]  # outermost last: the inside of the mouth must not paint the cheeks
    wrap = np.r_[uv, uv - [1, 0]]; both = np.r_[layer, layer + len(uv)]
    where = texels(wrap, both, np.r_[P0, P0], (W, H), slice(None)); facing = texels(wrap, both, np.r_[N0, N0], (W, H), slice(None)); ok = ~np.isnan(where[..., 0]); p = where[ok]; n = facing[ok]; n /= np.maximum(np.linalg.norm(n, axis=1), 1e-9)[:, None]
    q = cam.px(p); q = q + pic(q); to = cam.C - p; to /= np.linalg.norm(to, axis=1)[:, None]
    w = step(.22, .66, (n * to).sum(1)) * sample(mask, q) * step(.0, .03, p[:, 2]) * step(1.55, 1.575, p[:, 1])
    cheeks = np.concatenate([face_pic[1370:1440, 430:520].reshape(-1, 3), face_pic[1370:1440, 850:930].reshape(-1, 3), face_pic[1040:1090, 600:760].reshape(-1, 3)]); base = np.median(cheeks, 0)
    tone = base + (noise(W, H, 90)[..., None] * [16, 8, 7] + noise(W, H, 17)[..., None] * [12, 10, 9] + noise(W, H, 3)[..., None] * 9)
    skin = tone[ok]
    ear = step(.072, .082, np.abs(p[:, 0])) * step(1.645, 1.665, p[:, 1]) * (1 - step(1.72, 1.735, p[:, 1])); skin += ear[:, None] * [10, -6, -6]
    skin = skin * (1 - w[:, None]) + (sample(face_pic, q) + noise(W, H, 3)[ok][:, None] * 8) * w[:, None]
    hairy = hairline(p, cam, pic) * (1 - .25 * w); short = step(1.70, 1.76, p[:, 1])
    roots = np.array([88, 55, 39]) + noise(W, H, 4)[ok][:, None] * [46, 34, 24]; skin = skin * (1 - (hairy * (.62 + .36 * short))[:, None]) + roots * (hairy * (.62 + .36 * short))[:, None]
    canvas = tone.copy(); canvas[ok] = skin
    # eyes: painted, a picture each
    balls, ball_uv, ball_tri = [], [], []
    for i, e in enumerate(eyes):
        used, back = np.unique(e, return_inverse=True); c = V[used].mean(0); r = np.ptp(V[used][:, 0]) / 2
        yy, xx = np.mgrid[0:256, 0:256]; d = np.hypot(xx - 127.5, yy - 127.5) / 128 * r
        eye = np.array([214.0, 204, 198]) - step(.55, 1.0, d / r)[..., None] * [34, 44, 46] - (step(150, 60, yy) * 46)[..., None]
        iris = step(.0061, .0056, d)[..., None]; col = np.array([92.0, 56, 30]) * (1 - step(.0046, .0060, d))[..., None] + np.array([30.0, 18, 12]) * step(.0046, .0060, d)[..., None]
        eye = eye * (1 - iris) + col * iris; eye = eye * (1 - step(.0024, .0020, d)[..., None]) + 6 * step(.0024, .0020, d)[..., None]; eye[104:114, 138:148] = (235, 236, 240)
        canvas[H - 256:, i * 256:(i + 1) * 256] = eye
        base_i = sum(len(b) for b in balls); balls.append(V[used]); ball_uv.append(np.stack([(i + .5 + (V[used][:, 0] - c[0]) / (2 * r)) * 256 / W, (H - 128 - (V[used][:, 1] - c[1]) / (2 * r) * 256) / H], 1)); ball_tri.append(back.reshape(-1, 3) + base_i)
    # shape the head, then move each eye with the lids round it
    used = np.unique(tri); Vw = V.copy(); Vw[used] = sculpt(warp(V[used], cam, geo), N[used], [V[np.unique(e)].mean(0) for e in eyes])
    for i, e in enumerate(eyes):
        ids = np.unique(e); c = V[ids].mean(0); near = used[np.linalg.norm(V[used] - c, axis=1) < .022]; balls[i] = balls[i] + (Vw[near] - V[near]).mean(0); Vw[ids] = balls[i]
    Nw = normals(Vw, np.concatenate([tri, *eyes]))
    P = np.r_[Vw[at], np.concatenate(balls)]; NN = np.r_[Nw[at], np.concatenate([Nw[np.unique(e)] for e in eyes])]; U = np.r_[uv, np.concatenate(ball_uv)]
    T = np.r_[faces, np.concatenate(ball_tri) + len(at)]
    # into the model
    g = Glb(src); A = {k: pr['attributes'] for k, pr in g.prim.items()}; body = g.prim['body']
    pos, buv = g.get(A['body']['POSITION']), g.get(A['body']['TEXCOORD_0']); btri = g.get(body['indices']).reshape(-1, 3).astype(int); btex = np.asarray(g.picture('Image_0'), float)
    mid = pos[btri].mean(1); m = buv[btri].mean(1); col = btex[(m[:, 1] % 1 * 2048).astype(int) % 2048, (m[:, 0] % 1 * 2048).astype(int) % 2048]
    flesh_t = (col[:, 0] > 150) & (col[:, 0] > 1.12 * col[:, 2]); inner = (round_neck(pos)[0] < .104) & (pos[:, 1] > 1.42); inner |= (round_neck(pos)[0] < .14) & (pos[:, 1] > 1.547); keep = ~(inner[btri].any(1) | ((mid[:, 1] > 1.42) & (round_neck(mid)[0] < .112)) | (pos[btri][:, :, 1].max(1) > 1.560) | ((mid[:, 1] > 1.50) & flesh_t & (np.abs(mid[:, 0]) < .1)))
    flesh = (btex[..., 0] > 165) & (btex[..., 0] > 1.12 * btex[..., 2]); gain = base / np.median(btex[flesh], 0); toned = np.where(flesh[..., None], btex, np.clip(btex * 1.25 + 27, 0, 255)); toned[flesh] *= gain  # black cloth with nothing in it only ever shows its highlights, and reads as leather
    spot = texels(buv, btri, pos, (2048, 2048), keep & (mid[:, 1] > 1.44) & (np.abs(mid[:, 0]) < .12)); y = spot[..., 1]
    collar = ~np.isnan(y) & ((btex.sum(2) > 240) | (y > 1.485)); cloth = texels(buv, btri, pos, (2048, 2048), (mid[:, 1] > 1.30) & (mid[:, 1] < 1.40) & (np.abs(mid[:, 0]) < .08))
    knit = np.median(toned[~np.isnan(cloth[..., 0])], 0); toned[collar] = knit  # the ragged white collar goes: a plain crew neck
    P, NN, U, T = neckband(P, NN, U, T, pos, btri, Vw[used]); canvas[H - 256:, 512:768] = knit; canvas[H - 256:H - 128, 512:768] = knit * (.9 + .2 * (np.arange(256) % 16 < 8))[None, :, None]
    g.set_picture('Image_0', Image.fromarray(np.clip(toned, 0, 255).astype('u1'))); g.set_picture('face', Image.fromarray(np.clip(canvas, 0, 255).astype('u1')))
    g.set_picture('frame', tortoise()); g.set_picture('hair', strands())
    old_p = pos; J0, W0 = g.get(A['body']['JOINTS_0']), g.get(A['body']['WEIGHTS_0'])
    near = np.concatenate([((P[i:i + 500, None] - old_p[None]) ** 2).sum(2).argmin(1) for i in range(0, len(P), 500)])
    for k in ('JOINTS_0', 'WEIGHTS_0'): assert g.j['accessors'][A['face'][k]]['componentType'] == g.j['accessors'][A['body'][k]]['componentType']
    def index(prim, idx): a = g.j['accessors'][prim['indices']]; a['componentType'] = 5125; g.put(prim['indices'], np.asarray(idx).reshape(-1, 1))
    for k, d in (('POSITION', broad(P)), ('NORMAL', NN), ('TEXCOORD_0', U), ('JOINTS_0', J0[near]), ('WEIGHTS_0', W0[near])): g.put(A['face'][k], d)
    index(g.prim['face'], T); index(body, btri[keep])
    scalp = hairline(Vw[tri].mean(1), cam, pic) > .95
    hv, hn, hu, hi = curls(Vw, Nw, tri, scalp)
    crown = J0[near][P[:, 1].argmax()], W0[near][P[:, 1].argmax()]
    for name, parts in (('glasses', glasses(cam, pic, .128, Vw[used])), ('hair', (hv, hn, hu, hi))):
        a = A[name]; v, nn, u, i = parts; v = broad(v)
        for k, d in (('POSITION', v), ('NORMAL', nn), ('TEXCOORD_0', u), ('JOINTS_0', np.repeat(crown[0][None], len(v), 0)), ('WEIGHTS_0', np.repeat(crown[1][None], len(v), 0))): g.put(a[k], d)
        index(g.prim[name], i)
    hm = g.j['materials'][g.prim['hair']['material']]; hm['alphaMode'] = 'MASK'; hm['alphaCutoff'] = .35; hm['pbrMetallicRoughness']['roughnessFactor'] = .8
    g.save(dst); print('JOSHUA head tris', len(T), 'body kept', int(keep.sum()), 'hair tris', len(hi) // 3, 'skin gain', np.round(gain, 2))

if __name__ == '__main__': main(*sys.argv[1:5], *sys.argv[5:6])
