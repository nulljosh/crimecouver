"""Builds the trees' leaf sheet, godot/assets/leaves.webp, and their bark, godot/assets/bark.jpg, from photo-scanned leaves
(ambientCG LeafSet010 maple, LeafSet019 conifer, Bark012, all CC0). The sheet is 2x2: two maple twigs on top, two fir boughs below.
Run: uvx --with pillow --with numpy python tools/leaves.py <folder holding LeafSet010, LeafSet019 and bark, unzipped 1K-JPG>"""
import sys, math, random
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw

src = Path(sys.argv[1]); out = Path(__file__).resolve().parent.parent / 'godot/assets'; random.seed(4); C = 512

def load(n):
    c = Image.open(src / n / f'{n}_1K-JPG_Color.jpg').convert('RGB'); a = Image.open(src / n / f'{n}_1K-JPG_Opacity.jpg').convert('L')
    im = c.copy(); im.putalpha(a); return im

def bright(im, k):
    a = np.asarray(im, np.float32).copy(); a[..., :3] = np.clip(a[..., :3] * k, 0, 255); return Image.fromarray(a.astype(np.uint8), 'RGBA')

m = load('LeafSet010'); w, h = m.size
maple = [m.crop(b) for b in [(0, 0, w // 2, h // 2), (w // 2, 0, w, h // 2), (0, h // 2, w // 2, h), (w // 2, h // 2, w, h)]]
maple = [l.crop(l.getchannel('A').point(lambda v: 255 * (v > 128)).getbbox()) for l in maple]
f = load('LeafSet019'); w, h = f.size
fir = [f.crop((0, int(h * a), w, int(h * b))) for a, b in [(.29, .62), (.62, 1.0)]]
fir = [l.crop(l.getchannel('A').point(lambda v: 255 * (v > 128)).getbbox()) for l in fir]

def twig(seed):  # a spray of maple leaves on thin stems, the lower ones in shade
    random.seed(seed); im = Image.new('RGBA', (C, C), (0, 0, 0, 0)); d = ImageDraw.Draw(im); tips = []
    for k in range(13):
        a = k / 13 * math.tau + random.uniform(-.3, .3); r = random.uniform(70, 200); p = (C / 2 + math.cos(a) * r, C / 2 + math.sin(a) * r)
        d.line([(C / 2, C / 2), p], fill=(74, 58, 42, 255), width=3); tips.append((p, a))
    n = 130
    for i in range(n):
        p, a = random.choice(tips); q = (p[0] + random.gauss(0, 42), p[1] + random.gauss(0, 42)); l = random.choice(maple)
        s = random.uniform(56, 88) / max(l.size); l = l.resize((int(l.width * s), int(l.height * s)), Image.LANCZOS)
        ang = math.atan2(q[1] - C / 2, q[0] - C / 2); l = bright(l, 0.55 + 0.55 * i / n + random.uniform(-.08, .08)).rotate(-math.degrees(ang) - 90 + random.uniform(-45, 45), expand=True, resample=Image.BICUBIC)
        x, y = int(min(max(q[0] - l.width / 2, 2), C - l.width - 2)), int(min(max(q[1] - l.height / 2, 2), C - l.height - 2)); im.alpha_composite(l, (x, y))
    return im

def bough(seed):  # a fan of fir sprays growing from the left edge, the ones behind in shade
    random.seed(seed); im = Image.new('RGBA', (C, C), (0, 0, 0, 0))
    for k, ang in enumerate([34, -34, 18, -18, 0]):
        l = fir[(k + seed) % 2].transpose(Image.FLIP_LEFT_RIGHT); s = (C * (0.98 if k == 4 else 0.86)) / l.width; l = l.resize((int(l.width * s), int(l.height * s * 1.1)), Image.LANCZOS)
        big = Image.new('RGBA', (2 * C, 2 * C), (0, 0, 0, 0)); big.alpha_composite(l, (C, C - l.height // 2))   # stem at the middle, so it turns about its own foot
        im.alpha_composite(bright(big, 0.6 + 0.1 * k).rotate(ang, resample=Image.BICUBIC).crop((C, C // 2, 2 * C, C // 2 + C)))
    return im

sheet = Image.new('RGBA', (2 * C, 2 * C), (0, 0, 0, 0))
for i, t in enumerate([twig(4), twig(9), bough(0), bough(1)]): sheet.paste(t, (i % 2 * C, i // 2 * C))
# leaf colour spread under the see-through parts, or every edge gets a dark rim at a distance
rgb = np.asarray(sheet, np.float32); a = rgb[..., 3:] / 255; col, wt = rgb[..., :3] * a, a.copy(); full, seen = col.copy(), wt.copy()
soft = lambda x, r: np.asarray(Image.fromarray(x).resize((2 * C // r, 2 * C // r), Image.BOX).resize((2 * C, 2 * C), Image.BILINEAR))
for r in (4, 16, 64, 256):
    bc = np.stack([soft(col[..., k], r) for k in range(3)], -1); bw = soft(wt[..., 0], r)[..., None]
    hole = seen < 0.02; full = np.where(hole & (bw > 1e-3), bc / np.maximum(bw, 1e-3) , full); seen = np.where(hole & (bw > 1e-3), 1.0, seen)
solid = np.where(a > 0.02, rgb[..., :3], full)
Image.fromarray(np.concatenate([np.clip(solid, 0, 255), rgb[..., 3:]], -1).astype(np.uint8), 'RGBA').save(out / 'leaves.webp', quality=90, exact=True)
b = Image.open(src / 'bark/Bark012_1K-JPG_Color.jpg').convert('RGB').resize((512, 512), Image.LANCZOS); b.save(out / 'bark.jpg', quality=85)
cover = [float((np.asarray(sheet.crop((i % 2 * C, i // 2 * C, i % 2 * C + C, i // 2 * C + C)))[..., 3] > 128).mean()) for i in range(4)]
assert all(0.2 < c < 0.9 for c in cover), cover
print('leaf cover', [round(c, 2) for c in cover], (out / 'leaves.webp').stat().st_size // 1024, 'KB')
