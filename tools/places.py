"""Put an area's real stores on its real walls, from Overture Maps places (open data, updated monthly).

Run after tools/osm.py and tools/overture.py: uvx --with duckdb python tools/places.py --area brookswood [--rows cache.json]
Keeps storefronts only (no realtors, trades, cash machines or people's names), drops listings nobody has confirmed lately,
and gives each a spot on a wall that faces a car park or a road. Writes pois as [x, z, kind, name, out x, out z] into
site/data and godot/data; props.gd hangs a sign flat on the wall. Map (OSM) entries already there win over Overture's.
"""
import argparse, json, math, pathlib, re, sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "tools"))
from osm import AREAS  # noqa: E402

RELEASE = "2026-12-16.0"
KIND = {"restaurant": "restaurant", "casual_eatery": "restaurant", "food_service": "fast_food", "fast_food_restaurant": "fast_food", "coffee_shop": "cafe", "cafe": "cafe",
        "bakery": "cafe", "brewery": "bar", "bar": "bar", "pub": "pub", "pharmacy_and_drug_store": "pharmacy", "bank_or_credit_union": "bank", "convenience_store": "convenience",
        "food_and_beverage_store": "shop", "grocery_store": "grocery", "personal_or_beauty_service": "beauty", "wellness_service": "beauty", "animal_and_pet_store": "shop",
        "animal_or_pet_service": "vet", "flowers_and_gifts_store": "shop", "discount_store": "shop", "fashion_and_apparel_store": "clothes", "specialty_store": "shop",
        "arts_crafts_and_hobby_store": "shop", "hardware_home_and_garden_store": "shop", "vision_or_eye_care_clinic": "shop", "dental_clinic": "dentist", "laundry_service": "shop",
        "library": "library", "tutoring_service": "shop", "walk_in_clinic": "clinic", "physical_medicine_and_rehabilitation": "clinic", "specialty_school": "shop"}
NOT = re.compile(r"\b(dr|md|m\.d|realtor|construction|contracting|enterprises|plumbing|heating|atm|abbotsford|mobile|inc|holdings|club|obedience|mccaf[eé]|dds|denture|denturist|makeup|artistry|merchant|advisors?|svc|vocational|engineered|repairs?|insulation|import|at \d+.*)\b|\.com|\btest\b", re.I)
GONE = re.compile(r"^(bombay|bed bath|addition elle|the cash store|payless|sears|zellers|target|pier 1|robins donuts|melanie lyne|rw ?(&|and) ?co)", re.I)   # chains that have closed here since the map was drawn
FIRST = {w.strip().lower() for w in open("/usr/share/dict/propernames")}; WORDS = {w.strip() for w in open("/usr/share/dict/words") if w[0].islower()}


def person(name):
    """Somebody's own name, alone, after a dash or in front of their trade: real people never go on a sign in the game."""
    for part in re.split(r"\s+[-–/]\s+", name):
        t = part.split()
        if len(t) == 2 and all(re.fullmatch(r"[A-Z][a-z]+", x) for x in t) and any(x.lower() in FIRST for x in t): return True
        if len(t) > 2 and t[0].lower() in FIRST and re.fullmatch(r"[A-Z][a-z]+", t[1]) and t[1].lower() not in WORDS: return True
    return False


COMMON = {"the", "and", "of", "ltd", "langley", "brookswood", "store", "shop", "studio", "clinic", "centre", "center", "restaurant", "house", "pizza", "salon", "bank", "royal"}
STEP = 6.5   # metres of wall a store gets


def words(n): return {w for w in re.findall(r"[a-z0-9]+", n.lower().replace("'", "").replace("’", "")) if w not in COMMON and len(w) > 2}


def same(a, b):
    """One business listed twice: near each other and sharing a telling word, or a liquor store beside a liquor store."""
    if len(words(a[3])) > 1 and a[3].lower() == b[3].lower() and math.dist(a[:2], b[:2]) < 400: return True   # a shop that moved down the road, not a chain
    return math.dist(a[:2], b[:2]) < 90 and (words(a[3]) & words(b[3]) or a[3].lower() == b[3].lower())


def slots(data):
    """Every stretch of wall a store could have: [x, z, out x, out z, building], on walls facing a car park or a road."""
    def inside(p, x, z):
        hit = False
        for (ax, az), (bx, bz) in zip(p, p[1:] + p[:1]):
            if (az > z) != (bz > z) and x < (bx - ax) * (z - az) / (bz - az) + ax: hit = not hit
        return hit
    segs = [(a, b, float(r.get("w", 5)) / 2) for r in data["roads"] if r.get("k") not in ("footway", "path", "cycleway", "steps") for a, b in zip(r["p"], r["p"][1:])]
    def road(x, z):
        best = 99.0
        for (ax, az), (bx, bz), hw in segs:
            if min(ax, bx) - 15 > x or max(ax, bx) + 15 < x or min(az, bz) - 15 > z or max(az, bz) + 15 < z: continue
            l = (bx - ax) ** 2 + (bz - az) ** 2; t = 0 if l == 0 else max(0, min(1, ((x - ax) * (bx - ax) + (z - az) * (bz - az)) / l))
            best = min(best, math.hypot(x - ax - t * (bx - ax), z - az - t * (bz - az)) - hw)
        return best
    out = []
    for i, b in enumerate(data["buildings"]):
        p = b["p"]; area = sum(a[0] * c[1] - c[0] * a[1] for a, c in zip(p, p[1:] + p[:1])) / 2
        if abs(area) < 90: continue
        for a, c in zip(p, p[1:] + p[:1]):
            l = math.dist(a, c)
            if l < 5: continue
            u = ((c[0] - a[0]) / l, (c[1] - a[1]) / l); o = (u[1], -u[0]) if area > 0 else (-u[1], u[0]); n = max(1, int(l / STEP))
            for k in range(n):
                s = l * (k + .5) / n; x, z = a[0] + u[0] * s, a[1] + u[1] * s; fx, fz = x + o[0] * 5, z + o[1] * 5
                if any(inside(q, fx, fz) for q in data["lots"]) or road(fx, fz) < 4: out.append([round(x, 1), round(z, 1), round(o[0], 2), round(o[1], 2), i])
    return out


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--area", choices=AREAS, required=True); ap.add_argument("--conf", type=float, default=.75, help="how sure Overture must be; a town centre needs .9 or so, it lists every shop that ever was"); ap.add_argument("--rows", help="cache file for the Overture query (reused when present)")
    args = ap.parse_args(); (lat0, lon0), (s, w, n, e) = AREAS[args.area]
    cache = pathlib.Path(args.rows) if args.rows else None
    if cache and cache.exists(): rows = json.loads(cache.read_text())
    else:
        import duckdb
        db = duckdb.connect(); db.execute("INSTALL spatial; LOAD spatial; INSTALL httpfs; LOAD httpfs; SET s3_region='us-west-2';")
        rows = db.execute(f"""SELECT names.primary, basic_category, confidence, ST_Y(geometry), ST_X(geometry), addresses[1].freeform, operating_status, sources[1].dataset, sources[1].update_time::VARCHAR
            FROM read_parquet('s3://overturemaps-us-west-2/release/{RELEASE}/theme=places/type=place/*', hive_partitioning=1)
            WHERE bbox.xmin BETWEEN {w} AND {e} AND bbox.ymin BETWEEN {s} AND {n}""").fetchall()
        if cache: cache.write_text(json.dumps(rows))
    kx = math.cos(math.radians(lat0)) * 111320
    path = ROOT / "site/data" / f"{args.area}.json"; data = json.loads(path.read_text())
    osm = data.get("places") or [p[:4] for p in data["pois"]]  # the map's own, kept so a second run starts from the same place
    osm = [p for p in osm if not GONE.search(p[3]) and not person(p[3])]; new = []
    for name, cat, conf, lat, lon, addr, status, _, when in sorted(rows, key=lambda r: -r[2]):
        kind = KIND.get(cat); when = when or ""
        if not kind or conf < args.conf or status in ("closed", "permanently_closed", "temporarily_closed") or NOT.search(name) or GONE.search(name) or person(name) or not addr: continue
        if when < ("2025-06" if conf < .99 else "2024-06"): continue
        if kind == "beauty" and re.search(r"hair|barber|cuts", name, re.I): kind = "barber"
        if kind == "shop" and re.search(r"\bfoods\b|grocer|market", name, re.I): kind = "grocery"
        q = [round((lon - lon0) * kx, 1), round(-(lat - lat0) * 110540, 1), kind, re.split(r"\s+-\s+|,\s", name.strip())[0]]
        if not any(same(q, p) for p in osm + new): new.append(q)
    free = slots(data); out = []; lost = []; homes = []
    def size(i): q = data["buildings"][i]["p"]; return abs(sum(a[0] * c[1] - c[0] * a[1] for a, c in zip(q, q[1:] + q[:1]))) / 2
    for p in osm + new:
        best = min(((math.dist(p[:2], f[:2]), i) for i, f in enumerate(free)), default=(99, -1))
        if best[0] > 45: lost.append(p[3]); continue
        f = free[best[1]]
        if p not in osm and size(f[4]) < 260 and sum(math.dist(p[:2], q[:2]) < 120 for q in osm + new) < 3: homes.append(p[3]); continue   # alone and in a house: someone's business at home
        free = [g for g in free if math.dist(g[:2], f[:2]) > STEP * .7]  # some buildings are on the map twice
        out.append([f[0], f[1], p[2], p[3], f[2], f[3]])
        if p[2] in ("grocery", "pharmacy") and len(p[3]) < 22: free = [g for g in free if g[4] != f[4] or math.dist(g[:2], f[:2]) > STEP * 1.6]  # an anchor store: room either side
    data["places"] = osm; data["pois"] = out
    path.write_text(json.dumps(data, separators=(",", ":"), ensure_ascii=False))
    game = ROOT / "godot/data" / f"{args.area}.json"; g = json.loads(game.read_text()); g["pois"] = out; game.write_text(json.dumps(g, separators=(",", ":"), ensure_ascii=False))
    assert all(len(p) == 6 and abs(math.hypot(p[4], p[5]) - 1) < .02 for p in out) and len({(p[0], p[1]) for p in out}) == len(out), "every store has its own wall"
    print(f"{len(osm)} on the map already, {len(new)} new, {len(out)} on walls, no wall near: {lost}, run from a house: {homes}")
    for p in out: print(p[2], "|", p[3], "|", p[0], p[1])


# What Joshua, who grew up there, says the listings get wrong: closed, renamed, or on the wrong bit of wall. (x east, z south)
FIX = {"brookswood": {
    "gone": ["Petfude.ca", "The Diligent Diva", "Petfare", "Pharmacy Care Clinic"],
    "name": {"Great Canadian Dollar Store": "Dollarama"},
    "at": {"McDonald's": (-129.2, -90), "Brookswood Brewing Company": (-129.2, -82), "Vape Street": (-131, -74),   # north to south
           "Bosley's": (-15.7, -84), "Brookswood Nail Salon": (-16.3, -70), "Presto Cleaners": (-16.6, -63),        # Presto beside Starbucks
           "Smile365 Dental": (161, 74), "Belle en Rose Skin Studio": (161, 80), "Belmont Physiotherapy and Health Clinic": (165, 88)},   # the 40 Avenue end
    "tall": {"Belmont Centre": 13.5}}}   # shops at the street, three floors of flats over them


def fix(area):
    f = FIX[area]
    for folder in ("site", "godot"):
        path = ROOT / folder / "data" / f"{area}.json"; d = json.loads(path.read_text())
        d["pois"] = [p for p in d["pois"] if p[3] not in f["gone"]]
        for p in d["pois"]:
            p[3] = f["name"].get(p[3], p[3])
            if p[3] in f["at"]: p[0], p[1] = f["at"][p[3]]; p[4:] = [-1.0, 0.0] if p[0] > 0 or p[0] > -50 else [1.0, 0.0]
        for b in d["buildings"]:
            if b.get("n") in f["tall"]: b["h"] = f["tall"][b["n"]]
        names = [p[3] for p in d["pois"]]; assert all(n in names for n in f["at"]) and not any(n in names for n in f["gone"])
        path.write_text(json.dumps(d, separators=(",", ":"), ensure_ascii=False))


assert all(map(person, ["Maureen Perry", "Clinic - Maureen Perry", "Rhianna Michael - Terra Casa", "Richard Vega Tattoo Studio"])) and not any(map(person, ["Jim's Pizzeria", "Red Swan Pizza", "Langley Barber Shop"]))
if __name__ == "__main__":
    if sys.argv[1:2] == ["--fix"]: fix(sys.argv[2])   # just the corrections
    else:
        main()
        area = sys.argv[sys.argv.index("--area") + 1] if "--area" in sys.argv else ""
        if area in FIX: fix(area)
