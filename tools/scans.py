"""Photo-scanned surfaces for the streets and buildings (godot/scripts/scan.gdshaderinc).
Takes 1K sets from ambientCG (CC0, public domain) and packs them into two sheets of six 1024 px tiles, one under the other:
  godot/assets/scan_tint.jpg  colour over the tile's own average, so our shaders keep choosing the colour: sqrt(ratio / 4)
  godot/assets/scan_bump.jpg  red, green: the normal map; blue: roughness
Run: uvx --with pillow --with numpy --with scipy python tools/scans.py <folder of unzipped sets, one folder a set>"""
import sys
from pathlib import Path
import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter

SETS = ['Asphalt031', 'Concrete034', 'Bricks097', 'Concrete042A', 'Grass004', 'Gravel023']  # the layer numbers in scan.gdshaderinc
FLAT = [60, 40, 120, 90, 40, 40]  # blotches wider than this many pixels are evened out, or the tiling shows from the air
src, out = Path(sys.argv[1]), Path(__file__).resolve().parent.parent / 'godot/assets'; N = 1024
def load(name, kind, mode):
    f = next((src / name).glob(f'*_{kind}.jpg')); return np.asarray(Image.open(f).convert(mode).resize((N, N), Image.LANCZOS), np.float32) / 255
tint, bump = [], []
for name, wide in zip(SETS, FLAT):
    c = load(name, 'Color', 'RGB') ** 2.2; slow = np.stack([gaussian_filter(c[..., i], wide, mode='wrap') for i in range(3)], -1)
    r = c / np.maximum(slow, 1e-4); r /= r.mean((0, 1)); tint.append(np.sqrt(np.clip(r / 4, 0, 1)))
    n = load(name, 'NormalGL', 'RGB'); bump.append(np.dstack([n[..., 0], n[..., 1], load(name, 'Roughness', 'L')]))
    print(name, 'spread', round(float(r.std()), 3))
for a, f in ((tint, 'scan_tint.jpg'), (bump, 'scan_bump.jpg')):
    Image.fromarray((np.concatenate(a) * 255 + .5).astype(np.uint8)).save(out / f, quality=93, subsampling=0); print(f, (out / f).stat().st_size // 1024, 'KB')
