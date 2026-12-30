"""Seawall, the Crimecouver typeface, in two cuts drawn from the same skeletons:
  Seawall       heavy and narrow, capitals only (lowercase maps to them): wordmark, titles, tags, shop signs
  Seawall Text  medium, upper and lower case: everything you read in a sentence
Every glyph is a few strokes. The pen does what a type designer does by hand: level strokes a little thinner than upright
ones, arches that thin out where they leave a stem, ends cut level or upright, round letters a hair taller than flat ones.
Spacing is optical: kerning() measures the white between every pair of shapes.
A character that isn't here (a star, say) falls back to the system font.
Run: uvx --with shapely --with fonttools python tools/make_font.py  ->  brand/ and godot/assets/ Seawall.ttf, SeawallText.ttf"""
import math, pathlib, shutil, unicodedata
from fontTools.feaLib.builder import addOpenTypeFeaturesFromString
from fontTools.fontBuilder import FontBuilder
from fontTools.pens.ttGlyphPen import TTGlyphPen
from shapely import affinity
from shapely.geometry import LinearRing, LineString, MultiPolygon, Point, Polygon, box
from shapely.geometry.polygon import orient
from shapely.ops import unary_union
from font_glyphs import ASC, CAP, DESC, OVER, XH, Shape, glyphs

ROOT = pathlib.Path(__file__).resolve().parents[1]
def stroke(s, sw, con):
    if isinstance(s, Shape): return Polygon(s)
    k, thin, fix = getattr(s, "k", 1.0), getattr(s, "thin", (1, 1)), getattr(s, "ends", True)
    H = sw * k / 2; pts = [(x, y * con) for x, y in s]
    back = lambda g: affinity.scale(g, 1, 1 / con, origin=(0, 0))
    if len(pts) > 8 and math.dist(pts[0], pts[-1]) < 1: return back(LinearRing(pts[:-1]).buffer(H, join_style=2, mitre_limit=6))
    parts = []
    for turn in (0, 1):
        pts.reverse(); (x2, y2), (x, y) = pts[-2], pts[-1]; d = math.dist(pts[-1], pts[-2]); dx, dy = (x - x2) / d, (y - y2) / d
        if fix is False or (isinstance(fix, tuple) and not fix[turn]): continue
        if abs(dx) < .02:
            if d > 24 or d < 1: pts[-1] = (x, y + math.copysign(H, dy))   # upright end: cut square, half a level stroke further on
        elif abs(dy) > .08:                                                   # slanted end: cut it level, or upright when it runs mostly level
            L = LineString(pts); tail = min(H * 2.1, L.length * .45); cut = L.length - tail
            keep = [p for p in pts if L.project(Point(p)) < cut - 1]; at = L.interpolate(cut).coords[0]
            rest = [p for p in pts if L.project(Point(p)) > cut + 1]
            e = (x + dx * H * 5, y + dy * H * 5); piece = LineString([L.interpolate(cut - 2).coords[0], at, *rest, e]).buffer(H, cap_style=2, join_style=2, mitre_limit=8)
            if abs(dy) > .42: piece = piece.intersection(box(-3000, y - 3000, 3000, y) if dy > 0 else box(-3000, y, 3000, y + 3000))
            else: piece = piece.intersection(box(x - 3000, -3000, x, 3000) if dx > 0 else box(x, -3000, x + 3000, 3000))
            parts.append(piece); pts = [*keep, at]
    if thin != (1, 1):
        L = LineString(pts); n = max(8, round(L.length / 8)); a, b = [], []
        for i in range(n + 1):
            u = i / n * L.length; p, q = L.interpolate(max(0, u - 1.5)).coords[0], L.interpolate(min(L.length, u + 1.5)).coords[0]; x, y = L.interpolate(u).coords[0]
            l = math.dist(p, q); nx, ny = -(q[1] - p[1]) / l, (q[0] - p[0]) / l; w = H
            for t, far in ((thin[0], u), (thin[1], L.length - u)):
                v = min(1, far / (sw * 1.75)); w *= t + (1 - t) * v * v * (3 - 2 * v)
            a.append((x + nx * w, y + ny * w)); b.append((x - nx * w, y - ny * w))
        parts.append(Polygon(a + b[::-1]).buffer(0))
    else: parts.append(LineString(pts).buffer(H, cap_style=2, join_style=2, mitre_limit=6))
    return back(unary_union([p.buffer(.05) for p in parts]))


FREE = set("★☆●▸,;/$()[]_@gjpqyçÉ#|¡")                 # may leave the band between the baseline and the top
FLAT = set("AVWMNXYZKvwxz147")                      # points and corners cut exactly on the lines


def outline(width, strokes, ch, sw, con, side):
    marks = [stroke(s, sw, con) for s in strokes if getattr(s, "mark", False)]
    u = unary_union([stroke(s, sw, con) for s in strokes if not getattr(s, "mark", False)]); ch = unicodedata.normalize("NFD", ch)[0]
    o = 0 if ch in FLAT else OVER + 1; top = XH if ch in "vwxz" else ASC + 12 if ch.islower() else CAP
    if ch == "y": u = u.intersection(box(-400, DESC, width + 400, XH))
    if ch not in FREE: u = u.intersection(box(-400, -o, width + 400, top + o))
    if ch == "4": u = u.intersection(box(0, 0, width, CAP))
    u = unary_union([u, *marks]).buffer(.6, join_style=2).buffer(-.6, join_style=2).simplify(.22); u = affinity.translate(u, side - u.bounds[0]); pen = TTGlyphPen(None)
    for p in (u.geoms if isinstance(u, MultiPolygon) else [u]):
        if p.area < 60: continue
        p = orient(p, sign=-1.0)
        for ring in [p.exterior, *(r for r in p.interiors if Polygon(r).area > 60)]:
            pts = [(round(x), round(y)) for x, y in ring.coords[:-1]]
            pen.moveTo(pts[0]); [pen.lineTo(q) for q in pts[1:]]; pen.closePath()
    return pen.glyph(), u


# How much of the standard side space each shape wants, left and right: upright stems all of it, bowls less, open or slanted sides least.
def sides(c):
    base = unicodedata.normalize("NFD", c)[0]
    if c != base and base == "i": return .7, .7
    left = .28 if base in "AVWYTXvwyxftJj74" else .7 if base in "OCGQ0689S235oecdqgsaz" else .8 if base in ".,-'’‘“”\"" else 1.0
    right = .28 if base in "AVWYTXvwyxkKRFLrft7" else .5 if base in "ECPecsz2" else .7 if base in "OQDB0689S35obp" else .8 if base in ".,-'’‘“”\"" else 1.0
    return left, right


def kerning(ink, adv, side):
    """Optical kerning. The white between two letters, measured in level slices, should be the same for every pair as it is
    between two uprights. Deep gaps (under a T, inside an L) only count up to `deep`: the eye doesn't see further in."""
    ys = range(20, 730, 30); deep = side * 3.6; edge = {}
    for c, u in ink.items():
        l, r = [], []
        for y in ys:
            cut = u.intersection(LineString([(-900, y), (2500, y)])); b = None if cut.is_empty else cut.bounds
            l.append(b[0] if b else None); r.append(adv[c] - b[2] if b else None)
        edge[c] = (l, r)
    def white(a, b):
        up = sum(1 for c in (a, b) if c.isupper() or c.isdigit()); tot = wt = 0; near = 9999
        for y, r, l in zip(ys, edge[a][1], edge[b][0]):
            w = 1.0 if y < XH or up == 2 else .5 if up else .2   # what stands above the small letters matters less between small letters
            g = deep if r is None or l is None else r + l
            if r is not None and l is not None: near = min(near, g)
            tot += w * min(max(g, 0), deep); wt += w
        return tot / wt, near
    out = []; caps, small = white("H", "H")[0], white("n", "n")[0] if "n" in ink else 0
    round_ = .5 * (white("O", "O")[0] - caps)                    # two bowls may sit a touch looser than two stems
    for a in ink:
        for b in ink:
            letters = a.isalnum() and b.isalnum()
            if not letters and not (a in ".,'’”)!?" or b in ".,'’”)!?" or a in "“(-$" or b in "-"): continue
            if not a.isalnum() and not b.isalnum(): continue
            w, near = white(a, b); goal = (small if a.islower() and b.islower() and small else caps) + round_ + side * .12
            k = max((goal - w) * (.35 if a.isdigit() and b.isdigit() else .85), side * (1.12 if letters else 1.6 if a.isdigit() or b.isdigit() else 1.25) - near, -side * 2.4)   # never closer than about half a normal gap
            if not letters and not (a.isdigit() or b.isdigit()): k = min(k, 0)
            k = round(min(k, side * .5))
            if abs(k) >= 4: out.append((a, b, k))
    return out


def build(family, sw, wide, con, side, space, lower):
    G = glyphs(sw, wide, con, lower); names = {c: "uni%04X" % ord(c) for c in G}; order = [".notdef", "space", *names.values()]
    glyf = {".notdef": TTGlyphPen(None).glyph(), "space": TTGlyphPen(None).glyph()}; adv = {".notdef": 500, "space": space}; ink = {}
    for c, (w, st) in G.items():
        l, r = sides(c); glyf[names[c]], ink[c] = outline(w, st, c, sw, con, side * l); adv[names[c]] = round(ink[c].bounds[2] + side * r)
    cmap = {32: "space", 160: "space", **{ord(c): names[c] for c in G}}
    if not lower: cmap.update({ord(c.lower()): names[c] for c in G if c.isalpha()})
    fb = FontBuilder(1000, isTTF=True); fb.setupGlyphOrder(order); fb.setupCharacterMap(cmap); fb.setupGlyf(glyf)
    for n in order: fb.font["glyf"][n].recalcBounds(fb.font["glyf"])
    fb.setupHorizontalMetrics({n: (adv[n], getattr(fb.font["glyf"][n], "xMin", 0) or 0) for n in order}); fb.setupHorizontalHeader(ascent=930, descent=-250)
    ps = family.replace(" ", "")
    fb.setupNameTable({"familyName": family, "styleName": "Regular", "uniqueFontIdentifier": ps + "-Regular-2.0", "fullName": family, "psName": ps + "-Regular", "version": "Version 2.000", "copyright": "Copyright 2026 Joshua Trommel. Made for Crimecouver."})
    fb.setupOS2(sTypoAscender=930, sTypoDescender=-250, usWinAscent=930, usWinDescent=250, sxHeight=XH, sCapHeight=CAP, achVendID="JTVV"); fb.setupPost()
    pairs = kerning(ink, {c: adv[names[c]] for c in ink}, side)
    addOpenTypeFeaturesFromString(fb.font, "feature kern {\n" + "".join(f"  pos {names[a]} {names[b]} {k};\n" for a, b, k in pairs) + "} kern;")
    out = ROOT / "brand" / (ps + ".ttf"); fb.save(out); shutil.copy(out, ROOT / "godot/assets" / out.name); print("wrote", out, len(G), "glyphs", len(pairs), "kerned pairs", out.stat().st_size // 1024, "KB")


if __name__ == "__main__":
    build("Seawall", 148, 404, 1.2, 34, 190, False)
    build("Seawall Text", 94, 452, 1.15, 56, 238, True)
