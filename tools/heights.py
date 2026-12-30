"""Real building heights for the Vancouver maps, from the city's own measured footprints (LiDAR, 2009).
OpenStreetMap leaves most buildings without a height, so ours stood at a flat 9 m. Where a footprint we have is still 9 m
and the city measured a building there, it takes the measured one. Heights OSM or Overture gave are left alone: towers
have gone up since 2009.
Data: City of Vancouver, "Building footprints 2009", Open Government Licence - Vancouver (credited in credits.gd).
Run: python3 tools/heights.py [heights.csv]   then python3 tools/godot_data.py"""
import csv, io, json, sys, urllib.request
from collections import defaultdict
from pathlib import Path

URL = ('https://opendata.vancouver.ca/api/explore/v2.1/catalog/datasets/building-footprints-2009/exports/csv'
       '?select=hgt_agl,avght_m,maxht_m,rooftype,area_m2,geo_point_2d&delimiter=%2C')
AREAS = ['downtown', 'kits', 'vancouver']
CELL = 25.0

def inside(p, ring):
    x, y = p; hit = False; j = len(ring) - 1
    for i in range(len(ring)):
        (xi, yi), (xj, yj) = ring[i], ring[j]
        if (yi > y) != (yj > y) and x < (xj - xi) * (y - yi) / (yj - yi) + xi: hit = not hit
        j = i
    return hit

def area(ring): return abs(sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(ring, ring[1:] + ring[:1]))) / 2

def fill(d, rows):
    """Set h on the 9 m buildings of map d from rows of (lat, lon, height, area). Returns how many changed."""
    la0, lo0 = d['origin']; grid = defaultdict(list); n = 0
    for la, lo, h, a in rows:
        x, z = (lo - lo0) * 72614, -(la - la0) * 111200; grid[int(x // CELL), int(z // CELL)].append((x, z, h, a))
    for b in d['buildings']:
        if b['h'] != 9: continue
        xs, zs = [q[0] for q in b['p']], [q[1] for q in b['p']]
        got = [m for gx in range(int(min(xs) // CELL), int(max(xs) // CELL) + 1) for gz in range(int(min(zs) // CELL), int(max(zs) // CELL) + 1)
               for m in grid.get((gx, gz), []) if inside(m[:2], b['p'])]
        if not got:  # drawn a little apart: ours stands in the middle of a measured one
            cx, cz = sum(xs) / len(xs), sum(zs) / len(zs); kx, kz = int(cx // CELL), int(cz // CELL)
            got = [m for gx in (kx - 1, kx, kx + 1) for gz in (kz - 1, kz, kz + 1) for m in grid.get((gx, gz), []) if (m[0] - cx) ** 2 + (m[1] - cz) ** 2 < m[3] * 0.25]
        got = [m for m in got if m[2] < 2.2 * min(m[3], area(b['p'])) ** 0.5]  # a chimney, or a bridge passing over
        got = [m for m in got if m[3] > area(b['p']) * 0.25]  # a shed's height isn't the house's
        if got: b['h'] = round(min(max(max(got, key=lambda m: m[3])[2], 3), 200), 1); n += 1
    return n

def sheds(d):
    """Garages and sheds nobody measured: a small footprint is one storey, not 9 m."""
    small = [b for b in d['buildings'] if b['h'] == 9 and area(b['p']) < 75]
    for b in small: b['h'] = 3.2
    return len(small)

if __name__ == '__main__':
    sq = {'origin': [49.0, -123.0], 'buildings': [{'p': [[0, 0], [10, 0], [10, 10], [0, 10]], 'h': 9}, {'p': [[50, 50], [60, 50], [60, 60]], 'h': 9}]}
    assert fill(sq, [(49 - 5 / 111200, -123 + 5 / 72614, 14.2, 100)]) == 1 and [b['h'] for b in sq['buildings']] == [14.2, 9]
    raw = Path(sys.argv[1]).read_bytes() if len(sys.argv) > 1 else urllib.request.urlopen(URL).read()
    rows = []
    for r in csv.DictReader(io.StringIO(raw.decode('utf-8-sig'))):
        try: la, lo = map(float, r['geo_point_2d'].split(',')); rows.append((la, lo, min(float(r['avght_m'] or r['hgt_agl']), float(r['hgt_agl'] or r['avght_m'])), float(r['area_m2'])))
        except ValueError: pass
    print(len(rows), 'measured buildings')
    for f in sorted((Path(__file__).resolve().parent.parent / 'site/data').glob('*.json')):
        d = json.loads(f.read_text())
        if 'buildings' not in d or d.get('scale', 1) != 1 or f.stem == 'corridor': continue
        was = sum(b['h'] == 9 for b in d['buildings']); n = fill(d, rows) if f.stem in AREAS else 0; m = sheds(d)
        if n + m: f.write_text(json.dumps(d, separators=(',', ':'))); print(f.stem, was, 'at 9 m,', n, 'measured,', m, 'garages')
