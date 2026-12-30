"""The parts tools/joshua.py puts on the head: the GLB reader, a texture rasteriser, hair cards and his glasses."""
import io, json, struct, subprocess, sys
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw, ImageFilter
rng = np.random.default_rng(4)

KIND = {5126: '<f4', 5123: '<u2', 5125: '<u4', 5121: 'u1'}; WIDE = {'SCALAR': 1, 'VEC2': 2, 'VEC3': 3, 'VEC4': 4, 'MAT4': 16}

def step(a, b, x): t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)

class Glb:
    def __init__(s, path):
        d = open(path, 'rb').read(); n = struct.unpack('<I', d[12:16])[0]; s.j = json.loads(d[20:20 + n]); b = d[28 + n:]
        s.views = [b[v.get('byteOffset', 0):][:v['byteLength']] for v in s.j['bufferViews']]
        s.prim = {s.j['materials'][p['material']]['name'].split('_')[1]: p for p in s.j['meshes'][0]['primitives']}
    def get(s, i): a = s.j['accessors'][i]; return np.frombuffer(s.views[a['bufferView']], KIND[a['componentType']], a['count'] * WIDE[a['type']], a.get('byteOffset', 0)).reshape(a['count'], -1).copy()
    def put(s, i, v):
        a = s.j['accessors'][i]; v = np.asarray(v, KIND[a['componentType']]); a['count'] = len(v); a.pop('byteOffset', None); s.views[a['bufferView']] = v.tobytes()
        if 'min' in a: a['min'], a['max'] = v.min(0).tolist(), v.max(0).tolist()
    def picture(s, name): return Image.open(io.BytesIO(s.views[s.at(name)['bufferView']])).convert('RGB')
    def at(s, name): return next(i for i in s.j['images'] if i['name'] == name)
    def set_picture(s, name, im): f = io.BytesIO(); im.save(f, 'WEBP', quality=93, method=6); s.views[s.at(name)['bufferView']] = f.getvalue()
    def save(s, path):
        out = b''
        for v, b in zip(s.j['bufferViews'], s.views): out += b'\0' * (-len(out) % 4); v['byteOffset'] = len(out); v['byteLength'] = len(b); out += b
        out += b'\0' * (-len(out) % 4); s.j['buffers'][0] = {'byteLength': len(out)}; t = json.dumps(s.j, separators=(',', ':')).encode(); t += b' ' * (-len(t) % 4)
        open(path, 'wb').write(struct.pack('<4sII', b'glTF', 2, 28 + len(t) + len(out)) + struct.pack('<I4s', len(t), b'JSON') + t + struct.pack('<I4s', len(out), b'BIN\0') + out)

def texels(uv, tri, pos, size, keep):
    """Where on the head every pixel of a picture sits: (h, w, 3) of metres, nan where nothing uses it. Two pixels of margin."""
    w, h = size; out = np.full((h, w, 3), np.nan)
    for pad in (2.0, 0.0):
        for t in tri[keep]:
            q = uv[t] * (w, h) - .5; lo = np.maximum(np.floor(q.min(0) - pad), 0).astype(int); hi = np.minimum(np.ceil(q.max(0) + pad) + 1, (w, h)).astype(int)
            (x0, y0), (x1, y1), (x2, y2) = q; d = (y1 - y2) * (x0 - x2) + (x2 - x1) * (y0 - y2)
            if abs(d) < 1e-9 or (hi <= lo).any(): continue
            gx, gy = np.meshgrid(np.arange(lo[0], hi[0]), np.arange(lo[1], hi[1])); a = ((y1 - y2) * (gx - x2) + (x2 - x1) * (gy - y2)) / d; b = ((y2 - y0) * (gx - x2) + (x0 - x2) * (gy - y2)) / d; c = 1 - a - b
            m = pad * np.array([np.hypot(x2 - x1, y2 - y1), np.hypot(x0 - x2, y0 - y2), np.hypot(x1 - x0, y1 - y0)]) / abs(d) + 1e-4; ok = (a >= -m[0]) & (b >= -m[1]) & (c >= -m[2])
            a, b, c = [np.clip(v, 0, 1) for v in (a, b, c)]; k = a + b + c; a, b, c = a / k, b / k, c / k  # a sliver's margin would land metres away
            out[gy[ok], gx[ok]] = a[ok, None] * pos[t[0]] + b[ok, None] * pos[t[1]] + c[ok, None] * pos[t[2]]
    return out

def strands():
    """Four hair cards side by side, root at the top: fine separate hairs in a few loose locks, with gaps between them."""
    S = 4; W, H = 512 * S, 256 * S; im = Image.new('RGBA', (W, H), (0, 0, 0, 0)); d = ImageDraw.Draw(im); wide = W // 4
    for card in range(4):
        locks = rng.uniform(-.6, .6, 5)
        for i in range(95):
            to = rng.choice(locks); u = np.clip(rng.normal(0, .42), -.9, .9); end = rng.uniform(.55, 1.0); tone = rng.uniform(.6, 1.35) * (.8, .92, 1.0, 1.12)[card]; ph = rng.uniform(0, 6.28); to += rng.normal(0, .05)
            q = [(wide * (card + .5 + .5 * (u + (to - u) * t ** 1.3 * .9 + .02 * np.sin(ph + 9 * t))), H * t) for t in np.linspace(0, end, 16)]
            for k in range(15): c = (np.array([80, 47, 29]) * (1 - k / 15) + np.array([162, 97, 57]) * k / 15) * tone; d.line([q[k], q[k + 1]], fill=(*np.clip(c, 0, 255).astype(int), 255), width=max(3, int(9 - 5 * k / 15)))
    im = im.resize((512, 256), Image.LANCZOS); a = np.asarray(im).copy(); a[a[..., 3] < 20, :3] = (116, 68, 38); return Image.fromarray(a)

def field(p, seed, scale):
    """A smooth random number per point, so neighbouring locks agree with each other."""
    r = np.random.default_rng(seed); k = r.normal(0, 1, (6, 3)); k *= (scale / np.linalg.norm(k, axis=1))[:, None]; return np.sin(k @ p + r.uniform(0, 6.28, 6)).sum() / 2.4

def curls(pos, nor, tri, hairy, n=4200):
    """Cards on the scalp: loose waves on top that move together in locks, short and flat at the sides and back."""
    t = tri[hairy]; a, b, c = pos[t[:, 0]], pos[t[:, 1]], pos[t[:, 2]]; area = np.linalg.norm(np.cross(b - a, c - a), axis=1); pick = rng.choice(len(t), n, p=area / area.sum())
    r1, r2 = np.sqrt(rng.random(n)), rng.random(n); w = np.stack([1 - r1, r1 * (1 - r2), r1 * r2], 1); P = (pos[t[pick]] * w[..., None]).sum(1); V, M, U, I = [], [], [], []; K = 8
    for q, p in enumerate(P):
        nn = p - [0, 1.735, 0]; nn /= np.linalg.norm(nn); top = max(step(1.735, 1.775, p[1]), .85 * step(.045, .07, p[2]) * (1 - step(.036, .054, abs(p[0])))); fringe = step(.05, .085, p[2]) * (1 - step(.036, .054, abs(p[0]))); swirl = field(p, 1, 75)
        flow = np.array([.9 * swirl * top + .15 * np.sign(p[0]) * (1 - top), -1.2 * (1 - top) + .55 * fringe * max(.3, .6 + field(p, 5, 120)), (.9 + .4 * field(p, 2, 90)) * top - .25 * (1 - top)]) + rng.normal(0, .13, 3); flow -= nn * flow.dot(nn); flow /= np.linalg.norm(flow); side = np.cross(nn, flow)
        long = (.0065 + .0245 * top) * rng.uniform(.75, 1.2); wave = (.0003 + .0042 * top) * rng.uniform(.7, 1.2); ph = 2.6 * field(p, 3, 110) + rng.normal(0, .35); half = (.0036 + .0008 * top) * rng.uniform(.8, 1.2); lift = (.0010 + .0060 * top * rng.random() ** 1.4) + .003 * step(.05, .07, p[2]) * (1 - top)
        s = np.linspace(0, 1, K); ang = ph + 6.283 * (.4 + .75 * top) * s; path = p + np.outer(s * long, flow) + np.outer(lift * np.sin(s * 2.5) + wave * .5 * (1 + np.sin(ang + 1.6)) * s - .0012 * (1 - s), nn) + np.outer(wave * (np.sin(ang) - np.sin(ph)), side)
        tan = np.gradient(path, axis=0); tan /= np.linalg.norm(tan, axis=1)[:, None]; roll = rng.normal(0, .35); up = nn * np.cos(roll) + side * np.sin(roll); across = np.cross(tan, up); across /= np.linalg.norm(across, axis=1)[:, None]; at = q * 2 * K; card = rng.integers(4); h = half * (1 - .25 * s)[:, None]
        V.append(np.concatenate([path - across * h, path + across * h])); soft = nn + .45 * tan * np.sin(ang)[:, None]; soft /= np.linalg.norm(soft, axis=1)[:, None]; M.append(np.concatenate([soft, soft]))
        U.append(np.concatenate([np.stack([np.full(K, card / 4 + .008), .02 + .96 * s], 1), np.stack([np.full(K, card / 4 + .242), .02 + .96 * s], 1)])); I += [[at + k, at + K + k, at + k + 1, at + k + 1, at + K + k, at + K + k + 1] for k in range(K - 1)]
    return np.concatenate(V), np.concatenate(M), np.concatenate(U), np.array(I).ravel()

def tube(path, up, a, b, closed=False, sides=10):
    """A rim or an arm: an oval a (across) by b (along up) swept along path. -> verts, normals, uv, indices"""
    n = len(path); t = (np.roll(path, -1, 0) - np.roll(path, 1, 0)) if closed else np.gradient(path, axis=0); t /= np.linalg.norm(t, axis=1)[:, None]
    u = np.cross(np.broadcast_to(up, t.shape), t); u /= np.linalg.norm(u, axis=1)[:, None]; v = np.cross(t, u); ang = np.linspace(0, 2 * np.pi, sides, endpoint=False); c, s = np.cos(ang)[None, :, None], np.sin(ang)[None, :, None]
    a = np.broadcast_to(a, n)[:, None, None]; b = np.broadcast_to(b, n)[:, None, None]; V = path[:, None] + u[:, None] * c * a + v[:, None] * s * b; N = u[:, None] * c / a + v[:, None] * s / b; N /= np.linalg.norm(N, axis=2)[..., None]
    U = np.stack(np.broadcast_arrays((np.arange(n) / n * .9 + .02)[:, None], (np.arange(sides) / sides * .8 + .05)[None]), 2); I = []
    for i in range(n if closed else n - 1):
        for j in range(sides):
            k = (i + 1) % n; q = (j + 1) % sides; I += [i * sides + j, i * sides + q, k * sides + j, k * sides + j, i * sides + q, k * sides + q]
    return V.reshape(-1, 3), N.reshape(-1, 3), U.reshape(-1, 2), np.array(I)

def smoothed(pts, n, closed):
    p = np.array(pts, float); m = len(p); out = []
    for t in np.linspace(0, m if closed else m - 1, n, endpoint=not closed):
        i = min(int(t), m - 1 if closed else m - 2); f = t - i; p0, p1, p2, p3 = [p[(i + k) % m if closed else min(max(i + k, 0), m - 1)] for k in (-1, 0, 1, 2)]
        out.append(.5 * (2 * p1 + (p2 - p0) * f + (2 * p0 - 5 * p1 + 4 * p2 - p3) * f ** 2 + (3 * p1 - p0 - 3 * p2 + p3) * f ** 3))
    return np.array(out)

def tortoise():
    r = lambda w, h: np.asarray(Image.fromarray((rng.random((h, w)) * 255).astype('u1')).resize((512, 256), Image.BICUBIC), float) / 255
    k = step(.46, .74, .6 * r(22, 7) + .4 * r(52, 16))[..., None]; a = np.array([20, 14, 12]) * (1 - k) + np.array([104, 52, 22]) * k; a[-24:, -36:] = (196, 196, 192); return Image.fromarray(a.astype('u1'))
