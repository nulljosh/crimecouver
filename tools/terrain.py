"""The real mountains round the Lower Mainland, for the skyline (godot/scripts/terrain.gdshader).
Reads the open terrain tiles on AWS (Mapzen/Tilezen: SRTM, NRCan CDEM and others, credited in credits.gd) and writes
godot/assets/terrain.bin: heights in metres as half floats, gzipped, north row first.
Run: uvx --with pillow --with numpy python tools/terrain.py"""
import gzip, io, math, sys, urllib.request
from pathlib import Path
import numpy as np
from PIL import Image

WEST, EAST, SOUTH, NORTH, W, H = -123.75, -121.30, 48.65, 49.75, 1188, 816  # keep in step with props._mountains()
Z = 10
OUT = Path(__file__).resolve().parent.parent / 'godot/assets/terrain.bin'

def px(lon, lat):
    n = 256 * 2 ** Z; r = np.radians(lat)
    return (lon + 180) / 360 * n, (1 - np.log(np.tan(r) + 1 / np.cos(r)) / math.pi) / 2 * n

x0, y0 = (int(v // 256) for v in px(WEST, NORTH)); x1, y1 = (int(v // 256) for v in px(EAST, SOUTH))
big = np.zeros(((y1 - y0 + 1) * 256, (x1 - x0 + 1) * 256), np.float32)
for ty in range(y0, y1 + 1):
    for tx in range(x0, x1 + 1):
        b = urllib.request.urlopen(f'https://s3.amazonaws.com/elevation-tiles-prod/terrarium/{Z}/{tx}/{ty}.png').read()
        a = np.asarray(Image.open(io.BytesIO(b)).convert('RGB'), np.float32)
        big[(ty - y0) * 256:(ty - y0 + 1) * 256, (tx - x0) * 256:(tx - x0 + 1) * 256] = a[..., 0] * 256 + a[..., 1] + a[..., 2] / 256 - 32768
lon = np.linspace(WEST, EAST, W); lat = np.linspace(NORTH, SOUTH, H)
gx, gy = px(*np.meshgrid(lon, lat)); gx -= x0 * 256 + .5; gy -= y0 * 256 + .5
gx = np.clip(gx, 0, big.shape[1] - 2); gy = np.clip(gy, 0, big.shape[0] - 2); ix, iy = gx.astype(int), gy.astype(int); fx, fy = gx - ix, gy - iy
h = (big[iy, ix] * (1 - fx) + big[iy, ix + 1] * fx) * (1 - fy) + (big[iy + 1, ix] * (1 - fx) + big[iy + 1, ix + 1] * fx) * fy
h = np.maximum(np.round(h / 2) * 2, 0)
OUT.write_bytes(gzip.compress(h.astype('<f2').tobytes(), 9))

def top(lo, la, r=12):
    c, w = int((lo - WEST) / (EAST - WEST) * (W - 1)), int((NORTH - la) / (NORTH - SOUTH) * (H - 1)); return h[w - r:w + r, c - r:c + r].max()
for name, lo, la, real in [('Grouse', -123.082, 49.386, 1231), ('Seymour', -122.940, 49.393, 1449), ('Baker', -121.813, 48.777, 3286), ('Golden Ears', -122.510, 49.360, 1716)]:
    t = top(lo, la); print(name, t, 'real', real); assert abs(t - real) < 130, name
print(OUT, OUT.stat().st_size // 1024, 'KB')
