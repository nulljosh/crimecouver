extends Node3D
## Street action: pedestrians on the sidewalks, parked cars you can jack (E) and drive, a pistol (click or F),
## wanted stars, and the missions (a data table and one step runner, see MISSIONS). main.gd owns flow; this owns everything on the street.
## Demo/QA: set `auto` (a Dictionary of fake inputs) to drive it without a keyboard.

const Pick := preload("res://scripts/engine_pick.gd")  # not the autoload's name: tools run with -s can't see autoloads
const PEDS := ["res://assets/peds/ped_f.glb", "res://assets/peds/ped_m.glb", "res://assets/peds/ped_b.glb", "res://assets/peds/ped_s.glb", "res://assets/peds/ped_g.glb", "res://assets/peds/ped_j.glb", "res://assets/peds/ped_w.glb", "res://assets/peds/ped_t.glb"]  # made for the game (Higgsfield/Meshy/Rodin), same 24-bone rig as Joshua (tools/transfer_rig.py rigs a bare mesh)
const PED_TOP := {"ped_f": "yellow", "ped_m": "grey", "ped_b": "olive"}  # the top ped.gdshader recolours per walker; the rest keep their own clothes
const ANIMS := "res://assets/joshua.glb"   # peds borrow his walk, run and fall clips
const CAR := "res://assets/sedan.glb"
const Wheels := preload("res://scripts/wheels.gd")
const Driver := preload("res://scripts/driver.gd")
const CAR_SCALE := 2.4
const CAR_LIFT := 0.74        # sedan.glb's floor sits 0.308 below its origin
const CAR_TURN := -PI / 2     # the sedan's nose points down -X
# More traffic bodies made for the game (Higgsfield image, Meshy mesh): [path, length in metres, turn that
# points the nose down -Z]. car_body() measures each once and fits it to the street: wheels on y = 0, centred.
const BODIES := {"taxi": ["res://assets/cars/taxi.glb", 4.6, -PI / 2], "van": ["res://assets/cars/van.glb", 5.6, -PI / 2], "truck": ["res://assets/cars/truck.glb", 5.5, -PI / 2], "golf": ["res://assets/cars/golf.glb", 4.6, -PI / 2], "lightning": ["res://assets/cars/lightning.glb", 6.0, -PI / 2]}
const MAX_PEDS := 32  # on an ordinary computer in the middle of the day: times busy()
const MAX_CARS := 14
## How full the streets are through the day: rush hours, a slow evening, nobody at 4 am. Strong computers (HD lighting) get
## 1.75 times the people and cars.
const HOURS := [[0.0, 0.6], [2.0, 0.4], [5.0, 0.4], [8.0, 1.15], [10.0, 1.0], [16.0, 1.0], [17.5, 1.2], [20.0, 1.0], [22.0, 0.8], [24.0, 0.6]]
static func busy_at(h: float) -> float:
	for i in HOURS.size() - 1:
		var a: Array = HOURS[i]; var b: Array = HOURS[i + 1]
		if h <= float(b[0]): return lerpf(a[1], b[1], (h - float(a[0])) / (float(b[0]) - float(a[0])))
	return 0.6
func busy() -> float: return busy_at(main.clock) * (1.75 if Pick.is_hd() and int(main.settings.quality) > 0 else 1.0)

## True if someone turning up at q would be seen doing it: in shot and close. A street that is still nearly empty (you
## just got here) fills regardless.
func _seen(q: Vector2, close: float) -> bool:
	var cam := get_viewport().get_camera_3d()
	return cam != null and Vector2(cam.global_position.x, cam.global_position.z).distance_to(q) < close and cam.is_position_in_frustum(Vector3(q.x, 1.0, q.y))
const SPAWNS_PER_TICK := 3  # new walkers and new cars per _populate tick (a second): a refill spreads over a few seconds
const SPAWN_GAP := 0.15     # seconds between two of them: building one is slow, so never two in a frame

var main: Node
var city: Node
var peds: Array = []          # {node, anim, dir: Vector2, speed, dead, t}
var cars: Array[Node3D] = []
var car: Node3D = null        # the car you're driving
var car_v := 0.0
var car_h := 0.0              # heading, same convention as player.yaw
var car_top := 19.0           # what full throttle would reach right now: the autopilot holds a speed as a share of it
var wanted := 0
var wanted_t := 0.0
var kills := 0
var cool := 0.0
var spawn_t := 0.0
var due := 0                  # walkers and cars still to make before the next _populate tick, one every SPAWN_GAP
var due_t := 0.0
var walk_spots: Array = []    # shuffled road points near you to make them at
var park_spots: Array = []
var _kept: Array = []         # the street's models, held so the last one leaving never means a read from disk mid-play
var towed := 0                # cars towed off the carriageway (_populate)
var shot_snd: AudioStreamPlayer3D
var shot_snds := {}  # one report per gun (tools/make_gun_audio.py)
var gun_snd: AudioStreamPlayer3D  # reload, dry click and punch, on the hero
var engine: AudioStreamPlayer3D
var squeal_snd: AudioStreamPlayer
var wind_snd: AudioStreamPlayer
const GEARS := [7.0, 13.0, 19.0, 25.0, 40.0]   # top of each gear in m/s: the engine climbs through a gear, drops at the shift
var flash: OmniLight3D
var contact := {}             # who is waiting with the next job: {id, name, at, node}
const TALK := 3.5
var mission := {}             # def, step, at (named places), markers, thieves, car, prop, left, held, fails, passed
var banner := ""
var banner_t := 0.0
var epilogue: Array = []  # the finale's closing lines, [title, line], played one at a time after MISSION PASSED
var clock := 0.0              # game seconds (not the wall clock, so a QA run replays the same way)
var cops: Array = []            # {node, v, h, bar_r, bar_b, siren, t}
var _lib: AnimationLibrary
var traffic: Node3D            # traffic.gd: moving cars on the street graph
var auto := {}                # demo inputs: move (Vector2), throttle, steer, shoot (bool), aim (Vector3)
var D: Node3D                 # damage.gd: dents, fire, explosions, bullet impacts
var folk: Node3D              # life.gd: witnesses who call the cops, street scenes, the feed
const MAG := 12  # the pistol's; every gun has its own in WEAPONS
## Guns: the pistol you start with, the rest from pickups around the map (loot.gd). 1 to 6 pick one, X cycles.
const WEAPONS := {
	"pistol": {"name": "Pistol", "mag": 12, "cool": 0.28, "pellets": 1, "spread": 0.0, "range": 120.0, "kick": 0.012, "reload": 1.3, "len": 0.2},
	"smg": {"name": "SMG", "mag": 30, "cool": 0.085, "pellets": 1, "spread": 0.03, "range": 90.0, "kick": 0.006, "reload": 1.6, "len": 0.34},
	"shotgun": {"name": "Shotgun", "mag": 6, "cool": 0.85, "pellets": 8, "spread": 0.075, "range": 35.0, "kick": 0.045, "reload": 2.2, "len": 0.62},
	"rifle": {"name": "Rifle", "mag": 30, "cool": 0.12, "pellets": 1, "spread": 0.01, "range": 200.0, "kick": 0.01, "reload": 2.0, "len": 0.7},
	"sniper": {"name": "Sniper", "mag": 5, "cool": 1.2, "pellets": 1, "spread": 0.0, "range": 400.0, "kick": 0.06, "reload": 2.6, "len": 0.95},
	"launcher": {"name": "Launcher", "mag": 1, "cool": 1.0, "pellets": 1, "spread": 0.0, "range": 220.0, "kick": 0.07, "reload": 2.8, "len": 0.85, "boom": true},
}
const ORDER := ["pistol", "smg", "shotgun", "rifle", "sniper", "launcher"]
var weapon := "pistol"
var assist := true  # Settings > Controls > Aim assist
var owned := {"pistol": MAG}  # gun -> rounds left in its mag
var ammo := MAG
var reload_t := 0.0
var enemy_snd: AudioStreamPlayer3D
var door_snd: AudioStreamPlayer3D
var pick_snd: AudioStreamPlayer3D
var cop_t := 0.0              # cooldown before another cruiser joins (after one loses you or burns)
var block_t := 0.0            # cooldown between roadblocks
var blocks: Array = []        # roadblock cruisers: {node, red, blue, red_m, blue_m, t}
var shots_at_hero := 0
var searching := false        # stars are counting down: no cruiser close
var heat := 0                 # bodies since the stars last cleared

func _ready() -> void:
	if not OS.has_feature("web"):  # behind the loading card (a phone browser is short of memory: there they load as they come)
		for path in PEDS + [CAR, ANIMS] + BODIES.values().map(func(b): return b[0]):
			if ResourceLoader.exists(path): _kept.append(load(path))
	for w in ORDER + ["reload", "empty", "punch"]: shot_snds[w] = load("res://assets/audio/%s%s.ogg" % ["shot_" if w in ORDER else "", w])
	shot_snd = AudioStreamPlayer3D.new(); shot_snd.stream = shot_snds.pistol; shot_snd.bus = "SFX"; shot_snd.unit_size = 12.0; shot_snd.max_polyphony = 6; add_child(shot_snd)
	gun_snd = AudioStreamPlayer3D.new(); gun_snd.bus = "SFX"; gun_snd.unit_size = 6.0; gun_snd.max_polyphony = 2; add_child(gun_snd)
	var e: AudioStreamOggVorbis = load("res://assets/audio/engine.ogg"); e.loop = true
	engine = AudioStreamPlayer3D.new(); engine.stream = e; engine.bus = "SFX"; engine.unit_size = 10.0; engine.volume_db = -8.0; add_child(engine)
	for k in ["squeal", "wind"]:  # in-car layers under the engine: tyres at the limit, air at speed (tools/make_car_audio.py)
		var ls: AudioStreamOggVorbis = load("res://assets/audio/%s.ogg" % k); ls.loop = true
		var pl := AudioStreamPlayer.new(); pl.stream = ls; pl.bus = "SFX"; pl.volume_db = -80.0; add_child(pl); set(k + "_snd", pl)
	flash = OmniLight3D.new(); flash.light_color = Color("#ffd27a"); flash.omni_range = 6.0; flash.light_energy = 0.0; add_child(flash)
	traffic = preload("res://scripts/traffic.gd").new(); add_child(traffic); traffic.setup(self)
	D = preload("res://scripts/damage.gd").new(); D.action = self; add_child(D)
	tyres = preload("res://scripts/tyres.gd").new(); add_child(tyres); tyres.setup(D)
	fists = preload("res://scripts/fight.gd").new(); fists.A = self; add_child(fists)
	folk = preload("res://scripts/life.gd").new(); folk.main = main; folk.action = self; folk.city = city; add_child(folk)
	door_snd = AudioStreamPlayer3D.new(); door_snd.stream = load("res://assets/audio/door.ogg"); door_snd.bus = "SFX"; door_snd.volume_db = -5.0; door_snd.unit_size = 4.0; add_child(door_snd)  # a door thunk: the crunch, short and high
	pick_snd = AudioStreamPlayer3D.new(); pick_snd.stream = load("res://assets/audio/ui_click.ogg"); pick_snd.bus = "SFX"; pick_snd.volume_db = -2.0; pick_snd.pitch_scale = 0.8; add_child(pick_snd)
	enemy_snd = AudioStreamPlayer3D.new(); enemy_snd.stream = shot_snds.pistol; enemy_snd.bus = "SFX"; enemy_snd.unit_size = 14.0; enemy_snd.volume_db = -3.0; enemy_snd.pitch_scale = 0.85; enemy_snd.max_polyphony = 4; add_child(enemy_snd)
	for a in [["shoot", KEY_F], ["use", KEY_E], ["reload", KEY_R]]:
		if not InputMap.has_action(a[0]):
			InputMap.add_action(a[0]); var ev := InputEventKey.new(); ev.physical_keycode = a[1]; InputMap.action_add_event(a[0], ev)
	var mb := InputEventMouseButton.new(); mb.button_index = MOUSE_BUTTON_LEFT; InputMap.action_add_event("shoot", mb)

func reset() -> void:
	end_mission(); traffic.clear(); D.clear(); folk.reset(); weapon = "pistol"; owned = {"pistol": MAG}; ammo = MAG; reload_t = 0.0
	for p in peds: p.node.queue_free()
	for c in cars: c.queue_free()
	for c in cops: c.node.queue_free()
	cops.clear(); blocks.clear(); cop_t = 0.0; block_t = 0.0
	due = 0; peds.clear(); cars.clear(); car = null; car_v = 0.0; wanted = 0; kills = 0; mission = {}; banner = ""
	_car_audio_off()

func hero() -> CharacterBody3D: return main.player
func here() -> Vector2: return Vector2(hero().global_position.x, hero().global_position.z)

# --- the street -------------------------------------------------------------------

## Direction of the nearest drivable segment at p (for lining cars and walkers up with the street).
func street_dir(p: Vector2) -> Vector2:
	return city.drive_dir(p)

func _populate(dt: float) -> void:
	spawn_t -= dt
	if main.shops and main.shops.inside != "": return  # in a store's room, high over its door: the street below keeps its people and cars
	if spawn_t > 0.0: _spawn_due(dt); return
	spawn_t = 1.0
	var me := here()
	for p in peds.duplicate():
		if p.node.global_position.distance_to(hero().global_position) > 110.0 and p.get("role", "") == "": p.node.queue_free(); peds.erase(p)
	for c in cars.duplicate():
		if c != car and c != mission.get("car") and not c.get_meta("keep", false) and c.global_position.distance_to(hero().global_position) > 160.0: c.queue_free(); cars.erase(c)
	# Tow: a car knocked out of traffic (or a wreck) stopped in a lane blocks the rail traffic behind it, and the jam
	# never clears while you're near (2026-12-12: Rainy Day's van sat 20 min behind two sedans knocked sideways). Once
	# it has sat still 20 s out of shot it's gone, or after 2 min anyway; cars parked at the kerb are left alone.
	var cam := get_viewport().get_camera_3d()
	for c in cars.duplicate():
		if c == car or c == mission.get("car") or c.get_meta("keep", false) or not c.get_meta("tow", false): continue
		var cp := Vector2(c.global_position.x, c.global_position.z)
		if cp.distance_to(c.get_meta("tow_at", Vector2.INF)) > 0.5: c.set_meta("tow_at", cp); c.set_meta("tow_t", 0.0); continue
		var tt: float = float(c.get_meta("tow_t", 0.0)) + 1.0; c.set_meta("tow_t", tt)
		if city.road_dist(cp, 3.0) > 2.6: continue
		var in_shot: bool = cam != null and cam.is_position_in_frustum(c.global_position)
		if tt > 120.0 or tt > 20.0 and not in_shot: c.queue_free(); cars.erase(c); towed += 1
	walk_spots = city.road_points_near(me, 90.0); walk_spots.shuffle()
	park_spots = city.road_points_near(me, 120.0); park_spots.shuffle()
	due = SPAWNS_PER_TICK * 2; due_t = 0.0  # the first on the next physics step, so all six fit in the second

## Between ticks: one walker, then one parked car, turn about, until the tick's share is made. Distances are checked
## here, not when the spots were picked: you may have driven on (or switched hero) since.
func _spawn_due(dt: float) -> void:
	due_t -= dt
	if due <= 0 or due_t > 0.0: return
	due -= 1; due_t = SPAWN_GAP
	if due % 2 == 1: _spawn_walker(here())
	else: _spawn_parked(here())

func _spawn_walker(me: Vector2) -> void:
	if peds.size() >= int(MAX_PEDS * busy() * (1.0 if main.area == "downtown" else 0.45)) or "--nopeds" in OS.get_cmdline_user_args(): return  # --nopeds: route-only QA films
	while not walk_spots.is_empty():
		var q: Vector2 = walk_spots.pop_back(); var d := q.distance_to(me)
		if d < 15.0 or d > 110.0 or peds.size() > 12 and _seen(q, 60.0): continue
		var s := walk_spot(q)
		if s != Vector2.INF: add_ped(s); return

## The sidewalk beside road point q, or INF. Not the strip between the two halves of a wide street: walk out from the
## kerb, and if there's more road within 14 m before any building, that side is the middle.
func walk_spot(q: Vector2) -> Vector2:
	var side := street_dir(q).orthogonal() * (1.0 if randf() < 0.5 else -1.0); var hw: float = city.half_width(q)
	for sgn: float in [1.0, -1.0]:
		var s: Vector2 = q + side * sgn * (hw + 1.4)
		if city.in_road(s) or city.blocked(s) or city.wet(s): continue
		var middle := false
		for k in range(1, 13):
			var o: Vector2 = s + side * sgn * k
			if city.blocked(o): break
			if city.in_road(o): middle = true; break
		if not middle: return s
	return Vector2.INF

func _spawn_parked(me: Vector2) -> void:
	var lot: Array = city.stalls_near(me, 85.0)   # a lot near you fills up: up to 14 more cars, two stalls in five taken
	if cars.size() >= int(MAX_CARS * busy()) + mini(14, int(lot.size() * 0.4)): return
	lot.shuffle()
	for s: Array in lot.slice(0, 6):
		var q: Vector2 = s[0]; var d := q.distance_to(me)
		if d < 8.0 or cars.size() > 9 and _seen(q, 40.0) or cars.any(func(c: Node3D) -> bool: return Vector2(c.global_position.x, c.global_position.z).distance_to(q) < 2.2): continue
		var pc := add_car(q, s[1] * (1.0 if randf() < 0.8 else -1.0), "van" if randf() < 0.12 else "sedan", 0.0); pc.set_meta("kerb", true)
		if pc.get_meta("kind") == "sedan": paint(pc, Color(traffic.PAINT[randi() % traffic.PAINT.size()]))
		return
	while not park_spots.is_empty():
		var q: Vector2 = park_spots.pop_back(); var d := q.distance_to(me)
		if d < 8.0 or d > 160.0 or cars.size() > 5 and _seen(q, 90.0): continue
		var ok := true
		for c in cars: if Vector2(c.global_position.x, c.global_position.z).distance_to(q) < 12.0: ok = false
		if ok:
			var roll := randf(); var kind := "taxi" if roll < 0.1 else ("van" if roll < 0.24 else "sedan")
			var pc := add_car(q, street_dir(q), kind, maxf(3.6, city.half_width(q) - 1.1)); pc.set_meta("kerb", true)  # against this street's own kerb: at 3.2 m he sat in the lane and jammed the block
			if kind == "sedan": paint(pc, Color(traffic.PAINT[randi() % traffic.PAINT.size()]))
			return

func paint(n: Node3D, col: Color) -> void:
	for mi in Driver.bodywork(n):
		for i in mi.mesh.get_surface_count():
			var bm = mi.mesh.surface_get_material(i)
			if bm is StandardMaterial3D and not bm.resource_name in ["glass", "glass_clear", "cabin", "seat"]: bm = bm.duplicate(); bm.albedo_color = col; mi.set_surface_override_material(i, bm)

## Every pedestrian model shares one texture: shift the shirt to a random colour so the street isn't all one outfit.
const PED_SHADER := preload("res://scripts/ped.gdshader")
func _dress(n: Node3D, hue: float, top: String) -> void:
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			var bm = mi.mesh.surface_get_material(i)
			if bm is BaseMaterial3D and bm.albedo_texture:
				var sm := ShaderMaterial.new(); sm.shader = PED_SHADER; sm.set_shader_parameter("tex", bm.albedo_texture); sm.set_shader_parameter("hue", hue); sm.set_shader_parameter("grey_top", top == "grey"); sm.set_shader_parameter("olive_top", top == "olive"); sm.set_shader_parameter("plain", top == "")
				sm.set_shader_parameter("dark", randf() < 0.3); mi.set_surface_override_material(i, sm)

## Makes two base walkers read as a crowd: build (tall, short, broad, slight), and what they carry. Umbrellas
## (it's Vancouver), backpacks, tote bags and coffee cups. All plain meshes on the walker, no extra rig.
const KIT_COLS := ["#1d2a3a", "#7a1f2b", "#2f4f3a", "#d9b44a", "#3a3a3f", "#c45a2c", "#5b6f8f", "#e8e4dc"]
func _kit(n: Node3D) -> void:
	var had := n.get_child_count()
	var h := randf_range(0.9, 1.1); var w := randf_range(0.9, 1.15)
	n.scale = Vector3(w, h, w) * n.scale.x
	var col := Color(KIT_COLS[randi() % KIT_COLS.size()])
	var r := randf()
	if r < 0.22:  # umbrella over the right shoulder
		var u := Node3D.new(); u.position = Vector3(-0.28, 0.0, 0.05); n.add_child(u)
		var shaft := CylinderMesh.new(); shaft.top_radius = 0.012; shaft.bottom_radius = 0.012; shaft.height = 1.1; shaft.radial_segments = 4; shaft.rings = 1
		var sm := MeshInstance3D.new(); sm.mesh = shaft; sm.position.y = 1.45; u.add_child(sm)
		var canopy := CylinderMesh.new(); canopy.top_radius = 0.02; canopy.bottom_radius = 0.55; canopy.height = 0.28; canopy.radial_segments = 8; canopy.rings = 1
		var cmat := StandardMaterial3D.new(); cmat.albedo_color = col; cmat.roughness = 0.4; canopy.material = cmat
		var cm := MeshInstance3D.new(); cm.mesh = canopy; cm.position.y = 2.05; u.add_child(cm)
	elif r < 0.45:  # backpack
		var bag := BoxMesh.new(); bag.size = Vector3(0.32, 0.4, 0.16); var bm := StandardMaterial3D.new(); bm.albedo_color = col.darkened(0.2); bm.roughness = 0.8; bag.material = bm
		var bi := MeshInstance3D.new(); bi.mesh = bag; bi.position = Vector3(0, 1.2, -0.17); n.add_child(bi)
	elif r < 0.6:  # tote on the left hip
		var tote := BoxMesh.new(); tote.size = Vector3(0.08, 0.34, 0.3); var tm := StandardMaterial3D.new(); tm.albedo_color = col.lightened(0.3); tm.roughness = 0.9; tote.material = tm
		var ti := MeshInstance3D.new(); ti.mesh = tote; ti.position = Vector3(0.27, 0.82, 0.0); n.add_child(ti)
	elif r < 0.72:  # a coffee, obviously
		var cup := CylinderMesh.new(); cup.top_radius = 0.042; cup.bottom_radius = 0.034; cup.height = 0.14; cup.radial_segments = 8; cup.rings = 1
		var um := StandardMaterial3D.new(); um.albedo_color = Color("#f2efe8"); cup.material = um
		var ci := MeshInstance3D.new(); ci.mesh = cup; ci.position = Vector3(-0.24, 1.0, 0.16); n.add_child(ci)
	for k in range(had, n.get_child_count()): n.get_child(k).set_meta("kit", true)  # let go of when they fall (ragdoll.gd)

## The road is drawn up to 8 cm over the flat floor everybody stands on, so soles have to come up or the shoes go under.
const CURB := 0.07
func _stand_on_road(n: Node3D) -> void:
	for c in n.get_children(): if c is Node3D: c.position.y += CURB

## Gives a walker model Joshua's clips (one shared copy).
func _clips(ap: AnimationPlayer) -> void:
	if _lib == null:
		var donor := (load(ANIMS) as PackedScene).instantiate()
		_lib = (donor.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer).get_animation_library("").duplicate(true); donor.free()
	if ap.has_animation_library(""): ap.remove_animation_library("")
	ap.add_animation_library("", _lib)

## This walker, or one that is here already while the browser build is still fetching the others (web.gd).
func who(i: int) -> int:
	if ResourceLoader.exists(PEDS[i]): return i
	var here_now := range(PEDS.size()).filter(func(k): return ResourceLoader.exists(PEDS[k]))
	return here_now[i % here_now.size()]

## Everyone gets a turn before anyone comes round again, so you don't pass the same woman three times on one block.
var _bag := []
func _next_ped() -> int:
	if _bag.is_empty(): _bag = range(PEDS.size()); _bag.shuffle()
	return _bag.pop_back()

const CREW := [1, 2, 3]  # Pierce's people (thieves, runners): the hoodie, the bomber, the suit. Never the hi-vis worker, the grandma or the teen
func add_ped(at: Vector2, role := "", model := -1) -> Dictionary:
	var pick := who(CREW[randi() % CREW.size()] if role in ["thief", "runner", "snatcher"] else (1 if role in ["officer", "cop"] else _next_ped()))
	if model >= 0: pick = model
	var n: Node3D = (load(PEDS[pick]) as PackedScene).instantiate(); add_child(n); _stand_on_road(n)
	n.global_position = Vector3(at.x, 0.0, at.y); n.scale = Vector3.ONE * randf_range(0.92, 1.06)
	var d := street_dir(at) * (1.0 if randf() < 0.5 else -1.0)
	var ap: AnimationPlayer = null
	var f := n.find_children("*", "AnimationPlayer", true, false)
	if f.size():
		ap = f[0]; _clips(ap)
		if ap.has_animation("Casual_Walk"): ap.get_animation("Casual_Walk").loop_mode = Animation.LOOP_LINEAR; ap.play("Casual_Walk"); ap.seek(randf() * 1.0, true)
	_dress(n, randf_range(0.22, 0.9), PED_TOP.get(PEDS[pick].get_file().get_basename(), ""))  # (the shader also drops the metallic the export leaves on)
	_kit(n); lamplit(n)
	var p := {"node": n, "anim": ap, "dir": d, "speed": 1.2 + randf() * 0.4, "dead": false, "t": 0.0, "role": role}
	if role == "thief":
		var tag := MeshInstance3D.new(); var cone := CylinderMesh.new(); cone.top_radius = 0.0; cone.bottom_radius = 0.18; cone.height = 0.35
		var tm := StandardMaterial3D.new(); tm.albedo_color = Color("#e8343a"); tm.emission_enabled = true; tm.emission = Color("#e8343a"); tm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		cone.material = tm; tag.mesh = cone; tag.rotation_degrees.x = 180; tag.position.y = 2.25; n.add_child(tag)
		tag.visible = not "--nohud" in OS.get_cmdline_user_args()
		p.speed = 0.0
		if ap and ap.has_animation("Idle"): ap.play("Idle")
	peds.append(p)
	return p

var _fits := {}   # kind -> [scale, offset]

## A car body to parent under a node that faces the car's heading. "sedan" is the tintable default.
func car_body(kind := "sedan") -> Node3D:
	if kind == "boat": return _boat_body()
	if kind == "sedan" or not BODIES.has(kind) or not ResourceLoader.exists(BODIES[kind][0]):
		var s: Node3D = (load(CAR) as PackedScene).instantiate(); s.scale = Vector3.ONE * CAR_SCALE; s.position.y = CAR_LIFT; s.rotation.y = CAR_TURN; _plates(s, 0.845); see_through(s); Wheels.fit(s, "sedan"); return s
	var m: Node3D = (load(BODIES[kind][0]) as PackedScene).instantiate()
	var turn: float = BODIES[kind][2]
	if not _fits.has(kind):
		var box := car_box(m)
		var sc: float = BODIES[kind][1] / maxf(box.size.x, box.size.z)
		var mid := Basis(Vector3.UP, turn) * Vector3(box.get_center().x, 0.0, box.get_center().z) * sc
		_fits[kind] = [sc, Vector3(-mid.x, -box.position.y * sc, -mid.z)]
	var f: Array = _fits[kind]
	m.rotation.y = turn; m.scale = Vector3.ONE * float(f[0]); m.position = f[1]
	_plates(m); see_through(m); Wheels.fit(m, kind); return m

## Windows you can see into: pale glass, and an interior behind it that isn't pitch black. Panes a model left solid
## stay solid (nothing is modelled behind them).
const SEEN := {"glass": Color(0.45, 0.62, 0.72, 0.14), "glass_clear": Color(0.45, 0.62, 0.72, 0.14), "cabin": Color(0.27, 0.27, 0.29), "seat": Color(0.55, 0.43, 0.31)}
var _panes := {}   # the model's material -> ours
func see_through(m: Node3D) -> void:
	for mi in m.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			var bm = mi.mesh.surface_get_material(i)
			if bm is StandardMaterial3D and bm.resource_name == "paint":   # lacquer: a dark car shows its shape by what it reflects
				if not _panes.has(bm):
					var coat: StandardMaterial3D = bm.duplicate(); var c := coat.albedo_color; coat.albedo_color = Color(maxf(c.r, 0.2), maxf(c.g, 0.205), maxf(c.b, 0.22)) if c.v < 0.2 else c
					coat.metallic = 0.0; coat.metallic_specular = 0.8; coat.clearcoat_enabled = true; coat.clearcoat = 1.0; coat.clearcoat_roughness = 0.06; coat.rim_enabled = true; coat.rim = 0.3; coat.rim_tint = 0.3; _panes[bm] = coat
				mi.set_surface_override_material(i, _panes[bm]); continue
			if not bm is StandardMaterial3D or not SEEN.has(bm.resource_name): continue
			if bm.resource_name.begins_with("glass") and bm.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED: continue
			if not _panes.has(bm):
				var mine: StandardMaterial3D = bm.duplicate(); mine.albedo_color = SEEN[bm.resource_name]; _panes[bm] = mine
			mi.set_surface_override_material(i, _panes[bm])

## A licence plate front and back (made-up numbers). The model's nose points down -X. A model with its own blank plate
## (material "plate") gets the number on that; the rest get a plate of ours.
func _plates(m: Node3D, recess := 0.0) -> void:   # recess: how high (m) a model's own rear plate hollow is
	var box := car_box(m); var k := 1.0 / m.scale.x; var own := plate_panels(m)
	var no := "%s%s%d %d%d%s" % [char(65 + randi() % 26), char(65 + randi() % 26), randi() % 10, randi() % 10, randi() % 10, char(65 + randi() % 26)]
	for e: float in [-1.0, 1.0]:
		var p := Node3D.new(); p.name = "Plate" + ("Front" if e < 0.0 else "Rear"); m.add_child(p); p.scale = Vector3.ONE * k; p.rotation.y = e * PI / 2.0
		if own.has(e):
			var a: AABB = own[e]; p.position = Vector3(a.position.x if e < 0.0 else a.end.x, a.get_center().y, a.get_center().z) + Vector3(e * 0.002 * k, 0, 0)
		else:
			var hollow := recess > 0.0 and e > 0.0
			p.position = Vector3((box.position.x if e < 0.0 else box.end.x) + e * 0.012 * k, box.position.y + (recess if hollow else 0.56) * k, box.get_center().z)
			if hollow: p.position.x = _skin_x(m, p.position, box.end.x + k) + 0.012 * k
			var back := MeshInstance3D.new(); var q := QuadMesh.new(); q.size = Vector2(0.34, 0.12 if hollow else 0.15); back.mesh = q; p.add_child(back)
			var white := StandardMaterial3D.new(); white.albedo_color = Color("#e9edf2"); q.material = white; back.visibility_range_end = 40.0
		var t := Label3D.new(); t.text = no; t.font = load("res://assets/Seawall.ttf"); t.font_size = 48; t.pixel_size = 0.0014; t.modulate = Color("#14306b"); t.outline_size = 0; t.position.z = 0.004; p.add_child(t)
		t.visibility_range_end = 40.0

## Where the body's skin is at this height, coming in along the tail from x = `from`.
var _skins := {}
func _skin_x(m: Node3D, at: Vector3, from: float) -> float:
	var key := [m.scene_file_path, snappedf(at.y, 0.001)]
	if _skins.has(key): return _skins[key]
	var best := -INF; var a := Vector3(from, at.y, at.z); var b := Vector3(car_box(m).get_center().x, at.y, at.z)
	for mi in m.find_children("*", "MeshInstance3D", true, false):
		if mi.get_parent().name.begins_with("Plate"): continue
		var t: Transform3D = mi.transform; var up: Node = mi.get_parent()
		while up != m and up != null: t = (up as Node3D).transform * t; up = up.get_parent()
		var hit: Dictionary = mi.mesh.generate_triangle_mesh().intersect_segment(t.affine_inverse() * a, t.affine_inverse() * b)
		if not hit.is_empty(): best = maxf(best, (t * (hit.position as Vector3)).x)
	_skins[key] = best if best > -INF else from
	return _skins[key]

## The model's own blank plates: -1 (front) or 1 (rear) to the box round that one, in the body's own units.
func plate_panels(m: Node3D) -> Dictionary:
	var out := {}; var mid := car_box(m).get_center().x
	for mi in m.find_children("*", "MeshInstance3D", true, false):
		var t: Transform3D = mi.transform; var up: Node = mi.get_parent()
		while up != m and up != null: t = (up as Node3D).transform * t; up = up.get_parent()
		for i in mi.mesh.get_surface_count():
			var mat: Material = mi.mesh.surface_get_material(i)
			if mat == null or mat.resource_name != "plate": continue
			for v: Vector3 in mi.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]:
				var at: Vector3 = t * v; var e := -1.0 if at.x < mid else 1.0
				out[e] = (out[e] as AABB).expand(at) if out.has(e) else AABB(at, Vector3.ZERO)
	return out

## The box round every mesh of a car body, in the body's own units.
func car_box(m: Node3D) -> AABB:
	var box := AABB(); var first := true
	for mi in m.find_children("*", "MeshInstance3D", true, false):
		var t: Transform3D = mi.transform; var p: Node = mi.get_parent()
		while p != m and p != null: t = (p as Node3D).transform * t; p = p.get_parent()
		var b: AABB = t * mi.get_aabb()
		box = b if first else box.merge(b); first = false
	return box

## The charter boat (False Creek): a white hull with a blue stripe, a pointed bow and a cabin aft. Bow is -Z, like the cars.
func _boat_body() -> Node3D:
	var b := Node3D.new()
	var mat := func(c: String, rough: float, metal := 0.0) -> StandardMaterial3D:
		var m := StandardMaterial3D.new(); m.albedo_color = Color(c); m.roughness = rough; m.metallic = metal; m.cull_mode = BaseMaterial3D.CULL_DISABLED; return m
	var white: Material = mat.call("#f2f4f6", 0.25); var blue: Material = mat.call("#1c4f96", 0.35); var teak: Material = mat.call("#8f6a3f", 0.8)
	var dark: Material = mat.call("#1a2028", 0.4); var seat: Material = mat.call("#d9cdb8", 0.7); var glass: Material = mat.call("#16202a", 0.06, 0.4)
	# The hull, stern to bow. Each row: z, half width and height of the rail, half width and height of the chine, keel height.
	const RIBS := [[3.2, 1.12, 0.95, 0.92, -0.05, -0.30], [1.6, 1.20, 0.95, 1.0, -0.05, -0.36], [0.0, 1.20, 0.97, 1.0, -0.03, -0.38], [-1.4, 1.10, 1.03, 0.82, 0.03, -0.35], [-2.6, 0.78, 1.14, 0.46, 0.16, -0.22], [-3.4, 0.38, 1.24, 0.17, 0.36, 0.06], [-3.9, 0.02, 1.32, 0.01, 0.62, 0.44]]
	var skin := func(m: Material, at: Callable) -> void:  # a band of hull between two lines, both sides; at(rib) gives the two lines on the right side
		var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for side: float in [1.0, -1.0]: for i in RIBS.size() - 1:
			var p: Array = at.call(RIBS[i]); var q: Array = at.call(RIBS[i + 1]); var f := Vector3(side, 1, 1)
			for v: Vector3 in ([p[0], q[0], q[1], p[0], q[1], p[1]] if side > 0.0 else [p[0], q[1], q[0], p[0], p[1], q[1]]): st.add_vertex(v * f)
		st.generate_normals(); var mi := MeshInstance3D.new(); mi.mesh = st.commit(); mi.material_override = m; b.add_child(mi)
	var rail := func(r: Array, k: float) -> Vector3: return Vector3(lerpf(r[3], r[1], k), lerpf(r[4], r[2], k), r[0])
	skin.call(white, func(r: Array) -> Array: return [rail.call(r, 1.0), rail.call(r, 0.35)])
	skin.call(blue, func(r: Array) -> Array: return [rail.call(r, 0.35), rail.call(r, 0.0)])
	skin.call(dark, func(r: Array) -> Array: return [rail.call(r, 0.0), Vector3(0, r[5], r[0])])
	skin.call(white, func(r: Array) -> Array: return [rail.call(r, 1.0) * Vector3(0.88, 1, 1), rail.call(r, 1.0)])                         # the rail's flat top
	skin.call(white, func(r: Array) -> Array: return [Vector3(0, r[2] + 0.03, minf(r[0], -1.3)), Vector3(r[1] * 0.9, r[2], minf(r[0], -1.3))])   # the foredeck
	for p in [[Vector3(1.88, 0.05, 4.0), Vector3(0, 0.47, 1.12), teak], [Vector3(2.2, 1.0, 0.12), Vector3(0, 0.45, 3.16), white], [Vector3(1.9, 0.55, 0.5), Vector3(0, 0.72, -1.05), white],
		[Vector3(1.9, 0.42, 0.55), Vector3(0, 0.68, 2.75), seat], [Vector3(1.9, 0.4, 0.14), Vector3(0, 1.0, 2.98), seat], [Vector3(0.5, 0.75, 0.55), Vector3(0, 0.95, 3.5), dark], [Vector3(0.2, 0.9, 0.25), Vector3(0, 0.2, 3.5), dark]]:
		var mi := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = p[0]; mi.mesh = bm; mi.material_override = p[2]; b.add_child(mi); mi.position = p[1]
	var screen := MeshInstance3D.new(); var sm := BoxMesh.new(); sm.size = Vector3(1.9, 0.5, 0.03); screen.mesh = sm; screen.material_override = glass; b.add_child(screen); screen.position = Vector3(0, 1.22, -1.0); screen.rotation.x = 0.5
	return b

## People and cars also sit on layer 2, which is all the street lamps' real lights touch (props._lamplight).
static func lamplit(n: Node) -> void:
	for v: VisualInstance3D in n.find_children("*", "VisualInstance3D", true, false): v.layers |= 2

## Physics interpolation: a node moved on the physics tick (60 Hz) is drawn between its last two spots, so it glides
## at any frame rate instead of stepping. Call after placing it, so it doesn't streak in from where it was made.
## Headlights: two beams on whatever car you're in, up from dusk (or under a dark rain sky), so the road ahead isn't black at night.
var lamps: Node3D
func headlights() -> void:
	var dark: float = clampf((maxf(main.night, main.rain * 0.5) - 0.25) / 0.5, 0.0, 1.0)
	if car == null or not is_instance_valid(car) or car.get_meta("kind", "") == "boat" or dark <= 0.0:
		if lamps and is_instance_valid(lamps): lamps.visible = false
		return
	if lamps == null or not is_instance_valid(lamps):  # built once; it went with the car if that car was freed
		lamps = Node3D.new(); lamps.name = "Headlights"
		for x in [-0.62, 0.62]:
			var s := SpotLight3D.new(); s.position = Vector3(x, 0.72, 0.0); s.rotation.x = deg_to_rad(-7.0)  # aimed a little down the road
			s.spot_range = 40.0; s.spot_angle = 30.0; s.spot_attenuation = 0.7; s.light_color = Color(1.0, 0.95, 0.84); s.shadow_enabled = false
			lamps.add_child(s)
	if lamps.get_parent() != car:
		if lamps.get_parent(): lamps.get_parent().remove_child(lamps)
		car.add_child(lamps)
	lamps.position = Vector3(0, 0, -D.half(car).z); lamps.visible = true  # the nose: cars face -Z
	for s in lamps.get_children(): (s as SpotLight3D).light_energy = 3.2 * dark

func smooth(n: Node3D) -> void:
	lamplit(n)
	n.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON; n.reset_physics_interpolation()

func add_car(at: Vector2, dir: Vector2, kind := "sedan", off := 3.2) -> Node3D:
	var c := Node3D.new(); add_child(c); c.set_meta("kind", kind)
	var m: Node3D = car_body(kind); c.add_child(m)
	var side := dir.orthogonal() * off  # parked at the kerb, not in the lane centre
	var p := at + side
	if city.blocked(p): p = at - side
	c.global_position = Vector3(p.x, 0.0, p.y); c.rotation.y = atan2(-dir.x, -dir.y)
	solid(c); cars.append(c); smooth(c)
	return c

## Cars are solid on foot: one box per car (its D.half extents) on physics layer 2. The hero's capsule collides with
## layers 1 and 2, so he bumps into and slides along every car, parked, traffic, cruiser, mission car or wreck; the
## only way in is E. Shots, cop sight lines and the camera arm stay on layer 1. The body rides along with the car node
## (driven, on its traffic rail, knocked). A StaticBody3D, not an AnimatableBody3D: a kinematic body only takes its new
## spot at the next physics step, a static one at once, so exit and walker checks see where the car is now.
const CAR_LAYER := 2
func solid(n: Node3D) -> void:
	var e: Vector3 = D.half(n)
	var b := StaticBody3D.new(); b.name = "Solid"; b.collision_layer = CAR_LAYER; b.collision_mask = 0
	var s := CollisionShape3D.new(); var box := BoxShape3D.new(); box.size = e * 2.0; s.shape = box; s.position.y = e.y
	b.add_child(s); n.add_child(b)

## True if p (map coords) is inside a car's box: walkers turn round here instead of walking through.
var _pt := PhysicsPointQueryParameters3D.new()
func in_car(p: Vector2) -> bool:
	_pt.position = Vector3(p.x, 0.8, p.y); _pt.collision_mask = CAR_LAYER
	return not get_world_3d().direct_space_state.intersect_point(_pt, 1).is_empty()

## Where to head on foot to reach `to` without walking into a car: `to` itself if the line is clear, else the corner of
## the first car in the way (its box plus 0.8 m) that makes the shortest way round. The demo autopilot walks with it.
func detour(from: Vector3, to: Vector3) -> Vector3:
	var q := PhysicsRayQueryParameters3D.create(Vector3(from.x, 0.8, from.z), Vector3(to.x, 0.8, to.z), CAR_LAYER)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty() or not hit.collider is Node: return to
	var n: Node3D = (hit.collider as Node).get_parent(); var e: Vector3 = D.half(n) + Vector3(0.8, 0, 0.8)
	var lt: Vector3 = n.global_transform.affine_inverse() * to
	if absf(lt.x) < e.x + 0.5 and absf(lt.z) < e.z + 0.5: return to  # heading for this car (its door): walk up to it
	var best := to; var bd := INF
	for c in [Vector3(e.x, 0, e.z), Vector3(-e.x, 0, e.z), Vector3(e.x, 0, -e.z), Vector3(-e.x, 0, -e.z)]:
		var w: Vector3 = n.global_transform * c; w.y = from.y
		var d := Vector2(w.x - from.x, w.z - from.z).length() + Vector2(to.x - w.x, to.z - w.z).length()
		if d < bd: bd = d; best = w
	return best

## True if the hero's capsule fits standing at p: no building and no car box. Where getting out of a car puts him.
func hero_fits(p: Vector3) -> bool:
	if city.blocked(Vector2(p.x, p.z)): return false
	var q := PhysicsShapeQueryParameters3D.new(); var cap := CapsuleShape3D.new(); cap.radius = 0.4; cap.height = 1.6
	q.shape = cap; q.transform = Transform3D(Basis(), Vector3(p.x, 1.0, p.z)); q.collision_mask = CAR_LAYER
	return get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()

func _walk(dt: float) -> void:
	for p in peds:
		var n: Node3D = p.node
		if p.dead:
			p.t += dt
			if p.t > 45.0: n.visible = false
			continue
		if p.role == "thief":  # mission targets fight back once you're close
			var d: Vector3 = hero().global_position - n.global_position; d.y = 0.0
			if d.length() < 30.0:
				n.rotation.y = atan2(d.x, d.z); p.speed = 0.0
				p["gun_t"] = float(p.get("gun_t", randf_range(0.8, 1.8))) - dt
				if p.gun_t <= 0.0:
					p.gun_t = randf_range(1.1, 1.9)
					if p.anim and p.anim.has_animation("Walk_Forward_While_Shooting_inplace") and p.anim.current_animation != "Walk_Forward_While_Shooting_inplace": p.anim.play("Walk_Forward_While_Shooting_inplace")
					fire_at_hero(n.global_position + Vector3(0, 1.35, 0) + d.normalized() * 0.5, 0.3, 6.0)
			continue
		if p.role in ["runner", "snatcher"]: _run_off(p, n, dt); continue
		if fists.tick(p, n, dt): continue
		if p.role == "cop": _officer(p, n, dt); continue
		if _dodge(p, n, dt): continue
		if p.get("react_t", 0.0) > 0.0:
			p.react_t -= dt
			if p.react_t <= 0.0:  # done filming or running: walk on
				phone_out(n, false); p["reading"] = false
				p.speed = 1.2 + randf() * 0.4
				if p.anim and p.anim.has_animation("Casual_Walk"): p.anim.play("Casual_Walk")
		if not car and not entering: _bump(p, n)
		if p.get("bump_t", 0.0) > 0.0:
			p.bump_t -= dt
			if p.bump_t <= 0.0 and p.anim and p.anim.current_animation == "Right_Jab_from_Guard" and p.anim.has_animation("Casual_Walk"): p.anim.play("Casual_Walk")  # the jab's done: back to walking
			continue
		if p.speed <= 0.0: continue
		var cur := Vector2(n.global_position.x, n.global_position.z)
		if p.role == "" and p.get("react_t", 0.0) <= 0.0 and p.speed < 2.0:
			p["look_t"] = float(p.get("look_t", randf_range(0.0, 0.5))) - dt
			if p.look_t <= 0.0: p.look_t = 0.5; _keep_left(p, n, cur)
			if p.speed <= 0.0: continue
		var nxt: Vector2 = cur + p.dir * p.speed * dt
		if city.blocked(nxt + p.dir * 0.6) or randf() < 0.002 or (in_car(nxt + p.dir * 0.6) and not in_car(cur)): p.dir = -p.dir; continue
		if _in_road(nxt + p.dir * 1.2) and not _in_road(cur):  # the corner: round it onto the next street, or back the way they came
			var along: Vector2 = street_dir(nxt + p.dir * 1.5); along = along if randf() < 0.5 else -along
			p.dir = along if p.role == "" and absf(along.dot(p.dir)) < 0.8 and not _in_road(cur + along * 1.5) and not city.blocked(cur + along * 1.5) else -p.dir; continue
		n.global_position = Vector3(nxt.x, 0.0, nxt.y); n.rotation.y = lerp_angle(n.rotation.y, atan2(p.dir.x, p.dir.y), minf(1.0, 7.0 * dt)) if p.role == "" else atan2(p.dir.x, p.dir.y)

## Twice a second, for someone out for a walk: follow the street round its bends, keep 1 to 3 m off the kerb, and now and
## then stop to read the phone.
func _keep_left(p: Dictionary, n: Node3D, cur: Vector2) -> void:
	if randf() < 0.012:
		p["react_t"] = randf_range(3.0, 8.0); p["reading"] = true; p.speed = 0.0; phone_out(n, true)
		if p.anim and p.anim.has_animation("Idle"): p.anim.play("Idle", 0.3)
		return
	var c: float = city.road_dist(cur, 9.0) - city.half_width(cur)
	if c > 4.0 or c < 0.0: return   # a park, a plaza or a crossing: they know where they're going
	var along := street_dir(cur); along = along if along.dot(p.dir) >= 0.0 else -along
	if along.dot(p.dir) < 0.7: return
	var out := along.orthogonal()
	if city.road_dist(cur + out, 9.0) < city.road_dist(cur - out, 9.0): out = -out
	p.dir = (along + out * clampf((1.8 - c) * 0.25, -0.3, 0.3)).normalized()

## Auto drive: follows the GPS line in the right-hand lane at city speed and stops for what is in front.
## Touch a pedal or the wheel and it is yours again.
var autopilot := false
func toggle_autopilot() -> void:
	if autopilot: _auto_stop("AUTO DRIVE OFF"); return
	if car == null: return
	main.map.update_route()
	if main.map.route.size() < 2: _say("AUTO DRIVE", "Set a waypoint on the map first."); return
	autopilot = true; _say("AUTO DRIVE", "Touch the wheel to take over.")

func _auto_stop(why: String) -> void:
	autopilot = false; auto.erase("throttle"); auto.erase("steer"); _say(why, "")

var _held_t := 0.0    # auto drive: seconds stopped
var _round_t := 0.0   # seconds left of going round what stopped it: back up, then pass beside it
var _block := Vector2.ZERO
var _side := Vector2.ZERO
var _tries := 0       # how many times it has had to, without getting anywhere
var _from := Vector2.ZERO
func _autopilot(dt: float) -> void:
	if not autopilot: _held_t = 0.0; _round_t = 0.0; _tries = 0; return
	for a in ["forward", "back", "left", "right"]:
		if Input.is_action_pressed(a): _auto_stop("YOU'RE DRIVING"); return
	var r: PackedVector2Array = main.map.route; var me := here()
	if r.size() < 2 or me.distance_to(r[r.size() - 1]) < 14.0: _auto_stop("ARRIVED"); return
	var i := 0
	for k in r.size(): if r[k].distance_to(me) < r[i].distance_to(me): i = k
	var j := mini(i + 1, r.size() - 1)
	while j < r.size() - 1 and r[j].distance_to(me) < 9.0 + absf(car_v) * 0.6: j += 1
	var along := (r[j] - r[j - 1]).normalized()
	var aim: Vector2 = r[j] + Vector2(-along.y, along.x) * minf(2.6, city.half_width(r[j]) * 0.5)
	var fw := Vector2(-sin(car_h), -cos(car_h))
	_round_t = maxf(0.0, _round_t - dt)
	var past := _round_t > 0.0 and _round_t < 5.5
	if past and (_block - me).dot(fw) > -1.0: aim = _block + _side * 3.8 + along * 1.5
	var d := aim - me; var off := angle_difference(car_h, atan2(-d.x, -d.y))
	var want := minf(6.0 if absf(off) > 0.4 else 14.0, me.distance_to(r[r.size() - 1]) * 0.45)
	var things: Array = cars.map(func(c): return c) + traffic.cars.map(func(c): return c.node) + peds.filter(func(p): return not p.dead).map(func(p): return p.node)
	var near := Vector2.INF
	for n in things:
		if n == car or not is_instance_valid(n): continue
		var at := Vector2(n.global_position.x, n.global_position.z); var rel := at - me; var ahead := rel.dot(fw)
		var gap := 3.0 if past else 7.0 + absf(car_v) * 1.1
		if ahead > 0.0 and ahead < gap and absf(rel.dot(fw.orthogonal())) < (1.6 if past else 1.9):
			want = 0.0
			if near == Vector2.INF or rel.length() < me.distance_to(near): near = at
	if past: want = minf(want, 5.0)
	var stop: float = INF if past or wanted > 0 else traffic.red_on(r, i, me, car_v)  # nobody waits at a light with the police behind them
	if stop < INF: want = minf(want, maxf(0.0, stop * 0.7))
	var line: bool = stop < 3.0 or (near != Vector2.INF and traffic.cars.any(func(c): return c.get("queued", false) and near.distance_to(Vector2(c.node.global_position.x, c.node.global_position.z)) < 0.5))
	_held_t = _held_t + dt if absf(car_v) < 0.5 and not line else 0.0   # waiting at a light, or in the queue for one, isn't being stuck
	if _held_t > 2.5:   # it isn't going to move: a parked car, someone standing there, a pole
		_held_t = 0.0; _round_t = 7.0; _block = near if near != Vector2.INF else me + fw * 3.0
		_side = Vector2(along.y, -along.x)
		if city.blocked(_block + _side * 3.8): _side = -_side
		_tries = 1 if me.distance_to(_from) > 25.0 else _tries + 1; _from = me
		if _tries > 3: _auto_stop("BLOCKED. TAKE THE WHEEL"); return
	auto.steer = clampf(2.0 * sin(off) / clampf(d.length(), 4.0, 9.0 + absf(car_v) * 0.6) * maxf(car_v, 1.0) / maxf(turn_rate(maxf(car_v, 1.0)), 0.05), -1.0, 1.0) if absf(off) < 1.4 else signf(off)
	auto.throttle = clampf((want - car_v) * 0.5, -1.0 if car_v > 0.5 else 0.0, 1.0)
	if _round_t >= 5.5: auto.throttle = -0.25; auto.steer = 0.0

func _in_road(q: Vector2) -> bool:
	return city.road_dist(q, 9.0) < city.half_width(q) - 0.4

## A car bearing down on them: they dive out of its line, each to their own side, so a crowd scatters. Under 1 s of
## warning, so at speed you can still clip the slow ones.
const DODGE_WARN := 0.9
func car_going() -> Vector3: return Vector3(-sin(car_h), 0.0, -cos(car_h)) * car_v + Vector3(cos(car_h), 0.0, -sin(car_h)) * car_side   # over the ground: a slide counts
func _dodge(p: Dictionary, n: Node3D, dt: float) -> bool:
	if p.get("dodge_t", 0.0) > 0.0:
		p.dodge_t -= dt
		var to: Vector3 = n.global_position + p.dodge * 6.5 * dt
		if city.blocked(Vector2(to.x, to.z)): to = n.global_position
		to.y = sin(clampf(p.dodge_t / 0.6, 0.0, 1.0) * PI) * 0.35  # off the ground: it's a leap
		n.global_position = to
		if p.dodge_t <= 0.0:
			n.global_position.y = 0.0
			if p.anim and p.anim.has_animation("Casual_Walk"): p.anim.play("Casual_Walk")
		return true
	if car == null: return false
	var going := car_going(); var fast := going.length()
	if fast < 4.0: return false
	var fwd := going / fast
	var rel: Vector3 = n.global_position - car.global_position; rel.y = 0.0
	var ahead := rel.dot(fwd); var side := rel - fwd * ahead
	if ahead < 0.0 or ahead > fast * DODGE_WARN + 4.0 or side.length() > 2.4: return false
	var away: Vector3 = side.normalized() if side.length() > 0.05 else fwd.cross(Vector3.UP)
	p["dodge"] = away; p["dodge_t"] = 0.6; n.rotation.y = atan2(away.x, away.z)
	if p.anim and p.anim.has_animation("Run_02"): p.anim.get_animation("Run_02").loop_mode = Animation.LOOP_LINEAR; p.anim.play("Run_02", 0.05)
	return true

## A foot_chase runner: sprints away from you along the streets (at a corner or a wall he takes whichever way leads
## away), 5.6 m/s tiring to 3.4 over 20 s, so a running hero (6.5, winded after 9 s) closes in.
func _run_off(p: Dictionary, n: Node3D, dt: float) -> void:
	p.run_t = float(p.get("run_t", 0.0)) + dt
	var cur := Vector2(n.global_position.x, n.global_position.z); var me := here(); var away := (cur - me).normalized()
	p.turn_t = float(p.get("turn_t", 0.0)) - dt
	if p.turn_t <= 0.0 or city.blocked(cur + p.dir * 1.2):
		p.turn_t = 0.6
		var sd := street_dir(cur); var best: Vector2 = p.dir; var bs := -INF
		for d in [sd, -sd, sd.orthogonal(), -sd.orthogonal()]:
			if city.blocked(cur + d * 3.0): continue
			var score: float = d.dot(away) + (0.3 if d.dot(p.dir) > 0.9 else 0.0)  # keeps his line unless another way is clearly better
			if score > bs: bs = score; best = d
		p.dir = best
	p.speed = maxf(3.4, 5.6 - 0.11 * p.run_t)
	if p.anim and p.anim.has_animation("Run_02") and p.anim.current_animation != "Run_02":
		p.anim.get_animation("Run_02").loop_mode = Animation.LOOP_LINEAR; p.anim.play("Run_02")
	var nxt: Vector2 = cur + p.dir * p.speed * dt
	if not city.blocked(nxt): n.global_position = Vector3(nxt.x, 0.0, nxt.y)
	n.rotation.y = atan2(p.dir.x, p.dir.y)

## On foot you can't walk through people: you shoulder past, they stagger and stop a second; run into them and they
## get knocked a metre and turn to look at you.
const BUMP_R := 0.7
var bumps := 0
func _bump(p: Dictionary, n: Node3D) -> void:
	var h := hero(); var d: Vector3 = n.global_position - h.global_position
	if absf(d.y) > 50.0: return  # he's in a store's room (shops.gd), they're on the street under it
	d.y = 0.0
	var l := d.length()
	if l >= BUMP_R or l < 0.001: return
	var sep := d / l; var hv := Vector2(h.velocity.x, h.velocity.z).length()
	var push := (BUMP_R - l)
	if hv < 0.3:  # you're standing still and he walked into you: he steps round and carries on. No shove, no jab
		var round := sep.cross(Vector3.UP); if round.dot(Vector3(p.dir.x, 0, p.dir.y)) < 0.0: round = -round
		var past: Vector3 = n.global_position + sep * push + round * 1.2 * get_physics_process_delta_time()
		if not city.blocked(Vector2(past.x, past.z)): n.global_position = past
		else: p.dir = -p.dir
		return
	h.global_position -= sep * push * 0.5
	var shove := push * 0.5 + (0.9 if hv > 4.5 else 0.0)  # running hits harder
	var to: Vector3 = n.global_position + sep * shove
	if not city.blocked(Vector2(to.x, to.z)): n.global_position = to
	else: h.global_position -= sep * push * 0.5  # they're against a wall: you take all of it
	var side := Vector3(-sep.z, 0, sep.x); var hvel := Vector3(h.velocity.x, 0, h.velocity.z)
	if hvel.length() > 0.3: h.global_position += side * signf(side.dot(hvel) + 0.001) * minf(hvel.length(), 3.0) * get_physics_process_delta_time()  # and slide round them, the way you're already leaning
	if p.get("bump_t", 0.0) <= 0.0 and clock - float(p.get("bumped_at", -99.0)) > 6.0:  # once, not every time you touch
		bumps += 1; p["bumped_at"] = clock; p.dir = Vector2(sep.x, sep.z); p["bump_t"] = 1.2 if hv > 4.5 else 0.6
		n.rotation.y = atan2(-sep.x, -sep.z)  # turn round to see who did that
		if p.anim and hv > 4.5 and p.anim.has_animation("Right_Jab_from_Guard") and p.get("react_t", 0.0) <= 0.0:  # then a jab from Joshua's guard (not while fleeing or filming)
			p.anim.get_animation("Right_Jab_from_Guard").loop_mode = Animation.LOOP_NONE; p.anim.play("Right_Jab_from_Guard")
		if hv > 4.5: create_tween().tween_property(n, "rotation:x", -0.25, 0.12); get_tree().create_timer(0.5).timeout.connect(func(): if is_instance_valid(n) and not p.dead: n.rotation.x = 0.0)

func kill(p: Dictionary, from: Vector3, fling := Vector3.ZERO) -> void:
	if p.dead: return
	p.dead = true; p.t = 0.0; kills += 1; main.mark("kill_" + p.role if p.role != "" else "kill")
	var n: Node3D = p.node
	if main.shops: main.shops.drop(Vector2(n.global_position.x, n.global_position.z) + Vector2(randf_range(-0.6, 0.6), randf_range(-0.6, 0.6)), randi_range(10, 60))
	var away := (n.global_position - from); away.y = 0
	# down as a ragdoll, shoved the way the hit came: thrown by a car or a blast, or knocked off their feet by a round
	var thrown := fling.length() > 4.0
	var push := fling if thrown else (away.normalized() if away.length() > 0.01 else Vector3.BACK) * randf_range(1.5, 3.4)
	var doll = p.get("doll")
	if is_instance_valid(doll): doll.shove(push)   # already on the ground
	else: doll = Ragdoll.drop(n, push, randf_range(0.5, 0.9) if thrown else randf_range(0.85, 1.6), city)
	p["doll"] = doll
	if not doll:   # a rig it can't take falls the old way
		if fling.length() > 4.0: _fly(n, fling)
		var ap: AnimationPlayer = p.anim
		if away.length() > 0.01: n.rotation.y = atan2(-away.x, -away.z)  # face the shooter, fall back
		if ap and ap.has_animation("Shot_and_Fall_Backward"): ap.get_animation("Shot_and_Fall_Backward").loop_mode = Animation.LOOP_NONE; ap.play("Shot_and_Fall_Backward")
		elif ap and ap.has_animation("falling_down"): ap.get_animation("falling_down").loop_mode = Animation.LOOP_NONE; ap.play("falling_down")
		else: create_tween().tween_property(n, "rotation:x", -PI / 2, 0.4)
	if p.role == "cop": wanted = maxi(wanted, 3); wanted_t = 0.0   # they take that personally
	if p.role != "thief":  # armed mission targets shooting at you don't count: VPD calls it self-defence
		heat += 1  # bodies add up: 1 star, 2 at 3 down, 3 at 6, 4 at 10, 5 at 15
		var lvl := 1 if heat < 3 else (2 if heat < 6 else (3 if heat < 10 else (4 if heat < 15 else 5)))
		react(n.global_position, 25.0, 1.0); folk.seen(lvl, n.global_position); folk.post("kill")
	else: react(n.global_position, 25.0, 1.0)

## The punch button. The fight itself is in fight.gd.
var fists: Node
const Ragdoll := preload("res://scripts/ragdoll.gd")
func punch() -> void:
	if main.shops and main.shops.threaten(): return
	fists.swing()

## A body thrown by a car or a blast: a ballistic arc with a tumble, stopped short of walls, then it lands flat.
func _fly(n: Node3D, v: Vector3) -> void:
	var g := 18.0; var t_up := maxf(0.25, v.y / g); var T := 2.0 * t_up
	var start := n.global_position; var flat := Vector2(v.x, v.z)
	var reach := flat.length() * T; var dir := flat.normalized()
	var s := 1.0
	while s * reach > 1.0 and city.blocked(Vector2(start.x, start.z) + dir * s * reach): s -= 0.15  # don't sail into a building
	s = maxf(s, 0.0)
	var spin := randf_range(-1.0, 1.0)
	var arc := func(t: float):
		if not is_instance_valid(n): return
		n.global_position = start + Vector3(v.x * t * s, maxf(0.0, v.y * t - 0.5 * g * t * t), v.z * t * s)
		n.rotation.x = -t / T * PI * 1.5; n.rotation.z = spin * t * 4.0
	var tw := create_tween(); tw.tween_method(arc, 0.0, T, T)
	tw.tween_callback(func(): if is_instance_valid(n): n.rotation.x = -PI / 2.0; n.rotation.z = 0.0)

## Through the windshield: a hard head-on hit (about 85 km/h or more) throws the hero out over the bonnet.
## Scripted demo driving never does (it would derail the run); damage to your own car must be on.
func _eject(sp: float, at: Vector3) -> bool:
	if auto.has("throttle") or D.own_scale <= 0.0 or car == null: return false
	var fwd := Vector3(-sin(car_h), 0.0, -cos(car_h)) * signf(car_v if car_v != 0.0 else 1.0)
	var h := hero(); var c := car
	use(true); h.global_position = c.global_position + Vector3(0, D.half(c).y * 2.0 + 0.1, 0) + fwd * 1.6  # over the roof, clear of its box
	h.fling(fwd * sp * 0.55 + Vector3(0, 5.5, 0))
	D.burst(at + Vector3(0, 1.0, 0), Color(0.82, 0.9, 1.0), 40, 7.0, 1.2, 0.06)
	h.shake = 1.0; hurt(20.0 + (sp - 24.0) * 2.0)
	main.mark("eject")
	return true

## Health: cruisers that ram you hurt; at zero you're CANUCKED and wake up at VGH, $100 lighter, no stars.
const VGH := Vector2(-334.0, 2357.0)   # Vancouver General Hospital, 49.2621, -123.1233
func hurt(n: float) -> void:
	var soak := minf(main.armour, n); main.armour -= soak; n -= soak  # body armour takes it first
	main.health = maxf(0.0, main.health - n)
	if n > 1.0 and main.pad: main.pad.buzz(0.4, clampf(n / 30.0, 0.2, 1.0), 0.18)
	if main.health > 0.0 or dying: return
	_die()

## Dying: he drops in slow motion, the city drains to grey, CANUCKED comes up, then you wake at VGH.
## (Headless QA skips the wait; a recorded QA movie shows it.)
var dying := false
var death_fx: CanvasLayer
const DEATH_SHADER := """
shader_type canvas_item;
uniform sampler2D screen : hint_screen_texture, filter_linear;
uniform float amount = 0.0;
void fragment() {
	vec3 c = texture(screen, SCREEN_UV).rgb;
	float g = dot(c, vec3(0.3, 0.59, 0.11));
	vec3 grey = mix(vec3(g), vec3(g * 1.05, g * 0.9, g * 0.88), 0.6) * 0.85;
	float v = smoothstep(0.95, 0.35, distance(SCREEN_UV, vec2(0.5)));
	COLOR = vec4(mix(c, grey * mix(0.55, 1.0, v), amount), 1.0);
}
"""
func _die() -> void:
	if car: use(true)  # straight out: no climbing while he is dying
	var quick: bool = main.qa != "" and not (Engine.get_write_movie_path() != "" and "--demo" in OS.get_cmdline_user_args())  # the checklist QA respawns at once (its next checks run on the next frames); filmed demos play the fall
	if death_fx == null:
		death_fx = CanvasLayer.new(); death_fx.layer = 5; add_child(death_fx)
		var r := ColorRect.new(); r.set_anchors_preset(Control.PRESET_FULL_RECT); r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var sm := ShaderMaterial.new(); sm.shader = Shader.new(); sm.shader.code = DEATH_SHADER; r.material = sm; r.name = "Grey"; death_fx.add_child(r)
		var l := Label.new(); l.text = "CANUCKED"; l.name = "Title"; l.set_anchors_preset(Control.PRESET_FULL_RECT); l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.add_theme_font_override("font", main.ui.body); l.add_theme_font_size_override("font_size", 48)
		l.add_theme_color_override("font_color", Color("#e8343a")); l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9)); l.add_theme_constant_override("outline_size", 22)
		death_fx.add_child(l)
	main.mark("canucked"); folk.post("canucked")
	if quick: _respawn(_home(VGH), 100, "CANUCKED", "Vancouver General patched you up. -$100" if main.area == "downtown" else "The ER patched you up. -$100"); return
	dying = true
	var h := hero(); main._freeze(true); h.anim.speed_scale = 1.0
	var doll = Ragdoll.drop(h, Vector3(randf_range(-2, 2), 0, randf_range(-2, 2)), randf_range(0.8, 1.5), city)
	if not doll:
		for clip in ["Shot_and_Fall_Backward", "falling_down"]:
			if h.anim.has_animation(clip): h.anim.get_animation(clip).loop_mode = Animation.LOOP_NONE; h.anim.play(clip, 0.15); break
	var grey: ColorRect = death_fx.get_node("Grey"); var title: Label = death_fx.get_node("Title")
	death_fx.visible = true; (grey.material as ShaderMaterial).set_shader_parameter("amount", 0.0); title.modulate.a = 0.0; title.scale = Vector2.ONE * 1.4
	title.pivot_offset = get_viewport().get_visible_rect().size * 0.5
	Engine.time_scale = 0.3
	var tw := create_tween().set_ignore_time_scale(true).set_parallel(true)
	tw.tween_property(grey.material, "shader_parameter/amount", 1.0, 1.2)
	tw.tween_property(title, "modulate:a", 1.0, 0.35).set_delay(0.7); tw.tween_property(title, "scale", Vector2.ONE, 0.35).set_delay(0.7).set_trans(Tween.TRANS_BACK)
	await get_tree().create_timer(3.6, true, false, true).timeout
	Engine.time_scale = 1.0; death_fx.visible = false; dying = false
	if is_instance_valid(doll): doll.get_up(h, h.anim)
	main._freeze(false)
	_respawn(_home(VGH), 100, "CANUCKED", "Vancouver General patched you up. -$100" if main.area == "downtown" else "The ER patched you up. -$100")

## VGH and VPD are downtown spots; in the other towns you wake up or walk out in the middle of town.
func _home(p: Vector2) -> Vector2: return p if main.area == "downtown" else city.open_spot(Vector2.ZERO)

## BOOKED: at 2+ stars, on foot within 8 m of a stopped cruiser for 3 s. You walk out of VPD on Cambie, $200 lighter.
const VPD := Vector2(269.0, 2013.0)    # 2120 Cambie St, 49.2652, -123.1150
var book_t := 0.0
func booked() -> void:
	book_t = 0.0; folk.post("booked"); _respawn(_home(VPD), 200, "BOOKED", "Released from the station on Cambie. -$200" if main.area == "downtown" else "Released from the local detachment. -$200")

var lives := 0
func _respawn(where: Vector2, fee: int, title: String, sub: String) -> void:
	if car: use(true)
	var h := hero(); var spot: Vector2 = city.open_spot(where); city.near(spot)
	h.global_position = Vector3(spot.x, 0.5, spot.y); h.velocity = Vector3.ZERO; h.stop_fling()
	main.health = 100.0; main.armour = 0.0; main.cash = maxi(0, main.cash - fee); wanted = 0
	for c in cops: c.node.queue_free()
	for p in peds.duplicate(): if p.role == "cop": peds.erase(p); p.node.queue_free()
	cops.clear(); blocks.clear(); cop_t = 0.0; block_t = 0.0
	lives += 1  # a climb in or out cut short by this respawn sees it and stops (_get_in, use)
	if car == null:  # control always comes back: a death mid-climb, mid-fling or mid-pause left him frozen on the hospital steps
		entering = false; h.driving = false; h.speed_kick = 0.0; h.visible = true; h.collision_layer = 1; h.collision_mask = 3
		h.set_physics_process(true); h.set_process_unhandled_input(true); h.reset_physics_interpolation()
		if h.anim: h.anim.speed_scale = 1.0
	Engine.time_scale = 1.0
	_say(title, sub)
	if not step().is_empty() and title in mission.def.get("fail", []): _fail(title)

func crime(stars: int) -> void:
	wanted = mini(5, wanted + stars); wanted_t = 0.0

## The next epilogue line: letterboxed, the camera swinging round the hero, 4.5 s each.
func _epilogue() -> void:
	var e: Array = epilogue.pop_front(); _say(e[0], e[1]); banner_t = 4.5
	main.ui.letterbox(4.4); hero().cine_t = 4.5

# --- guns -------------------------------------------------------------------------------

## Walkers near something bad react like people do: most run, some stop and film it on their phone (then walk
## on), a few freeze. `scare` 0..1: a death sends everyone, a fender bender only turns a few heads.
func react(at: Vector3, radius: float, scare: float) -> void:
	folk.scare(at, radius)
	for o in peds:
		if o.dead or o.role != "" or (o.get("react_t", 0.0) > 0.0 and not o.get("reading", false)): continue
		var d: Vector3 = o.node.global_position - at; d.y = 0.0
		if d.length() > radius: continue
		if o.get("reading", false): o.reading = false; o.react_t = 0.01; phone_out(o.node, false)   # looks up from the phone
		var r := randf()
		if r < 0.55 * scare:  # run away
			o.dir = Vector2(d.x, d.z).normalized(); o.speed = 4.5; o.react_t = 6.0
			if o.anim and o.anim.has_animation("Run_02"): o.anim.get_animation("Run_02").loop_mode = Animation.LOOP_LINEAR; o.anim.play("Run_02")
		elif r < 0.55 * scare + 0.35:  # stop, turn, film it
			o.speed = 0.0; o.react_t = randf_range(4.0, 7.0); o.node.rotation.y = atan2(-d.x, -d.z)
			if o.anim and o.anim.has_animation("Idle"): o.anim.play("Idle")
			phone_out(o.node, true)
		elif r < 0.55 * scare + 0.45:  # freeze
			o.speed = 0.0; o.react_t = randf_range(2.0, 4.0)
			if o.anim and o.anim.has_animation("Idle"): o.anim.play("Idle")

## A walker's phone, up in front of them (filming, or calling you in) or away.
func phone_out(n: Node3D, on: bool) -> void:
	var ph: MeshInstance3D = n.get_node_or_null("Phone")
	if ph == null:
		if not on: return
		ph = MeshInstance3D.new(); ph.name = "Phone"; ph.set_meta("kit", true); var pb := BoxMesh.new(); pb.size = Vector3(0.075, 0.15, 0.01)
		var pm := StandardMaterial3D.new(); pm.albedo_color = Color("#111318"); pm.emission_enabled = true; pm.emission = Color("#9cc8ff"); pm.emission_energy_multiplier = 0.6; pb.material = pm
		ph.mesh = pb; ph.position = Vector3(0.0, 1.48, 0.32); n.add_child(ph)
	ph.visible = on

func shoot() -> void:
	if cool > 0.0 or reload_t > 0.0: return
	if ammo <= 0: _gun_sound("empty"); reload(); return
	var W: Dictionary = WEAPONS[weapon]
	cool = W.cool; ammo -= 1; owned[weapon] = ammo
	if main.pad: main.pad.buzz(0.5, 0.15, 0.08)
	react(hero().global_position, 35.0, 0.9)  # gunfire: people scatter
	var h := hero()
	var from: Vector3 = h.cam.global_position
	var fwd: Vector3 = -h.cam.global_transform.basis.z
	if auto.has("aim"): fwd = (auto.aim - from).normalized()
	elif car: from += fwd * maxf(0.0, (car.global_position + Vector3(0, 1.6, 0) - from).dot(fwd))  # a drive-by: the chase camera hangs well back, so the round starts level with your car, not in whatever is behind it
	elif assist:  # aim assist: a round that would just miss someone close to the crosshair finds them
		var best := 0.07; var snap := fwd
		for p in peds:
			if p.dead: continue
			var to: Vector3 = p.node.global_position + Vector3(0, 1.2, 0) - from
			if to.length() > 45.0: continue
			var a := fwd.angle_to(to)  # always against the crosshair, never a previous snap
			if a < best and shot_ray(from, to.normalized(), to.length()).get("kind", "") != "world": best = a; snap = to.normalized()
		fwd = snap
	if car == null:
		h.model.rotation.y = atan2(fwd.x, fwd.z) + h.turn  # face where you shoot
		h.shoot_t = 0.6
		if h.aimer: h.aimer.aim_dir = fwd
	var muzzle := h.global_position + Vector3(0, 1.35, 0) + Vector3(fwd.x, 0, fwd.z).normalized() * 0.6
	flash.global_position = muzzle; flash.light_energy = 6.0
	if car == null: h.flash_gun()
	if car == null and not W.get("boom", false): D.eject(muzzle - Vector3(fwd.x, 0, fwd.z).normalized() * 0.35, Vector3(-fwd.z, 0, fwd.x).normalized())  # brass out to the right
	create_tween().tween_property(flash, "light_energy", 0.0, 0.08)
	var any_ped := false
	for k in int(W.pellets):  # a shotgun throws a cone of pellets; the rest one round
		var d := fwd
		if W.spread > 0.0: d = (fwd + Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * W.spread).normalized()
		var r := shot_ray(from, d, W.range)
		_tracer(muzzle, r.at)
		if W.get("boom", false): _blast(r.at); continue
		if r.kind == "ped": any_ped = true; D.impact(r.at, -d, "ped"); kill(r.ped, h.global_position)
		elif r.kind != "none":
			D.impact(r.at, r.normal, r.kind, r.get("car"))
			if r.kind == "world" and main.shops: main.shops.shot(r.at)  # a gas pump
			if r.kind == "world" and city.store and city.store.in_door(r.at): _break_in()
	if shot_snd.stream != shot_snds[weapon]: shot_snd.stream = shot_snds[weapon]
	shot_snd.global_position = muzzle; shot_snd.pitch_scale = randf_range(0.95, 1.05); shot_snd.play()
	h.pitch = clampf(h.pitch + W.kick, -1.3, 0.9); h.yaw += randf_range(-0.005, 0.005) * (1.0 + W.kick * 40.0); h.shake = maxf(h.shake, 0.08 + W.kick * 2.0)  # kick
	if not any_ped and wanted == 0: folk.seen(1, h.global_position, 60.0)  # gunfire downtown gets you noticed, if anyone is there to hear it
	if ammo == 0: reload()

## Where a round from `from` along `dir` stops: the nearest of a pedestrian, a car (traffic, parked, cruiser) and the
## world (buildings, ground). Returns {kind: ped|car|world|none, at, normal, ped, car}.
func shot_ray(from: Vector3, dir: Vector3, reach: float) -> Dictionary:
	var out := {"kind": "none", "at": from + dir * reach, "normal": -dir}; var best := reach
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * reach); q.exclude = [hero().get_rid()]; q.collision_mask = 1  # cars: D.ray_car below
	var w := get_world_3d().direct_space_state.intersect_ray(q)
	if not w.is_empty(): best = from.distance_to(w.position); out = {"kind": "world", "at": w.position, "normal": w.normal}
	for p in peds:
		if p.dead: continue
		var c: Vector3 = p.node.global_position + Vector3(0, 1.1, 0)
		var t: float = (c - from).dot(dir)
		if t < 0.5 or t > best: continue
		if (from + dir * t).distance_to(c) < 0.65: best = t; out = {"kind": "ped", "at": from + dir * t, "normal": -dir, "ped": p}
	var all: Array = cars.duplicate()
	for c in traffic.cars: all.append(c.node)
	for c in cops: all.append(c.node)
	for n in all:
		if n == car or not is_instance_valid(n) or n.global_position.distance_to(from) > best + 4.0: continue
		var t: float = D.ray_car(from, dir, n)
		if t > 0.3 and t < best: best = t; out = {"kind": "car", "at": from + dir * t, "normal": -dir, "car": n}
	return out

## A moving car is a hard target: the faster you drive, the more shots miss (at 10 m/s half of them, at 20 a third).
func aim_odds(acc: float) -> float:
	return acc / (1.0 + absf(car_v) / 10.0) if car else acc

## Someone shoots at the hero from `from` (a cop leaning out, a thief): a tracer and a bang, and a hit some of the time.
## A wall in the way means no shot. In a car, the car soaks most of it.
func fire_at_hero(from: Vector3, acc: float, dmg: float) -> bool:
	var to := hero().global_position + Vector3(0, 1.1, 0)
	if car: to = car.global_position + Vector3(0, 0.9, 0)
	var q := PhysicsRayQueryParameters3D.create(from, to); q.exclude = [hero().get_rid()]; q.collision_mask = 1  # walls, not car boxes
	if not get_world_3d().direct_space_state.intersect_ray(q).is_empty(): return false
	var hit := randf() < aim_odds(acc)
	var end := to if hit else to + Vector3(randf_range(-1.6, 1.6), randf_range(-0.6, 1.2), randf_range(-1.6, 1.6))
	_tracer(from, end); enemy_snd.global_position = from; enemy_snd.play(); shots_at_hero += 1; main.mark("shot_at")
	if hit:
		var d := (end - from).normalized()
		if car: D.hit(car, end, d, dmg * 0.5); D.impact(end, -d, "car", null); hurt(dmg * 0.3)
		else: hurt(dmg)  # no blood burst on the hero: it hung on him like red paint
		hero().shake = maxf(hero().shake, 0.3)
	return true

func reload() -> void:
	if reload_t > 0.0 or ammo == mag(): return
	reload_t = WEAPONS[weapon].reload
	_gun_sound("reload")

func _gun_sound(what: String) -> void:
	if not hero(): return
	gun_snd.stream = shot_snds[what]; gun_snd.global_position = hero().global_position + Vector3(0, 1.2, 0); gun_snd.pitch_scale = randf_range(0.95, 1.05); gun_snd.play()

func mag() -> int: return int(WEAPONS[weapon].mag)

## Pick a gun you own: the hand mesh changes, and the round count is that gun's.
func pick_weapon(w: String) -> void:
	if not owned.has(w) or w == weapon: return
	owned[weapon] = ammo; weapon = w; ammo = int(owned[w]); reload_t = 0.0; cool = 0.2
	if hero(): hero().set_gun(w)
	if ammo <= 0: reload()

func next_weapon(step := 1) -> void:
	var have: Array = ORDER.filter(func(x): return owned.has(x))
	pick_weapon(have[(have.find(weapon) + step + have.size()) % have.size()])

## A pickup: the gun goes in your bag with a full mag (one you have already gets a fresh mag). It never swaps what's
## in your hand mid-fight; 1 to 6 or X when you want it.
func give_weapon(w: String) -> void:
	owned[w] = int(WEAPONS[w].mag)
	if w == weapon: ammo = owned[w]; reload_t = 0.0

## A launcher round: everything within a few metres goes up.
func _blast(at: Vector3) -> void:
	D.burst(at, Color(1.0, 0.6, 0.15), 40, 9.0, 0.7, 0.9, 2.0); D.burst(at, Color(0.12, 0.12, 0.12, 0.8), 14, 6.0, 1.6, 0.25)
	D.boom_snd.global_position = at; D.boom_snd.play(); D._shake(at, 1.0)
	for p in peds:
		if not p.dead and p.node.global_position.distance_to(at) < 6.0:
			var away: Vector3 = p.node.global_position - at; away.y = 0.0
			kill(p, at, away.normalized() * 9.0 + Vector3(0, 8.0, 0))
	var near: Array = []
	near.append_array(cars); for x in cops: near.append(x.node)
	for x in traffic.cars: near.append(x.node)
	for c in near:
		if is_instance_valid(c) and c != car and c.global_position.distance_to(at) < 6.5: D.explode(c)
	if hero().global_position.distance_to(at) < 5.0: hurt(35.0)
	crime(2); folk.post("boom")  # no witness needed: half the city heard that
	if main.shops: main.shops.blast(at)  # gas pumps go up too

func _tracer(a: Vector3, b: Vector3) -> void:
	var m := MeshInstance3D.new(); var bx := BoxMesh.new(); var len := a.distance_to(b); if len < 0.5: return
	var streak := minf(len, 4.0); var go := (b - a) / len   # a short streak that flies, not a rod from the gun to the wall
	bx.size = Vector3(0.014, 0.014, streak); var mat := StandardMaterial3D.new(); mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.86, 0.5, 0.9); mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; bx.material = mat; m.mesh = bx
	add_child(m); m.global_position = a + go * streak * 0.5; m.look_at(b + go, Vector3.UP if absf(go.y) < 0.99 else Vector3.RIGHT)
	var tw := create_tween(); tw.tween_property(m, "global_position", b - go * streak * 0.5, clampf(len / 400.0, 0.03, 0.12)); tw.tween_callback(m.queue_free)

# --- cars ---------------------------------------------------------------------------------

## What the use button would do right now, for the touch screen's one button. "" hides it.
func use_label() -> String:
	if dying: return ""
	if entering: return "PULL" if hang > 0.0 else ""  # the struggle for the wheel
	if car: return "" if absf(car_v) > 6.0 else "GET OUT"
	var h := hero()
	if h == null: return ""
	if main.house and main.house.at_door(): return "OPEN"
	if main.house and main.house.near() != "": return "TALK"
	if city.store and city.store.at_door(h.global_position): return "BREAK IN"
	if not contact.is_empty() and here().distance_to(contact.at) < TALK: return "TALK"
	var shop: String = main.shops.use_label() if main.shops else ""
	if shop != "": return shop
	for c in cars:
		if not D.wrecked(c) and c.global_position.distance_to(h.global_position) < 4.5: return "GET IN"
	return "GET IN" if traffic.nearest(h.global_position, 4.5) != null else ""

func use(quick := false) -> void:
	if entering: pull(); return
	var h := hero()
	if car == null and main.house and main.house.talk(): return
	if car == null and city.store and city.store.at_door(h.global_position): _break_in(); return
	if car == null and not contact.is_empty() and here().distance_to(contact.at) < TALK: talk(); return
	if car and mission.has("ride") and not quick and absf(car_v) > 0.5: _say("DAD'S DRIVING", "Stay in. Shoot."); return  # stopped, you can hop out (a vest he can't reach from the seat)
	if car:  # get out on the kerb side
		var e: Vector3 = D.half(car); var fw := Vector3(-sin(car_h), 0, -cos(car_h))
		var side := Vector3(cos(car_h), 0, -sin(car_h)) * (e.x + 1.4)
		var step := side  # kerb side, then the other side, then behind and in front: never into a wall or another car
		var boat: bool = car.get_meta("kind", "") == "boat"
		if boat:  # off a boat: only onto dry land within a short hop
			step = Vector3.INF
			for o in [side, -side, -fw * (e.z + 0.9), fw * (e.z + 0.9), side * 2.5, -side * 2.5, fw * (e.z + 4.0)]:
				var q: Vector3 = car.global_position + o
				if not city.wet(Vector2(q.x, q.z)) and hero_fits(q): step = o; break
			if step == Vector3.INF:
				if not quick: _say("NOT HERE", "Pull up to the shore."); return
				step = Vector3.ZERO  # died or switched at sea: he still comes out of the boat
		else:
			for o in [side, -side, -fw * (e.z + 0.9), fw * (e.z + 0.9)]:
				if hero_fits(car.global_position + o): step = o; break
		var animate: bool = not quick and (main.qa == "" or ((Engine.get_write_movie_path() != "" or _climb_qa()) and main.demo))
		if animate and not boat and hero_fits(car.global_position - side): step = -side  # the driver's door
		var left_side: bool = step == -side and not boat
		var was := car
		var out: Vector3 = car.global_position + step
		var seat: Vector3 = car.global_position + step.normalized() * (step.length() - 1.0)  # the open door, just clear of the body
		tyres.rest(car); car = null; car_v = 0.0; car_side = 0.0; _car_audio_off()
		h.driving = false; h.speed_kick = 0.0
		if animate:  # getting out: the door swings, he climbs out of the seat and clear of the car
			entering = true
			var life := lives
			if left_side:
				var stand := Driver.stand(was, self)
				h.global_position = Vector3(stand.x, was.global_position.y, stand.z)  # on the road, where the climb ends
				await _climb(h, was, true)
				seat = h.global_position
			else:
				_door(seat)
				if is_instance_valid(was): Driver.unseat(was)
			if life != lives: entering = false; return
			h.global_position = Vector3(seat.x, out.y + 0.2, seat.z); h.visible = true
			var away := out - seat; away.y = 0.0
			if h.model and away.length() > 0.01: h.model.rotation.y = atan2(away.x, away.z) + h.turn
			h._play("walk")
			var tw := create_tween(); tw.tween_property(h, "global_position", out + Vector3(0, 0.2, 0), 0.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			await tw.finished
			entering = false; auto.erase("use")
			if life != lives: return  # respawned while stepping out: _respawn already put him on his feet somewhere else  # a scripted press made while he climbed out is stale: it would put him straight back in
		h.global_position = out + Vector3(0, 0.2, 0); h.reset_physics_interpolation(); h.visible = true; h.set_physics_process(true); h.collision_layer = 1; h.collision_mask = 3  # world and cars
		return
	var best: Node3D = null; var bd := 4.5
	for c in cars:
		if D.wrecked(c): continue
		var d := c.global_position.distance_to(h.global_position)
		if d < bd: bd = d; best = c
	var want = mission.get("car") if not mission.is_empty() and step().get("this", false) else null
	if want != null and is_instance_valid(want) and want.global_position.distance_to(h.global_position) < 5.5: best = want; bd = -1.0  # the step wants the mission car: never jack a passing taxi instead
	var tc = traffic.nearest(h.global_position, 4.5)
	if tc != null and tc.node.global_position.distance_to(h.global_position) < bd:  # pull the driver out
		best = traffic.take(tc, "", _by_hand()); cars.append(best)
	if best == null: return
	if not best.has_meta("yank"): Driver.unseat(best)
	var life := lives
	await _get_in(h, best)
	if is_instance_valid(best) and best.has_meta("yank"): _let_go(best)  # it was called off on the way: they get out by themselves
	if life != lives: entering = false; return  # he died or was booked while climbing in: he's at the hospital now, not in that car
	auto.erase("use")  # a scripted press made during the climb-in is stale: it would pull him straight back out
	if not is_instance_valid(best) or D.wrecked(best): h.set_physics_process(true); h.collision_layer = 1; h.collision_mask = 3; h.visible = true; if is_instance_valid(best): Driver.unseat(best)
	if not is_instance_valid(best) or D.wrecked(best): return  # it blew up as he got in: he's still on foot
	_unpin(best)
	car = best; car_h = best.rotation.y; car_v = 0.0; car_side = 0.0; smooth(best)
	h.visible = false; h.set_physics_process(false); h.collision_layer = 0; h.collision_mask = 0; h.velocity = Vector3.ZERO
	h.driving = true
	engine.play()
	if car != mission.get("car") and not car.has_meta("mine"):  # it's not your car (a star at most: jacking doesn't stack), and the driver you pulled out has a phone
		folk.post("jack")
		if wanted == 0: folk.seen(1, car.global_position)

## A car with a wall at its nose and its tail can't move. Take one and it comes out onto the nearest lane, pointing the
## way it faced, in the first free gap.
func _unpin(c: Node3D) -> void:
	if c.get_meta("kind", "") == "boat": return
	var p := Vector2(c.global_position.x, c.global_position.z); var f := Vector2(-sin(c.rotation.y), -cos(c.rotation.y))
	if not city.blocked(p) and not (city.blocked(p + f * 2.4) and city.blocked(p - f * 2.4)): return
	var l: Array = city.lane_near(p, f)
	if l.is_empty(): return
	var d: Vector2 = (l[1] - l[0]).normalized(); var at: Vector2 = Geometry2D.get_closest_point_to_segment(p, l[0], l[1]) + d.orthogonal() * traffic.LANE
	for room in [10.0, 2.4]:  # with a car length or two free ahead if there is such a gap, else any gap it fits in
		for off in [0.0, 7.0, -7.0, 14.0, -14.0]:
			var q: Vector2 = at + d * off; var free := true
			var k := -2.4
			while k <= room and free: free = not city.blocked(q + d * k) and not in_car(q + d * k); k += 1.2
			if not free: continue
			c.global_position = Vector3(q.x, 0.0, q.y); c.rotation.y = atan2(-d.x, -d.y); return

## The door: a short low thunk (the crash sample pitched down and cut off), not a squeak.
func _door(at: Vector3) -> void:
	door_snd.global_position = at; door_snd.play()
	get_tree().create_timer(0.3).timeout.connect(func(): if is_instance_valid(door_snd): door_snd.stop())

## Straight into the driver's seat, rolling at v (an area handoff, QA).
func drive_now(c: Node3D, v: float) -> void:
	var h := hero(); car = c; car_h = c.rotation.y; car_v = v; smooth(c); h.reset_physics_interpolation()
	h.visible = false; h.set_physics_process(false); h.collision_layer = 0; h.collision_mask = 0; h.velocity = Vector3.ZERO
	h.driving = true; engine.play()

## --climb: a headless mission demo plays the climb in and out like a film does, so CI catches what only films showed.
func _climb_qa() -> bool: return main.demo and "--climb" in OS.get_cmdline_user_args()

## Getting in: he walks round to the driver's door, turns, and drops into the seat (about 0.8 s). Headless QA skips it.
var entering := false
var climb_anyway := false  # QA: walk up and climb in like a real game does
func _get_in(h: Node3D, c: Node3D) -> void:
	if not _by_hand(): return  # QA checks need him in the seat at once; only mission films (and --climb) show the climb
	entering = true
	var life := lives  # die or get booked on the way and the climb is off: _respawn already put him on his feet
	h.set_physics_process(false); h.collision_layer = 0; h.collision_mask = 0; h.velocity = Vector3.ZERO
	var pace: float = h.map.get("walk_speed", h.WALK)
	for goal: Vector3 in Driver.approach(c, self, h.global_position):
		goal.y = h.global_position.y
		var leg := goal - h.global_position
		if leg.length() < 0.05: continue
		if h.model: h.model.rotation.y = atan2(leg.x, leg.z) + h.turn
		h._play("walk", 1.4)  # brisk, and the clip keeps pace with the ground so his feet don't skate
		while h.global_position.distance_to(goal) > 0.01:  # not a tween: one would carry on and drag him back from the hospital
			await get_tree().physics_frame
			if life != lives or not is_instance_valid(c): entering = false; return
			h.global_position = h.global_position.move_toward(goal, pace * 1.4 * get_physics_process_delta_time())
	if h.model:  # turn to face the way the car does
		var a0: float = h.model.rotation.y; var a1: float = c.rotation.y + PI + h.turn
		h._play("idle")
		var face := create_tween(); face.tween_method(func(k: float) -> void: h.model.rotation.y = lerp_angle(a0, a1, k), 0.0, 1.0, 0.18)
		await face.finished
	if life == lives and is_instance_valid(c) and c.has_meta("yank"): await _yank(h, c)
	if life == lives and is_instance_valid(c): await _climb(h, c, false)
	entering = false

## Do we act it out? QA checks need him in the seat at once; only mission films (and --climb) show the climb.
func _by_hand() -> bool: return main.qa == "" or climb_anyway or (Engine.get_write_movie_path() != "" and main.demo) or _climb_qa()

## Haul the driver out: the door opens, he gets both hands on them, and about half of them hold on to the wheel. Hammer E
## (Triangle, or tap PULL) to win; the grip goes in the end either way. They land on the road, and then they run or come
## back at you.
var hang := 0.0          # how hard they're still holding on, 1 to 0
func pull() -> void: hang -= 0.17
func _yank(h: Node3D, c: Node3D) -> void:
	var p: Dictionary = c.get_meta("yank"); var life := lives; var seat: Node3D = c.get_node_or_null("Driver")
	_door(c.global_position)
	var left := -c.global_transform.basis.x.normalized(); var ahead := -c.global_transform.basis.z.normalized()
	var at: Vector3 = c.to_global(Driver.geom(c, self).seat); var arms: SkeletonModifier3D = preload("res://scripts/arms.gd").on(h, h.model, h.turn)
	h.model.rotation.y = atan2(-left.x, -left.z) + h.turn; h._play("idle")
	var from: Transform3D = seat.transform if seat else Transform3D.IDENTITY
	h.pulling = true
	hang = 1.0 if randf() < 0.5 else 0.0; var tries := hang > 0.0; var t := 0.0
	while t < 0.3 or hang > 0.0:
		await get_tree().physics_frame
		if life != lives or not is_instance_valid(c): break
		var dt := get_physics_process_delta_time(); t += dt; hang -= 0.28 * dt
		Driver.door(c, self, maxf(0.002, smoothstep(0.0, 0.3, t)))
		if tries and t > 0.3: banner = "PULL!\n" + ("Tap PULL, fast" if main.touch else main.pad.names("Hammer {Y}") if main.pad and main.pad.on else "Hammer E"); banner_t = 0.2
		var tug := sin(t * 17.0) * 0.05 if t > 0.3 else 0.0
		if arms: arms.active = true; arms.hold = [at + Vector3(0, 0.35, 0) + ahead * 0.14 + left * (0.2 + tug), at + Vector3(0, 0.3, 0) - ahead * 0.14 + left * (0.2 + tug)]
		if is_instance_valid(seat): seat.transform = Transform3D(from.basis, from.origin + Vector3(-0.06 - tug, 0, 0))
	if is_instance_valid(seat):  # out they come, over the sill
		var tw := create_tween(); tw.tween_property(seat, "transform", Transform3D(Basis(Vector3.BACK, 0.9) * from.basis, from.origin + Vector3(-0.95, 0.12, 0.15)), 0.28).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
		await tw.finished
	if arms: arms.hold = []; arms.active = false
	h.pulling = false
	banner_t = 0.0
	if is_instance_valid(c): _let_go(c, true)
	elif is_instance_valid(p.node): p.node.visible = true; p.out_t = 0.01
	if life == lives: await get_tree().create_timer(0.25).timeout

## Whoever was in the seat is out of it: thrown on the road, or (the grab was called off) just stood beside it.
func _let_go(c: Node3D, thrown := false) -> void:
	var p: Dictionary = c.get_meta("yank"); c.remove_meta("yank"); Driver.unseat(c)
	if not is_instance_valid(p.node): return
	var left := -c.global_transform.basis.x.normalized(); var n: Node3D = p.node; var e: Vector3 = D.half(c)
	n.global_position = c.global_position + left * (e.x + (1.5 if thrown else 1.0)) + c.global_transform.basis.z.normalized() * (0.9 if thrown else 0.0); n.global_position.y = 0.0
	n.rotation.y = atan2(-left.x, -left.z); n.visible = true; n.reset_physics_interpolation()
	if not thrown: p.out_t = 0.01; return
	p.out_t = randf_range(1.8, 3.0); p.speed = 0.0; p["hurled"] = randf() < 0.4; p["robbed"] = c.get_instance_id()
	p["doll"] = Ragdoll.drop(n, left * 2.2, 0.9, city); _gun_sound("punch")

## The climb in, or out: the key poses in driver.gd, played at a brisk pace. A boat has no door.
func _climb(h: Node3D, c: Node3D, out: bool) -> void:
	_door(c.global_position)
	if c.get_meta("kind", "") == "boat" or h.model == null: return
	var life := lives
	Driver.unseat(c)
	var fig := Driver.figure(h.model); c.add_child(fig)
	Driver.plan(c, fig, self)
	Driver.door(c, self, 0.002)  # cut the door now, while he stands still, not as it starts to move
	var move := func(t: float) -> void:
		if not is_instance_valid(fig) or not is_instance_valid(c): return
		Driver.pose_at(fig, t); Driver.door(c, self, maxf(Driver.door_at(t), 0.002))
	var from: float = Driver.T if out else 0.0
	move.call(from); h.visible = false
	var tw := create_tween(); tw.tween_method(move, from, Driver.T - from, Driver.T / 1.25)
	await tw.finished
	if not is_instance_valid(c): return
	Driver.door(c, self, 0.0); _door(c.global_position)
	if life != lives: Driver.unseat(c); return
	if out:
		Driver.unseat(c)
		h.model.rotation.y = c.rotation.y + PI + h.turn; h._play("idle"); h.visible = true

## The Orchard Store's door goes in. Doing it is the job: whatever else you were on can wait.
func _break_in() -> void:
	city.store.smash()
	D.burst(Vector3(city.store.DOOR.x, 1.6, city.store.DOOR.y), Color(0.82, 0.92, 1.0), 90, 6.0, 1.4, 0.07)
	_door(Vector3(city.store.DOOR.x, 1.0, city.store.DOOR.y)); hero().shake = 0.5
	if mission.get("id", "") != "after_hours": run_mission(MISSIONS.after_hours, "after_hours")

## How fast a car can turn at speed v, in radians a second: tight when slow, and no more than the tyres hold when fast.
static func turn_rate(v: float) -> float: return minf(1.9 * minf(absf(v) / 6.0, 1.0), 18.0 / maxf(absf(v), 1.0))

## A trunk or a pole in front of the car (`way`: where it's heading): how far off its middle, or INF.
func _post(at: Vector2, way: Vector2, flank := false) -> float:
	var e: Vector3 = D.half(car); if flank: e = Vector3(e.z, e.y, e.x)
	for q: Vector2 in main.props.posts_near(at):
		var a := (q - at).dot(way); var l := (q - at).dot(way.orthogonal())
		if a > 0.0 and a < e.z + 0.15 and absf(l) < e.x + 0.1: return l
	return INF

func _drive(dt: float) -> void:
	var h := hero()
	var thr := Input.get_axis("back", "forward"); var st := Input.get_axis("right", "left")
	if auto.has("throttle"): thr = auto.throttle
	if auto.has("steer"): st = auto.steer
	var boat: bool = car.get_meta("kind", "") == "boat"
	var top := (24.0 if Input.is_action_pressed("run") else 17.0) if boat else (26.0 if Input.is_action_pressed("run") else 19.0)
	var eng: float = D.engine(car)
	if eng <= 0.0:
		thr = 0.0
		if Engine.get_physics_frames() % 240 == 0: _say("ENGINE DEAD", "Find another car.")
	elif eng < 40.0: top *= 0.45 + 0.55 * eng / 40.0; thr *= 0.6 + 0.4 * absf(sin(clock * 6.0))  # it coughs
	var tune := float(car.get_meta("engine_lvl", 0)); top *= 1.0 + 0.15 * tune  # respray engine upgrades
	car_top = top
	car_v = move_toward(car_v, thr * top if thr != 0.0 else 0.0, (11.0 * (1.0 + 0.25 * tune) if thr != 0.0 else 6.0) * dt)
	st = move_toward(float(car.get_meta("wheel", 0.0)), st, (4.0 if st != 0.0 else 6.0) * dt); car.set_meta("wheel", st)  # the wheel takes a quarter second to turn: a key is all or nothing, and the car snapped round with it
	var h0 := car_h; var hand: bool = (Input.is_action_pressed("jump") or auto.get("hand", false)) and not boat
	car_h += (st * signf(car_v) * turn_rate(car_v) + car_kick) * dt; car_kick = move_toward(car_kick, 0.0, 5.0 * dt)
	if hand:  # handbrake: the back steps out and it scrubs speed off
		car_h += st * signf(car_v) * turn_rate(car_v) * 0.8 * dt; car_v = move_toward(car_v, 0.0, 8.0 * dt)
	var fwd := Vector2(-sin(car_h), -cos(car_h))
	if boat: car_side = 0.0
	else:  # the nose turns first, the car follows as fast as the tyres can pull it round: past their grip it slides
		var going := Vector2(-sin(h0), -cos(h0)) * car_v + Vector2(cos(h0), -sin(h0)) * car_side
		car_v = going.dot(fwd); car_side = move_toward(going.dot(Vector2(cos(car_h), -sin(car_h))), 0.0, grip(hand) * dt)
	var cur := Vector2(car.global_position.x, car.global_position.z)
	var out := Vector2(cos(car_h), -sin(car_h)); var nxt := cur + (fwd * car_v + out * car_side) * dt
	if absf(car_side) > 0.5 and (city.blocked(nxt + out * signf(car_side) * 1.2) or _post(nxt, out * signf(car_side), true) != INF):  # its flank meets a wall, a tree or a pole
		if absf(car_side) > 5.0: D.hit(car, car.global_position + Vector3(out.x, 0.7, out.y) * signf(car_side), -Vector3(out.x, 0, out.y) * signf(car_side), absf(car_side)); D.crunch(car.global_position, absf(car_side))
		car_side *= -0.25; nxt = cur + fwd * car_v * dt
	var sp := absf(car_v); var dir3 := Vector3(fwd.x, 0, fwd.y) * signf(car_v)
	var bumper := car.global_position + dir3 * 2.2 + Vector3(0, 0.75, 0)
	var post := INF if boat else _post(nxt, fwd * signf(car_v))
	var parked = _parked_hit(cur, nxt + fwd * signf(car_v) * 0.4)
	if boat:  # on the water the shore is the wall: bump off it, and the hull rocks with the speed
		if not city.wet(nxt + fwd * signf(car_v) * 3.2): car_v = -car_v * 0.25; nxt = cur
		var hull: Node3D = car.get_child(0); hull.rotation.x = -clampf(car_v / 60.0, -0.08, 0.12); hull.rotation.z = sin(float(Engine.get_physics_frames()) * 0.05) * 0.03 - st * clampf(car_v / 40.0, 0.0, 0.08)
	elif traffic.hits(cur, nxt + fwd * signf(car_v) * 0.4, car_h):  # rear-ended or T-boned a car in traffic
		var tc: Dictionary = traffic.last
		if tc.get("flee", false):  # the car you're chasing: it crumples and slows, but keeps running until it's smoking
			if sp > 4.0 and get_meta("ram_t", 0.0) < clock:
				_crash(tc.node, bumper, dir3, sp); D.hit(tc.node, bumper, dir3, 12.0); main.mark("ram"); set_meta("ram_t", clock + 0.6)
			car_v *= 0.6
		elif sp > 5.0:  # a real crash: both crumple, it gets knocked out of its lane and the driver bails
			_crash(tc.node, bumper, dir3, sp); var way := Vector2(-sin(tc.h), -cos(tc.h)) * float(tc.get("was", 0.0)); var n: Node3D = traffic.take(tc); cars.append(n); _knock(n, way, fwd, bumper)
			if sp > 24.0 and _eject(sp, bumper): return
		else: car_v = -car_v * 0.3; nxt = cur
	elif parked != null:
		var pq := Vector2(parked.global_position.x, parked.global_position.z); var pf := Vector2(-sin(parked.rotation.y), -cos(parked.rotation.y))
		var lat: float = (nxt - pq).dot(pf.orthogonal())
		if absf(fwd.dot(pf)) > 0.97 and absf(lat) > D.half(parked).x + 0.2:  # side by side: a scrape along its flank, not a crash
			# (within 14 degrees: at 0.85, 32 degrees, a car parked at an angle let you drive straight through its nose)
			car_v *= 0.97; nxt += pf.orthogonal() * signf(lat) * 0.05
		elif sp > 3.0:
			_crash(parked, bumper, dir3, sp)
			if cops.any(func(k): return k.node == parked): car_v *= 0.3
			else: _knock(parked, Vector2.ZERO, fwd, bumper)
			if sp > 24.0 and _eject(sp, bumper): return
		else: car_v = -car_v * 0.3; nxt = cur
	elif post != INF and absf(post) > D.half(car).x - 0.3:  # only a corner of the bumper: it slides past
		car_v *= 0.98; nxt -= (fwd * signf(car_v)).orthogonal() * signf(post) * 0.06
	elif not boat and (post != INF or city.blocked(nxt + fwd * signf(car_v) * 2.3)):  # bumper hits a wall: bounce, and crumple if you were moving
		if sp > 5.0: D.hit(car, bumper, -dir3, maxf(2.0, (sp - 8.0) * 1.2)); D.crunch(bumper, sp)
		if sp > 24.0 and _eject(sp, bumper): return
		car_v = -car_v * 0.25; nxt = cur
		if absf(car_v) > 2.0: crime(0)
	elif city.open_water(nxt + fwd * signf(car_v) * 2.3) and not city.open_water(cur):  # the shore stops a car too; one already out there can still drive back
		car_v = -car_v * 0.25; nxt = cur
	if nxt == cur: car_side = 0.0
	car.global_position = Vector3(nxt.x, 0.0, nxt.y); car.rotation.y = car_h
	if not boat: tyres.tick(car, car_v, car_side, st * turn_rate(car_v), hand or (thr != 0.0 and signf(thr) != signf(car_v) and absf(car_v) > 9.0), maxf(main.rain, main.snow), dt)
	var over := car_going(); var fast := over.length()
	for p in peds:  # run them over, nose first or sideways
		if not p.dead and fast > 4.0 and p.node.global_position.distance_to(car.global_position) < 2.2:
			kill(p, car.global_position, over * 0.75 + Vector3(0, fast * 0.35, 0) if fast > 9.0 else Vector3.ZERO)
	h.global_position = car.global_position + Vector3(0, 0.2, 0)
	h.speed_kick = minf(absf(car_v) * 0.45, 14.0)
	h.drive_car = car; h.drive_st = st; h.drive_v = car_v  # the chase camera follows in player._process, every frame
	engine.global_position = car.global_position
	_car_audio(dt, thr, st)
	if car and D.wrecked(car): use()  # it blew up under you

## Engine, tyres and wind for the car you drive. The engine runs through five gears (pitch climbs, then drops at each
## shift) and pulls harder on the throttle; the tyres squeal when you corner hard or stand on the brakes at speed;
## the wind comes up past about 30 km/h.
func _car_audio(dt: float, thr: float, st: float) -> void:
	var spd := absf(car_v); var lo := 0.0; var hi: float = GEARS[0]
	for g in GEARS:
		hi = g
		if spd < g: break
		lo = g
	var rpm := clampf((spd - lo) / maxf(1.0, hi - lo), 0.0, 1.0) if spd >= 0.5 else 0.0
	var want := 0.72 + rpm * 0.5 + (0.06 if absf(thr) > 0.1 else -0.04)
	engine.pitch_scale = lerpf(engine.pitch_scale, want, minf(1.0, 9.0 * dt))
	engine.volume_db = lerpf(engine.volume_db, -10.0 + 5.0 * absf(thr), minf(1.0, 6.0 * dt))
	if car and car.get_meta("kind", "") == "lightning":  # electric: no gears, just a faint whine that climbs with speed
		engine.pitch_scale = 1.5 + spd * 0.03; engine.volume_db = lerpf(-46.0, -26.0, clampf(spd / 20.0, 0.0, 1.0))
	var braking := thr != 0.0 and signf(thr) != signf(car_v) and spd > 9.0
	var slip := clampf(absf(st) * (spd - 11.0) / 12.0, 0.0, 1.0) + (0.6 if braking else 0.0) + absf(car_side) / 5.0
	_layer(squeal_snd, clampf(slip, 0.0, 1.0) * 0.55, 0.9 + slip * 0.15, dt)
	_layer(wind_snd, clampf((spd - 8.0) / 22.0, 0.0, 1.0) * 0.45, 0.8 + spd / 60.0, dt)

func _layer(p: AudioStreamPlayer, vol: float, pitch: float, dt: float) -> void:
	if vol > 0.01 and not p.playing: p.play()
	var now := db_to_linear(p.volume_db); now = move_toward(now, vol, 3.0 * dt)
	p.volume_db = linear_to_db(maxf(now, 0.0001)); p.pitch_scale = pitch
	if now <= 0.0011 and p.playing: p.stop()

func _car_audio_off() -> void:
	engine.stop()
	for p in [squeal_snd, wind_snd]:
		if p: p.stop(); p.volume_db = -80.0

## How hard the tyres can pull the car sideways, m/s2. Dry, it is just over what the steering asks for, so it corners as if on
## rails; the handbrake, rain and snow let it go. Autopilots keep dry grip: they drive a line, they don't catch slides.
var car_side := 0.0
var tyres: Node3D
func grip(hand: bool) -> float:
	if hand: return 6.5
	if auto.has("steer"): return 20.0
	return 20.0 - 7.0 * main.rain - 12.0 * main.snow

## The weight of a crash: the other car slides and spins off the corner you hit, and yours slows and gets turned by as much.
var car_kick := 0.0
func _knock(other: Node3D, moving: Vector2, fwd: Vector2, at: Vector3) -> void:
	var k: Dictionary = D.collide(car, fwd * car_v, other, moving, Vector2(at.x, at.z)); car_v = (k.v as Vector2).dot(fwd); car_kick = k.spin

## Both cars take the hit, the harder the faster: dents where they touched, sparks, glass, a crunch.
func _crash(other: Node3D, at: Vector3, dir3: Vector3, sp: float) -> void:
	if main.pad: main.pad.buzz(0.3, clampf(sp / 25.0, 0.2, 1.0), 0.25)
	var dmg := maxf(3.0, (sp - 8.0) * 1.7)   # 20 m/s: about 20; three hard ones set it smoking, five burn it
	D.hit(car, at, -dir3, dmg * 0.8); D.hit(other, at, dir3, dmg); D.crunch(at, sp)
	if sp > 8.0: crime(0)
	if sp > 16.0: folk.post("crash")
	if sp > 6.0: react(at, 30.0, clampf((sp - 6.0) / 14.0, 0.0, 0.6))  # a fender bender draws phones; a big one sends people running

## A parked or knocked car (not yours) your bumper is moving into, or null. Backing out of an overlap is always allowed.
func _parked_hit(from: Vector2, p: Vector2):
	for c in cars + cops.map(func(k): return k.node):
		if c == car or not is_instance_valid(c): continue
		var q := Vector2(c.global_position.x, c.global_position.z); var rel := p - q
		if rel.length() > 6.0 or rel.length() >= (from - q).length(): continue
		var f := Vector2(-sin(c.rotation.y), -cos(c.rotation.y)); var e: Vector3 = D.half(c)
		var lim_a := e.z * (0.5 + 0.5 * absf(cos(angle_difference(car_h, c.rotation.y)))) + 2.2
		if absf(rel.dot(f)) < lim_a and absf(rel.dot(f.orthogonal())) < e.x + 0.95: return c
	return null

## damage.gd calls this when a car goes up: whoever is inside gets out hurt, people and cruisers close by are hit.
func blown(n: Node3D, at: Vector3) -> void:
	if n == car: use(); hurt(45.0)
	elif hero().global_position.distance_to(at) < 7.0: hurt(35.0 * (1.0 - hero().global_position.distance_to(at) / 7.0))
	for p in peds:
		if not p.dead and p.node.global_position.distance_to(at) < 5.0: kill(p, at)
	for c in cops.duplicate():
		if c.node == n:  # its siren and lights die with it; the wreck stays
			cops.erase(c); cars.append(n); n.set_meta("tow", true); cop_t = 6.0
			for a in n.find_children("*", "AudioStreamPlayer3D", true, false): (a as AudioStreamPlayer3D).stop()
			c.red.light_energy = 0.0; c.blue.light_energy = 0.0
	for tc in traffic.cars.duplicate():
		if tc.node == n: traffic.cars.erase(tc); cars.append(n); n.set_meta("tow", true)
	for o in cars.duplicate() + traffic.cars.map(func(tc): return tc.node):
		if o != n and is_instance_valid(o) and o.global_position.distance_to(n.global_position) < 6.0: D.hit(o, at, (o.global_position - at).normalized(), 30.0)

# --- police --------------------------------------------------------------------------------

## Can a cruiser at `a` see the hero at `b`? No building footprint on the line between them (sampled every 4 m).
func sees(a: Vector3, b: Vector3) -> bool:
	var p := Vector2(a.x, a.z); var q := Vector2(b.x, b.z); var n := int(p.distance_to(q) / 4.0)
	for i in range(1, n):
		if city.blocked(p.lerp(q, float(i) / float(n))): return false
	return true

## What each wanted star brings: how many cruisers hunt you, the odds an officer's shot lands on a hero standing still,
## what it costs you, the seconds between shots, and whether the cruisers are armoured (half damage, like your plating).
const HEAT := [
	{"cars": 0, "acc": 0.0, "dmg": 0.0, "gap": 0.0, "plate": 0},
	{"cars": 0, "acc": 0.0, "dmg": 0.0, "gap": 0.0, "plate": 0},
	{"cars": 2, "acc": 0.0, "dmg": 0.0, "gap": 0.0, "plate": 0},
	{"cars": 3, "acc": 0.3, "dmg": 6.0, "gap": 1.8, "plate": 0},
	{"cars": 4, "acc": 0.36, "dmg": 8.0, "gap": 1.4, "plate": 1},
	{"cars": 6, "acc": 0.42, "dmg": 10.0, "gap": 1.0, "plate": 1}]

## Two stars and up, VPD cruisers come for you: lights, siren, and they stay on your bumper until the stars fade.
func _police(dt: float) -> void:
	_officers(dt)
	var lv: Dictionary = HEAT[clampi(wanted, 0, 5)]; var want: int = lv.cars
	while cops.size() > want:
		var c: Dictionary = cops.pop_back(); c.node.queue_free()
	cop_t -= dt
	if cops.size() < want and cop_t <= 0.0:
		var spots: Array = city.road_points_near(here(), 130.0); spots.shuffle()
		for q in spots:
			if q.distance_to(here()) > 70.0 and not (searching and sees(Vector3(q.x, 0, q.y), hero().global_position)): cops.append(_cruiser(q)); cops[-1].node.set_meta("plate", lv.plate); cop_t = 2.0; break
	var tgt := hero().global_position
	var held := false; var near := false
	for c in cops.duplicate():
		var n: Node3D = c.node; c.t += dt; c.gun_t = float(c.get("gun_t", 2.0)) - dt
		var dd := tgt - n.global_position; dd.y = 0.0
		if dd.length() > 170.0: cops.erase(c); n.queue_free(); cop_t = 8.0; continue  # it lost you
		if dd.length() < 20.0 or dd.length() < (38.0 if wanted <= 2 else 55.0) and sees(n.global_position, tgt): near = true  # out of sight round a building, the stars count down
		if wanted >= 3 and dd.length() < 28.0 and c.gun_t <= 0.0: c.gun_t = float(lv.gap) * randf_range(0.78, 1.22); fire_at_hero(n.global_position + Vector3(0, 1.4, 0), lv.acc, lv.dmg)
		var d := tgt - n.global_position; d.y = 0; var dist := d.length()
		var off := angle_difference(c.h, atan2(-d.x, -d.z))
		c.h += clampf(off * 3.0, -1.0, 1.0) * 2.0 * dt
		if dist < 2.6 and c.v > 6.0 and (car != null or c.v > 12.0):  # rammed (on foot they brake for you, unless they're flying)
			if car == null: hurt(c.v * 1.2)  # in a car, the car takes it (the _crash below), not you
			if car: _crash(n, n.global_position.lerp(tgt, 0.5) + Vector3(0, 0.75, 0), -d.normalized(), minf(c.v, 13.0))  # a PIT bump, not a write-off
			c.v = 0.0
		if car == null and wanted >= 2 and dist < 12.0 and c.v < 1.5: held = true
		var top := 0.0 if c.get("officer") != null or c.has("lost") or dist < (7.0 if car else 11.0) else minf(23.0 if wanted <= 2 else 27.0, (dist - (0.0 if car else 6.0)) * 0.8)
		if absf(off) > 0.9: top = minf(top, 7.0)
		c.v = move_toward(c.v, top, 12.0 * dt)
		var fwd := Vector2(-sin(c.h), -cos(c.h)); var cur := Vector2(n.global_position.x, n.global_position.z); var nxt: Vector2 = cur + fwd * c.v * dt
		if city.blocked(nxt + fwd * 2.3):
			c.v = 2.0; c.h += signf(off if off != 0.0 else 1.0) * 2.5 * dt; nxt = cur
		n.global_position = Vector3(nxt.x, 0, nxt.y); n.rotation.y = c.h
		var on := fmod(c.t, 0.5) < 0.25
		c.red.light_energy = 2.5 if on else 0.0; c.blue.light_energy = 0.0 if on else 2.5
		c.red_m.emission_energy_multiplier = 4.0 if on else 0.2; c.blue_m.emission_energy_multiplier = 0.2 if on else 4.0
	book_t = book_t + dt if held else 0.0
	if book_t >= 3.0: booked()
	# stars only fade while no cruiser is on you (20 m) or in sight (55 m): break the line round a building and they count down, 20 s a star.
	# While they search, a new cruiser never turns up in plain view: one always did, and a chase at two stars could last for ever (two mission tests, 2026-12-18)
	searching = wanted > 0 and not near
	if wanted > 0:
		wanted_t = maxf(0.0, wanted_t + (dt if searching else -2.0 * dt))  # a glimpse costs you twice its length, not the whole countdown
		if wanted_t > 20.0:
			wanted -= 1; wanted_t = 0.0
			if wanted == 0: folk.post("lost")
	if wanted == 0: heat = 0
	_roadblocks(dt)

## Nobody sits in a cruiser and watches. Once it has stopped by you its officer gets out. At two stars they run up and
## arrest you, and pull you out of a parked car to do it. At three they stay by their own car and shoot. Get far enough
## away and they climb back in and the chase is on again.
const GRAB := 1.5         # seconds at your door, or with a hand on you
func _officers(dt: float) -> void:
	for c in cops:
		var out = c.get("officer"); var gone: bool = out == null or out.dead or not is_instance_valid(out.node)
		if gone and out != null: c.officer = null; c["lost"] = true   # that car's officer is down: it stays where it is
		var dd: float = c.node.global_position.distance_to(hero().global_position)
		var at_wheel = c.node.get_node_or_null("Driver")
		if at_wheel: at_wheel.visible = gone and not c.has("lost")
		if gone and not c.has("lost") and wanted >= 2 and absf(c.v) < 1.5 and dd < 16.0 and (car == null or absf(car_v) < 2.0) and not entering:
			var side := Vector2(cos(c.h), -sin(c.h)) * 1.5; var at := Vector2(c.node.global_position.x, c.node.global_position.z)
			if side.dot(Vector2(hero().global_position.x, hero().global_position.z) - at) < 0.0: side = -side  # out of the door on your side, not behind their own car
			at += side
			if city.blocked(at): at -= side * 2.0
			var o := add_ped(at, "cop"); o["props"] = []; folk._uniform(o); o["cruiser"] = c; o["grab"] = 0.0; o["gun_t"] = randf_range(0.8, 1.6); c["officer"] = o
			main.mark("officer_out")

## One officer on foot, from _walk.
func _officer(p: Dictionary, n: Node3D, dt: float) -> void:
	var c: Dictionary = p.cruiser; var back: bool = wanted < 2 or not cops.has(c)
	var d: Vector3 = hero().global_position - n.global_position; d.y = 0.0; var l := d.length()
	if l > 30.0 and not back: p["ret"] = true
	if back or p.has("ret"):   # back to the car, or off down the street if it has gone
		var home: Vector3 = c.node.global_position if cops.has(c) and is_instance_valid(c.node) else n.global_position
		var h := home - n.global_position; h.y = 0.0
		if h.length() < 2.2: c.erase("officer"); peds.erase(p); n.queue_free(); return
		_officer_go(p, n, h.normalized(), 4.6, dt); return
	n.rotation.y = lerp_angle(n.rotation.y, atan2(d.x, d.z), minf(1.0, 10.0 * dt))
	if wanted >= 3:
		var lv: Dictionary = HEAT[clampi(wanted, 0, 5)]; p.gun_t = float(p.gun_t) - dt
		if l > 18.0: _officer_go(p, n, d / l, 3.6, dt); return
		_officer_clip(p, "Walk_Forward_While_Shooting_inplace")
		if p.gun_t <= 0.0: p.gun_t = float(lv.gap) * randf_range(0.8, 1.3); fire_at_hero(n.global_position + Vector3(0, 1.35, 0) + d.normalized() * 0.5, lv.acc, lv.dmg)
		return
	var reach := 2.3 if car else 1.3
	if l > reach: p.grab = maxf(0.0, float(p.grab) - dt); _officer_go(p, n, d / l, 4.9, dt); return
	_officer_clip(p, "Idle")
	if car and absf(car_v) > 2.0 or hero().punch_t > 0.0: p.grab = 0.0; return
	p.grab = float(p.grab) + dt
	if p.grab < GRAB: return
	p.grab = 0.0
	if car: use(true); main.mark("dragged_out")
	else: booked()

func _officer_go(p: Dictionary, n: Node3D, way: Vector3, v: float, dt: float) -> void:
	_officer_clip(p, "Run_02"); n.rotation.y = lerp_angle(n.rotation.y, atan2(way.x, way.z), minf(1.0, 10.0 * dt))
	var here2 := Vector2(n.global_position.x, n.global_position.z); var stuck: bool = city.blocked(here2)  # already in a wall: walk out of it
	var s: float = p.get("turn", 1.0)   # keep going round the same way, or he dithers behind a parked car for good
	for turn: float in [0.0, 0.6, 1.2, 1.7, -0.6, -1.2, -1.7]:   # straight there, or round whatever is in the way
		var w := way.rotated(Vector3.UP, turn * s); var to := n.global_position + w * v * dt; var ahead := Vector2(to.x + w.x * 0.5, to.z + w.z * 0.5)
		if (stuck or not city.blocked(ahead)) and (not in_car(ahead) or in_car(here2)):
			if turn != 0.0: p["turn"] = signf(turn * s)
			n.global_position = Vector3(to.x, 0.0, to.z); return

func _officer_clip(p: Dictionary, k: String) -> void:
	if p.anim and p.anim.has_animation(k) and p.anim.current_animation != k: p.anim.get_animation(k).loop_mode = Animation.LOOP_LINEAR; p.anim.play(k, 0.15)

## At 4 stars and up, two cruisers park nose to nose across the road about 110 m ahead of you, lights going.
func _roadblocks(dt: float) -> void:
	for b in blocks.duplicate():
		if not is_instance_valid(b.node): blocks.erase(b); continue
		var on := fmod(b.t + Time.get_ticks_msec() / 1000.0, 0.5) < 0.25
		b.red.light_energy = 2.5 if on else 0.0; b.blue.light_energy = 0.0 if on else 2.5
		if wanted < 4 and not D.wrecked(b.node) and b.node.global_position.distance_to(hero().global_position) > 50.0:
			cars.erase(b.node); b.node.queue_free(); blocks.erase(b)
	block_t -= dt
	if wanted < 4 or car == null or block_t > 0.0 or blocks.size() >= 4: return
	var fwd := Vector2(-sin(car_h), -cos(car_h)); var best := Vector2.INF
	for far in [110.0, 90.0, 130.0, 75.0]:
		var ahead: Vector2 = here() + fwd * far; var bd := 40.0
		for q in city.road_points_near(ahead, 40.0):
			if q.distance_to(ahead) < bd and (q - here()).dot(fwd) > 50.0: bd = q.distance_to(ahead); best = q
		if best != Vector2.INF: break
	if best == Vector2.INF: return
	block_t = 30.0; main.mark("roadblock")
	var across: Vector2 = street_dir(best).orthogonal()
	for sgn in [-1.0, 1.0]:
		var at: Vector2 = best + across * 2.6 * sgn
		var b := _cruiser(at); b.node.rotation.y = atan2(-across.x, -across.y) + (0.0 if sgn > 0 else PI)
		for a in b.node.find_children("*", "AudioStreamPlayer3D", true, false): (a as AudioStreamPlayer3D).stop()  # parked: lights, no siren
		cars.append(b.node); blocks.append(b); Driver.unseat(b.node)  # parked: its officer is out

func _cruiser(q: Vector2) -> Dictionary:
	var n := Node3D.new(); add_child(n); n.global_position = Vector3(q.x, 0, q.y); solid(n); smooth(n)
	var m: Node3D = (load(CAR) as PackedScene).instantiate(); m.scale = Vector3.ONE * CAR_SCALE; m.position.y = CAR_LIFT; m.rotation.y = CAR_TURN; n.add_child(m); see_through(m); Wheels.fit(m, "sedan")
	put_driver(n, who(1))
	for mi in m.find_children("*", "MeshInstance3D", true, false):  # black-and-white paint
		for i in mi.mesh.get_surface_count():
			var bm = mi.mesh.surface_get_material(i)
			if bm is StandardMaterial3D and not bm.resource_name in ["glass", "glass_clear", "cabin", "seat"]: bm = bm.duplicate(); bm.albedo_color = Color("#30343a"); mi.set_surface_override_material(i, bm)
	var out := {"node": n, "v": 0.0, "h": 0.0, "t": randf(), "gun_t": 2.0}
	for k in 2:
		var col := Color("#ff2a2a") if k == 0 else Color("#2a6bff")
		var bar := MeshInstance3D.new(); var bx := BoxMesh.new(); bx.size = Vector3(0.5, 0.16, 0.3)
		var bm2 := StandardMaterial3D.new(); bm2.albedo_color = col; bm2.emission_enabled = true; bm2.emission = col; bx.material = bm2; bar.mesh = bx
		bar.position = Vector3(-0.28 if k == 0 else 0.28, 1.55, 0.1); n.add_child(bar)
		var l := OmniLight3D.new(); l.light_color = col; l.omni_range = 7.0; l.position = bar.position + Vector3(0, 0.4, 0); n.add_child(l)
		out["red" if k == 0 else "blue"] = l; out["red_m" if k == 0 else "blue_m"] = bm2
	var s: AudioStreamOggVorbis = load("res://assets/audio/siren.ogg"); s.loop = true
	var sp := AudioStreamPlayer3D.new(); sp.stream = s; sp.bus = "SFX"; sp.unit_size = 18.0; sp.volume_db = -6.0; sp.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_PHYSICS_STEP; sp.attenuation_filter_cutoff_hz = 3500.0; n.add_child(sp); sp.play(randf() * 8.0)
	return out

# --- missions ----------------------------------------------------------------------------------

## Missions are data, and one runner walks their steps. Each belongs to a hero, in story order; becoming a hero starts
## their next unfinished one, and switching heroes mid-mission drops it (it starts over next time). Places are named
## once, when the mission starts: "home" (the hero's own spawn), "here" (the street spot where you stand),
## "down_street" (from home straight down that street to the first building, 60 m or more, else 120 m), or [x, z] in
## map metres ([x, z, "curb"] puts it on the sidewalk). Step types (the docs/design/story.md vocabulary):
##   steal       you're in a car ("this": true means it has to be the mission car)
##   drive_to    within r of at, slower than "slow" m/s if given
##   walk_to     on foot within r of at
##   kill        n red-tagged targets at "at" are down; they show up once you're within 30 m, shoot back, and drop a prop
##   chase       a car runs from "at"; ram or shoot it until it smokes, then its driver gets out shooting (the next
##               kill step's target) and "drop" is where it stopped. It eases off past 80 m; past 320 m it got away
##   pickup      on foot within 2.2 m of the dropped prop ("color" tints its light)
##   stars       wanted goes up to n
##   lose_stars  wanted is back to 0
##   hold        stay within r of at for s seconds; stepping out resets it
##   ride        you ride shotgun while Dad drives the mission car to at; n vests on the kerb on the way, he stops beside
##               each until it's down (v is his speed)
## A friend can come along: "friend": [scene, place] on the mission stands them on the kerb there. A drive_to with "board"
## picks them up (you need a car and no stars), one with "alight" lets them out, and "clean": n fails it at n stars.
## Any step can add "time" (seconds to finish it, or MISSION FAILED and back to step one), "say" ([title, sub],
## shown as it starts) and "text" (the objective line). A mission's "fail" lists the respawns that fail it.
const MISSIONS := {
	# The opening: Joshua at home in Brookswood, before the road into town (missions with "town" run only there)
	"four_bucks": {
		"town": "brookswood", "hero": "Joshua", "giver": "MOM", "title": "FOUR BUCKS", "sub": "Morning in Brookswood. Nothing happens before coffee.",
		"places": {"home": [-60, 60, "curb"], "spot": [-13, -53, "curb"]},
		"car": ["home", "spot"], "reward": 60, "film": 400.0, "limit": 900.0,
		"passed": "Nine dollars for a coffee. You need a better job.",
		"fail": ["CANUCKED", "BOOKED"],
		"steps": [
			{"type": "steal", "text": "Get in the car (E)"},
			{"type": "drive_to", "at": "spot", "r": 16.0, "slow": 4.0, "text": "Drive to Four Bucks"},
			{"type": "walk_to", "at": "spot", "r": 3.0, "text": "Walk up to the door"},
			{"type": "hold", "at": "spot", "r": 6.0, "s": 5.0, "text": "Wait in line", "say": ["BARISTA", "\"Name? Josh... ew... ah? Cool.\""]},
			{"type": "pickup", "at": "spot", "color": "#5fd35a", "text": "Grab your coffee"},
			{"type": "drive_to", "at": "home", "r": 14.0, "slow": 4.0, "text": "Get home before it goes cold"},
		],
	},
	"overdue": {
		"town": "brookswood", "hero": "Joshua", "giver": "MOM", "title": "OVERDUE", "sub": "A library book is three years late, and the librarian has your number.",
		"places": {"home": [-60, 60, "curb"], "spot": [30, 87, "curb"]},
		"car": ["home", "spot"], "reward": 120, "film": 400.0, "limit": 900.0,
		"passed": "Late fees: paid in full, sort of.",
		"fail": ["CANUCKED", "BOOKED"],
		"steps": [
			{"type": "steal", "text": "Get in the car (E)"},
			{"type": "drive_to", "at": "spot", "r": 16.0, "slow": 4.0, "text": "Drive to the library"},
			{"type": "walk_to", "at": "spot", "r": 3.0, "text": "Walk up to the door"},
			{"type": "hold", "at": "spot", "r": 6.0, "s": 6.0, "text": "Explain yourself", "say": ["LIBRARIAN", "\"Three years. Three.\""]},
			{"type": "stars", "n": 1, "text": "Lose the cops", "say": ["THE ALARM", "You walked out holding the display copy."]},
			{"type": "lose_stars", "at": "spot", "text": "Lose the cops"},
			{"type": "drive_to", "at": "home", "r": 14.0, "slow": 4.0, "text": "Get home"},
		],
	},
	"side_hustle": {
		"town": "brookswood", "hero": "Joshua", "giver": "BEN", "title": "SIDE HUSTLE", "sub": "A neighbour pays cash to have a parcel picked up. Do not ask what is in it.",
		"places": {"home": [-60, 60, "curb"], "spot": [-24, 32, "curb"]},
		"car": ["home", "spot"], "reward": 250, "film": 400.0, "limit": 900.0,
		"passed": "That is the seed money. Highway 1 goes to Vancouver whenever you are ready.",
		"fail": ["CANUCKED", "BOOKED"],
		"steps": [
			{"type": "steal", "text": "Get in the car (E)"},
			{"type": "drive_to", "at": "spot", "r": 16.0, "slow": 4.0, "text": "Drive to the pickup"},
			{"type": "kill", "at": "spot", "n": 2, "text": "Two porch pirates got here first (red tags)", "say": ["PORCH PIRATES", "\"Finders keepers, bud.\""]},
			{"type": "pickup", "at": "spot", "color": "#c9a227", "text": "Grab the parcel"},
			{"type": "stars", "n": 2, "text": "Lose the cops", "say": ["PORCH PIRATE ALERT", "The doorbell camera got your good side."]},
			{"type": "lose_stars", "at": "spot", "text": "Lose the cops"},
			{"type": "drive_to", "at": "home", "r": 14.0, "slow": 4.0, "text": "Bring it home"},
		],
	},
	"genius_bar": {
		"hero": "Joshua", "giver": "ORCHARD STORE", "title": "BRAINIAC BAR", "sub": "Your laptop's ready. A guy in a vest picked it up an hour ago. He knew your name.",
		"places": {"store": [8, 16, "curb"], "clock": [715, -129], "loft": [715, -129, "curb"]},  # the Orchard Store on Robson, FastFollow by the Steam Clock
		"car": ["store", "clock"], "reward": 1200, "passed": "Approved overnight. First week of sales: half the rent.",
		"fail": ["CANUCKED", "BOOKED"],
		"steps": [
			{"type": "steal", "text": "Steal a car (E)"},
			{"type": "drive_to", "at": "clock", "r": 16.0, "slow": 4.0, "text": "Drive to Pierce's app studio by the Steam Clock"},
			{"type": "kill", "at": "loft", "n": 2, "text": "Take out Pierce's vests (red tags)", "say": ["FASTFOLLOW", "Pierce's app studio. Two vests are reading your code."]},
			{"type": "chase", "at": "loft", "text": "Pierce has your laptop. Wreck his car (red marker)", "say": ["HE'S RUNNING", "Pierce, in the car, with your laptop. Ram him."]},
			{"type": "kill", "at": "drop", "n": 1, "text": "Pierce is out and shooting. Drop him", "say": ["HE'S OUT", "\"It's a fork, not a copy!\""]},
			{"type": "pickup", "at": "drop", "color": "#d6dade", "text": "Grab your laptop", "say": ["GOT HIM", "Grab the laptop."]},
			{"type": "steal", "text": "Get back in the car (E)", "say": ["GOT IT", "Pierce ships his copy Friday. Ship yours first."]},
			{"type": "drive_to", "at": "store", "r": 16.0, "slow": 4.0, "text": "Back to the Orchard Store", "call": ["MOM", "Did you eat today? Your father says you're stealing cars now."]},
			{"type": "walk_to", "at": "store", "r": 3.0, "text": "Walk in for the free Wi-Fi"},
			{"type": "hold", "at": "store", "r": 6.0, "s": 8.0, "text": "Uploading to Orchard Review. Stay in the store", "say": ["ORCHARD STORE", "Free Wi-Fi. Build 1.0 (1), uploading."]},
		],
	},
	"burrard_bridge": {
		"hero": "Joshua", "giver": "DAD", "title": "BURRARD BRIDGE, RUSH HOUR", "sub": "Pierce reported your car stolen. Lose the cops and come to the garage. Take the bridge.",
		"places": {"start": "home", "bridge": [-1646, 1022], "garage": [-2668, 1636, "curb"]},  # the Kits half of the Burrard Street Bridge deck (map road), Dad's garage on Yew St
		"car": ["start", "bridge"], "reward": 800, "film": 1100.0, "limit": 1200.0, "passed": "Dad: \"Your whole app is on my drive? Since you were fifteen?\"",
		"fail": ["CANUCKED", "BOOKED"],
		"steps": [
			{"type": "steal", "text": "Get in a car (E)"},
			{"type": "stars", "n": 2, "text": "Lose the cops", "say": ["PIERCE CALLED IT IN", "He reported your car stolen. It is."]},
			{"type": "lose_stars", "at": "start", "text": "Lose the cops"},
			{"type": "drive_to", "at": "bridge", "r": 30.0, "text": "Get over the Burrard Bridge", "call": ["MOM", "Don't take the bridge at rush hour. You're on the bridge at rush hour. Joshua."], "say": ["DAD", "\"Come to the garage. Bring the laptop.\""]},
			{"type": "drive_to", "at": "garage", "r": 14.0, "slow": 4.0, "text": "Get to Dad's garage on Yew Street", "say": ["THE BRIDGE", "Backed up. It's always backed up."]},
			{"type": "walk_to", "at": "garage", "r": 3.0, "text": "Knock on the garage door"},
		],
	},
	"launch_party": {
		"hero": "Joshua", "giver": "BEN", "title": "LAUNCH PARTY", "sub": "FastFollow's launch party on Granville. Pierce is demoing your app with a new icon.",
		"places": {"start": "home", "club": [-239, 392, "curb"]},  # the club strip on Granville (by the Roxy: the mall blocks cars further north)
		"car": ["start", "club"], "reward": 2000, "film": 600.0, "limit": 1200.0,
		"passed": "Pierce's laptop: Harlan Vance's money is all over FastFollow.",
		"fail": ["CANUCKED", "BOOKED"],
		"steps": [
			{"type": "steal", "text": "Get in a car (E)"},
			{"type": "drive_to", "at": "club", "r": 16.0, "slow": 4.0, "text": "Crash the launch party on Granville", "say": ["ON STAGE", "\"FASTFOLLOW. Ship first. Ask never.\""]},
			{"type": "kill", "at": "club", "n": 2, "text": "Get past the bouncers (red tags)", "say": ["LAUNCH PARTY", "Same app. New icon. Same bugs."]},
			{"type": "chase", "at": "club", "text": "Pierce's driver has the laptop. Wreck his car", "say": ["HE'S RUNNING", "The driver took Pierce's laptop. After him."]},
			{"type": "kill", "at": "drop", "n": 1, "text": "The driver's out. Drop him", "say": ["HE'S OUT", "\"I just drive the car, man!\""]},
			{"type": "pickup", "at": "drop", "color": "#9aa3ad", "text": "Grab Pierce's laptop", "call": ["MOM", "Your cousin says your app was on stage at a party. Were you at a party? Did you eat?"]},
			{"type": "stars", "n": 2, "text": "Lose the cops", "say": ["THE LAPTOP", "Harlan Vance's name is on every invoice."]},
			{"type": "lose_stars", "at": "drop", "text": "Lose the cops"},
		],
	},
	"demo_day": {
		"giver": "BEN", "hero": "Joshua", "title": "DEMO DAY", "sub": "FastFollow is pitching investors at the convention centre. Slide 3 says \"We're a taxi app for apps that already exist.\"",
		"places": {"start": "home", "hall": [552, -612, "curb"]},  # Canada Place and the convention centre
		"car": ["start", "hall"], "reward": 1500, "film": 600.0, "limit": 1200.0,
		"passed": "The investors fund your app instead. Pierce says it's \"a pivot\".",
		"fail": ["CANUCKED", "BOOKED"],
		"steps": [
			{"type": "steal", "text": "Get in a car (E)"},
			{"type": "drive_to", "at": "hall", "r": 18.0, "slow": 4.0, "time": 240.0, "text": "Get to the convention centre before the pitch", "call": ["MOM", "Are you wearing the nice shirt? Wear the nice shirt."]},
			{"type": "walk_to", "at": "hall", "r": 3.0, "text": "Walk in like you're on the guest list"},
			{"type": "hold", "at": "hall", "r": 6.0, "s": 8.0, "text": "Swap their pitch deck for your changelog", "say": ["DEMO DAY", "Slide 3: \"We're a taxi app for apps that already exist.\""]},
			{"type": "stars", "n": 1, "text": "Lose the cops", "say": ["SECURITY", "Pierce's head of security is also his roommate. He called it in."]},
			{"type": "lose_stars", "at": "hall", "text": "Lose the cops"},
		],
	},
	"false_creek": {
		"giver": "DAD", "hero": "Joshua", "title": "FALSE CREEK", "sub": "Pierce's vests have the Granville Island market staked out. Your only way out is a charter boat. It's a car that's wet. Go.",
		"places": {"start": "home", "market": [-1184, 1179], "dock": [-1200, 1150], "boat": [-1200, 1121, "water"], "landing": [760, 1204, "water"], "village": [780, 1290],
			"w1": [-1100, 1116, "water"], "w2": [-1000, 1232, "water"], "w3": [-900, 1324, "water"], "w4": [-800, 1496, "water"], "w5": [-500, 1536, "water"], "w6": [-200, 1488, "water"],
			"w7": [0, 1348, "water"], "w8": [200, 1292, "water"], "w9": [400, 1224, "water"], "w10": [600, 1112, "water"]},  # midstream down the creek, under the Cambie Bridge
		"car": ["boat", "w1"], "body": "boat", "reward": 2500, "film": 700.0, "limit": 1200.0,
		"passed": "Joshua: \"I don't know how to drive a boat.\" Dad: \"You do now.\"",
		"fail": ["CANUCKED", "BOOKED"],
		"steps": [
			{"type": "steal", "text": "Get in a car (E)"},
			{"type": "drive_to", "at": "market", "r": 25.0, "slow": 4.0, "text": "Drive to the Granville Island market", "call": ["MOM", "Get me the good bread from the market. The one with the seeds."]},
			{"type": "walk_to", "at": "market", "r": 8.0, "text": "Walk through the market"},
			{"type": "kill", "at": "market", "n": 2, "text": "Pierce's vests were waiting (red tags)", "say": ["GRANVILLE ISLAND", "It's not really an island. They've blocked the bridge."]},
			{"type": "walk_to", "at": "dock", "r": 6.0, "text": "Run for the charter dock"},
			{"type": "steal", "this": true, "text": "Take the charter boat (E)", "say": ["JOSHUA", "\"I don't know how to drive a boat.\""]},
			{"type": "stars", "n": 1, "text": "Harbour patrol is on you"},
			{"type": "drive_to", "at": "landing", "via": ["w1", "w2", "w3", "w4", "w5", "w6", "w7", "w8", "w9", "w10"], "r": 16.0, "text": "Down False Creek to Olympic Village. Under the Cambie Bridge", "call": ["DAD", "\"It's a car that's wet. Go.\""]},
			{"type": "walk_to", "at": "village", "r": 8.0, "text": "Get off at the Village"},
			{"type": "lose_stars", "at": "village", "text": "Lose the cops"},
		],
	},
	"expo_line": {
		"giver": "DAD", "hero": "Joshua", "title": "EXPO LINE", "sub": "Pierce's runner grabbed your drive outside Stadium station. He's on the SkyTrain to Main Street.",
		"places": {"start": "home", "stadium": [682, 431, "curb"], "main_st": [1326, 1122, "curb"], "bend": [1000, 700]},  # Stadium–Chinatown, the viaduct bend, Main Street–Science World
		"car": ["start", "stadium"], "reward": 3000, "film": 700.0, "limit": 1200.0,
		"passed": "Joshua: \"That drive has been stolen more times than Dad's bike.\"",
		"fail": ["CANUCKED", "BOOKED"],
		"steps": [
			{"type": "steal", "text": "Get in a car (E)"},
			{"type": "drive_to", "at": "stadium", "r": 20.0, "slow": 4.0, "text": "Get to Stadium–Chinatown station"},
			{"type": "walk_to", "at": "stadium", "r": 4.0, "text": "Up to the platform", "say": ["STADIUM–CHINATOWN", "The doors close in your face. He waves."]},
			{"type": "race", "via": ["stadium", "bend"], "at": "main_st", "r": 22.0, "v": 6.0, "late": "The train beat you to Main Street", "text": "The train has no driver. You do. Beat it to Main Street", "call": ["MOM", "Are you on the SkyTrain? Hold the pole. People lick those poles."]},
			{"type": "foot_chase", "at": "main_st", "late": "The runner got away", "text": "He bolts. Catch him (or drop him)", "say": ["MAIN STREET", "He wasn't expecting you at the bottom of the stairs."]},
			{"type": "pickup", "at": "drop", "color": "#3aa0ff", "text": "Grab the drive", "say": ["GOT HIM", "\"Pierce pays me forty bucks a day, man.\""]},
		],
	},
	"the_favour": {
		"giver": "SARAH", "hero": "Joshua", "title": "THE FAVOUR", "sub": "You need a hacker. I'm the best one you know, so you owe me. Drive me to my interview.",
		"places": {"start": "home", "clock": [715, -129, "curb"], "office": [-893, 400, "curb"]},  # Joshua's sister by the Steam Clock, her interview on Burrard at Davie
		"friend": ["res://assets/sarah.glb", "clock"],  # her own model: tools notes in docs/tech/assets.md
		"car": ["start", "clock"], "reward": 1000, "film": 700.0, "limit": 1200.0,
		"passed": "Sarah: \"They offered me the job. I said I'd think about it. What do you need hacked?\"",
		"fail": ["CANUCKED", "BOOKED"],
		"steps": [
			{"type": "steal", "text": "Get in a car (E)"},
			{"type": "drive_to", "at": "clock", "r": 16.0, "slow": 4.0, "board": true, "text": "Pick up Sarah by the Steam Clock"},
			{"type": "drive_to", "at": "office", "r": 16.0, "slow": 4.0, "time": 300.0, "clean": 2, "alight": true, "late": "She missed her interview", "text": "Get Sarah to her interview on Burrard. No cops", "say": ["SARAH", "\"On time. No cops. No stealing cars. ...Whose car is this?\""], "call": ["MOM", "Is your sister in the car? Drive like your sister is in the car."]},
			{"type": "hold", "at": "office", "r": 25.0, "s": 8.0, "text": "Wait for Sarah", "say": ["SARAH", "\"How do I look? Don't answer that.\""]},
		],
	},
	"guest_wifi": {
		"giver": "JOSHUA", "hero": "Sarah", "title": "GUEST WI-FI", "sub": "You said you could get into FastFollow from the sidewalk. Prove it.",
		"places": {"start": "home", "studio": [715, -129], "kerb": [715, -129, "curb"]},  # FastFollow by the Steam Clock
		"car": ["start", "studio"], "reward": 900, "film": 700.0, "limit": 1200.0,
		"passed": "Sarah: \"Every email Pierce ever sent. He signs them 'Visionary'.\"",
		"fail": ["CANUCKED", "BOOKED"],
		"steps": [
			{"type": "steal", "text": "Get in a car (E)"},
			{"type": "drive_to", "at": "studio", "r": 16.0, "slow": 4.0, "text": "Drive to FastFollow by the Steam Clock", "call": ["MOM", "Your brother says you're helping him with computers. That's nice. Did he eat?"]},
			{"type": "walk_to", "at": "kerb", "r": 3.0, "text": "Get close enough for one bar of Wi-Fi"},
			{"type": "hold", "at": "kerb", "r": 6.0, "s": 10.0, "text": "Guess the password. Stay in range", "say": ["SARAH", "\"It's 'password'. I'm almost insulted.\""]},
			{"type": "kill", "at": "kerb", "n": 2, "text": "The vests want their Wi-Fi back (red tags)", "say": ["FASTFOLLOW", "\"Ma'am, that network is for guests.\""]},
			{"type": "stars", "n": 1, "text": "Lose the cops", "say": ["SARAH", "\"They called the cops over Wi-Fi.\""]},
			{"type": "lose_stars", "at": "studio", "text": "Lose the cops"},
		],
	},
	"two_factor": {
		"giver": "BEN", "hero": "Sarah", "title": "TWO-FACTOR", "sub": "Vance's bank wants a code, and it goes to his bookkeeper's phone. He's on Harwood Street.",
		"places": {"start": "home", "harwood": [-1038, 640, "curb"], "bank": [-893, 400, "curb"]},  # up the West End from her place, Vance's office at Davie and Burrard
		"car": ["start", "bank"], "reward": 2200, "film": 700.0, "limit": 1200.0,
		"passed": "Sarah: \"His backup question was his mother's name. It's on the building.\"",
		"fail": ["CANUCKED", "BOOKED"],
		"steps": [
			{"type": "walk_to", "at": "harwood", "r": 20.0, "text": "Find the bookkeeper on Harwood Street"},
			{"type": "foot_chase", "at": "harwood", "late": "The bookkeeper got away with the phone", "text": "He knows your face. Catch him (or drop him)", "say": ["THE BOOKKEEPER", "\"I just do the spreadsheets!\""]},
			{"type": "pickup", "at": "drop", "color": "#3aa0ff", "text": "Grab the phone", "say": ["GOT IT", "41 percent battery and no passcode. A bookkeeper."]},
			{"type": "steal", "text": "Get in a car (E)", "call": ["MOM", "I got a text with a code in it. Is that you? I sent it to your aunt."]},
			{"type": "drive_to", "at": "bank", "r": 16.0, "slow": 4.0, "time": 240.0, "late": "The code expired", "text": "Get to Vance's office before the code runs out"},
			{"type": "hold", "at": "bank", "r": 25.0, "s": 8.0, "text": "Move the deposits back where they came from", "say": ["SARAH", "\"Four hundred condos. Four hundred refunds.\""]},
		],
	},
	"exit_interview": {
		"giver": "SARAH", "hero": "Sarah", "title": "EXIT INTERVIEW", "sub": "The job I got? It's one of Vance's companies. Today's my first day. Also my last.",
		"places": {"start": "home", "office": [-893, 400, "curb"]},  # where Joshua drove her in The Favour
		"car": ["start", "office"], "reward": 4000, "film": 700.0, "limit": 1200.0,
		"passed": "Sarah: \"One day of work. I'm putting it on my resume.\"",
		"fail": ["CANUCKED", "BOOKED"],
		"steps": [
			{"type": "steal", "text": "Get in a car (E)"},
			{"type": "drive_to", "at": "office", "r": 16.0, "slow": 4.0, "text": "Drive to work", "call": ["MOM", "First day! Did you bring a lunch? Be nice to everybody."]},
			{"type": "walk_to", "at": "office", "r": 3.0, "text": "Badge in"},
			{"type": "hold", "at": "office", "r": 6.0, "s": 8.0, "text": "Copy everything before the welcome lunch", "say": ["ORIENTATION", "\"We're a family here.\" There's a waiver."]},
			{"type": "kill", "at": "office", "n": 2, "text": "Hand in your notice (red tags)", "say": ["SARAH", "\"I'd like to give two seconds' notice.\""]},
			{"type": "chase", "at": "office", "text": "The boss is running with the server. Wreck the car", "say": ["HE'S RUNNING", "He put the whole server on the passenger seat. He buckled it in."]},
			{"type": "kill", "at": "drop", "n": 1, "text": "He's out and shooting. Drop him", "say": ["HE'S OUT", "\"You're not eligible for rehire!\""]},
			{"type": "pickup", "at": "drop", "color": "#9aa3ad", "text": "Grab the server"},
			{"type": "stars", "n": 1, "text": "Lose the cops", "say": ["SARAH", "\"Please forward my last cheque.\""]},
			{"type": "lose_stars", "at": "drop", "text": "Lose the cops"},
		],
	},
	"dads_drive": {
		"hero": "Brian", "giver": "JOSHUA", "title": "DAD'S HARD DRIVE", "sub": "Dad, someone pawned your hard drive. Every backup I own is on it. Get it back.",
		"places": {"garage": "home", "pawn": "down_street"},
		"car": ["garage", "pawn"],   # a car waits at the garage, nose toward the pawn shop
		"reward": 500, "passed": "Dad's hard drive is home", "fail": ["CANUCKED", "BOOKED"],
		"steps": [
			{"type": "steal", "text": "Steal a car (E)"},
			{"type": "drive_to", "at": "pawn", "r": 14.0, "text": "Drive to Granville Pawn (yellow marker)", "call": ["MOM", "Brian, the garage door is open. Again. And where is your old hard drive?"]},
			{"type": "kill", "at": "pawn", "n": 1, "text": "Take out the guy who pawned it (red tag)", "say": ["GRANVILLE PAWN", "There he is."]},
			{"type": "chase", "at": "pawn", "text": "His buddy's driving off with it. Wreck the car", "say": ["THE OTHER ONE'S RUNNING", "He's got Dad's drive. Ram him off the road."]},
			{"type": "kill", "at": "drop", "n": 1, "text": "He's out. Take him down (red tag)", "say": ["HE'S OUT", "And he's armed."]},
			{"type": "pickup", "at": "drop", "text": "Pick up Dad's hard drive", "say": ["THEY'RE DOWN", "Grab the drive."]},
			{"type": "steal", "text": "Get back in the car (E)", "say": ["GOT IT", "Dad's drive. Now get it home."]},
			{"type": "drive_to", "at": "garage", "r": 12.0, "slow": 3.0, "text": "Bring it home to the garage"},
		],
	},
	"repo": {
		"hero": "Brian", "giver": "BEN", "title": "REPO", "sub": "Pierce took your work truck as \"collateral\". It's in his condo parkade in Olympic Village.",
		"places": {"garage": "home", "parkade": [777, 1479, "curb"], "truck": [777, 1479, "curb", 30.0]},  # Dad's garage on Yew St, Pierce's parkade by the Village, the truck round the corner
		"car": ["truck", "garage"], "body": "truck", "reward": 900, "film": 2100.0, "limit": 2100.0, "passed": "Dad: \"Forty-two dollars a day to park down there. They can keep the ticket.\"",
		"fail": ["CANUCKED", "BOOKED"],
		"steps": [
			{"type": "steal", "text": "Get a car (E)"},
			{"type": "drive_to", "at": "parkade", "r": 18.0, "slow": 4.0, "text": "Drive to Pierce's parkade in Olympic Village"},
			{"type": "kill", "at": "parkade", "n": 2, "text": "Take out the vests guarding the truck (red tags)", "say": ["OLYMPIC VILLAGE", "Two vests. One of them is eating a sandwich in your truck."]},
			{"type": "steal", "this": true, "text": "Take back the truck (E)", "call": ["MOM", "Brian. Is that your truck on the news?"], "say": ["THE TRUCK", "Still smells like garage door grease. Good."]},
			{"type": "stars", "n": 2, "text": "Lose the cops", "say": ["PIERCE CALLED IT IN", "He reported his collateral stolen."]},
			{"type": "lose_stars", "at": "parkade", "text": "Lose the cops"},
			{"type": "drive_to", "at": "garage", "r": 14.0, "slow": 4.0, "text": "Bring the truck home to the garage"},
		],
	},
	"seagull_season": {
		"hero": "Brian", "title": "SEAGULL SEASON", "sub": "Dad keeps the backup USB in his fish and chips hand at Kits Beach. A seagull takes both.",
		"places": {"garage": "home", "beach": [-2593, 979], "gelato": [-2621, 1228, "curb"]},  # Kits Beach, the gelato shop on Yew
		"car": ["garage", "beach"], "reward": 600, "film": 600.0, "limit": 1000.0,
		"passed": "Dad: \"Fourteen years in Kits. First time I've chased one.\"",
		"fail": ["CANUCKED", "BOOKED"],
		"steps": [
			{"type": "steal", "text": "Get in a car (E)"},
			{"type": "drive_to", "at": "beach", "r": 22.0, "slow": 5.0, "text": "Drive down to Kits Beach for fish and chips", "call": ["MOM", "Fish and chips again? Your cholesterol, Brian."]},
			{"type": "gull", "at": "beach", "to": "gelato", "time": 150.0, "text": "Follow that gull. On foot. Guard your fries", "say": ["KITS BEACH", "A gull took Dad's fish and chips. And the USB."]},
			{"type": "pickup", "at": "gelato", "color": "#e8b21c", "text": "Grab the USB"},
			{"type": "steal", "text": "Get a car (E)", "say": ["THE USB", "Slightly greasy. Still works."]},
			{"type": "drive_to", "at": "garage", "r": 14.0, "slow": 4.0, "text": "Get the backup home to the garage"},
		],
	},
	"spring_tension": {
		"giver": "MOM", "hero": "Brian", "title": "SPRING TENSION", "sub": "A torsion spring snapped on West 4th. There's a Wattson trapped behind the door and its owner is \"working from the car\".",
		"places": {"garage": "home", "client": [-2400, 1532, "curb"]},  # a house on West 4th in Kits
		"car": ["garage", "client"], "body": "truck", "reward": 250, "film": 420.0, "limit": 900.0,
		"passed": "The Wattson owner offers to pay in exposure. Dad invoices him anyway.",
		"fail": ["CANUCKED", "BOOKED"],
		"steps": [
			{"type": "steal", "this": true, "text": "Get in the truck (E)"},
			{"type": "drive_to", "at": "client", "r": 16.0, "slow": 4.0, "time": 120.0, "text": "Get the spring to West 4th before his standup"},
			{"type": "walk_to", "at": "client", "r": 3.0, "text": "Walk up to the garage"},
			{"type": "hold", "at": "client", "r": 5.0, "s": 8.0, "text": "Wind the new spring. Thirty quarter turns", "say": ["WEST 4TH", "\"Can you do it quietly? I'm on a call with Singapore.\""]},
			{"type": "steal", "this": true, "text": "Back in the truck (E)", "call": ["MOM", "Did he pay? Brian. Did he pay."]},
			{"type": "drive_to", "at": "garage", "r": 14.0, "slow": 4.0, "text": "Back to the garage"},
		],
	},
	"rainy_day": {
		"hero": "Brian", "crew": ["Joshua"], "giver": "JOSHUA", "title": "RAINY DAY", "sub": "Pierce and Vance are sailing out of Coal Harbour with the deposits and my drive. Pick me up at Waterfront.",
		"places": {"garage": "home", "waterfront": [471, -318, "curb"], "marina": [-457, -801, "curb"]},  # Waterfront station, the Coal Harbour marina
		"car": ["garage", "waterfront"], "body": "truck", "reward": 10000, "film": 1800.0, "limit": 1800.0, "rain": true,
		"passed": "It starts raining. Joshua's app hits number one. FastFollow's copy is still in review.",
		"epilogue": [  # the story's last word, after the finale
			["JOSHUA", "\"Number one in Canada. Number forty in Lithuania. I'll take it.\""],
			["BEN", "\"Vance's showhome door is still off its track. Net 90.\""],
			["BRIAN", "\"The drive goes in the safe. The safe goes in the garage. The garage door, I installed.\""],
			["MOM", "\"Dinner's at six. All three of you. Wipe your feet.\""],
			["CRIMECOUVER", "Thanks for playing. The city's still yours."],
		],
		"fail": ["CANUCKED", "BOOKED"],
		"steps": [
			{"type": "steal", "this": true, "text": "Get in the truck (E)"},
			{"type": "drive_to", "at": "waterfront", "r": 18.0, "slow": 4.0, "text": "Pick up Joshua at Waterfront station", "call": ["MOM", "Bring a jacket. It's going to rain. It's always going to rain."]},
			{"type": "switch", "hero": "Joshua", "at": "waterfront", "text": "Joshua takes it from here", "say": ["JOSHUA", "\"Dad, keep the engine running. I'll get the drive.\""]},
			{"type": "steal", "this": true, "text": "Get in Dad's truck. He's driving (E)"},
			{"type": "ride", "at": "marina", "n": 4, "v": 11.0, "text": "Dad drives to the marina. Drop Pierce's vests on the way (red tags)", "say": ["BRIAN", "\"Seatbelt. Then shoot.\""]},
			{"type": "pickup", "at": "marina", "color": "#3aa0ff", "text": "Grab the drive off the yacht", "say": ["THE DRIVE", "Every backup since you were fifteen."]},
			{"type": "kill", "at": "marina", "n": 2, "text": "Pierce's vests on the dock (red tags)", "say": ["COAL HARBOUR", "Pierce's yacht. Vance's money. Your drive."]},
			{"type": "steal", "text": "Get in a car (E)", "say": ["PIERCE AND VANCE", "BOOKED. The deposits go back to the buyers."]},
			{"type": "drive_to", "at": "waterfront", "r": 20.0, "text": "Back to Dad at Waterfront. Cops or no cops", "call": ["DAD", "\"Next time, back up to the cloud like a normal person.\""]},
		],
	},
	"no_pay_no_door": {
		"hero": "Ben", "giver": "DAD", "title": "NO PAY, NO DOOR", "sub": "Harlan Vance's showhome door is off its track. Take the truck. No discounts.",
		"places": {"home": "home", "show": [-893, 400, "curb"], "remote": [-846, 378, "curb"]},  # Ben's in Yaletown, Vance's showhome at Davie and Burrard
		"car": ["home", "show"], "body": "truck", "reward": 350, "passed": "Dad: \"Net 90. He gets his remote back in 90 days.\"",
		"fail": ["CANUCKED", "BOOKED"],
		"steps": [
			{"type": "steal", "this": true, "text": "Get in Dad's truck (E)"},
			{"type": "drive_to", "at": "show", "r": 16.0, "slow": 4.0, "time": 200.0, "text": "Get to Harlan's showhome before it opens", "call": ["MOM", "Ben, Harlan Vance's wife is in my book club. Be nice. Not too nice."]},
			{"type": "walk_to", "at": "show", "r": 3.0, "text": "Walk to the garage door"},
			{"type": "hold", "at": "show", "r": 5.0, "s": 6.0, "text": "Put the door back on its track", "say": ["SHOWHOME", "Off its track. Two cables and a bent roller."]},
			{"type": "pickup", "at": "remote", "color": "#3aa0ff", "text": "No pay, no door. Take his remote", "say": ["HARLAN", "\"Bill my assistant. Net 90.\""]},
			{"type": "steal", "this": true, "text": "Back in the truck (E)"},
			{"type": "stars", "n": 1, "text": "Get the truck home", "say": ["HARLAN CALLED THE COPS", "On his own garage door guy."]},
			{"type": "drive_to", "at": "home", "r": 14.0, "slow": 4.0, "text": "Get the truck home to Yaletown"},
		],
	},
	"sliding_doors": {
		"hero": "Ben", "giver": "JOSHUA", "title": "SLIDING DOORS", "sub": "Harlan Vance's presale deposits paid for FastFollow. The ledger is in his parkade office. Clone the gate.",
		"places": {"home": "home", "gate": [-168, 868, "curb"], "office": [-168, 868, "curb", 25.0], "garage": [-2668, 1636, "curb"]},  # Vance's presale centre by the brewery in Yaletown, Dad's garage
		"car": ["home", "gate"], "body": "truck", "reward": 5000, "film": 1500.0, "limit": 1500.0,
		"passed": "Dad, on the phone: \"Deposits from four hundred condos. For an app that copies apps.\"",
		"fail": ["CANUCKED", "BOOKED"],
		"steps": [
			{"type": "steal", "this": true, "text": "Get in the truck (E)"},
			{"type": "drive_to", "at": "gate", "r": 16.0, "slow": 4.0, "text": "Drive to Vance's presale centre"},
			{"type": "walk_to", "at": "gate", "r": 3.0, "text": "Walk up to the parkade gate"},
			{"type": "hold", "at": "gate", "r": 5.0, "s": 10.0, "door": true, "text": "Clone the gate remote. Look like you belong", "call": ["MOM", "Ben, you sound like you're standing in a parkade. Call me back."], "say": ["BEN", "\"Every gate in this city opens on the same four chips.\""]},
			{"type": "kill", "at": "office", "n": 2, "text": "Take out Vance's guards (red tags)", "say": ["GATE'S OPEN", "Two guards. Neither one is a garage door guy."]},
			{"type": "pickup", "at": "office", "color": "#c9a227", "text": "Grab the ledger"},
			{"type": "steal", "text": "Get a car (E)", "say": ["THE LEDGER", "Presale deposits, wired to FastFollow. Every one."]},
			{"type": "stars", "n": 2, "text": "Lose the cops", "say": ["VANCE CALLED IT IN", "He has the police chief's cell."]},
			{"type": "lose_stars", "at": "office", "text": "Lose the cops"},
			{"type": "drive_to", "at": "home", "r": 14.0, "slow": 4.0, "text": "Get the ledger home to Yaletown"},
		],
	},
	"smart_garage": {
		"giver": "DAD", "hero": "Ben", "title": "SMART GARAGE", "sub": "A Gastown startup's AI garage door app bricked forty doors in Yaletown. Their master remote is in their office.",
		"places": {"home": "home", "office": [1046, -33, "curb"]},  # Maple Tree Square, Gastown
		"car": ["home", "office"], "body": "truck", "reward": 700, "film": 600.0, "limit": 1200.0,
		"passed": "Dad: \"Forty doors. Forty service calls. Tell them we take cash.\"",
		"fail": ["CANUCKED", "BOOKED"],
		"steps": [
			{"type": "steal", "this": true, "text": "Get in the truck (E)"},
			{"type": "drive_to", "at": "office", "r": 18.0, "slow": 4.0, "time": 300.0, "text": "Drive to the startup in Gastown", "call": ["MOM", "Ben, wear a hat. It's Gastown. Someone will try to sell you a scarf."]},
			{"type": "kill", "at": "office", "n": 1, "text": "Their head of security wants a word (red tag)", "say": ["DOORLY.AI", "\"Our doors use machine learning.\" They learned to stay shut."]},
			{"type": "pickup", "at": "office", "color": "#5fd35a", "text": "Grab the master remote"},
			{"type": "hold", "at": "office", "r": 6.0, "s": 6.0, "text": "Factory reset. Hold the button for six seconds", "say": ["THE REMOTE", "It's always six seconds."]},
			{"type": "steal", "this": true, "text": "Back in the truck (E)"},
			{"type": "drive_to", "at": "home", "r": 14.0, "slow": 4.0, "text": "Back to Yaletown. Forty doors to fix"},
		],
	},
	"door_hangers": {
		"giver": "DAD", "hero": "Ben", "title": "DOOR HANGERS", "sub": "Someone's hanging flyers on my customers' doors on Harwood. My logo, a QR code, and it's not my number.",
		"places": {"home": "home", "harwood": [-959, 579, "curb"]},  # Harwood Street in the West End, a block off Burrard
		"car": ["home", "harwood"], "body": "truck", "reward": 500, "film": 600.0, "limit": 1200.0,
		"passed": "Dad: \"Scan to book. Book what? A guy in a vest?\"",
		"fail": ["CANUCKED", "BOOKED"],
		"steps": [
			{"type": "steal", "this": true, "text": "Get in the truck (E)"},
			{"type": "drive_to", "at": "harwood", "r": 18.0, "slow": 4.0, "text": "Drive to Harwood Street in the West End", "call": ["MOM", "Ben, there's no parking in the West End. Put the flashers on like your father."]},
			{"type": "walk_to", "at": "harwood", "r": 4.0, "text": "Find the guy with the flyers", "say": ["HARWOOD STREET", "A vest, a lanyard and a stack of door hangers. He sees the truck."]},
			{"type": "foot_chase", "at": "harwood", "late": "He got away with the list", "text": "Catch the flyer guy (or drop him)"},
			{"type": "pickup", "at": "drop", "color": "#f2c14e", "text": "Grab his clipboard", "say": ["GOT HIM", "\"It's a growth hack, bro. Door to door is so back.\""]},
			{"type": "steal", "this": true, "text": "Back in the truck (E)", "say": ["THE CLIPBOARD", "Every one of Dad's customers on Harwood. \"FastFollow Doors, beta.\""]},
			{"type": "drive_to", "at": "home", "r": 14.0, "slow": 4.0, "text": "Get the list home to Yaletown"},
		],
	},
	"liquor_run": {
		"hero": "Ben", "giver": "JOSHUA", "title": "LIQUOR RUN", "sub": "Rent is due Friday. Rain City Liquor on Howe keeps a lot in the till and nothing on camera.",
		"places": {"home": "home", "store": [-651, 765, "curb"]},  # a liquor store's corner on Howe, under a made-up name
		"car": ["home", "store"], "reward": 1600, "film": 600.0, "limit": 900.0,
		"passed": "Joshua: \"Where did you get rent money?\" Ben: \"Retail.\"",
		"fail": ["CANUCKED", "BOOKED"],
		"steps": [
			{"type": "steal", "text": "Get in a car (E)"},
			{"type": "drive_to", "at": "store", "r": 16.0, "slow": 4.0, "text": "Drive to Rain City Liquor on Howe"},
			{"type": "walk_to", "at": "store", "r": 3.0, "text": "Walk up to the door"},
			{"type": "hold", "at": "store", "r": 6.0, "s": 10.0, "text": "Hold up the counter. Stay until the till is empty", "say": ["BEN", "\"The till. All of it. No, keep the kombucha.\""]},
			{"type": "pickup", "at": "store", "color": "#5fd35a", "text": "Grab the bag"},
			{"type": "stars", "n": 2, "text": "Lose the cops", "say": ["SILENT ALARM", "The clerk had a button under the counter."]},
			{"type": "lose_stars", "at": "store", "text": "Lose the cops"},
			{"type": "drive_to", "at": "home", "r": 14.0, "slow": 4.0, "text": "Get the bag home to Yaletown"},
		],
	},
	"vip_section": {
		"hero": "Joshua", "giver": "BEN", "title": "VIP SECTION", "sub": "Harlan Vance is at a club on Granville with your source code on his phone. Go take it.",
		"places": {"start": "home", "club": [-239, 392, "curb"]},  # the club strip on Granville
		"car": ["start", "club"], "reward": 1800, "film": 600.0, "limit": 900.0,
		"passed": "His passcode was 1-2-3-4. Your code is yours again.",
		"fail": ["CANUCKED", "BOOKED"],
		"steps": [
			{"type": "steal", "text": "Get in a car (E)"},
			{"type": "drive_to", "at": "club", "r": 16.0, "slow": 4.0, "text": "Drive to the club on Granville"},
			{"type": "walk_to", "at": "club", "r": 3.0, "text": "Get in the line"},
			{"type": "hold", "at": "club", "r": 6.0, "s": 8.0, "text": "Work your way to the VIP booth", "say": ["BOUNCER", "\"You're not on the list, my guy.\""]},
			{"type": "pickup", "at": "club", "color": "#d6dade", "text": "Lift Vance's phone off the table"},
			{"type": "stars", "n": 2, "text": "Lose the cops", "say": ["HE SAW YOU", "The bouncer is on the phone to the cops. Go."]},
			{"type": "lose_stars", "at": "club", "text": "Lose the cops"},
			{"type": "drive_to", "at": "start", "r": 14.0, "slow": 4.0, "text": "Get the phone home"},
		],
	},
	"after_hours": {  # the break-in: also starts from the store's door whenever you like (_break_in)
		"hero": "Joshua", "giver": "SARAH", "title": "AFTER HOURS", "sub": "The Orchard Store's alarm runs on firmware from 2019. Break the door, clear the tables, leave.",
		"places": {"door": [-1.5, 15, "in"], "t1": [5.5, 9.5, "in"], "t2": [12.0, 9.5, "in"], "t3": [12.0, 21.0, "in"], "t4": [5.5, 21.0, "in"], "fence": [715, -129, "curb"]},
		"reward": 6000, "passed": "Six thousand dollars for somebody else's laptops.",
		"fail": ["CANUCKED", "BOOKED"],
		"steps": [
			{"type": "walk_to", "at": "door", "r": 4.0, "text": "Go to the Orchard Store's door"},
			{"type": "smash", "at": "door", "text": "Smash the door (E)"},
			{"type": "pickup", "at": "t1", "color": "#d6dade", "text": "Grab the laptops"},
			{"type": "pickup", "at": "t2", "color": "#3aa0ff", "text": "Grab the phones"},
			{"type": "pickup", "at": "t3", "color": "#7ed957", "text": "Grab the tablets"},
			{"type": "pickup", "at": "t4", "color": "#c9a227", "text": "Grab the watches"},
			{"type": "stars", "n": 3, "text": "Get out", "say": ["SILENT ALARM", "It was not silent."]},
			{"type": "steal", "text": "Get a car (E)"},
			{"type": "lose_stars", "at": "fence", "text": "Lose the cops"},
			{"type": "drive_to", "at": "fence", "r": 16.0, "slow": 4.0, "text": "Take it all to the fence by the Steam Clock"},
		],
	},
}

var done: Array = []          # ids of passed missions, saved with the game

func start_mission(id := "dads_drive") -> void:
	run_mission(MISSIONS[id], id)

## The hero's next mission in story order, or "".
## Story progress for the map card: "STORY  5 / 13" and each hero's share ("Joshua 2/5").
func story_line() -> String:
	var per := {}; var n := 0
	for id in MISSIONS:
		var h: String = MISSIONS[id].get("hero", "")
		if not per.has(h): per[h] = [0, 0]
		per[h][1] += 1
		if id in done: per[h][0] += 1; n += 1
	var parts := []
	for h in per: parts.append("%s %d/%d" % [h, per[h][0], per[h][1]])
	return "STORY  %d / %d     %s" % [n, MISSIONS.size(), "  ·  ".join(parts)]

func next_for(hero_name: String) -> String:
	for id in MISSIONS:
		if MISSIONS[id].get("hero", "") == hero_name and MISSIONS[id].get("town", "downtown") == main.area and not id in done: return id
	return ""

## Called as a hero takes over: drop the other hero's unfinished mission, start this one's next.
## Jobs start by talking to somebody: they stand near you with their name over their head (and a dot on the map).
func offer(id: String) -> void:
	dismiss()
	var me: Vector2 = here()
	var at: Vector2 = _beside(me)
	var giver: String = MISSIONS[id].get("giver", "MOM")
	var family: Dictionary = main.HEROES.get({"DAD": "Brian"}.get(giver, giver.capitalize()), {}); var face: String = family.get("scene", PEDS[0] if giver == "MOM" else PEDS[3])
	if not ResourceLoader.exists(face): face = PEDS[who(0)]
	var n: Node3D = (load(face) as PackedScene).instantiate(); add_child(n); _stand_on_road(n)
	if family.is_empty(): _dress(n, 0.36, PED_TOP.get(face.get_file().get_basename(), ""))  # Mom's coat is teal, and always the same one
	n.global_position = Vector3(at.x, 0.0, at.y); n.rotation.y = atan2(me.x - at.x, me.y - at.y); lamplit(n)
	var f := n.find_children("*", "AnimationPlayer", true, false)
	if f.size():
		var ap: AnimationPlayer = f[0]; _clips(ap)
		var h := hero()
		if h and h.anim.has_animation("Stand"):
			if not ap.has_animation("Stand"): ap.get_animation_library("").add_animation("Stand", h.anim.get_animation("Stand"))
			ap.play("Stand")
	var tag := Label3D.new(); tag.text = giver.capitalize(); tag.font = load("res://assets/SeawallText.ttf"); tag.font_size = 40; tag.outline_size = 10
	tag.pixel_size = 0.006; tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED; tag.modulate = Color("#ffd23f"); tag.position.y = 2.45; tag.visibility_range_begin = 4.0; n.add_child(tag)  # walk past and it filled the screen
	contact = {"id": id, "name": giver.capitalize(), "at": at, "node": n}

## A spot on the sidewalk 5 to 40 m from you. The street points are far apart out in the suburbs: asked for one 8 m
## away, they gave back the one you stood on, and Mom waited inside Joshua.
func _beside(me: Vector2) -> Vector2:
	for far in [8.0, 13.0, 19.0, 27.0, 38.0]:
		for way in [street_dir(me), -street_dir(me)]:
			var p: Vector2 = preload("res://scripts/player.gd").curb(city, city.open_spot(me + way * far))
			if p.distance_to(me) > 5.0 and p.distance_to(me) < 40.0 and not city.blocked(p): return p
	for k in 16:  # no street point will do: any open ground 5 m away
		var p := me + Vector2.from_angle(k * TAU / 16.0) * 5.5
		if not city.blocked(p) and not city.blocked((p + me) * 0.5): return p
	return me + street_dir(me) * 5.5

## All the street view says: that there is someone here to talk to. The rest is on the map (M).
func talk_prompt() -> String:
	if car == null and main.house and main.house.at_door(): return main.pad.prompt("Open the door (E)") if main.pad else "Open the door (E)"
	if car == null and main.house and main.house.near() != "": return main.pad.prompt("Talk to %s (E)" % main.house.near()) if main.pad else "Talk to %s (E)" % main.house.near()
	return objective() if mission.is_empty() and not contact.is_empty() and here().distance_to(contact.at) < TALK else ""

func talk() -> void:
	var id: String = contact.id; dismiss(); start_mission(id)

func dismiss() -> void:
	if not contact.is_empty() and is_instance_valid(contact.node): contact.node.queue_free()
	contact = {}

func hero_changed(hero_name: String) -> void:
	dismiss()
	var h := hero()
	if h and h.has_method("set_gun"): h.set_gun(weapon)  # wear() rebuilt a pistol; show the gun in hand
	if main.area != "downtown" and next_for(hero_name) == "": return  # the story: Brookswood first, then downtown
	if main.web and main.web.hold_missions(): return  # a browser: the job starts once the whole city is up and you have clicked in
	if not mission.is_empty() and mission.def.get("hero", "") != hero_name and not hero_name in mission.def.get("crew", []) and not mission.get("passed", false): end_mission()  # (a crew job keeps running across a switch step)
	if mission.is_empty() or mission.get("passed", false):
		var id := next_for(hero_name)
		if id == "": return
		if main.qa != "": start_mission(id)  # scripted runs skip the chat
		else: end_mission(); offer(id)

func run_mission(def: Dictionary, id := "") -> void:
	dismiss(); end_mission(); epilogue = []
	if def.get("rain", false) and not main.has_meta("qa_dry"): main.rain_to = 1.0; main.rain = 1.0  # the finale is called Rainy Day: it opens in the rain
	var home: Vector2 = city.open_spot(main.HEROES[def.hero].at if def.has("hero") and not def.has("town") else here())
	var at := {}
	for k in def.get("places", {}): at[k] = _place(def.places[k], home)
	mission = {"def": def, "id": id, "at": at, "markers": [], "step": 0, "left": -1.0, "held": 0.0, "fails": 0}
	_mission_car()
	_enter(0)

## The car a mission leaves waiting at its first place, nose toward the second, in the lane.
func _mission_car() -> void:
	var def: Dictionary = mission.def
	if not def.has("car"): return
	var a: Vector2 = mission.at[def.car[0]]; var b: Vector2 = mission.at[def.car[1]]; var d := street_dir(a)
	if d.dot(b - a) < 0.0: d = -d  # along the street, nose toward where you're going
	if def.get("body", "") == "boat": d = (b - a).normalized()
	var mc := add_car(a, d, def.get("body", main.HEROES.get(def.get("hero", ""), {}).get("ride", "sedan")));  # their own car, if they have one
	mc.global_position = Vector3(a.x, 0, a.y); mc.rotation.y = atan2(-d.x, -d.y)  # in the lane, not at the kerb
	mission.car = mc
	# The opening shot: letterbox, the camera swings round the hero, and whoever gives the job phones it in.
	mission.intro = true  # played on the first tick the loading card is gone (a film's opening seconds are the card)

func _intro() -> void:
	mission.erase("intro"); mission.intro_done = true; var def: Dictionary = mission.def
	if def.has("giver"): _say(def.title, ""); main.ui.call_card(def.giver, def.get("sub", ""))
	else: _say(def.title, def.get("sub", ""))
	hero().cine_t = 3.0; main.ui.letterbox(2.6); main.mark("intro")

func _place(spec, home: Vector2) -> Vector2:
	if spec is Array:
		if spec.size() > 2 and spec[2] in ["water", "in"]: return Vector2(spec[0], spec[1])  # a point on the water, as given (a boat or its route)
		var q: Vector2 = city.open_spot(Vector2(spec[0], spec[1]))
		if spec.size() > 3: q = city.open_spot(q + street_dir(q) * float(spec[3]))  # [x, z, "curb", m]: m metres down the same street
		return preload("res://scripts/player.gd").curb(city, q) if spec.size() > 2 and spec[2] == "curb" else q
	if spec == "here": return city.open_spot(here())
	if spec == "down_street":
		var dir := street_dir(home); var best := home; var far := 0.0
		for sgn in [1.0, -1.0]:
			var p := home
			for i in 50:
				var n: Vector2 = p + dir * sgn * 5.0
				if city.blocked(n): break
				p = n
			if p.distance_to(home) > far: far = p.distance_to(home); best = p
		return best if far >= 60.0 else home + dir * 120.0
	return home

## Clears the mission and everything it put in the street (the mission car stays, as an ordinary parked car).
func end_mission() -> void:
	if mission.is_empty(): return
	for m in mission.get("markers", []):
		if is_instance_valid(m): m.queue_free()
	if mission.has("prop") and is_instance_valid(mission.prop): mission.prop.queue_free()
	if mission.has("door") and is_instance_valid(mission.door.node): mission.door.node.queue_free()
	if mission.has("gull") and is_instance_valid(mission.gull.node): mission.gull.node.queue_free()
	if mission.has("train"):
		for k in ["node", "guide"]: if is_instance_valid(mission.train[k]): mission.train[k].queue_free()
	for t in mission.get("thieves", []):
		if not t.dead: t.node.queue_free(); peds.erase(t)
	if mission.has("runner") and not mission.runner.dead: mission.runner.node.queue_free(); peds.erase(mission.runner)
	if mission.has("friend") and is_instance_valid(mission.friend): mission.friend.queue_free()
	mission = {}

## Stands the mission's friend on the kerb at `at`. Not one of `peds`: nothing on the street can hit them, and they never carry a gun.
func _friend(at: Vector2) -> void:
	if not mission.has("friend"):
		var n: Node3D = (load(mission.def.friend[0]) as PackedScene).instantiate(); add_child(n); mission.friend = n
		for f in n.find_children("*", "AnimationPlayer", true, false): _clips(f)
	mission.friend.global_position = Vector3(at.x, 0.0, at.y); mission.friend.visible = true; _friend_play("Idle")

func _friend_play(clip: String) -> void:
	for f in mission.friend.find_children("*", "AnimationPlayer", true, false):
		if f.has_animation(clip): f.get_animation(clip).loop_mode = Animation.LOOP_LINEAR; f.play(clip)

## Waiting, they turn to look at you. Dropped off, they walk away down the pavement.
func _friend_tick(dt: float) -> void:
	var n: Node3D = mission.friend; var d := here() - Vector2(n.global_position.x, n.global_position.z)
	if mission.has("friend_dir"): d = mission.friend_dir; n.global_position += Vector3(d.x, 0.0, d.y) * 1.3 * dt
	if d.length() > 0.5: n.rotation.y = lerp_angle(n.rotation.y, atan2(d.x, d.y), minf(1.0, dt * 6.0))

## The step you're on, or {} with no mission or once it's passed.
func step() -> Dictionary:
	if mission.is_empty() or mission.get("passed", false): return {}
	return mission.def.steps[mission.step]

## Where the current step wants you, or Vector2.INF.
func goal() -> Vector2:
	var st := step()
	if st.is_empty(): return Vector2.INF
	if st.type == "chase" and mission.has("target"): var p: Vector3 = mission.target.node.global_position; return Vector2(p.x, p.z)
	if st.type == "foot_chase" and mission.has("runner"): var r: Vector3 = mission.runner.node.global_position; return Vector2(r.x, r.z)
	if st.type == "gull" and mission.has("gull"): var g: Vector3 = mission.gull.node.global_position; return Vector2(g.x, g.z)
	return mission.at.get(st.get("at", ""), Vector2.INF)

func _enter(i: int) -> void:
	mission.step = i; mission.held = 0.0
	if i == 0 and mission.def.has("friend"): _friend(mission.at[mission.def.friend[1]])
	if main.demo:  # the demo's runner check sees every step, even one that passes inside a single filmed frame
		var seen: Array = main.get_meta("seen", [])
		if seen.is_empty() or seen.back() != i: seen.append(i); main.set_meta("seen", seen)
	var steps: Array = mission.def.steps
	if i >= steps.size():
		mission.passed = true; mission.left = -1.0
		var pay: int = mission.def.get("reward", 0); main.cash += pay
		for m in mission.markers: m.queue_free()
		mission.markers = []
		folk.post("passed"); hero().cine_t = 3.5; main.mark("passed")  # the camera swings round the hero while the banner is up
		if mission.id != "" and not mission.id in done: done.append(mission.id); main.job_done()
		if mission.def.has("epilogue"): epilogue = mission.def.epilogue.duplicate(); main.mark("epilogue")
		# the results line: time on the job (retries included), retries, and where the story stands
		var secs := int(mission.get("time", 0.0)); var f: int = mission.fails; var n := 0
		for id in done: if MISSIONS.has(id): n += 1
		mission.stats = "%d:%02d   ·   %s   ·   STORY %d / %d" % [secs / 60, secs % 60, "no retries" if f == 0 else ("1 retry" if f == 1 else "%d retries" % f), n, MISSIONS.size()]
		var top: String = ("+%s   " % main.ui.dollars(pay) if pay > 0 else "") + mission.def.get("passed", "")
		_say("MISSION PASSED", (top + "\n" if top != "" else "") + mission.stats); banner_t = 6.0
		main.save_game()  # autosave on a pass
		return
	var st: Dictionary = steps[i]
	main.mark("step_%s" % st.type)
	mission.left = float(st.get("time", -1.0))
	if main.demo and mission.left > 0.0: mission.left *= 1.5  # the test bot takes about 300 s for a drive a player does in 80
	match st.type:
		"stars": crime(maxi(0, int(st.n) - wanted))
		"kill": _spawn_targets(st)
		"chase":
			mission.target = traffic.flee(mission.at[st.at])
		"gull": _gull(mission.at[st.at], mission.at[st.to])
		"ride": _ride_start(st)
		"foot_chase":  # he bolts from `at`, 12 m up the pavement: catch him (1.8 m) or drop him
			var c0: Vector2 = mission.at[st.at]
			mission.runner = add_ped(preload("res://scripts/player.gd").curb(city, c0 + street_dir(c0) * 12.0), "runner"); mission.runner.run_t = 0.0
		"race":  # beat the SkyTrain: it runs the guideway through `via` to `at`; the timer is its arrival
			var pts: Array[Vector2] = []
			for k in st.via: pts.append(mission.at[k] if k is String else Vector2(k[0], k[1]))
			pts.append(mission.at[st.at])
			mission.left = _train(pts, float(st.get("v", 10.0)))
		"switch":  # control passes to another hero, who's waiting at `at` (the camera flies over in a real game)
			var sp: Vector2 = mission.at.get(st.get("at", ""), here())
			main.spots[st.hero] = city.open_spot(sp + Vector2(4, 4)); main.hero_areas[st.hero] = main.area
			main.switch_to.call_deferred(st.hero)
		"hold":
			if st.get("door", false) and not mission.has("door"): mission.door = _parkade(mission.at[st.at])
		"pickup":
			var d: Vector2 = mission.at[st.at]; _prop(Vector3(d.x, 0.0, d.y), Color(st.get("color", "#3aa0ff")))
	var to := Vector2.INF  # the marker goes on the next place you need to be
	for j in range(i, steps.size()):
		var s: Dictionary = steps[j]
		if s.has("at") and mission.at.has(s.at): to = mission.at[s.at]; break
	if st.type == "chase" or st.type == "gull" or st.type == "foot_chase": _marker(mission.at[st.at], Color(0.95, 0.2, 0.2, 0.3))  # a red marker that rides on the car (or the gull)
	elif to != Vector2.INF: _marker(to)
	else:
		for m in mission.markers: m.queue_free()
		mission.markers = []
	if st.has("call"): main.ui.call_card(st.call[0], st.call[1]); main.mark("call")

func _complete(st: Dictionary) -> void:
	match st.type:
		"kill":
			var last: Vector3 = mission.thieves[-1].node.global_position
			mission.at["drop"] = _clear_of_cars(Vector2(last.x, last.z)); mission.erase("thieves")  # run over, he drops it under the car
		"drive_to":
			if st.get("board", false): mission.friend.visible = false; main.mark("board")
			if st.get("alight", false): _friend(mission.at[st.at]); mission.friend_dir = street_dir(mission.at[st.at]); _friend_play("Casual_Walk"); main.mark("alight")
		"pickup":
			if mission.has("prop"): mission.prop.queue_free(); mission.erase("prop")
		"ride": mission.erase("ride"); mission.erase("thieves"); car_v = 0.0  # there: the truck stops and you can get out
		"foot_chase":  # caught (or down): he drops it where he stands; caught, he puts his hands up, then walks off
			var r: Dictionary = mission.runner; var rn: Node3D = r.node
			mission.at["drop"] = _clear_of_cars(Vector2(rn.global_position.x, rn.global_position.z))
			if not r.dead:
				r.role = ""; r.speed = 0.0; r.react_t = 4.0
				if r.anim and r.anim.has_animation("Idle"): r.anim.play("Idle")
			mission.erase("runner"); main.mark("caught")
		"chase":  # it's smoking: the driver pulls over and comes out shooting
			var tc: Dictionary = mission.target; var n: Node3D = tc.node; var drv: Dictionary
			if tc in traffic.cars: traffic.take(tc, "thief"); cars.append(n); drv = traffic.last_ped
			else: drv = add_ped(preload("res://scripts/player.gd").curb(city, Vector2(n.global_position.x, n.global_position.z)), "thief")
			mission.thieves = [drv]; mission.at["drop"] = Vector2(n.global_position.x, n.global_position.z); mission.erase("target")
	_enter(mission.step + 1)

## p, or the nearest spot just past the side of any car it's under, so a dropped prop is never hidden inside a car's
## box where you can't stand. (A thief run over drops the MacBook or the drive right under the bumper.)
func _clear_of_cars(p: Vector2) -> Vector2:
	var near: Array = cars.duplicate() + traffic.cars.map(func(c): return c.node) + cops.map(func(k): return k.node)
	const PAD := 0.9
	for n in near:
		if not is_instance_valid(n): continue
		var e: Vector3 = D.half(n); var nt: Transform3D = (n as Node3D).global_transform; var l: Vector3 = nt.affine_inverse() * Vector3(p.x, 0.5, p.y)
		var dx := e.x + PAD - absf(l.x); var dz := e.z + PAD - absf(l.z)
		if dx <= 0.0 or dz <= 0.0: continue
		var tries: Array = [Vector3(signf(l.x + 0.001) * (e.x + PAD), l.y, l.z), Vector3(-signf(l.x + 0.001) * (e.x + PAD), l.y, l.z), Vector3(l.x, l.y, signf(l.z + 0.001) * (e.z + PAD))]
		if dz < dx: tries.push_front(tries.pop_back())
		for t in tries:
			var w: Vector3 = nt * t
			if not city.blocked(Vector2(w.x, w.z)): p = Vector2(w.x, w.z); break
	return p

## Out of time, washed out or booked: MISSION FAILED, and it starts over from step one with the same places.
func _fail(why: String) -> void:
	if OS.get_cmdline_user_args().has("--demo"): print("MISSION FAILED: ", why, " at step ", mission.step, " stars ", wanted)
	var def: Dictionary = mission.def; var id: String = mission.id; var at: Dictionary = mission.at; var mc = mission.get("car"); var fails: int = mission.fails + 1
	if mission.has("target"):
		var tc: Dictionary = mission.target; traffic.cars.erase(tc)
		if is_instance_valid(tc.node): tc.node.queue_free()
	var intro_done: bool = mission.get("intro_done", false); var t_on: float = mission.get("time", 0.0)
	end_mission()
	at.erase("drop")
	mission = {"def": def, "id": id, "at": at, "markers": [], "step": 0, "left": -1.0, "held": 0.0, "fails": fails, "intro_done": intro_done, "time": t_on}
	if mc != null and is_instance_valid(mc) and not D.wrecked(mc): mission.car = mc
	elif mc != null: _mission_car()  # it burned: a fresh one waits back at the start
	_enter(0)
	_say("MISSION FAILED", why)

func _spawn_targets(st: Dictionary) -> void:
	if mission.has("thieves"): return
	var c: Vector2 = mission.at[st.at]
	mission.thieves = []
	for k in int(st.get("n", 1)):
		var s: Vector2 = preload("res://scripts/player.gd").curb(city, c + street_dir(c) * (2.0 + k * 2.5))
		mission.thieves.append(add_ped(s, "thief"))

func _marker(at: Vector2, col := Color(1.0, 0.82, 0.2, 0.28)) -> void:
	for m in mission.get("markers", []): m.queue_free()
	var m := MeshInstance3D.new(); var cy := CylinderMesh.new(); cy.top_radius = 2.2; cy.bottom_radius = 2.2; cy.height = 40.0
	var mat := StandardMaterial3D.new(); mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = col; mat.cull_mode = BaseMaterial3D.CULL_DISABLED; cy.material = mat; m.mesh = cy
	add_child(m); m.global_position = Vector3(at.x, 20.0, at.y); mission.markers = [m]
	m.visible = false  # no beam in the world: the node only feeds the map and the radar

func _say(title: String, sub: String) -> void:
	banner = title + ("\n" + sub if sub != "" else ""); banner_t = 4.0

func objective() -> String:
	if mission.is_empty():
		if contact.is_empty(): return ""
		return "Talk to %s (E)" % contact.name if here().distance_to(contact.at) < TALK else "%s wants a word. See the map." % contact.name
	if mission.get("passed", false): return "MISSION PASSED"
	var st := step(); var s: String = st.get("text", st.type)
	if st.type == "hold": s += "  %ds" % ceili(float(st.s) - float(mission.held))
	var left: float = mission.left
	if left >= 0.0: s += "   %d:%02d" % [floori(ceilf(left) / 60.0), int(ceilf(left)) % 60]
	return s

func _mission(dt: float) -> void:
	var st := step()
	if st.is_empty(): return
	mission.time = float(mission.get("time", 0.0)) + dt
	if mission.get("intro", false) and main.ui.mode != "loading": _intro()
	var pos := here()
	var steps: Array = mission.def.steps
	for j in [mission.step, mission.step + 1]:  # targets wait outside before you pull up
		if j < steps.size() and steps[j].type == "kill" and not mission.has("thieves") and pos.distance_to(mission.at.get(steps[j].at, Vector2.INF)) < 30.0: _spawn_targets(steps[j])
	var mcar = mission.get("car")
	if mcar != null and is_instance_valid(mcar) and D.wrecked(mcar) and steps.slice(mission.step).any(func(s): return s.get("this", false)):
		_fail("The %s's totalled" % ("truck" if mission.def.get("body", "") == "truck" else "car")); return
	if mission.left >= 0.0:
		mission.left -= dt
		if mission.left <= 0.0: _fail(st.get("late", "Out of time")); return
	if st.has("clean") and wanted >= int(st.clean): _fail("Too many cops. Sarah got out"); return
	if mission.has("friend") and mission.friend.visible: _friend_tick(dt)
	if mission.has("prop") and is_instance_valid(mission.prop): mission.prop.rotation.y = fmod(mission.prop.rotation.y + dt * PI, TAU)
	var at: Vector2 = mission.at.get(st.get("at", ""), Vector2.INF)
	var ok := false
	match st.type:
		"steal": ok = car != null and (not st.get("this", false) or car == mission.get("car"))
		"drive_to":
			ok = pos.distance_to(at) < float(st.r) and absf(car_v) < float(st.get("slow", INF))
			if ok and st.get("board", false) and (car == null or wanted > 0):
				ok = false
				if not mission.has("wait_said"): mission.wait_said = true; _say("SARAH", "\"Not with the cops here. Lose them.\"" if wanted > 0 else "\"In what? Get a car.\"")
		"walk_to": ok = car == null and pos.distance_to(at) < float(st.r)
		"kill":
			var ts: Array = mission.get("thieves", [])
			ok = ts.size() > 0
			for t in ts:
				if not t.dead: ok = false
		"pickup": ok = car == null and pos.distance_to(at) < 2.2
		"smash": ok = city.store == null or not city.store.intact
		"chase":
			var tn: Node3D = mission.target.node; var tp := Vector2(tn.global_position.x, tn.global_position.z)
			for mk in mission.markers: mk.global_position = Vector3(tp.x, 20.0, tp.y)
			if tp.distance_to(pos) > 320.0: _fail("He got away"); return
			ok = D.hp(tn) <= 45.0
		"gull": ok = _gull_tick(dt, pos)
		"foot_chase":
			var rn: Node3D = mission.runner.node; var rp := Vector2(rn.global_position.x, rn.global_position.z)
			for mk in mission.markers: mk.global_position = Vector3(rp.x, 20.0, rp.y)
			if not mission.runner.dead and rp.distance_to(pos) > 90.0: _fail(st.get("late", "He got away")); return
			ok = mission.runner.dead or (car == null and rp.distance_to(pos) < 1.8)
		"race":
			_train_tick(dt); ok = pos.distance_to(at) < float(st.r)
		"ride":
			ok = mission.has("ride") and mission.ride.d >= mission.ride.len - 0.5
			for t in mission.get("thieves", []): if not t.dead: ok = false
		"switch": ok = main.who == st.hero and not main.switching
		"stars": ok = wanted >= int(st.n)
		"lose_stars": ok = wanted == 0
		"hold":
			mission.held = mission.held + dt if pos.distance_to(at) < float(st.r) else 0.0
			ok = mission.held >= float(st.s)
			if mission.has("door"): _parkade_open(minf(1.0, mission.held / float(st.s)))
	if ok: _complete(st)

## The SkyTrain (Expo Line): a guideway on columns along `pts`, and a four-car train that runs it at `v` m/s.
## Returns the seconds it needs, so the race step's timer is the train's arrival.
const GUIDE_H := 11.0
## The ride step: Dad drives the mission car down the GPS route to `at` in the traffic lane while you ride shotgun.
## `n` vests (red tags) stand on the kerb along the way; he slows as one comes up and stops beside him until he's
## down, waits behind traffic, and slows for corners. `v` is his cruising speed. You can't get out until he's there.
func _ride_start(st: Dictionary) -> void:
	var c: Node3D = car if car else mission.get("car")
	var from := Vector2(c.global_position.x, c.global_position.z); var to: Vector2 = mission.at[st.at]
	var pts: Array[Vector2] = [from]
	for q in main.map.astar.get_point_path(main.map.nearest(from), main.map.nearest(to)):
		if q.distance_to(pts.back()) > 1.0: pts.append(q)
	var total := 0.0
	for i in pts.size() - 1: total += pts[i].distance_to(pts[i + 1])
	mission.ride = {"pts": pts, "d": 0.0, "len": total}
	mission.thieves = []
	var n := int(st.get("n", 4))
	for k in n:  # spread along the route, the last one short of the end
		var at: Array = _ride_at(mission.ride, total * (k + 1.0) / (n + 1.0))
		mission.thieves.append(add_ped(preload("res://scripts/player.gd").curb(city, at[0]), "thief"))
	main.mark("ride")

## [point on the route `d` metres in, its direction]
func _ride_at(r: Dictionary, d: float) -> Array:
	var pts: Array[Vector2] = r.pts
	for i in pts.size() - 1:
		var len := pts[i].distance_to(pts[i + 1])
		if d <= len or i == pts.size() - 2: return [pts[i].lerp(pts[i + 1], clampf(d / maxf(len, 0.01), 0.0, 1.0)), (pts[i + 1] - pts[i]).normalized() if len > 0.01 else Vector2.UP]
		d -= len
	return [pts[0], Vector2.UP]

func _ride(dt: float) -> void:
	var r: Dictionary = mission.ride; var h := hero()
	var me := Vector2(car.global_position.x, car.global_position.z)
	var st: Dictionary = mission.def.steps[mission.step]
	var want := float(st.get("v", 11.0))
	var now: Array = _ride_at(r, r.d); var soon: Array = _ride_at(r, r.d + 14.0)
	if (now[1] as Vector2).dot(soon[1]) < 0.7: want = minf(want, 5.0)  # a corner coming up
	for t in mission.get("thieves", []):
		if t.dead: continue
		var dv: float = Vector2(t.node.global_position.x, t.node.global_position.z).distance_to(me)
		if dv < 14.0: want = 0.0  # pulled up beside him: drop him
		elif dv < 45.0: want = minf(want, 4.0)
	# Behind a car: wait like everyone else; 3 s and it's not moving (parked in the lane, a wreck), swing out round it.
	var blocked: bool = float(traffic.ahead(me, Vector2(-sin(car_h), -cos(car_h)), 14.0)[0]) < 9.0
	r.wait = float(r.get("wait", 0.0)) + dt if blocked and want > 0.0 else 0.0
	if r.wait > 3.0: r.swing_t = 4.0
	r.swing_t = maxf(0.0, float(r.get("swing_t", 0.0)) - dt)
	if blocked and r.swing_t <= 0.0: want = 0.0
	r.swing = move_toward(float(r.get("swing", 0.0)), 1.0 if r.swing_t > 0.0 else 0.0, dt)
	if r.d >= r.len: want = 0.0
	car_v = move_toward(car_v, want, (5.0 if want > car_v else 9.0) * dt)
	r.d = minf(float(r.d) + car_v * dt, float(r.len))
	now = _ride_at(r, r.d); var dir: Vector2 = now[1]
	var p: Vector2 = now[0] + Vector2(-dir.y, dir.x) * traffic.LANE * clampf(float(r.d) / 12.0, 0.0, 1.0) * (1.0 - 1.8 * float(r.swing))  # eases out from the kerb into the lane (and over the line to pass)
	car_h = lerp_angle(car_h, atan2(-dir.x, -dir.y), minf(1.0, 4.0 * dt))
	car.global_position = Vector3(p.x, 0.0, p.y); car.rotation.y = car_h
	h.global_position = car.global_position + Vector3(0, 0.2, 0); h.speed_kick = minf(absf(car_v) * 0.45, 14.0)
	engine.global_position = car.global_position
	_car_audio(dt, 1.0 if want > car_v else 0.0, 0.0)

func _train(pts: Array[Vector2], v: float) -> float:
	var guide := Node3D.new(); main.add_child(guide)
	var concrete := StandardMaterial3D.new(); concrete.albedo_color = Color("#b9bec4"); concrete.roughness = 0.9
	var total := 0.0
	for i in pts.size() - 1:
		var a: Vector2 = pts[i]; var b: Vector2 = pts[i + 1]; var len := a.distance_to(b); total += len
		var beam := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = Vector3(6.0, 1.4, len + 3.0); beam.mesh = bm; beam.material_override = concrete
		guide.add_child(beam); beam.global_position = Vector3((a.x + b.x) * 0.5, GUIDE_H, (a.y + b.y) * 0.5); beam.rotation.y = atan2(b.x - a.x, b.y - a.y)
		for c in int(len / 36.0) + 1:
			var p := a.lerp(b, (float(c) + 0.5) / (int(len / 36.0) + 1))
			var col := MeshInstance3D.new(); var cm := CylinderMesh.new(); cm.top_radius = 0.9; cm.bottom_radius = 1.1; cm.height = GUIDE_H; col.mesh = cm; col.material_override = concrete
			guide.add_child(col); col.global_position = Vector3(p.x, GUIDE_H * 0.5, p.y)
	var train := Node3D.new(); main.add_child(train)
	var body := StandardMaterial3D.new(); body.albedo_color = Color("#eef1f4"); body.roughness = 0.35; body.metallic = 0.3
	var stripe := StandardMaterial3D.new(); stripe.albedo_color = Color("#1f5fbf"); stripe.emission_enabled = true; stripe.emission = Color("#1f5fbf") * 0.3
	var glass := StandardMaterial3D.new(); glass.albedo_color = Color("#1a2430"); glass.roughness = 0.1
	for k in 4:
		var car := MeshInstance3D.new(); var m := BoxMesh.new(); m.size = Vector3(2.7, 3.0, 12.4); car.mesh = m; car.material_override = body
		train.add_child(car); car.position = Vector3(0, 1.5, -k * 13.0)
		var s := MeshInstance3D.new(); var sm := BoxMesh.new(); sm.size = Vector3(2.75, 0.45, 12.0); s.mesh = sm; s.material_override = stripe; car.add_child(s); s.position.y = -0.7
		var w := MeshInstance3D.new(); var wm := BoxMesh.new(); wm.size = Vector3(2.76, 0.9, 10.6); w.mesh = wm; w.material_override = glass; car.add_child(w); w.position.y = 0.45
	mission.train = {"node": train, "guide": guide, "pts": pts, "d": 0.0, "v": v, "len": total}
	_train_tick(0.0); main.mark("train")
	return total / v
func _train_tick(dt: float) -> void:
	var tr: Dictionary = mission.train; tr.d = minf(float(tr.d) + float(tr.v) * dt, float(tr.len))
	var d: float = tr.d; var pts: Array[Vector2] = tr.pts
	for i in pts.size() - 1:
		var len := pts[i].distance_to(pts[i + 1])
		if d <= len or i == pts.size() - 2:
			var p := pts[i].lerp(pts[i + 1], clampf(d / maxf(len, 0.01), 0.0, 1.0)); var dir := (pts[i + 1] - pts[i]).normalized()
			var n: Node3D = tr.node; n.global_position = Vector3(p.x, GUIDE_H + 0.7, p.y); n.rotation.y = atan2(-dir.x, -dir.y)
			return
		d -= len

## The gull step (Seagull Season): a gull with your stuff hops perch to perch towards `to`. Get within 7 m on foot
## and it takes off for the next perch; at the last one, walk up and it drops what it took. A car scares it off
## further (it won't land while you drive at it), so this one's on foot.
func _gull(from: Vector2, to: Vector2) -> void:
	var n := Node3D.new(); add_child(n)
	var white := StandardMaterial3D.new(); white.albedo_color = Color("#f2f3f5"); var grey := StandardMaterial3D.new(); grey.albedo_color = Color("#9aa3ad")
	var body := MeshInstance3D.new(); var bm := CapsuleMesh.new(); bm.radius = 0.13; bm.height = 0.55; bm.material = white; body.mesh = bm; body.rotation.x = PI / 2; n.add_child(body)
	var beak := MeshInstance3D.new(); var km := BoxMesh.new(); km.size = Vector3(0.05, 0.05, 0.12); var ym := StandardMaterial3D.new(); ym.albedo_color = Color("#e8b21c"); km.material = ym; beak.mesh = km; beak.position = Vector3(0, 0.04, -0.32); n.add_child(beak)
	var wings: Array = []
	for sx in [-1.0, 1.0]:
		var piv := Node3D.new(); piv.position = Vector3(sx * 0.1, 0.05, 0); n.add_child(piv)
		var w := MeshInstance3D.new(); var wm := BoxMesh.new(); wm.size = Vector3(0.55, 0.02, 0.22); wm.material = grey; w.mesh = wm; w.position = Vector3(sx * 0.28, 0, 0); piv.add_child(w); wings.append(piv)
	var fries := MeshInstance3D.new(); var fm := BoxMesh.new(); fm.size = Vector3(0.12, 0.08, 0.1); var fy := StandardMaterial3D.new(); fy.albedo_color = Color("#f4d35e"); fm.material = fy; fries.mesh = fm; fries.position = Vector3(0, -0.12, -0.25); n.add_child(fries)
	var pts: Array[Vector2] = []
	for f in [0.33, 0.66, 1.0]:
		var q: Vector2 = from.lerp(to, f) + (Vector2(randf_range(-12, 12), randf_range(-12, 12)) if f < 1.0 else Vector2.ZERO)
		if city.blocked(q) or city.wet(q): q = city.open_spot(q)
		pts.append(q)
	n.global_position = Vector3(from.x, 0.15, from.y)
	mission.gull = {"node": n, "wings": wings, "pts": pts, "i": -1, "fly": 0.0, "from": from, "t": 0.0}
	main.mark("gull")

func _gull_tick(dt: float, pos: Vector2) -> bool:
	var g: Dictionary = mission.gull; var n: Node3D = g.node; g.t += dt
	var here2 := Vector2(n.global_position.x, n.global_position.z)
	for mk in mission.markers: mk.global_position = Vector3(here2.x, 20.0, here2.y)
	var flying: bool = g.i >= 0 and g.fly < 1.0
	for w in g.wings: w.rotation.z = (sin(g.t * (16.0 if flying else 2.0)) * (0.7 if flying else 0.08)) * (1.0 if w.position.x > 0 else -1.0)
	if flying:
		var a: Vector2 = g.from; var b: Vector2 = g.pts[g.i]; var span := maxf(1.0, a.distance_to(b))
		g.fly = minf(1.0, g.fly + dt * 9.0 / span)
		var p: Vector2 = a.lerp(b, g.fly); n.global_position = Vector3(p.x, 0.15 + sin(g.fly * PI) * minf(9.0, span * 0.15), p.y)
		n.rotation.y = atan2(-(b - a).x, -(b - a).y)
		return false
	var last: bool = g.i == g.pts.size() - 1
	if car == null and pos.distance_to(here2) < (4.0 if last else 7.0):
		if last: _say("GELATO", "It traded the USB for a waffle cone."); return true
		g.from = here2; g.i += 1; g.fly = 0.0; main.mark("gull_hop")
	return false

## A parkade's roll-up door on the building wall beside `at`, for a hold step with "door": true. It rolls up as the
## hold runs (the clone working) and stays open after. A concrete frame, a slatted steel panel, an amber light.
func _parkade(at: Vector2) -> Dictionary:
	var side := street_dir(at).orthogonal(); var wall := INF; var n := side
	for sgn in [1.0, -1.0]:
		for k in range(2, 24):
			if city.blocked(at + side * sgn * k * 0.5):
				if k * 0.5 < wall: wall = k * 0.5; n = side * sgn
				break
	if wall == INF: wall = 2.0
	var base := at + n * (wall - 0.15)
	var root := Node3D.new(); add_child(root); root.global_position = Vector3(base.x, 0.0, base.y); root.rotation.y = atan2(n.x, n.y)
	var concrete := StandardMaterial3D.new(); concrete.albedo_color = Color("#8e949b"); concrete.roughness = 0.95
	var steel := StandardMaterial3D.new(); steel.albedo_color = Color("#c3c8ce"); steel.metallic = 0.6; steel.roughness = 0.45
	for x in [-3.3, 3.3]:
		var post := MeshInstance3D.new(); var pm := BoxMesh.new(); pm.size = Vector3(0.6, 3.4, 0.8); post.mesh = pm; post.material_override = concrete
		root.add_child(post); post.position = Vector3(x, 1.7, 0.0)
	var lintel := MeshInstance3D.new(); var lm := BoxMesh.new(); lm.size = Vector3(7.2, 0.8, 0.8); lintel.mesh = lm; lintel.material_override = concrete
	root.add_child(lintel); lintel.position = Vector3(0, 3.6, 0)
	var dark := MeshInstance3D.new(); var dm := BoxMesh.new(); dm.size = Vector3(6.0, 3.0, 0.1); dark.mesh = dm  # the parkade beyond
	var black := StandardMaterial3D.new(); black.albedo_color = Color("#0b0c0e"); dark.material_override = black; root.add_child(dark); dark.position = Vector3(0, 1.5, 0.3)
	var panel := MeshInstance3D.new(); var sm := BoxMesh.new(); sm.size = Vector3(6.0, 3.0, 0.12); panel.mesh = sm; panel.material_override = steel
	root.add_child(panel); panel.position = Vector3(0, 1.5, 0.0)
	for k in 6:  # slats
		var sl := MeshInstance3D.new(); var slm := BoxMesh.new(); slm.size = Vector3(6.0, 0.06, 0.16); sl.mesh = slm; sl.material_override = concrete
		panel.add_child(sl); sl.position = Vector3(0, -1.25 + k * 0.5, 0.0)
	var lamp := MeshInstance3D.new(); var lb := BoxMesh.new(); lb.size = Vector3(0.3, 0.3, 0.3); lamp.mesh = lb
	var amber := StandardMaterial3D.new(); amber.albedo_color = Color("#ffb020"); amber.emission_enabled = true; amber.emission = Color("#ffb020"); amber.emission_energy_multiplier = 2.0
	lamp.material_override = amber; root.add_child(lamp); lamp.position = Vector3(3.3, 3.75, -0.45)
	return {"node": root, "panel": panel, "open": 0.0}

## Rolls the door to `f` (0 shut, 1 open). Never back down: once the clone has run that far, the door has opened.
func _parkade_open(f: float) -> void:
	var d: Dictionary = mission.door
	if not is_instance_valid(d.panel): return
	d.open = maxf(float(d.open), f)
	d.panel.scale.y = 1.0 - 0.9 * float(d.open); d.panel.position.y = 3.0 - 1.5 * d.panel.scale.y  # the bottom edge rises, the top stays under the lintel

## A prop to pick up: a small black box with a blue light, spinning where the last target fell. `_mission` turns it
## each tick. (Never a looping tween on it: freeing the prop under one spins a release build's tween loop forever,
## the freeze on grabbing the MacBook, the drive or the remote.)
func _prop(at: Vector3, glow := Color("#3aa0ff")) -> void:
	var m := MeshInstance3D.new(); var bx := BoxMesh.new(); bx.size = Vector3(0.42, 0.1, 0.3)
	var mat := StandardMaterial3D.new(); mat.albedo_color = Color("#15161a"); mat.emission_enabled = true; mat.emission = glow; mat.emission_energy_multiplier = 1.5
	bx.material = mat; m.mesh = bx; add_child(m); m.global_position = at + Vector3(0, 0.9, 0); mission.prop = m

# --- per frame ------------------------------------------------------------------------------------

func status() -> String:
	var s := ""
	if wanted > 0:
		var blink := searching and (Time.get_ticks_msec() / 350) % 2 == 0  # counting down: the stars flash
		s += "   " + ("☆" if blink else "★").repeat(wanted) + "☆".repeat(5 - wanted)
	var o := objective()
	if o != "": s += "\n▸ " + o
	if banner_t > 0.0: s += "\n\n" + banner
	return s

## Someone from the walkers sat at this car's wheel (traffic and police).
func put_driver(n: Node3D, pick: int) -> void:
	var src: Node3D = (load(PEDS[pick]) as PackedScene).instantiate()
	Driver.sit(n, Driver.figure(src), self); src.free(); n.set_meta("pick", pick)

## Whoever is driving, you can see them. Riding shotgun, Dad has the wheel and you sit beside him.
var seated: Node3D
func _seats() -> void:
	if entering: return
	var now: Node3D = car if car != null and car.get_meta("kind", "") != "boat" else null
	var ride: bool = now != null and mission.has("ride") and now == mission.get("car")
	if seated != null and is_instance_valid(seated) and (seated != now or bool(seated.get_meta("ride_seats", false)) != ride):
		Driver.unseat(seated); Driver.door(seated, self, 0.0); seated.remove_meta("ride_seats")
	seated = now
	if now == null or now.get_node_or_null("Driver") != null: return
	now.set_meta("ride_seats", ride)
	var me := Driver.figure(hero().model)
	if ride:
		var dad: Node3D = (load(main.HEROES.Brian.scene) as PackedScene).instantiate()
		Driver.sit(now, Driver.figure(dad), self); dad.free()
		me.name = "Passenger"; Driver.sit(now, me, self, 1.0)
	else: Driver.sit(now, me, self)

func _physics_process(dt: float) -> void:
	if main.state != "play" or hero() == null: return
	_seats()
	if city.store:
		var at: Vector3 = hero().global_position
		city.store.prompt.visible = car == null and city.store.at_door(at); city.store.relock(at)
	cool -= dt; banner_t -= dt; clock += dt
	if not epilogue.is_empty() and banner_t <= 0.0: _epilogue()
	_populate(dt); _walk(dt); traffic.tick(dt)
	if car and mission.has("ride") and car == mission.get("car"): _ride(dt)  # riding shotgun: Dad has the wheel
	elif car: _autopilot(dt); _drive(dt)
	elif not entering: _keep_out_of_cars()  # walking round to a door hugs the body: the net shoved him back as fast as he walked, for ever
	headlights()
	D.tick(dt)
	if hero(): hero().mag_in(reload_t <= 0.0)  # the magazine is out while he reloads
	if reload_t > 0.0:
		reload_t -= dt
		if reload_t <= 0.0: ammo = mag(); owned[weapon] = ammo
	if Input.is_action_just_pressed("reload"):
		if fists.on() and main.pad and main.pad.on: fists.dodge()
		else: reload()
	if Input.is_action_pressed("shoot") and (Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or (Engine.get_meta("touch", false) or Engine.get_meta("pad", false))) or auto.get("shoot", false): shoot()
	if auto.get("use", false): auto.erase("use"); use()
	_police(dt); folk.tick(dt)
	_mission(dt)

## The safety net under the car bodies (solid()): the capsule (0.35 m) stops at a car's box on its own, but a car
## moved onto him (knocked, sliding, a teleport) can leave him deep inside. Then he goes out through the nearest side.
func _keep_out_of_cars() -> void:
	var h := hero(); var p := h.global_position; const R := 0.25
	var near: Array = cars.duplicate() + traffic.cars.map(func(c): return c.node) + cops.map(func(k): return k.node)
	var mc = mission.get("car")
	if mc != null and is_instance_valid(mc) and not near.has(mc): near.append(mc)
	for n in near:
		if not is_instance_valid(n) or (n as Node3D).global_position.distance_to(p) > 6.0: continue
		var e: Vector3 = D.half(n); var local: Vector3 = (n as Node3D).global_transform.affine_inverse() * p
		if local.y > e.y * 2.0 + 0.3: continue  # standing on the roof
		var dx := e.x + R - absf(local.x); var dz := e.z + R - absf(local.z)
		if dx <= 0.0 or dz <= 0.0: continue
		if dx < dz: local.x = signf(local.x) * (e.x + R)
		else: local.z = signf(local.z) * (e.z + R)
		var out: Vector3 = (n as Node3D).global_transform * local
		h.global_position = Vector3(out.x, p.y, out.z); p = h.global_position
		var vel: Vector3 = h.velocity; var push: Vector3 = (n as Node3D).global_transform.basis * (Vector3(signf(local.x), 0, 0) if dx < dz else Vector3(0, 0, signf(local.z)))
		if vel.dot(push) < 0.0: h.velocity = vel - push * vel.dot(push)  # no walking on into it

func _unhandled_input(e: InputEvent) -> void:
	if main.state != "play": return
	if e.is_action_pressed("use"): use()
	elif e is InputEventKey and e.pressed and not e.echo and e.physical_keycode >= KEY_1 and e.physical_keycode <= KEY_6: pick_weapon(ORDER[e.physical_keycode - KEY_1])
	elif e is InputEventKey and e.pressed and not e.echo and e.physical_keycode == KEY_X: next_weapon()
	elif e.is_action_pressed("shoot") and e is InputEventKey: shoot()
