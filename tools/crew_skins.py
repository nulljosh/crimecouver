"""Joshua and Sarah, from the models Joshua picked. His is the whole generated one from November with ginger hair. Hers is
her first model with a neck: her head goes up a little and the skin under the chin stretches; her face and hair stay as they were, a size smaller.
Don't rebuild a head by hand or paint one face over another: both were tried, both looked worse.
Run: git show 728f351:godot/assets/joshua.glb > /tmp/j.glb; git show f25ab12:godot/assets/sarah.glb > /tmp/s.glb
     uvx --with pillow --with numpy python tools/crew_skins.py /tmp/j.glb /tmp/s.glb godot/assets   (always from those two: a second pass would stretch her again)"""
import io, json, os, struct, sys
import numpy as np
from PIL import Image, ImageFilter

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
    put(views, img, a * .91 * (1 - m) + a * [1.0, .92, .68] * m); save(dst, j, views)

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
