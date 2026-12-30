"""Puts the pictures posters.gd shot into the game and the site: a light grade (deeper blacks, a little warmth, a soft
vignette), 1920x1080 in godot/assets/art, and the landing page's share card, cover, still and four portraits in site/img. Run: uvx --with pillow --with numpy python tools/posters.py <qa path the shots were saved under>"""
import sys
from pathlib import Path
import numpy as np
from PIL import Image

root, src = Path(__file__).resolve().parent.parent, sys.argv[1]; out = root / 'godot/assets/art'
y, x = np.mgrid[-1:1:1080j, -1:1:1920j]; vig = (1 - 0.30 * np.clip((x * x * 0.8 + y * y) - 0.45, 0, 1))[..., None]
site = root / 'site/img'; MISSIONS = ['heist', 'bridge', 'party', 'creek', 'doors', 'rainy']   # these are only for the landing page
for name in ['crew', 'joshua', 'sarah', 'ben', 'dad', 'getaway', 'skyline', 'run', 'night', *MISSIONS]:
    if not Path(f'{src}_{name}.png').exists(): continue   # --only took some of them
    shot = Image.open(f'{src}_{name}.png').convert('RGB'); assert abs(shot.width / shot.height - 16 / 9) < .01, f'{name} is {shot.size}: it would come out stretched'
    a = np.asarray(shot.resize((1920, 1080), Image.LANCZOS), np.float32) / 255
    a = a * vig; a = a + (a * a * (3 - 2 * a) - a) * 0.35                                  # a gentle S curve
    l = a.mean(-1, keepdims=True); a = a * (1 + (np.array([1.03, 1.0, 0.95]) - 1) * l) + (1 - l) * np.array([0, 0.003, 0.010])   # warm lights, cool shadows
    im = Image.fromarray((np.clip(a, 0, 1) * 255 + .5).astype(np.uint8))
    if name in MISSIONS: im.resize((1280, 720), Image.LANCZOS).save(site / f'mission-{name}.jpg', quality=84); print('mission', name); continue
    im.save(out / f'{name}.jpg', quality=88, subsampling=0); print(name, (out / f'{name}.jpg').stat().st_size // 1024, 'KB')
art = lambda n: Image.open(out / f'{n}.jpg')
for name, to, size in [('crew', 'share', (1600, 900)), ('joshua', 'web-joshua', (1600, 900)), ('skyline', 'vv-downtown', (1280, 720)), ('sarah', 'letsplay', (1280, 720))]:
    art(name).resize(size, Image.LANCZOS).save(site / f'{to}.jpg', quality=84)
for name, to, x, y, w in [('skyline', 'lens-skyline', 1270, 340, 500), ('getaway', 'lens-chase', 520, 0, 1080)]:  # square, for the glasses on the landing page: Harbour Centre, and the chase
    art(name).crop((x, y, x + w, y + w)).resize((720, 720), Image.LANCZOS).save(site / f'{to}.jpg', quality=86)
for name, x, y in [('joshua', 1410, 470), ('dad', 1430, 660), ('ben', 1365, 640), ('sarah', 1480, 620)]:  # square, close on the face, for the round frames
    art(name).crop((x - 320, y - 320, x + 320, y + 320)).resize((600, 600), Image.LANCZOS).save(site / f'crew-{name}.jpg', quality=86)
