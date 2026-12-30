"""Joshua and Sarah, from the models Joshua picked. His is the whole generated one from November with ginger hair. Hers is
her first model with a neck: her head goes up a little and the skin under the chin stretches; her face and hair stay as they were, a size smaller.
Don't rebuild a head by hand or paint one face over another: both were tried, both looked worse.
Run: git show 728f351:godot/assets/joshua.glb > /tmp/j.glb; git show f25ab12:godot/assets/sarah.glb > /tmp/s.glb
     uvx --with pillow --with numpy python tools/crew_skins.py /tmp/j.glb /tmp/s.glb godot/assets   (always from those two: a second pass would stretch her again)"""
import io, json, os, struct, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

UP = float(os.environ.get('UP', .020))   # metres her head rises
HEAD = float(os.environ.get('HEAD', .88))   # her head was 26 cm on a 1.69 m body; a real one is about 22.5
NECK = float(os.environ.get('NECK', 1.08))  # and her neck was a stalk
step = lambda lo, hi, v: (lambda t: t * t * (3 - 2 * t))(np.clip((v - lo) / (hi - lo), 0, 1))

def load(path):
    b = open(path, 'rb').read(); n = struct.unpack('<I', b[12:16])[0]; j = json.loads(b[20:20 + n]); data = b[28 + n:]
    return j, [data[v.get('byteOffset', 0):v.get('byteOffset', 0) + v['byteLength']] for v in j['bufferViews']]

def save(path, j, views):
    raw = b''
    for v, d in zip(j['bufferViews'], views): v['byteOffset'] = len(raw); v['byteLength'] = len(d); raw += d + b'\0' * (-len(d) % 4)
    j['buffers'][0]['byteLength'] = len(raw); h = json.dumps(j, separators=(',', ':')).encode(); h += b' ' * (-len(h) % 4)
    open(path, 'wb').write(struct.pack('<III', 0x46546C67, 2, 28 + len(h) + len(raw)) + struct.pack('<II', len(h), 0x4E4F534A) + h + struct.pack('<II', len(raw), 0x4E4942) + raw)

def picture(j, views, material):
    t = j['textures'][material['pbrMetallicRoughness']['baseColorTexture']['index']]; img = j['images'][t['source'] if 'source' in t else t['extensions']['EXT_texture_webp']['source']]
    return img, np.asarray(Image.open(io.BytesIO(views[img['bufferView']])).convert('RGB'), float)

def put(views, img, a):
    f = io.BytesIO(); Image.fromarray(np.clip(a, 0, 255).astype('u1')).save(f, 'WEBP' if 'webp' in img['mimeType'] else 'JPEG', quality=94); views[img['bufferView']] = f.getvalue()

def joshua(src, dst):
    j, views = load(src); img, a = picture(j, views, j['materials'][0]); r, g, b = a[..., 0], a[..., 1], a[..., 2]
    hair = (r > 60) & (r < 212) & (r > 1.25 * g) & (g > 1.2 * b); assert .05 < hair.mean() < .3, hair.mean()   # brown and not pink: hair and brows
    m = np.asarray(Image.fromarray((hair * 255).astype('u1')).filter(ImageFilter.MedianFilter(5)).filter(ImageFilter.GaussianBlur(1.5)), float)[..., None] / 255
    out = a * .91 * (1 - m) + a * [1.0, .92, .68] * m
    body, keep = cloth(j, views, a.shape)   # hair and skin colour that landed on the clothes showed as red sticky patches
    warm = body & ~keep & (out[..., 0] > 40) & (out[..., 0] > 1.15 * out[..., 2]) & (out[..., 1] < .93 * out[..., 0])
    out[warm] = np.median(out[body & ~keep & ~warm & (out.max(-1) < 70)], axis=0)
    dark = body & ~keep & (out.max(-1) < 70); out[dark] = out[dark] * 1.15 + 9   # charcoal, so the arms read against the body
    untie(j, views); put(views, img, out); save(dst, j, views); print('patches repainted', int(warm.sum()))

def joints(j, views):
    """Joint names and where each sits in the bind pose, in the mesh's own space."""
    sk = j['skins'][0]; inv = read(j, views, sk['inverseBindMatrices']).reshape(-1, 4, 4)
    return [j['nodes'][i]['name'] for i in sk['joints']], np.array([np.linalg.inv(m.T)[:3, 3] for m in inv])

def untie(j, views):
    """The auto-rig tied his chest and waist to his arms, so raising the gun dragged the body with it. Whatever isn't
    within a sleeve's width of an arm bone goes back to the spine."""
    names, at = joints(j, views); ix = names.index
    for prim in j['meshes'][0]['primitives']:
        a = prim['attributes']; P = read(j, views, a['POSITION']).astype(float); J = read(j, views, a['JOINTS_0']).copy(); W = read(j, views, a['WEIGHTS_0']).copy()
        unit = P[:, 1].max() / 1.75; full = np.iinfo(W.dtype).max if W.dtype.kind == 'u' else 1.0
        spine = [ix(n) for n in ('Hips', 'Spine02', 'Spine01', 'Spine')]; near = spine[0] + 0 * J[:, 0]
        near = np.array(spine)[np.abs(P[:, 1][:, None] - at[spine, 1][None]).argmin(1)]
        moved = 0
        for side in ('Left', 'Right'):
            chain = [ix(side + n) for n in ('Arm', 'ForeArm', 'Hand')]
            def seg(u, v):
                d = v - u; t = np.clip(((P - u) @ d) / (d @ d), 0, 1); return np.linalg.norm(P - (u + t[:, None] * d), axis=1)
            tip = at[chain[2]] + (at[chain[2]] - at[chain[1]]) * .7   # the fingers reach past the wrist
            dist = np.minimum(np.minimum(seg(at[chain[0]], at[chain[1]]), seg(at[chain[1]], at[chain[2]])), seg(at[chain[2]], tip)) / unit
            inner = np.abs(P[:, 0]) < np.abs(at[chain[0], 0]) + .01 * unit   # inside the shoulder line, below the armpit: body unless it hugs the bone
            far = (dist > .085) | (inner & (dist > .055) & (P[:, 1] < at[chain[0], 1] - .09 * unit))
            hit = far[:, None] & np.isin(J, chain) & (W > 0); J[hit] = np.broadcast_to(near[:, None], J.shape)[hit]; moved += int(hit.any(1).sum())
        J, W = soften(P, read(j, views, prim['indices']).reshape(-1, 3), J, W, len(names), at, ix, unit)
        for key, data in (('JOINTS_0', J), ('WEIGHTS_0', W)): write(j, views, a[key], data)
        print('untied', moved, 'vertices from the arms')
        cut_web(j, views, prim, P, J, W, names, at, unit)

def soften(P, tri, J, W, n, at, ix, unit):
    """Average the weights with the neighbours' around each shoulder, so the armpit bends instead of stretching into a web."""
    _, first, weld = np.unique(np.round(P / unit, 4), axis=0, return_index=True, return_inverse=True); weld = weld.ravel(); m = len(first)
    D = np.zeros((len(P), n)); np.add.at(D, (np.arange(len(P))[:, None], J), W.astype(float)); D /= D.sum(1, keepdims=True); U = D[first]
    e = weld[np.concatenate([tri[:, [0, 1]], tri[:, [1, 2]], tri[:, [2, 0]]])]; e = np.concatenate([e, e[:, ::-1]])
    deg = np.maximum(np.bincount(e[:, 0], minlength=m), 1)[:, None]; Q = P[first]
    pit = np.min([np.linalg.norm(Q - (at[ix(s + 'Arm')] + [0, -.07 * unit, 0]), axis=1) for s in ('Left', 'Right')], axis=0) < .17 * unit
    for _ in range(40):
        mean = np.zeros_like(U); np.add.at(mean, e[:, 0], U[e[:, 1]]); U[pit] = (U + mean / deg)[pit] / 2
    D = U[weld]; top = np.argsort(D, axis=1)[:, ::-1][:, :4]; w = np.take_along_axis(D, top, 1); w /= w.sum(1, keepdims=True)
    full = np.iinfo(W.dtype).max if W.dtype.kind == 'u' else 1.0
    return top.astype(J.dtype), (np.round(w * full) if W.dtype.kind == 'u' else w).astype(W.dtype)

def aim_pose(P, J, W, names, at):
    """The pistol stance from aim.gd, skinned by hand: right arm straight ahead, left hand across to it."""
    def rot(a, b):
        a = a / np.linalg.norm(a); b = b / np.linalg.norm(b); v = np.cross(a, b); K = np.array([[0, -v[2], v[1]], [v[2], 0, -v[0]], [-v[1], v[0], 0]])
        return np.eye(3) + K + K @ K / (1 + a @ b)
    moves = {}; grip = None
    for side in ('Right', 'Left'):
        s, e, h = [at[names.index(side + k)] for k in ('Arm', 'ForeArm', 'Hand')]
        aim = np.array([0, 0, 1.0]) if side == 'Right' else (grip - s) / np.linalg.norm(grip - s)
        upper = rot(e - s, aim); e2 = s + upper @ (e - s); lower = rot(upper @ (h - e), aim if side == 'Right' else grip - e2) @ upper
        if side == 'Right': grip = e2 + lower @ (h - e)
        moves[names.index(side + 'Arm')] = (upper, s, s); moves[names.index(side + 'ForeArm')] = moves[names.index(side + 'Hand')] = (lower, e, e2)
    w = W.astype(float); w /= w.sum(1, keepdims=True); out = np.zeros_like(P)
    for k in range(4):
        q = P.copy()
        for b, (turn, src, dst) in moves.items(): m = J[:, k] == b; q[m] = (P[m] - src) @ turn.T + dst
        out += w[:, k:k + 1] * q
    return out

def cut_web(j, views, prim, P, J, W, names, at, unit):
    """The sleeves are fused to his sides, so an arm going up pulls a sheet of cloth with it: drop the triangles the
    aiming stance stretches apart. The material turns two-sided, so what's behind them reads as cloth, not a hole."""
    tri = read(j, views, prim['indices']).reshape(-1, 3); posed = aim_pose(P, J, W, names, at)
    edge = lambda Q: np.stack([np.linalg.norm(Q[tri[:, a]] - Q[tri[:, b]], axis=1) for a, b in ((0, 1), (1, 2), (2, 0))], 1)
    before, after = edge(P), edge(posed); web = ((after > 2.6 * before) & (after > .045 * unit)).any(1)
    keep = tri[~web]; c = j['accessors'][prim['indices']]; kind = {5125: 'u4', 5123: 'u2', 5121: 'u1'}[c['componentType']]
    data = keep.astype(kind).tobytes(); c['count'] = keep.size; c.pop('min', None); c.pop('max', None); c['byteOffset'] = 0
    v = c['bufferView']; assert sum(a['bufferView'] == v for a in j['accessors']) == 1; views[v] = data
    j['materials'][prim['material']]['doubleSided'] = True; print('cut', int(web.sum()), 'of', len(tri), 'triangles stretched by aiming')

def write(j, views, i, data):
    c = j['accessors'][i]; v = j['bufferViews'][c['bufferView']]; size = data.shape[1] * data.dtype.itemsize; step_ = v.get('byteStride') or size
    buf = np.frombuffer(views[c['bufferView']], 'u1').copy()
    buf[c.get('byteOffset', 0) + np.arange(c['count'])[:, None] * step_ + np.arange(size)] = np.ascontiguousarray(data).view('u1').reshape(c['count'], size); views[c['bufferView']] = buf.tobytes()

def read(j, views, i):
    c = j['accessors'][i]; v = j['bufferViews'][c['bufferView']]; t = np.dtype({5126: 'f4', 5125: 'u4', 5123: 'u2', 5121: 'u1'}[c['componentType']])
    n = {'SCALAR': 1, 'VEC2': 2, 'VEC3': 3, 'VEC4': 4, 'MAT4': 16}[c['type']]; size = n * t.itemsize; step_ = v.get('byteStride') or size
    idx = c.get('byteOffset', 0) + np.arange(c['count'])[:, None] * step_ + np.arange(size)
    return np.frombuffer(views[c['bufferView']], 'u1')[idx].reshape(-1).view(t).reshape(c['count'], n)

def cloth(j, views, shape):
    """Texel masks: the clothes (trunk, arms, legs below the collar), and everything that must keep its colour (head, neck, hands, feet)."""
    names = [j['nodes'][i]['name'] for i in j['skins'][0]['joints']]; h, w = shape[:2]
    bare = [i for i, n in enumerate(names) if any(k in n for k in ('ead', 'neck', 'Hand', 'Foot', 'Toe'))]
    body, keep = Image.new('L', (w, h)), Image.new('L', (w, h)); db, dk = ImageDraw.Draw(body), ImageDraw.Draw(keep)
    for prim in j['meshes'][0]['primitives']:
        at = prim['attributes']; uv = read(j, views, at['TEXCOORD_0']) * [w, h]; pos = read(j, views, at['POSITION']); jo = read(j, views, at['JOINTS_0'])
        dom = jo[np.arange(len(jo)), read(j, views, at['WEIGHTS_0']).argmax(1)]; skin = np.isin(dom, bare) | (pos[:, 1] > 1.40 * pos[:, 1].max() / 1.69)
        for t in read(j, views, prim['indices']).reshape(-1, 3):
            (dk if skin[t].any() else db).polygon([tuple(uv[i]) for i in t], fill=255, outline=255)
    return np.asarray(body.filter(ImageFilter.MaxFilter(3))) > 0, np.asarray(keep) > 0

def sarah(src, dst):
    j, views = load(src)
    for prim in j['meshes'][0]['primitives']:
        name = j['materials'][prim['material']]['name']; c = j['accessors'][prim['attributes']['POSITION']]; v = j['bufferViews'][c['bufferView']]; assert v.get('byteStride', 12) == 12 and c['componentType'] == 5126
        o = c.get('byteOffset', 0); d = bytearray(views[c['bufferView']]); p = np.frombuffer(d, 'f4', c['count'] * 3, o).reshape(-1, 3).copy(); y = p[:, 1].copy()
        low, high = (1.30, 1.50) if 'hair' in name else (1.425, 1.475)   # long hair takes the lift over its whole length
        # the whole head and hair shrink about the chin (long hair follows, less and less on the way down); the neck under it fills out
        x, z = p[:, 0].copy(), p[:, 2].copy()
        w = step(1.25, 1.45, y) if 'hair' in name else step(1.415, 1.44, y) * (1 - step(.11, .15, np.abs(x)))   # not the shoulders
        k = 1 - (1 - HEAD) * w; p[:, 0] *= k; p[:, 1] = 1.43 + (p[:, 1] - 1.43) * k; p[:, 2] = .02 + (p[:, 2] - .02) * k
        if 'hair' not in name:
            neck = 1 + (NECK - 1) * step(1.36, 1.39, y) * (1 - step(1.42, 1.445, y)) * (1 - step(.06, .09, np.abs(x)))
            p[:, 0] *= neck; p[:, 2] = .02 + (p[:, 2] - .02) * neck
        p[:, 1] += UP * step(low, high, y); d[o:o + c['count'] * 12] = p.tobytes(); views[c['bufferView']] = bytes(d); c['min'], c['max'] = p.min(0).tolist(), p.max(0).tolist()
        print(name, 'top %.3f -> %.3f' % (y.max(), p[:, 1].max()))
        if 'face' in name:   # a soft shadow under the chin, or face and neck run together under a street lamp
            img, a = picture(j, views, j['materials'][prim['material']]); k = np.arange(len(a))[:, None, None] / len(a); put(views, img, a * (1 - .20 * step(.665, .70, k) * (1 - step(.74, .88, k))))
        if 'hair' in name:   # the game's warm lamps turn a red-brown to rust: a cooler brown, the one she has in daylight
            img, a = picture(j, views, j['materials'][prim['material']]); grey = a.mean(-1, keepdims=True); put(views, img, (grey + (a - grey) * .45) * [.98, 1.0, 1.04])
    save(dst, j, views)

if __name__ == '__main__': joshua(sys.argv[1], sys.argv[3] + '/joshua.glb'); sarah(sys.argv[2], sys.argv[3] + '/sarah.glb')
