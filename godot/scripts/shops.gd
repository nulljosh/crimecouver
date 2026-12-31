extends Node3D
const Driver := preload("res://scripts/driver.gd")
## Money and shops (4.0). Every town map has a gun store and a respray, and bodies drop a little cash.
## The gun store (a made-up chain) stands where the map has a real one, else a pawn shop, else a shopfront near the middle of town;
## its door ring sits on the sidewalk in front. Stand in the ring on foot and the counter opens: 1 to 6 buy,
## step out and it closes. The respray is a paint bay on a street nearby: sit in it in a car for a second and
## $100 buys new paint, a fixed car and no stars, unless a cruiser is close enough to watch you go in.
## Corner stores (24/7, green $ on the map): up to 10 per town at real grocery and pharmacy spots. Press E (CAR on
## a phone) in the doorway ring for a hold-up: the alarm is a star, the till pays out over 8 s while you stay in the
## door, and walking off early keeps what you have. 2 stars after. Each store is cleaned out for 10 game minutes.
## On a phone the counter rows are tapped (touch.gd hands taps to tap()).
## Safehouses: each hero's home (downtown, where they start; other towns, one near the middle), a white HOME ring
## and a GARAGE pad on the street beside it. Walk in with no stars: the game saves, health tops up, and a car parked
## on the pad is kept in the save (kind, paint, upgrades) and waits there next time. The respray also sells upgrades
## while you sit in the bay: engine (two levels, +15% top speed and +25% pickup each) and armour plating (half damage).

const Slice := preload("res://scripts/slice.gd")
const GOODS := [["smg", 300], ["shotgun", 500], ["rifle", 1000], ["sniper", 1500], ["launcher", 3000], ["armour", 250]]
const SPRAY := 100
const PAINTS := ["#b3122e", "#0f3d8c", "#e8e8ea", "#1b1c1f", "#2f6f4e", "#c9a227", "#5b2a6e", "#7f8c99"]

var main: Node
var action: Node
var city: Node
var gun_at := Vector2.INF      # the gun store's door ring, on the sidewalk
var gun_name := ""
var spray_at := Vector2.INF    # the middle of the respray bay, on the road
var spray_dir := Vector2.RIGHT
var open := false              # the gun counter is open
var drops := []                # cash on the ground: {at: Vector2, cash: int, node: Node3D (bundles of bills), t: float}
var sprays := 0
var bought := 0
var picked := 0
var _bay_t := 0.0              # seconds the car has sat in the bay
var _bay_done := false         # one respray per visit: drive out to use it again
var _panel: PanelContainer
var _title: Label
var _foot: Label
var _btns: Array[Button] = []
const HOLD := 8.0
var stores := []               # corner stores: {at: Vector2, cool: float (action.clock it reopens), take: int}
var robbing := {}              # the store being held up
var rob_t := 0.0
var rob_cash := 0.0
var robs := 0
const UPGRADES := [["engine_lvl", 800, 2, "Engine"], ["plate", 1200, 1, "Armour plating"]]  # meta, price per level, levels, name
var homes := []                # {at: Vector2 (door ring), pad: Vector2 (garage), dir: Vector2}
var saves := 0
var upgrades := 0
var bay_open := false          # sitting still in the respray bay: the upgrade rows show
var _home_in := true           # one save per visit to the door (true at first: a new game starts in the ring)
var _garage_done := false      # the saved garage car is out on its pad
var _ubtns: Array[Button] = []
var _t := 0.0
## Gas stations (GASTOWN GAS, fictional): up to 3 per town on a clear lot beside a big road. The kiosk is a store
## you can hold up (more cash, 3 stars). The pumps blow up when shot, rammed or caught in a blast, and the one next
## to it goes too; they're back after 120 s.
var gas := []                  # {at: Vector2 (kerb), out: Vector2, store: Dictionary, pumps: [{node, at: Vector3, back: float}]}
const PUMP_BACK := 120.0
var pumps_blown := 0
## Clothes stores (RAIN CITY THREADS, fictional): up to 4 per town at real clothes POIs. Buy a snapback, or go bare.
## A new look with 1 or 2 stars and no cruiser within 60 m loses the cops.
const HATS := [["Navy snapback", "#00205b", 60], ["Green snapback", "#00843d", 60], ["Black snapback", "#1b1c1f", 60], ["Red snapback", "#b3122e", 60], ["White snapback", "#e8e8ea", 60], ["Bare head", "", 0]]
var threads := []              # door rings (Vector2)
var wear_open := false
var dressed := 0
var _cbtns: Array[Button] = []
## Stores you walk into: E in the doorway ring of the gun store, a THREADS, a barber, a cafe or the pawn shop. Each has
## its own room, built when you go in and freed when you leave. It hangs ROOM_Y over the store's own door with the counter
## right above the ring, so everything that reads your map spot (counters, radar, missions, traffic) still has you at
## that address. Walk onto the mat to leave.
const ROOM_Y := 900.0
const LOOK := {  # name, walls, floor, sign (and map icon) colour, the clerk (action.PEDS)
	"guns": ["HOLLOW POINT ARMS", "#4b4f45", "#3b332b", "#ff8a3b", 2],
	"clothes": ["RAIN CITY THREADS", "#e9e4ee", "#b99a78", "#c9a0ff", 6],
	"barber": ["SHORT BACK AND TIDES", "#cfe3e6", "#2c2f36", "#ff6b6b", 5],
	"cafe": ["RAIN CHECK COFFEE", "#7a5a43", "#8f6d4c", "#ffb37a", 1],
	"pawn": ["SECOND CHANCE PAWN", "#6f6a3f", "#4a4038", "#e0c14a", 3],
	"eds": ["ED'S MARKET", "#5b4a6e", "#6b5a45", "#ffb02e", 4],
	"store": ["OPEN LATE", "#dfe4e6", "#b9bdc0", "#5fd35a", 0],
}
const CUTS := [["Pink mohawk", "mohawk", 40], ["Afro", "afro", 60], ["Bowl cut", "bowl", 25], ["Top knot", "knot", 35], ["Your own hair back", "", 0]]  # name, player.HAIR key, price
const CAFE := [["Drip coffee", 15, 4], ["Nanaimo bar", 30, 6], ["Breakfast sandwich", 60, 11]]  # name, health, price; all of them fill stamina
## Ed's in Brookswood: snacks up front, glass at the back, and a man who will not let you leave without a bong.
const EDS := [["Beef jerky, sell by 2019", 8, 6], ["Starter bong", 15, 40], ["The Professor, three feet tall", 25, 120], ["The Gorilla, needs two people", 40, 260]]
const PITCH := ["You look like a man who needs a bong.", "That one? Hand blown. By my cousin. He has one lung.", "Three feet of glass, my friend. Your mother will love it.",
	"You come in, you don't buy? In front of the bongs?", "I have a family. They also sell bongs.", "For you, special price. Same price, but special.",
	"Touch it. No, don't touch it. Buy it, then touch it.", "My doctor has this one. He's not a doctor any more."]
const PAWN := 0.3              # what the pawn shop pays of a gun's price
var parlours := []             # the barbers, cafes and pawn shop: {kind, at: Vector2 (door ring)}
var inside := ""               # the kind of store whose room you're in, "" on the street
var door := Vector2.ZERO       # its door ring
var front := ""                # the kind of store whose doorway you're standing in, from the street
var counter := ""              # inside a barber, cafe or pawn shop, at the counter
var _room: Node3D
var _sbtns: Array[Button] = []

func build(pois: Array) -> void:
	var best = null; var rank := 9; var bd := INF
	for p in pois:  # a real gun store, then a pawn shop, then any shop; the one nearest the middle of town
		var r: int = {"guns": 0, "pawn": 1, "shop": 2}.get(p[2], 9)
		var d := Vector2(p[0], p[1]).length()
		if r < rank or (r == rank and d < bd): rank = r; bd = d; best = p
	var c0: Vector2 = Vector2(best[0], best[1]) if best != null and rank < 9 else city.open_spot(Vector2.ZERO)
	gun_name = "HOLLOW POINT ARMS"  # at a real gun or pawn shop's spot, never under a real business's name
	gun_at = _kerb(c0)
	var pick := Vector2.INF; var pd := INF
	for q: Vector2 in city.road_points_near(gun_at, 450.0):  # the respray: a street spot 120 to 450 m off, closest to 220 m
		var d := absf(q.distance_to(gun_at) - 220.0)
		if q.distance_to(gun_at) > 120.0 and d < pd and not city.blocked(q): pd = d; pick = q
	if pick == Vector2.INF: pick = city.open_spot(gun_at + Vector2(200, 0))
	spray_at = pick; spray_dir = city.drive_dir(pick)
	if spray_dir == Vector2.ZERO: spray_dir = Vector2.RIGHT
	var cand := []
	for p in pois:
		if _is_eds(p): var ea := _kerb(Vector2(p[0], p[1])); parlours.append({"kind": "eds", "at": ea, "cool": 0.0, "take": 380}); _store(ea, "ED'S", Color("#ffb02e")); break
	for p in pois:
		if _is_eds(p): continue
		if p[2] in ["grocery", "pharmacy", "convenience"]: cand.append(Vector2(p[0], p[1]))
	cand.sort_custom(func(x: Vector2, y: Vector2): return x.length() < y.length())
	for q: Vector2 in cand:  # nearest the middle of town first, 150 m apart, clear of the gun store
		if Slice.due(): await Slice.rest()
		var at := _kerb(q)
		if at.distance_to(gun_at) < 60.0 or at.distance_to(q) > 40.0: continue
		var ok := true
		for st in stores: if st.at.distance_to(at) < 150.0: ok = false
		for q2 in parlours: if q2.at.distance_to(at) < 30.0: ok = false
		if ok: stores.append({"at": at, "cool": 0.0, "take": 150 + absi(hash(Vector2i(at.round()))) % 450}); _store(at)
		if stores.size() >= 10: break
	var cl := []
	for p in pois: if p[2] == "clothes": cl.append(Vector2(p[0], p[1]))
	cl.sort_custom(func(x: Vector2, y: Vector2): return x.length() < y.length())
	for q: Vector2 in cl:  # nearest the middle first, 250 m apart, clear of the gun store and the 24/7s
		if threads.size() >= 4: break
		if Slice.due(): await Slice.rest()
		var at := _kerb(q); var ok := at.distance_to(q) < 40.0 and at.distance_to(gun_at) > 60.0
		for t in threads: if t.distance_to(at) < 250.0: ok = false
		for st in stores: if st.at.distance_to(at) < 30.0: ok = false
		if ok: threads.append(at); _store(at, "THREADS", Color("#c9a0ff"))
	for e in city.big_kerb:  # gas: a clear 11 x 12 m lot behind the kerb, 500 m apart, clear of the other shops
		if gas.size() >= 3: break
		if Slice.due(): await Slice.rest()
		var kp: Vector2 = e[0]; var out: Vector2 = e[1]; var along := out.orthogonal(); var ok := true
		for g in gas: if g.at.distance_to(kp) < 500.0: ok = false
		for st in stores: if st.at.distance_to(kp) < 80.0: ok = false
		if not ok or kp.distance_to(gun_at) < 80.0 or kp.distance_to(spray_at) < 60.0: continue
		for ix in [-5.5, -2.75, 0.0, 2.75, 5.5]:
			for iz in [1.0, 4.0, 7.0, 10.0, 12.5]:
				var q: Vector2 = kp + along * ix + out * iz
				if city.blocked(q) or city.wet(q) or city.road_dist(q, 8.0) < 7.0 or (main.area != "downtown" and city.on_lot(q)): ok = false  # out of town a mapped lot belongs to a real store
		if ok and not (main.area == "brookswood" and kp.length() < 400.0): _gas(kp, out)  # there is no gas station on 40th
	var hp := []
	if main.area == "downtown": for h in main.HEROES: hp.append(main.HEROES[h].at)
	else: hp.append(city.open_spot(Vector2(90, 90)))
	for p: Vector2 in hp:
		if Slice.due(): await Slice.rest()
		var at := _kerb(p); var pad := at; var hd := INF
		for q: Vector2 in city.road_points_near(at, 80.0):
			if q.distance_to(at) > 6.0 and q.distance_to(at) < hd: hd = q.distance_to(at); pad = q
		var dir: Vector2 = city.drive_dir(pad)
		if dir == Vector2.ZERO: dir = Vector2.RIGHT
		homes.append({"at": at, "pad": pad, "dir": dir}); _home(at, pad, dir)
	for w in [["barber", 2, "BARBER"], ["cafe", 2, "COFFEE"], ["pawn", 1, "PAWN"]]:  # at real ones, nearest the middle first; a town with none gets one in some other shopfront
		var left: int = w[1]
		for kind in [w[0], "shop"]:
			if left < int(w[1]): break
			var ps := []
			for p in pois: if p[2] == kind: ps.append(Vector2(p[0], p[1]))
			ps.sort_custom(func(x: Vector2, y: Vector2): return x.length() < y.length())
			for q: Vector2 in ps:
				if left <= 0: break
				if Slice.due(): await Slice.rest()
				var at := _kerb(q)
				if at.distance_to(q) > 40.0 or not _apart(at, w[0]): continue
				parlours.append({"kind": w[0], "at": at}); left -= 1; _store(at, w[2], Color(str(LOOK[w[0]][3])))
	_gun_store(); _bay(); _counter()
	print("shops: ", gun_name, " at ", gun_at.round(), ", respray at ", spray_at.round(), ", ", stores.size(), " corner stores")

func _is_eds(p: Array) -> bool: return p.size() > 3 and "ed's in brook" in String(p[3]).to_lower().replace("’", "'")

## Room for a store's door at `at`: 30 m from every other door, 250 m from another of its kind.
func _apart(at: Vector2, kind: String) -> bool:
	if at.distance_to(gun_at) < 30.0 or at.distance_to(spray_at) < 30.0: return false
	for t in threads: if t.distance_to(at) < 30.0: return false
	for o in stores + homes: if o.at.distance_to(at) < 30.0: return false
	for p in parlours: if p.at.distance_to(at) < (250.0 if p.kind == kind else 30.0): return false
	return true

## The kind and door of the store whose doorway `me` is in, or [].
func _doorway(me: Vector2) -> Array:
	if me.distance_to(gun_at) < 1.6: return ["guns", gun_at]
	for t in threads: if me.distance_to(t) < 1.6: return ["clothes", t]
	for p in parlours: if me.distance_to(p.at) < 1.6: return [p.kind, p.at]
	for st in stores: if me.distance_to(st.at) < 1.6: return ["store", st.at]
	return []

## E in a store's doorway: in you go. True when the press was used (inside a store it does nothing else). With cops
## after you the door stays shut, and E is still for your car.
func go_in() -> bool:
	if inside != "": return true
	if action.car or action.entering or action.dying or action.wanted >= 2 or not robbing.is_empty(): return false
	var d := _doorway(action.here())
	if d.is_empty(): return false
	inside = d[0]; door = d[1]; front = ""; pitch_t = 1.5; pitches = 0; blocked_you = false; _furnish()
	_stand(Vector3(door.x, ROOM_Y + 0.05, door.y + 3.0)); main.player.yaw = 0.0; main.player.pitch = -0.2  # facing the counter (-z)
	if main.player.model: main.player.model.rotation.y = PI + main.player.turn
	action._door(main.player.global_position); main.mark("in_" + inside); _show()
	return true

## What E would do at a counter or a doorway, for the touch screen's button.
func use_label() -> String:
	if inside != "" and not robbing.is_empty() and action.here().y - door.y <= -1.7: return "GRAB"
	if inside in ["store", "eds"] and robbing.is_empty() and not _clerk_down and is_instance_valid(_clerk_n) and main.player.aiming and action.here().distance_to(door) <= 3.2: return "HOLD UP"
	if inside != "" or action.car: return ""
	if action.wanted < 2 and robbing.is_empty() and not _doorway(action.here()).is_empty(): return "GO IN"
	for st in stores + parlours.filter(func(p): return p.has("take")):
		if robbing.is_empty() and action.here().distance_to(st.at) <= 1.6: return "ROB"
	return ""

## Back out to the store's door.
func leave() -> void:
	if inside == "": return
	if inside == "eds" and not blocked_you and pitches >= 2 and robbing.is_empty() and action.wanted == 0:  # he gets between you and the door, once
		blocked_you = true; _stand(Vector3(door.x, ROOM_Y + 0.05, door.y + 2.6)); action._say("EDDIE", "Wait, wait, wait. Where are you going? Half price!"); half_off = true; pitch_t = 4.0; return
	if not robbing.is_empty(): _rob_end()   # out the door with whatever was in the bag
	_shut(); _stand(Vector3(door.x, 0.3, door.y)); main.player.face_open(city); action._door(main.player.global_position)

func _shut() -> void:
	inside = ""; counter = ""; half_off = false; _clerk_n = null; _clerk_ap = null; _clerk_down = false; _hinted = false
	if is_instance_valid(_room): _room.queue_free()
	_room = null

func _stand(at: Vector3) -> void:
	main.player.global_position = at; main.player.velocity = Vector3.ZERO; main.player.reset_physics_interpolation()

## A box in the room, in metres from the spot where you stand at the counter (+x right, +z toward the way out).
func _box(size: Vector3, pos: Vector3, col: Color, solid := true) -> void:
	var bm := BoxMesh.new(); bm.size = size; var m := StandardMaterial3D.new(); m.albedo_color = col; m.roughness = 0.8; bm.material = m
	var mi := MeshInstance3D.new(); mi.mesh = bm; mi.position = pos; _room.add_child(mi)
	if not solid: return
	var sb := StaticBody3D.new(); var cs := CollisionShape3D.new(); var sh := BoxShape3D.new(); sh.size = size; cs.shape = sh; sb.add_child(cs); sb.position = pos; _room.add_child(sb)

func _sign(text: String, size: int, pos: Vector3, col: Color, turn := 0.0) -> void:
	var l := Label3D.new(); l.font = load("res://assets/SeawallText.ttf"); l.font_size = size; l.pixel_size = 0.005; l.text = text; l.modulate = col
	l.position = pos; l.rotation.y = turn; _room.add_child(l)

## The room: a shell, a counter with a clerk behind it, a mat at the way out, then what each kind of store sells. The
## middle aisle (1.4 m either side) stays clear.
func _furnish() -> void:
	var look: Array = LOOK[inside]; var wall := Color(str(look[1])); var trim := Color(str(look[3])); var wood := Color("#5a3b26"); var steel := Color("#9aa3ab"); var dark := Color("#1d1f24")
	_room = Node3D.new(); _room.position = Vector3(door.x, ROOM_Y, door.y); add_child(_room)
	_box(Vector3(9.4, 0.2, 9.9), Vector3(0, -0.1, 1.55), Color(str(look[2]))); _box(Vector3(9.4, 0.2, 9.9), Vector3(0, 3.5, 1.55), Color("#e4e0d8"))
	for x in [-4.6, 4.6]: _box(Vector3(0.2, 3.4, 9.7), Vector3(x, 1.7, 1.55), wall)
	for z in [-3.2, 6.3]: _box(Vector3(9.4, 3.4, 0.2), Vector3(0, 1.7, z), wall)
	_box(Vector3(5.0, 1.0, 0.7), Vector3(0, 0.5, -1.4), wood); _box(Vector3(5.2, 0.06, 0.8), Vector3(0, 1.03, -1.4), trim, false)
	_box(Vector3(1.6, 2.4, 0.06), Vector3(0, 1.2, 6.18), Color("#9fc4d8"), false); _box(Vector3(1.8, 0.02, 1.0), Vector3(0, 0.01, 5.5), dark, false)
	var lamp := OmniLight3D.new(); lamp.position = Vector3(0, 3.0, 1.2); lamp.omni_range = 11.0; lamp.light_energy = 1.5; lamp.light_color = Color("#ffe9cf"); _room.add_child(lamp)
	_clerk(int(look[4]))
	match inside:
		"guns":  # long guns on the wall, crates of rounds, a target
			for i in 4:
				var parts: Array = main.player.GUNS[["shotgun", "rifle", "sniper", "launcher"][i]]; var rack := Node3D.new()
				rack.transform = Transform3D(Basis(Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 1, 0)), Vector3(-2.6 + 1.6 * i, 1.9, -3.0)); _room.add_child(rack)  # barrels to the right
				for g in parts:
					var s: Vector3 = g[1]; var bm := BoxMesh.new(); bm.size = Vector3(s.x * 2.0, s.y, s.x * 2.0) if g[0] == "tube" else s
					var m := StandardMaterial3D.new(); m.albedo_color = Color(str(g[4])); bm.material = m
					var mi := MeshInstance3D.new(); mi.mesh = bm; mi.position = Vector3(0, float(g[2]), float(g[3])); rack.add_child(mi)
			_box(Vector3(0.7, 1.0, 4.0), Vector3(-4.1, 0.5, 2.4), dark)
			for z in [1.0, 2.0, 3.0, 4.0]: _box(Vector3(0.45, 0.3, 0.6), Vector3(-4.1, 1.15, z), Color("#4a5138"), false)
			_box(Vector3(0.05, 1.6, 1.0), Vector3(4.47, 1.7, 2.4), Color("#efe9d6"), false); _box(Vector3(0.05, 0.9, 0.5), Vector3(4.44, 1.6, 2.4), dark, false)
		"clothes":  # two rails of shirts, caps on a shelf
			for x in [-3.7, 3.7]:
				_box(Vector3(0.05, 0.05, 3.4), Vector3(x, 1.6, 2.4), steel, false)
				for z in [0.75, 4.05]: _box(Vector3(0.08, 1.6, 0.08), Vector3(x, 0.8, z), steel)
				for i in 10: _box(Vector3(0.5, 0.75, 0.07), Vector3(x, 1.2, 0.95 + 0.32 * i), Color(PAINTS[(i + (3 if x > 0 else 0)) % PAINTS.size()]), false)
			_box(Vector3(4.4, 0.06, 0.4), Vector3(0, 1.9, -2.9), wood, false)
			for i in 5: _box(Vector3(0.24, 0.14, 0.26), Vector3(-1.6 + 0.8 * i, 2.0, -2.9), Color(str(HATS[i][1])), false)
		"barber":  # chairs facing the mirrors, a bench, the pole
			for z in [1.2, 3.4]:
				_box(Vector3(0.05, 1.2, 1.0), Vector3(-4.47, 1.7, z), Color("#dcecf5"), false); _box(Vector3(0.35, 0.06, 1.2), Vector3(-4.3, 0.95, z), wood, false)
				_box(Vector3(0.65, 0.18, 0.65), Vector3(-3.1, 0.55, z), Color("#a3222b")); _box(Vector3(0.14, 0.8, 0.65), Vector3(-2.75, 0.95, z), Color("#a3222b")); _box(Vector3(0.18, 0.46, 0.18), Vector3(-3.1, 0.23, z), steel, false)
			_box(Vector3(0.6, 0.45, 3.0), Vector3(4.1, 0.225, 2.6), wood)
			for i in 9: _box(Vector3(0.2, 0.15, 0.2), Vector3(3.6, 1.0 + 0.15 * i, -3.0), [Color("#c8102e"), Color.WHITE, Color("#1f4fa3")][i % 3], false)
		"cafe":  # tables and stools, the espresso machine, the pastry case, the board
			for at in [Vector3(-3.1, 0, 1.4), Vector3(-3.1, 0, 4.2), Vector3(3.1, 0, 1.4), Vector3(3.1, 0, 4.2)]:
				_box(Vector3(0.9, 0.05, 0.9), at + Vector3(0, 0.75, 0), wood); _box(Vector3(0.1, 0.75, 0.1), at + Vector3(0, 0.375, 0), dark, false)
				_box(Vector3(0.1, 0.12, 0.1), at + Vector3(0.2, 0.83, 0.1), Color("#f2efe8"), false)
				for z in [-0.8, 0.8]: _box(Vector3(0.4, 0.46, 0.4), at + Vector3(0, 0.23, z), trim)
			_box(Vector3(0.9, 0.5, 0.5), Vector3(-1.7, 1.31, -1.4), steel, false); _box(Vector3(1.0, 0.35, 0.5), Vector3(1.7, 1.23, -1.4), Color("#cfe0e8"), false)
			_box(Vector3(2.0, 1.0, 0.05), Vector3(3.2, 1.8, -3.07), dark, false)
			for i in CAFE.size(): _sign("%s  %s" % [CAFE[i][0], main.ui.dollars(main.dear(CAFE[i][2]))], 28, Vector3(3.2, 2.1 - 0.28 * i, -3.03), Color.WHITE)
		"eds":  # chips and a fridge by the door, then the wall of glass
			for x in [-4.15, 4.15]:
				for y in [0.5, 1.1, 1.7]:
					_box(Vector3(0.6, 0.05, 4.2), Vector3(x, y, 2.5), wood, y < 1.5)
					for i in 7:
						var hue := Color.from_hsv(fmod(0.13 * i + y * 0.37, 1.0), 0.65, 0.8)
						if x < 0.0: _box(Vector3(0.12, 0.26, 0.2), Vector3(x + 0.1, y + 0.16, 0.7 + 0.6 * i), hue, false)   # crisps
						else: _bong(Vector3(x - 0.05, y + 0.03, 0.7 + 0.6 * i), 0.28 + 0.05 * (i % 4), hue)
			for i in 5: _bong(Vector3(-1.9 + 0.95 * i, 1.72, -2.95), 0.42 + 0.12 * (i % 3), Color.from_hsv(0.2 * i, 0.7, 0.9))
			_box(Vector3(5.2, 0.05, 0.4), Vector3(0, 1.7, -2.95), wood, false); _bong(Vector3(1.7, 1.06, -1.4), 0.95, Color("#7be0a0"))
			_sign("GLASS  *  PIPES  *  MILK", 44, Vector3(0, 2.42, -3.07), Color("#8dff9a"))
		"store":  # two aisles and a wall of fridges
			for x in [-3.0, 3.0]:
				_box(Vector3(0.7, 1.3, 3.6), Vector3(x, 0.65, 2.6), steel)
				for y in [0.35, 0.8, 1.3]:
					for i in 8: _box(Vector3(0.78, 0.24, 0.34), Vector3(x, y + 0.1, 1.05 + 0.43 * i), Color.from_hsv(fmod(0.17 * i + y, 1.0), 0.55, 0.75), false)
			for i in 4:
				_box(Vector3(0.06, 2.0, 1.0), Vector3(4.46, 1.2, 0.0 + 1.2 * i), Color("#bfe3ef"), false)
				for y in [0.5, 1.1, 1.7]: _box(Vector3(0.1, 0.26, 0.8), Vector3(4.42, y, 0.0 + 1.2 * i), Color.from_hsv(fmod(0.21 * i + y * 0.5, 1.0), 0.6, 0.7), false)
			_box(Vector3(0.4, 0.3, 0.35), Vector3(-1.2, 1.2, -1.4), dark, false); _box(Vector3(2.6, 0.9, 0.06), Vector3(0, 1.75, -3.05), Color("#3d434b"), false)
		"pawn":  # shelves of other people's things: old TVs, amps, boxes
			for x in [-4.15, 4.15]:
				for y in [0.4, 1.2, 2.0]:
					_box(Vector3(0.6, 0.06, 4.2), Vector3(x, y, 2.5), wood, y < 1.5)
					for i in 5:
						var h := 0.3 + 0.08 * ((i * 3 + int(y * 5.0)) % 4)
						_box(Vector3(0.42, h, 0.5), Vector3(x, y + 0.03 + h * 0.5, 0.8 + 0.85 * i), [dark, steel, Color("#7a4a2b"), Color("#2f4f6e"), Color("#8b2f2a")][(i + int(y * 5.0)) % 5], false)
						if (i + int(y * 5.0)) % 5 == 0: _box(Vector3(0.02, h * 0.7, 0.36), Vector3(x - signf(x) * 0.22, y + 0.03 + h * 0.5, 0.8 + 0.85 * i), Color("#7fa6b8"), false)  # a screen

## Someone behind the counter: a walker model standing still.
var _clerk_n: Node3D
var _take: Label3D   # what's out of the till so far, over the counter

## The clerk's hands in the air, over whatever clip is playing.
class HandsUp extends SkeletonModifier3D:
	var arms := []   # [upper arm, forearm, hand] per side
	func _point(sk: Skeleton3D, bone: int, tip: int, dir: Vector3) -> void:
		var g := sk.get_bone_global_pose(bone); var now := (sk.get_bone_global_pose(tip).origin - g.origin).normalized()
		g.basis = Basis(Quaternion(now, dir.normalized())) * g.basis; sk.set_bone_global_pose(bone, g)
	func _process_modification_with_delta(_dt: float) -> void:
		var sk := get_skeleton()
		if not sk or arms.size() < 2: return
		var up := (sk.global_transform.basis.inverse() * Vector3.UP).normalized()
		var mid := (sk.get_bone_global_pose(arms[0][0]).origin + sk.get_bone_global_pose(arms[1][0]).origin) * 0.5
		for a in arms:
			var out := (sk.get_bone_global_pose(a[0]).origin - mid).normalized()
			_point(sk, a[0], a[1], out + up * 0.25); _point(sk, a[1], a[2], up + out * 0.15)

func hands_up() -> bool:
	return is_instance_valid(_clerk_n) and not _clerk_n.find_children("*", "SkeletonModifier3D", true, false).filter(func(m): return m is HandsUp).is_empty()

func _stick_up() -> void:
	if not is_instance_valid(_clerk_n): return
	_take = Label3D.new(); _take.font = main.ui.body; _take.font_size = 48; _take.pixel_size = 0.004; _take.outline_size = 10; _take.modulate = Color("#8ff08f")
	_take.billboard = BaseMaterial3D.BILLBOARD_ENABLED; _take.position = Vector3(0, 2.15, 0); _clerk_n.add_child(_take)
	var sk: Array = _clerk_n.find_children("*", "Skeleton3D", true, false)
	if sk.is_empty() or hands_up(): return
	var s: Skeleton3D = sk[0]; var h := HandsUp.new()
	for side in [["L", "Left"], ["R", "Right"]]:
		var bone := func(names: Array) -> int:
			for n in names:
				if s.find_bone(n) >= 0: return s.find_bone(n)
			return -1
		var up: int = bone.call(["Bip01 %s UpperArm" % side[0], "%sArm" % side[1]])
		var fore: int = bone.call(["Bip01 %s Forearm" % side[0], "%sForeArm" % side[1]])
		var hand: int = bone.call(["Bip01 %s Hand" % side[0], "%sHand" % side[1]])
		if up >= 0 and fore >= 0 and hand >= 0: h.arms.append([up, fore, hand])
	s.add_child(h)
var _clerk_ap: AnimationPlayer
var pitch_t := 0.0     # Eddie: seconds to his next line
var pitches := 0
var blocked_you := false
var half_off := false

func _bong(at: Vector3, h: float, col: Color) -> void:
	var m := StandardMaterial3D.new(); m.albedo_color = Color(col, 0.55); m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; m.roughness = 0.08; m.metallic_specular = 0.9
	for part in [[h * 0.17, h * 0.22, h * 0.3, 0.15], [h * 0.06, h * 0.06, h * 0.75, 0.62]]:   # the bowl, the neck
		var c := CylinderMesh.new(); c.top_radius = part[0] * (0.45 if part[3] < 0.3 else 1.0); c.bottom_radius = part[1]; c.height = part[2]; c.radial_segments = 14; c.rings = 1; c.material = m
		var mi := MeshInstance3D.new(); mi.mesh = c; mi.position = at + Vector3(0, h * part[3], 0); _room.add_child(mi)
	var s := MeshInstance3D.new(); var sm := CylinderMesh.new(); sm.top_radius = h * 0.05; sm.bottom_radius = h * 0.025; sm.height = h * 0.32; sm.radial_segments = 8; sm.rings = 1; sm.material = m; s.mesh = sm
	s.position = at + Vector3(0, h * 0.28, h * 0.2); s.rotation.x = 0.8; _room.add_child(s)

## Eddie comes round the counter and follows you about, talking.
func _pester(dt: float) -> void:
	if not is_instance_valid(_clerk_n) or not robbing.is_empty(): return
	pitch_t -= dt
	if pitch_t <= 0.0: action._say("EDDIE", PITCH[pitches % PITCH.size()]); pitches += 1; pitch_t = 5.0
	if pitches < 2: return
	var me: Vector3 = main.player.global_position - _room.position; var at := _clerk_n.position; me.y = 0.0
	var goal := me if at.z > -0.6 else (Vector3(3.0, 0, -0.2) if at.x > 2.7 else Vector3(3.0, 0, -2.3))   # round the end of the counter first
	var d := goal - at; d.y = 0.0; var near := goal == me and d.length() < 1.3
	if not near: _clerk_n.position += d.normalized() * minf(1.7 * dt, d.length())
	var look := me - at; _clerk_n.rotation.y = lerp_angle(_clerk_n.rotation.y, atan2(look.x, look.z) if near else atan2(d.x, d.z), minf(1.0, 8.0 * dt))
	var clip := "Idle" if near else "Casual_Walk"
	if _clerk_ap and _clerk_ap.has_animation(clip) and _clerk_ap.current_animation != clip: _clerk_ap.get_animation(clip).loop_mode = Animation.LOOP_LINEAR; _clerk_ap.play(clip, 0.2)

func _clerk(k: int) -> void:
	var path: String = action.PEDS[action.who(k)]; var n: Node3D = (load(path) as PackedScene).instantiate(); _room.add_child(n); n.position = Vector3(0, 0, -2.3)
	action._dress(n, 0.6, action.PED_TOP.get(path.get_file().get_basename(), ""))
	var f := n.find_children("*", "AnimationPlayer", true, false)
	_clerk_n = n
	if f.is_empty(): return
	var ap: AnimationPlayer = f[0]; action._clips(ap); _clerk_ap = ap
	if ap.has_animation("Idle"): ap.get_animation("Idle").loop_mode = Animation.LOOP_LINEAR; ap.play("Idle")

## The rows at a barber's, cafe's or pawn shop's counter.
func _rows() -> Array:
	match counter:
		"barber": return CUTS.map(func(c): return "%s    %s" % [c[0], main.ui.dollars(main.dear(c[2])) if int(c[2]) > 0 else "free"])
		"cafe": return CAFE.map(func(c): return "%s    %s" % [c[0], main.ui.dollars(main.dear(c[2]))])
		"eds": return EDS.map(func(c): return "%s    %s" % [c[0], main.ui.dollars(_eds_price(c))])
		"pawn": return GOODS.filter(func(g): return g[0] != "armour").map(func(g): return "%s    %s" % [action.WEAPONS[g[0]].name, "pays " + main.ui.dollars(int(int(g[1]) * PAWN)) if action.owned.has(g[0]) else "none to sell"])
	return []

func _eds_price(c: Array) -> int: return int(c[2]) / 2 if half_off else int(c[2])

## Row i at that counter. False when the cash (or the gun) isn't there.
func serve(i: int) -> bool:
	if counter == "" or i >= _rows().size(): return false
	if counter == "pawn":
		var g: String = GOODS[i][0]; var gun: String = String(action.WEAPONS[g].name).to_upper(); var pays := int(int(GOODS[i][1]) * PAWN)
		if not action.owned.has(g): action._say(gun, "You don't have one to sell."); return false
		if action.weapon == g: action.pick_weapon("pistol")
		action.owned.erase(g); main.cash += pays; action._say(gun, "Sold. +%s" % main.ui.dollars(pays))
	else:
		var row: Array = CUTS[i] if counter == "barber" else (EDS[i] if counter == "eds" else CAFE[i]); var price: int = _eds_price(row) if counter == "eds" else main.dear(int(row[2])); var what: String = String(row[0]).to_upper()
		if main.cash < price: action._say(what, "%s. You have %s." % [main.ui.dollars(price), main.ui.dollars(main.cash)]); return false
		main.cash -= price
		if counter == "barber":
			if row[1] != "": main.outfits[main.who] = ""; main.player.set_hat("")  # the cap comes off for a cut
			main.hair[main.who] = row[1]; main.player.set_hair(row[1]); action._say(what, "Fresh." if row[1] != "" else "Good as old.")
		else:
			main.health = minf(100.0, main.health + float(row[1])); main.player.stamina = 100.0; main.player.winded = false
			if counter == "eds" and i > 0:   # he makes you try it
				action.D.burst(main.player.global_position + Vector3(0, 1.6, 0), Color(0.85, 0.9, 0.85), 26, 0.7, 2.6, 0.5, -0.4); blocked_you = true
				action._say("EDDIE", "No refunds. You know what goes with that? A bigger one."); pitch_t = 6.0
			else: action._say(what, "That hits the spot. -%s" % main.ui.dollars(price))
	action.pick_snd.global_position = main.player.global_position; action.pick_snd.play(); main.mark("serve_" + counter); _show()
	return true

## The line under a doorway's panel: how to go in.
func _way_in() -> String:
	if front == "": return ""
	if action.wanted >= 2: return "Lose the cops to go inside."
	var how: String = main.pad.names("{Y} to go inside.") if _on_pad() else "Tap CAR to go inside." if Engine.has_meta("touch") else "E to go inside."
	return how

func _home(at: Vector2, pad: Vector2, dir: Vector2) -> void:
	var ring := MeshInstance3D.new(); var tm := TorusMesh.new(); tm.inner_radius = 1.05; tm.outer_radius = 1.25
	var rm := StandardMaterial3D.new(); rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; rm.albedo_color = Color(1, 1, 1, 0.9); tm.material = rm
	ring.mesh = tm; ring.position = Vector3(at.x, 0.12, at.y); add_child(ring)
	var font: Font = load("res://assets/Seawall.ttf")
	var root := Node3D.new(); root.position = Vector3(pad.x, 0.06, pad.y); root.rotation.y = atan2(-dir.x, -dir.y); add_child(root)
	var pm := PlaneMesh.new(); pm.size = Vector2(3.4, 6.4)
	var mat := StandardMaterial3D.new(); mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; mat.albedo_color = Color(1, 1, 1, 0.16)
	pm.material = mat; var plate := MeshInstance3D.new(); plate.mesh = pm; root.add_child(plate)
	var word := Label3D.new(); word.font = font; word.font_size = 64; word.pixel_size = 0.012; word.text = "GARAGE"; word.modulate = Color(1, 1, 1, 0.7)
	word.rotation.x = -PI / 2; word.position = Vector3(0, 0.02, 2.4); word.visibility_range_end = 120.0; root.add_child(word)

## The HOME door: save, heal and keep the car on the pad. Refused with stars.
func home_save() -> bool:
	if action.wanted > 0: action._say("HOME", "Lose the cops first."); return false
	for c in action.cars:  # a car left on a garage pad goes in the save
		if not is_instance_valid(c) or action.D.wrecked(c): continue
		var cp := Vector2(c.global_position.x, c.global_position.z)
		for h in homes:
			if cp.distance_to(h.pad) < 3.6:
				main.garage = {"area": main.area, "kind": c.get_meta("kind", "sedan"), "paint": c.get_meta("paint", ""), "engine_lvl": int(c.get_meta("engine_lvl", 0)),
					"plate": int(c.get_meta("plate", 0)), "x": c.global_position.x, "z": c.global_position.z, "h": c.rotation.y}
				_garage_done = true; c.set_meta("keep", true)
	main.health = 100.0; var ok: bool = main.save_game(); saves += 1
	action._say("SAVED" if ok else "NOT SAVED", "Home. Health topped up." +(" Car in the garage." if not main.garage.is_empty() and main.garage.get("area") == main.area else ""))
	main.mark("home_save")
	return true

## The saved car waits on its pad when you're in its town.
func _garage_out() -> void:
	_garage_done = true
	var g: Dictionary = main.garage
	if g.is_empty() or g.get("area", "") != main.area: return
	var at := Vector2(float(g.x), float(g.z))
	var c: Node3D = action.add_car(at, Vector2(-sin(float(g.h)), -cos(float(g.h))), str(g.get("kind", "sedan")))
	c.global_position = Vector3(at.x, 0, at.y); c.rotation.y = float(g.h); c.set_meta("keep", true)
	if str(g.get("paint", "")) != "": action.paint(c, Color(str(g.paint))); c.set_meta("paint", g.paint)
	for k in ["engine_lvl", "plate"]: if int(g.get(k, 0)) > 0: c.set_meta(k, int(g[k]))
	main.mark("garage_car")

## A respray upgrade for the car in the bay. False when maxed or broke.
func upgrade(i: int) -> bool:
	var c: Node3D = action.car
	if c == null: return false
	var u: Array = UPGRADES[i]; var lvl := int(c.get_meta(u[0], 0)); var price: int = main.dear(int(u[1]) * (lvl + 1))
	if lvl >= int(u[2]): action._say(String(u[3]).to_upper(), "Maxed out."); return false
	if main.cash < price: action._say(String(u[3]).to_upper(), "%s. You have %s." % [main.ui.dollars(price), main.ui.dollars(main.cash)]); return false
	main.cash -= price; c.set_meta(u[0], lvl + 1); upgrades += 1
	action._say(String(u[3]).to_upper(), "Fitted. -%s" % main.ui.dollars(price))
	action.pick_snd.global_position = c.global_position; action.pick_snd.play(); main.mark("upgrade_" + String(u[0]))
	_show(); return true

func _gas(kp: Vector2, out: Vector2) -> void:
	var root := Node3D.new(); root.position = Vector3(kp.x, 0, kp.y); root.rotation.y = atan2(out.x, out.y); add_child(root)  # local +z = away from the road
	var steel := StandardMaterial3D.new(); steel.albedo_color = Color("#d8dce0"); steel.roughness = 0.6
	var red := StandardMaterial3D.new(); red.albedo_color = Color("#c8102e"); red.roughness = 0.5
	var glass := StandardMaterial3D.new(); glass.albedo_color = Color("#2b3a46"); glass.roughness = 0.2
	var box := func(size: Vector3, pos: Vector3, mat: Material, solid := false) -> Node3D:
		var bm := BoxMesh.new(); bm.size = size; bm.material = mat; var mi := MeshInstance3D.new(); mi.mesh = bm; mi.visibility_range_end = 320.0
		if not solid: mi.position = pos; root.add_child(mi); return mi
		var sb := StaticBody3D.new(); sb.position = pos; var cs := CollisionShape3D.new(); var sh := BoxShape3D.new(); sh.size = size; cs.shape = sh
		sb.add_child(cs); sb.add_child(mi); root.add_child(sb); return sb
	box.call(Vector3(11.0, 0.5, 6.4), Vector3(0, 4.7, 4.0), steel)  # canopy
	box.call(Vector3(11.1, 0.32, 6.5), Vector3(0, 4.42, 4.0), red)  # its red band
	for x in [-4.6, 4.6]: for z in [1.6, 6.4]: box.call(Vector3(0.3, 4.5, 0.3), Vector3(x, 2.25, z), steel, true)
	box.call(Vector3(5.0, 3.2, 3.4), Vector3(0, 1.6, 10.6), glass, true)  # the kiosk
	box.call(Vector3(5.2, 0.5, 3.6), Vector3(0, 3.45, 10.6), red)
	var pumps := []
	for x in [-2.4, 2.4]:
		var pump: Node3D = box.call(Vector3(0.7, 1.7, 0.5), Vector3(x, 0.85, 4.0), red, true)
		box.call(Vector3(0.9, 0.18, 0.9), Vector3(x, 0.09, 4.0), steel)  # its island
		pumps.append({"node": pump, "at": root.to_global(Vector3(x, 0.85, 4.0)), "back": 0.0})
	var font: Font = load("res://assets/Seawall.ttf")
	var door3: Vector3 = root.to_global(Vector3(0, 0, 8.3)); var door := Vector2(door3.x, door3.z)
	var st := {"at": door, "cool": 0.0, "take": 400 + absi(hash(Vector2i(door.round()))) % 600, "gas": true}
	stores.append(st); _store(door, "OPEN LATE")
	gas.append({"at": kp, "out": out, "store": st, "pumps": pumps})

## A round, a ram or a blast at `at`: blows the pump it hits (true), and the one beside it goes too.
func shot(at: Vector3, r := 1.0) -> bool:
	for g in gas:
		for p in g.pumps:
			if p.back <= 0.0 and Vector2(at.x, at.z).distance_to(Vector2(p.at.x, p.at.z)) < r and absf(at.y - p.at.y) < 2.0:
				_blow(p); return true
	return false

func _blow(p: Dictionary) -> void:
	p.back = PUMP_BACK; p.node.visible = false; p.node.process_mode = Node.PROCESS_MODE_DISABLED; pumps_blown += 1
	for cs in p.node.find_children("*", "CollisionShape3D", true, false): cs.set_deferred("disabled", true)
	action.D.burst(p.at + Vector3(0, 1.5, 0), Color(1.0, 0.45, 0.1), 50, 7.0, 1.4, 1.4, -1.0)  # a fireball that rises
	action._blast(p.at)  # (which chains to the pump beside it through blast())
	main.mark("pump")

## An explosion at `at` sets off any pump within 6 m.
func blast(at: Vector3) -> void:
	for g in gas:
		for p in g.pumps:
			if p.back <= 0.0 and p.at.distance_to(at) < 6.0: _blow(p)

func _store(at: Vector2, word := "OPEN LATE", col := Color("#5fd35a")) -> void:
	var ring := MeshInstance3D.new(); var tm := TorusMesh.new(); tm.inner_radius = 1.0; tm.outer_radius = 1.15
	var rm := StandardMaterial3D.new(); rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; rm.albedo_color = Color(1, 1, 1, 0.8); tm.material = rm
	ring.mesh = tm; ring.position = Vector3(at.x, 0.12, at.y); ring.visibility_range_end = 160.0; add_child(ring)

var _clerk_down := false
const HANDFULS := 8

## Square (or V) with the gun on the clerk: hands up. True when the press was used.
func threaten() -> bool:
	if not inside in ["store", "eds"] or not robbing.is_empty() or _clerk_down or not is_instance_valid(_clerk_n) or not main.player.aiming or action.here().distance_to(door) > 3.2: return false
	if not try_rob(): return false
	if not robbing.is_empty(): action._say("CLERK", "Okay! Take it! Come round and take it, %s!" % (main.pad.names("{Y}") if _on_pad() else ("GRAB" if main.touch else "E")))
	return true

## Or just shoot him: he goes down, the till is yours, and the cops care a lot more.
func shoot_clerk() -> void:
	_clerk_down = true
	for m in _clerk_n.find_children("*", "SkeletonModifier3D", true, false): m.free()
	if _clerk_ap: _clerk_ap.pause()
	load("res://scripts/ragdoll.gd").drop(_clerk_n, Vector3(0, 0, -2.6), 1.4, null)
	if robbing.is_empty(): try_rob()
	action.crime(2)

## Behind the counter, E (Triangle): one handful out of the till. True when the press was used.
func grab() -> bool:
	if inside == "" or robbing.is_empty() or action.here().y - door.y > -1.7: return false
	var take := float(robbing.take)
	rob_cash = minf(take, rob_cash + ceilf(take / HANDFULS))
	if is_instance_valid(_take): _take.text = main.ui.dollars(int(rob_cash))
	main.mark("grab")
	if main.pad: main.pad.buzz(0.4, 0.2, 0.08)
	if rob_cash >= take: _rob_end()
	return true

## E in a corner store's doorway: true when it was a store (a hold-up starts, or it says it's cleaned out).
func try_rob() -> bool:
	if action.car or not robbing.is_empty(): return false
	var me: Vector2 = action.here()
	for st in stores + parlours.filter(func(p): return p.has("take")):
		if me.distance_to(st.at) > (4.0 if inside != "" else 1.6): continue
		if st.cool > action.clock: action._say("GASTOWN GAS" if st.get("gas", false) else "CORNER STORE", "Cleaned out. Come back later."); return true
		robbing = st; rob_t = 0.0; rob_cash = 0.0; st.cool = action.clock + 600.0
		if action.wanted < 1: action.crime(1)
		action.react(Vector3(st.at.x, 1, st.at.y), 25.0, 0.7)
		if inside == "": action._say("HOLD-UP", "Stay in the doorway while the till empties.")
		if inside != "": _stick_up()
		main.mark("holdup"); _show(); return true
	return false

func _rob_end() -> void:
	if is_instance_valid(_take): _take.queue_free()
	var got := int(rob_cash); var big: bool = robbing.get("gas", false); robbing = {}; robs += 1
	main.cash += got
	if got > 0: action.wanted = maxi(action.wanted, 3 if big else 2); action.wanted_t = 0.0
	action._say("+%s" % main.ui.dollars(got), "Now get out of there.")
	main.mark("robbed"); action.folk.post("rob"); _show()

func _kerb(p: Vector2) -> Vector2:
	if _kerbs.is_empty():  # by 50 m cell: this is asked for every shop, and there are 80,000 kerb spots downtown
		for q in city.kerb_pts:
			var k := Vector2i(floori(q.x / 50.0), floori(q.y / 50.0))
			if not _kerbs.has(k): _kerbs[k] = []
			_kerbs[k].append(q)
	var best := p; var bd := INF; var c := Vector2i(floori(p.x / 50.0), floori(p.y / 50.0))
	for r in 200:
		if bd <= pow((r - 1) * 50.0, 2) and r > 0: break
		for cell in city._ring(c, r):
			for q: Vector2 in _kerbs.get(cell, []):
				var d := q.distance_squared_to(p)
				if d < bd and not city.blocked(q): bd = d; best = q
	return best

var _kerbs := {}
var _hinted := false   # told him this visit which button threatens

func _gun_store() -> void:
	var ring := MeshInstance3D.new(); var tm := TorusMesh.new(); tm.inner_radius = 1.05; tm.outer_radius = 1.25
	var rm := StandardMaterial3D.new(); rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; rm.albedo_color = Color("#ff8a3b"); tm.material = rm
	ring.mesh = tm; ring.position = Vector3(gun_at.x, 0.12, gun_at.y); add_child(ring)
	var font: Font = load("res://assets/Seawall.ttf")

## The respray bay: two pillars and a beam across the lane, a sign on the beam, a blue pad on the road.
func _bay() -> void:
	var root := Node3D.new(); root.position = Vector3(spray_at.x, 0, spray_at.y); root.rotation.y = atan2(-spray_dir.x, -spray_dir.y); add_child(root)
	var steel := StandardMaterial3D.new(); steel.albedo_color = Color("#2b3a4a"); steel.metallic = 0.5; steel.roughness = 0.4
	for x in [-3.6, 3.6]:
		var p := MeshInstance3D.new(); var b := BoxMesh.new(); b.size = Vector3(0.35, 4.6, 0.35); b.material = steel; p.mesh = b; p.position = Vector3(x, 2.3, 0); root.add_child(p)
	var beam := MeshInstance3D.new(); var bb := BoxMesh.new(); bb.size = Vector3(7.6, 0.9, 0.4); bb.material = steel; beam.mesh = bb; beam.position = Vector3(0, 4.6, 0); root.add_child(beam)
	var pad := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(6.8, 7.0)
	var padm := StandardMaterial3D.new(); padm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; padm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	padm.albedo_color = Color(0.35, 0.7, 1.0, 0.28); pm.material = padm; pad.mesh = pm; pad.position = Vector3(0, 0.06, 0); root.add_child(pad)
	for side in [1.0, -1.0]:  # the sign reads from both ways down the street
		var l := Label3D.new(); l.font = load("res://assets/Seawall.ttf"); l.font_size = 72; l.pixel_size = 0.006; l.text = "RESPRAY  $%d" % SPRAY
		l.modulate = Color("#5ab4ff"); l.outline_size = 12; l.outline_modulate = Color(0, 0, 0, 0.9); l.position = Vector3(0, 4.6, 0.22 * side)
		l.rotation.y = 0.0 if side > 0 else PI; l.visibility_range_end = 260.0; root.add_child(l)

func _counter() -> void:
	var layer := CanvasLayer.new(); layer.layer = 4; add_child(layer)
	_panel = PanelContainer.new(); _panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM); _panel.offset_top = -400; _panel.offset_bottom = -110
	_panel.offset_left = -240; _panel.offset_right = 240; _panel.visible = false; _panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var sb := StyleBoxFlat.new(); sb.bg_color = Color(0.04, 0.045, 0.06, 0.9); sb.border_color = Color("#ff3b30"); sb.border_width_left = 4; sb.content_margin_left = 22; sb.content_margin_right = 18; sb.content_margin_top = 14; sb.content_margin_bottom = 14
	_panel.add_theme_stylebox_override("panel", sb); layer.add_child(_panel)
	var box := VBoxContainer.new(); box.add_theme_constant_override("separation", 4); _panel.add_child(box)
	_title = main.ui._label("", 20, Color("#ff3b30"), HORIZONTAL_ALIGNMENT_LEFT, main.ui.body); box.add_child(_title)
	var empty := StyleBoxEmpty.new(); var hover := StyleBoxFlat.new(); hover.bg_color = Color(1, 1, 1, 0.08)
	for i in GOODS.size():  # rows are buttons, so a phone can tap them
		var g: String = GOODS[i][0]
		var b := Button.new(); b.flat = true; b.alignment = HORIZONTAL_ALIGNMENT_LEFT; b.focus_mode = Control.FOCUS_NONE
		b.text = "%d    %s    %s" % [i + 1, ("Body armour" if g == "armour" else String(action.WEAPONS[g].name)), main.ui.dollars(main.dear(GOODS[i][1]))]
		b.add_theme_font_override("font", main.ui.body); b.add_theme_font_size_override("font_size", 20)
		for st in ["normal", "pressed", "focus"]: b.add_theme_stylebox_override(st, empty)
		b.add_theme_stylebox_override("hover", hover)
		b.pressed.connect(buy.bind(i)); box.add_child(b); _btns.append(b)
	for i in UPGRADES.size():  # the respray's rows
		var b := Button.new(); b.flat = true; b.alignment = HORIZONTAL_ALIGNMENT_LEFT; b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_override("font", main.ui.body); b.add_theme_font_size_override("font_size", 20)
		for st in ["normal", "pressed", "focus"]: b.add_theme_stylebox_override(st, empty)
		b.add_theme_stylebox_override("hover", hover); b.pressed.connect(upgrade.bind(i)); b.visible = false; box.add_child(b); _ubtns.append(b)
	for i in HATS.size():  # the clothes store's rows
		var b := Button.new(); b.flat = true; b.alignment = HORIZONTAL_ALIGNMENT_LEFT; b.focus_mode = Control.FOCUS_NONE
		b.text = "%d    %s    %s" % [i + 1, HATS[i][0], main.ui.dollars(main.dear(HATS[i][2])) if int(HATS[i][2]) > 0 else "free"]
		b.add_theme_font_override("font", main.ui.body); b.add_theme_font_size_override("font_size", 20)
		for st in ["normal", "pressed", "focus"]: b.add_theme_stylebox_override(st, empty)
		b.add_theme_stylebox_override("hover", hover); b.pressed.connect(dress.bind(i)); b.visible = false; box.add_child(b); _cbtns.append(b)
	for i in 5:  # the barber's, cafe's or pawn shop's rows (_show fills them in)
		var b := Button.new(); b.flat = true; b.alignment = HORIZONTAL_ALIGNMENT_LEFT; b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_override("font", main.ui.body); b.add_theme_font_size_override("font_size", 20)
		for st in ["normal", "pressed", "focus"]: b.add_theme_stylebox_override(st, empty)
		b.add_theme_stylebox_override("hover", hover); b.pressed.connect(serve.bind(i)); b.visible = false; box.add_child(b); _sbtns.append(b)
	_foot = main.ui._label("", 16, Color(1, 1, 1, 0.7), HORIZONTAL_ALIGNMENT_LEFT); box.add_child(_foot)

## The panel: the gun counter while open, the hold-up while robbing.
func _show() -> void:
	_panel.visible = open or bay_open or wear_open or counter != "" or front != "" or not robbing.is_empty()
	if not robbing.is_empty() and inside != "": _panel.visible = false   # a stick-up is watched, not read off a box
	var rows := _rows()
	for i in _sbtns.size():
		_sbtns[i].visible = i < rows.size()
		if i < rows.size(): _sbtns[i].text = "%d    %s" % [i + 1, rows[i]]
	for b in _btns: b.visible = robbing.is_empty() and open and not bay_open
	for b in _cbtns: b.visible = robbing.is_empty() and wear_open and not open
	for i in _ubtns.size():
		_ubtns[i].visible = bay_open and robbing.is_empty()
		if bay_open and action.car:
			var u: Array = UPGRADES[i]; var lvl := int(action.car.get_meta(u[0], 0))
			_ubtns[i].text = "%d    %s%s    %s" % [i + 1, u[3], (" %d" % (lvl + 1)) if int(u[2]) > 1 else "", "fitted" if lvl >= int(u[2]) else main.ui.dollars(main.dear(int(u[1]) * (lvl + 1)))]
	if bay_open and robbing.is_empty():
		_title.text = "RESPRAY"; _foot.text = "You have %s. %s" % [main.ui.dollars(main.cash), _pick("fits it, drive out to leave.") if _on_pad() else "Tap to fit, drive out to leave." if Engine.has_meta("touch") else "1 or 2 fits, drive out to leave."]
	elif wear_open and not open and robbing.is_empty():
		_title.text = "RAIN CITY THREADS"; _foot.text = "You have %s. %s" % [main.ui.dollars(main.cash), _pick("tries it on, walk out to leave.") if _on_pad() else "Tap to try one on." if Engine.has_meta("touch") else "1 to 6 to try one on, walk out to leave."]
	elif not robbing.is_empty():
		_title.text = "HOLD-UP"; _foot.text = "%s of %s. Stay close." % [main.ui.dollars(int(rob_cash)), main.ui.dollars(int(robbing.take))]
	elif counter != "":
		_title.text = LOOK[counter][0]; _foot.text = "You have %s. %s" % [main.ui.dollars(main.cash), _pick("picks one.") if _on_pad() else "Tap a row." if Engine.has_meta("touch") else "1 to %d to pick one." % rows.size()]
	elif front != "" and not open:
		_title.text = LOOK[front][0]; _foot.text = _way_in(); return
	else:
		_title.text = gun_name; _foot.text = "You have %s. %s" % [main.ui.dollars(main.cash), _pick("buys, walk out to leave.") if _on_pad() else "Tap to buy, walk out to leave." if Engine.has_meta("touch") else "1 to 6 buy, walk out to leave."]
	if (open or wear_open) and robbing.is_empty() and front != "": _foot.text += "\n" + _way_in()

## Controllers: the D-pad moves a highlight down the rows and A presses the one it is on (pad.gd).
func _on_pad() -> bool: return main.pad != null and main.pad.on
func _pick(what: String) -> String: return main.pad.names("D-pad to choose, {A} ") + what
func pad_rows() -> Array: return (_btns + _ubtns + _cbtns + _sbtns).filter(func(b): return b.visible) if _panel and _panel.visible else []
func pad_mark(i: int) -> void:
	if _panel == null: return
	_show()
	var lit := StyleBoxFlat.new(); lit.bg_color = Color("#e0362c"); var rows := pad_rows(); var clear := StyleBoxEmpty.new()
	for b in _btns + _ubtns + _cbtns + _sbtns: b.add_theme_stylebox_override("normal", lit if _on_pad() and rows.find(b) == mini(i, rows.size() - 1) else clear)

## A tap from touch.gd while the counter is open: buys the row under it. True when it landed on the panel.
func tap(p: Vector2) -> bool:
	if not _panel.visible: return false
	for i in _btns.size():
		if _btns[i].visible and _btns[i].get_global_rect().has_point(p): buy(i); return true
	for i in _ubtns.size():
		if _ubtns[i].visible and _ubtns[i].get_global_rect().has_point(p): upgrade(i); return true
	for i in _cbtns.size():
		if _cbtns[i].visible and _cbtns[i].get_global_rect().has_point(p): dress(i); return true
	for i in _sbtns.size():
		if _sbtns[i].visible and _sbtns[i].get_global_rect().has_point(p): serve(i); return true
	return _panel.get_global_rect().has_point(p)

## Buy GOODS[i]: a gun goes in the bag full, armour fills to 100. False when the cash isn't there.
func buy(i: int) -> bool:
	var g: String = GOODS[i][0]; var price: int = main.dear(GOODS[i][1])
	var what: String = "BODY ARMOUR" if g == "armour" else String(action.WEAPONS[g].name).to_upper()
	if main.cash < price: action._say(what, "%s. You have %s." % [main.ui.dollars(price), main.ui.dollars(main.cash)]); return false
	main.cash -= price; bought += 1
	if g == "armour": main.armour = 100.0
	else: action.give_weapon(g)
	action._say(what, "Yours. -%s" % main.ui.dollars(price))
	action.pick_snd.global_position = Vector3(gun_at.x, 1, gun_at.y); action.pick_snd.play()
	main.mark("buy_" + g)
	if _panel: _show()
	return true

## Put on HATS[i] at a clothes store. A new look loses 1 or 2 stars when no cruiser is in sight.
func dress(i: int) -> bool:
	var h: Array = HATS[i]; var price: int = main.dear(h[2])
	if main.cash < price: action._say("THREADS", "%s. You have %s." % [main.ui.dollars(price), main.ui.dollars(main.cash)]); return false
	main.cash -= price; dressed += 1
	main.outfits[main.who] = h[1]; main.player.set_hat(h[1])
	var lost := false
	if action.wanted > 0 and action.wanted <= 2:
		lost = true
		for c in action.cops:
			if is_instance_valid(c.node) and c.node.global_position.distance_to(main.player.global_position) < 60.0: lost = false
		if lost: action.wanted = 0; action.wanted_t = 0.0; action.heat = 0
	action._say(String(h[0]).to_upper(), "New look. The cops lost you." if lost else ("Looking sharp." if price > 0 else "Hat off."))
	main.mark("clothes"); _show(); return true

## A fresh coat for car n: fixed, new paint, stars gone. False when broke or a cruiser is watching.
func respray(n: Node3D) -> bool:
	if main.cash < SPRAY: action._say("RESPRAY", "%s. You have %s." % [main.ui.dollars(SPRAY), main.ui.dollars(main.cash)]); return false
	for c in action.cops:
		if is_instance_valid(c.node) and c.node.global_position.distance_to(n.global_position) < 60.0:
			action._say("RESPRAY", "Not with a cruiser watching."); return false
	main.cash -= SPRAY; sprays += 1
	action.wanted = 0; action.wanted_t = 0.0; action.heat = 0
	n.set_meta("hp", 100.0); n.set_meta("engine", 100.0); action.D.burning.erase(n)
	for k in ["smoke", "fire", "fuse"]:
		if n.has_meta(k):
			var v = n.get_meta(k)
			if v is Node and is_instance_valid(v): (v as Node).queue_free()
			n.remove_meta(k)
	for m in Driver.bodywork(n):  # dents out, scuffs off
		if m.has_meta("orig"): m.mesh = m.get_meta("orig"); m.remove_meta("orig"); m.remove_meta("own")
		for s in m.mesh.get_surface_count():
			if m.has_meta("paint_%d" % s): m.remove_meta("paint_%d" % s)
			if s < m.get_surface_override_material_count(): m.set_surface_override_material(s, null)
	if n.get_meta("kind", "sedan") == "sedan":
		var col := Color(PAINTS[(sprays * 3 + int(main.played)) % PAINTS.size()])
		action.paint(n, col); n.set_meta("paint", col.to_html(false))
	action._say("RESPRAY", "New paint, no stars. -%s" % main.ui.dollars(SPRAY))
	action.pick_snd.global_position = n.global_position; action.pick_snd.play()
	main.mark("respray")
	return true

## Cash where a body fell: a few banded bundles of bills on the ground, turning slowly so they catch the eye. 90 s.
var _bill_mat: StandardMaterial3D; var _band_mat: StandardMaterial3D; var _bill_mesh: BoxMesh; var _band_mesh: BoxMesh
func drop(at: Vector2, amount: int) -> void:
	if _bill_mat == null:
		_bill_mat = StandardMaterial3D.new(); _bill_mat.albedo_color = Color("#6f9a5c"); _bill_mat.roughness = 0.85
		_bill_mat.emission_enabled = true; _bill_mat.emission = Color("#3f7a35"); _bill_mat.emission_energy_multiplier = 0.35  # still reads at night
		_band_mat = StandardMaterial3D.new(); _band_mat.albedo_color = Color("#efe9d6"); _band_mat.roughness = 0.7
		_bill_mesh = BoxMesh.new(); _bill_mesh.size = Vector3(0.17, 0.05, 0.08)
		_band_mesh = BoxMesh.new(); _band_mesh.size = Vector3(0.035, 0.054, 0.084)
	var n := Node3D.new(); n.name = "Cash"; add_child(n); n.position = Vector3(at.x, 0.03, at.y); n.rotation.y = randf() * TAU
	var piles := clampi(1 + amount / 40, 2, 4)
	for i in piles:  # a couple on the ground, one stacked across them
		var stack := Node3D.new(); n.add_child(stack)
		stack.position = Vector3(-0.07 + 0.14 * (i % 2), 0.05 * (i / 2), -0.03 + 0.06 * (i % 3)); stack.rotation.y = randf_range(-0.5, 0.5) + (PI / 2.0 if i >= 2 else 0.0)
		var bill := MeshInstance3D.new(); bill.mesh = _bill_mesh; bill.material_override = _bill_mat; bill.position.y = 0.025; stack.add_child(bill)
		var band := MeshInstance3D.new(); band.mesh = _band_mesh; band.material_override = _band_mat; band.position.y = 0.025; stack.add_child(band)
	drops.append({"at": at, "cash": amount, "node": n, "t": 0.0})

func _process(dt: float) -> void:
	_t += dt
	for d in drops.duplicate():
		d.t += dt; d.node.rotation.y += dt * 0.8
		if d.t > 90.0: d.node.queue_free(); drops.erase(d)
	if main == null or main.state != "play" or main.player == null:
		if _panel: _panel.visible = false
		open = false; return
	if inside != "":
		var in_at: Vector3 = main.player.global_position
		if in_at.y < ROOM_Y - 5.0: _shut()  # something else moved him to the street (a respawn, a load)
		elif in_at.z - door.y > 4.9 and absf(in_at.x - door.x) < 1.2: leave()  # on the mat
		else:
			for r in main._rain_fx: r.visible = false  # dry in here
	var me: Vector2 = action.here()
	if inside == "eds": _pester(dt)
	if inside in ["store", "eds"] and _clerk_n and not _clerk_down and main.player.aiming and main.player.shoot_t > 0.0 and me.distance_to(door) < 4.5 and absf(angle_difference(main.player.yaw, 0.0)) < 0.8:
		shoot_clerk()
	elif inside in ["store", "eds"] and _clerk_n and not _hinted and robbing.is_empty() and main.player.aiming and me.distance_to(door) < 3.2:
		_hinted = true; action._say("", "%s to threaten, or shoot." % (main.pad.names("{X}") if _on_pad() else "V"))
	var at_door: Array = _doorway(me) if inside == "" and action.car == null else []
	var front_was := front; front = "" if at_door.is_empty() else at_door[0]
	var counter_was := counter; counter = inside if inside in ["barber", "cafe", "pawn", "eds"] and me.distance_to(door) < 1.6 else ""
	if front != front_was or counter != counter_was: _show()
	var reach := 2.6 if action.car else 1.5
	for d in drops.duplicate():
		if me.distance_to(d.at) < reach:
			main.cash += d.cash; picked += 1; d.node.queue_free(); drops.erase(d)
			action._say("+%s" % main.ui.dollars(d.cash), "Cash"); main.mark("cash")
	var was := open
	var at_counter: bool = action.car == null and (inside != "" or main.qa != "")  # nothing is sold on the sidewalk: go in and talk to somebody
	open = at_counter and me.distance_to(gun_at) < 1.6
	var wear_was := wear_open; wear_open = false
	for t in threads: if at_counter and me.distance_to(t) < 1.6: wear_open = true
	if wear_open != wear_was: _show()
	if open and not was: main.mark("gun_store")
	if not robbing.is_empty():
		var at: Vector2 = robbing.at
		if action.car or me.distance_to(at) > (4.5 if inside != "" else 2.6) or main.health <= 0.0: _rob_end()
		elif inside == "":
			rob_t += dt; rob_cash = float(robbing.take) * minf(1.0, rob_t / HOLD)
			if is_instance_valid(_take): _take.text = main.ui.dollars(int(rob_cash))
			if rob_t >= HOLD: _rob_end()
	for g in gas:  # pumps: back after a while, and a car that hits one at speed sets it off
		for p in g.pumps:
			if p.back > 0.0:
				p.back -= dt
				if p.back <= 0.0:
					p.node.visible = true; p.node.process_mode = Node.PROCESS_MODE_INHERIT
					for cs in p.node.find_children("*", "CollisionShape3D", true, false): cs.set_deferred("disabled", false)
			elif action.car and absf(action.car_v) > 6.0 and action.car.global_position.distance_to(p.at) < 2.0: _blow(p)
	var home_now := false
	for h in homes: if action.car == null and me.distance_to(h.at) < 1.6: home_now = true
	if home_now and not _home_in: home_save()
	_home_in = home_now
	if not _garage_done: _garage_out()
	var bay_was := bay_open
	bay_open = action.car != null and Vector2(action.car.global_position.x, action.car.global_position.z).distance_to(spray_at) < 3.4 and absf(action.car_v) < 3.0
	if open != was or bay_open != bay_was or bay_open or not robbing.is_empty() or _panel.visible != (open or bay_open): _show()
	var c: Node3D = action.car
	var in_bay := c != null and Vector2(c.global_position.x, c.global_position.z).distance_to(spray_at) < 3.4
	if not in_bay:
		_bay_t = 0.0
		if c == null or Vector2(c.global_position.x, c.global_position.z).distance_to(spray_at) > 9.0: _bay_done = false
	elif not _bay_done and absf(action.car_v) < 3.0:
		_bay_t += dt
		if _bay_t > 1.0: _bay_done = true; respray(c)

func _unhandled_input(e: InputEvent) -> void:
	if main == null or main.state != "play": return
	if e.is_action_pressed("use") and not e.is_echo() and (grab() or threaten() or go_in() or try_rob()): get_viewport().set_input_as_handled(); return
	if not (open or bay_open or wear_open or counter != "") or not e is InputEventKey or not e.pressed or e.echo: return
	var k: int = e.physical_keycode - KEY_1
	if bay_open and k >= 0 and k < UPGRADES.size(): upgrade(k); get_viewport().set_input_as_handled()
	elif open and k >= 0 and k < GOODS.size(): buy(k); get_viewport().set_input_as_handled()
	elif wear_open and k >= 0 and k < HATS.size(): dress(k); get_viewport().set_input_as_handled()
	elif counter != "" and k >= 0 and k < _rows().size(): serve(k); get_viewport().set_input_as_handled()
