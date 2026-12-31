extends Node
## QA pictures of the street: `--qa <path> --streets` parks a free camera at fixed spots downtown and saves one PNG
## each, with the draw calls and triangles of that view. The same spots every run, so a change can be laid over the
## last one. `--only a,b` takes some of them. Run by the `streets` job in .github/workflows/reel.yml, never on the iMac.

## name, camera [x, y, z], looks at [x, y, z], hour
const SPOTS := [
	["robson", [-92, 1.75, 203], [-300, 6, 8], 13.0],                 # Robson from Granville, west along the shops
	["georgia", [-190, 1.75, -146], [60, 10, 100], 13.0],             # West Georgia at Burrard
	["water", [735, 1.75, -100], [893, 5, -58], 13.0],                # Gastown
	["mainland", [-141, 1.75, 842], [-250, 5, 958], 13.0],            # Yaletown
	["denman", [-1672, 1.75, -447], [-1560, 5, -560], 13.0],          # the West End
	["comox", [-903, 1.75, 20], [-1010, 4, -80], 13.0],               # houses and walk-ups
	["shopfront", [], [], 13.0],                                      # close on a ground floor on Robson, found at run time
	["crossing", [-318, 6.5, 22], [-290, 0, -8], 13.0],               # Robson and Burrard from a first-floor window
	["roofs", [-60, 95, 330], [-260, 25, 40], 13.0],
	["skyline", [-150, 45, 1500], [-150, 40, 500], 16.5],             # over False Creek
	["robson_night", [-92, 1.75, 203], [-300, 6, 8], 21.5],
	["yaletown", [150, 4, 1212], [172, 26, 1070], 19.3],              # off the seawall at dusk, a chase on the street behind it: the website's footer
	["yaletown_far", [110, 6, 1300], [180, 38, 1070], 19.3],
	["yaletown_low", [228, 0.8, 1121], [150, 1.6, 1110], 19.3],           # the same chase from the gutter
	["creek", [-40, 5, 1400], [190, 34, 1080], 19.3],
]
const BROOKSWOOD := [  # --area brookswood
	["street200", [-26, 1.75, -520], [-18, 4, -640], 13.0],           # 200 Street, north of the shops
	["side", [-473, 1.75, 215], [-468, 2.5, 150], 13.0],              # 198 Street, houses both sides
	["homes", [-466, 1.75, 185], [-490, 2.5, 160], 13.0],             # one front yard, close
	["avenue", [380, 1.75, -799], [470, 3, -797], 13.0],              # 44A Avenue
	["plaza", [-85, 1.75, -45], [-131, 3, -80], 13.0],                # Brookswood Plaza's shopfronts
	["village", [-20, 1.75, -95], [15, 3, -65], 13.0],                # across 200 Street to the Village
	["above", [-520, 60, 330], [-440, 0, 150], 13.0],
]
## `--opening`: the moving shots of the film a new game starts with, for --write-movie and tools/make_intro.py.
## name, camera from, camera to, looks at from, looks at to, hour, seconds
const OPENING := [
	["skyline", [-330, 38, 1520], [-210, 30, 1440], [-120, 60, 500], [-90, 60, 500], 19.0, 7.0],
	["tower", [-190, 1.2, -146], [-176, 1.6, -134], [40, 14, 86], [30, 60, 76], 19.3, 6.0],
	["gastown", [735, 0.9, -100], [752, 1.3, -95], [893, 6, -58], [893, 8, -58], 20.3, 6.0],
	["street", [-141, 0.7, 842], [-152, 1.0, 853], [-250, 6, 958], [-250, 8, 958], 19.2, 6.0],
	["chase", [-464, 0.9, -409], [-464, 0.9, -409], [-480, 1, -425], [-480, 1, -425], 18.8, 8.0],
	["side", [-464, 1.1, -409], [-464, 1.1, -409], [-480, 1, -425], [-480, 1, -425], 18.8, 6.0],
	["blast", [-400, 1.1, -346], [-400, 1.1, -346], [-420, 1, -366], [-420, 1, -366], 18.6, 3.2],
	["gun", [-400, 1.1, -346], [-400, 1.1, -346], [-420, 1, -366], [-420, 1, -366], 18.6, 4.0],
	["cops", [-400, 1.1, -346], [-400, 1.1, -346], [-420, 1, -366], [-420, 1, -366], 18.6, 3.0],
	["fight", [-400, 1.1, -346], [-400, 1.1, -346], [-420, 1, -366], [-420, 1, -366], 18.6, 3.5],
	["ram", [-400, 1.1, -346], [-400, 1.1, -346], [-420, 1, -366], [-420, 1, -366], 18.6, 4.5],
]
const OPENING_BROOKSWOOD := [
	["road", [-50, 15, 30], [-50, 8, 0], [-52, 3, -170], [-52, 3, -170], 7.8, 7.0],
	["plaza", [-58, 1.5, -112], [-68, 1.5, -96], [-131, 4, -80], [-131, 4, -76], 7.8, 7.0],
	["village", [-34, 1.3, -120], [-24, 1.7, -102], [15, 4, -65], [16, 4, -60], 8.2, 7.0],
]
const Driver := preload("res://scripts/driver.gd")
var main: Node
var todo: Array = []
var cam: Camera3D
var frames := 0
var wait := 0.0

func _ready() -> void:
	var args := OS.get_cmdline_user_args(); var i := args.find("--only")
	var only: PackedStringArray = args[i + 1].split(",") if i >= 0 and i + 1 < args.size() else PackedStringArray()
	if "--opening" in args: todo = (OPENING_BROOKSWOOD if "brookswood" in args else OPENING).filter(func(s: Array) -> bool: return only.is_empty() or s[0] in only)
	else: for s in (BROOKSWOOD if "brookswood" in args else SPOTS):
		if only.is_empty() or s[0] in only: todo.append(s)
	cam = Camera3D.new(); cam.fov = 62.0; cam.far = 4000.0; add_child(cam)
	if "--opening" in args: AudioServer.set_bus_mute(AudioServer.get_bus_index("Music"), true)  # the film brings its own song

## A shopfront to stand in front of: the first awning's wall within reach of Robson, seen from 7 m out and to one side.
func _front() -> Array:
	var best := []; var bd := INF; var c := Vector2(-200, 100)
	for mi in main.city.get_children():
		if not mi is MultiMeshInstance3D or not mi.multimesh.use_colors: continue
		for k in mi.multimesh.instance_count:
			var xf: Transform3D = mi.multimesh.get_instance_transform(k); var p := Vector2(xf.origin.x, xf.origin.z)
			if p.distance_to(c) > 300.0: continue
			var d := p.distance_to(c); var o := Vector2(xf.basis.z.x, xf.basis.z.z).normalized()
			if d < bd and not main.city.blocked(p + o * 9.0): bd = d; best = [p, o]
	if best.is_empty(): return [Vector3(0, 2, 0), Vector3(10, 2, 0)]
	var q: Vector2 = best[0]; var o2: Vector2 = best[1]; var eye := q + o2 * 7.0 + o2.orthogonal() * 5.0
	return [Vector3(eye.x, 1.7, eye.y), Vector3(q.x, 2.4, q.y)]

## `--postcard <spot>`: that view held still for 16 s with a getaway car and two cruisers going through it, for --write-movie.
var chase := []
func _postcard(dt: float) -> void:
	if chase.is_empty():
		var road := Curve2D.new(); for q in [[-70, 1126], [-17, 1092], [21, 1083], [79, 1085], [136, 1109], [223, 1115], [264, 1097], [278, 1040]]: road.add_point(Vector2(q[0], q[1]))
		var A: Node3D = main.action; var o := Vector2(-70, 1126)
		print("MARK postcard ", Engine.get_process_frames()); chase = [road, -4.0, A.add_car(o, Vector2.RIGHT, "golf")]
		for k in 2: chase.append(A._cruiser(o))
	chase[1] += dt; var d: float = chase[1] * 26.0; var on := int((chase[1] + 4.0) * 6.0) % 2 == 0
	for k in 3:
		var car = chase[2 + k]; var n: Node3D = car if k == 0 else car.node; var at: float = clampf(d - [0.0, 17.0, 31.0][k], 0.0, chase[0].get_baked_length() - 0.1)
		var p: Vector2 = chase[0].sample_baked(at, true); var f: Vector2 = (chase[0].sample_baked(at + 2.0, true) - p)
		n.global_position = Vector3(p.x, 0, p.y); if f.length() > 0.5: n.rotation.y = lerp_angle(n.rotation.y, atan2(-f.x, -f.y), minf(1.0, dt * 8.0))
		if k > 0:
			car.red.light_energy = 6.0 if on == (k == 1) else 0.0; car.blue.light_energy = 6.0 if on != (k == 1) else 0.0
			car.red_m.emission_energy_multiplier = 6.0 if on == (k == 1) else 0.2; car.blue_m.emission_energy_multiplier = 6.0 if on != (k == 1) else 0.2
	if chase[1] > 13.0: print("POSTCARD done"); get_tree().quit(0)

## The opening's "chase" and "side": Joshua's Golf down West Georgia with two cruisers on him and the camera on the car.
var run := []
func _chase(kind: String, t: float) -> void:
	var a := Vector2(-470.7, -415.0); var dir := (Vector2(-108.0, -58.4) - a).normalized(); var side := dir.orthogonal(); var A: Node3D = main.action
	if t == 0.0 or run.is_empty():
		for n in run:
			A.cars.erase(n.node); n.node.queue_free()
		var g: Node3D = A.add_car(a, dir, "golf"); g.set_meta("keep", true); Driver.sit(g, Driver.figure(main.player.model), A)
		run = [{"node": g}, A._cruiser(a), A._cruiser(a)]; main.player.visible = false; main.player.process_mode = Node.PROCESS_MODE_DISABLED
	var at := func(gap: float, lane: float, sway: float, lag: float) -> Array:   # where on the road, and which way it's pointing
		var u := t - lag; return [a + dir * (22.0 * t + 24.0 - gap) + side * (lane + sway * sin(u * 1.3)), dir * 22.0 + side * (sway * 1.3 * cos(u * 1.3)), -sway * 1.69 * sin(u * 1.3)]
	var spots := [at.call(0.0, 0.0, 2.2, 0.0), at.call(lerpf(13.0, 7.5, minf(1.0, t / 5.0)), 0.4, 1.9, 0.5), at.call(17.0 - 3.0 * sin(t * 0.5), -2.6, 1.0, 0.8)]
	for i in 3:
		var n: Node3D = run[i].node; var p: Vector2 = spots[i][0]; var d: Vector2 = spots[i][1]
		n.global_position = Vector3(p.x, 0, p.y); n.rotation = Vector3(0, atan2(-d.x, -d.y), 0); (n.get_child(0) as Node3D).rotation.z = spots[i][2] * 0.012   # it leans out of the turn
		if i > 0:
			var on := (int(t * 7.0) + i) % 2 == 0; var c: Dictionary = run[i]
			c.red.light_energy = 6.0 if on else 0.0; c.blue.light_energy = 0.0 if on else 6.0; c.red_m.emission_energy_multiplier = 7.0 if on else 0.2; c.blue_m.emission_energy_multiplier = 0.2 if on else 7.0
	var g2: Vector2 = spots[0][0]; main.player.global_position = Vector3(g2.x, 0.2, g2.y); main.city.near(g2)
	var shake := Vector3(sin(t * 31.0), sin(t * 37.0 + 1.0), 0) * 0.012; var eye: Vector2; var to: Vector2; var h := 0.75
	if kind == "chase": eye = g2 + dir * lerpf(7.5, 5.6, t / 8.0) + side * lerpf(2.6, -1.6, t / 8.0); to = g2 - dir * 3.0
	else: eye = g2 + side * 5.4 + dir * lerpf(2.5, -5.0, t / 6.0); to = g2 - dir * 2.5; h = 1.05
	cam.fov = 48.0; cam.look_at_from_position(Vector3(eye.x, h, eye.y) + shake, Vector3(to.x, 0.95, to.y) + shake * 0.5)
	for n: Node3D in A.cars + A.traffic.cars.map(func(c: Dictionary) -> Node3D: return c.node) + A.peds.map(func(w: Dictionary) -> Node3D: return w.node):   # the lane is clear before the lens gets there
		if not is_instance_valid(n) or n == run[0].node: continue
		var off := Vector2(n.global_position.x, n.global_position.z) - g2
		if absf(off.dot(side)) < 7.5 and off.dot(dir) > -34.0 and off.dot(dir) < 26.0: n.visible = false

## The violent ones, on the same stretch of West Georgia: a car goes up behind Joshua, he shoots it out with two officers
## (from his side, then from theirs), drops one of Pierce's men, and drives through a roadblock.
func _act(kind: String, t: float) -> void:
	var dir := (Vector2(-108.0, -58.4) - Vector2(-470.7, -415.0)).normalized(); var side := dir.orthogonal(); var c := Vector2(-470.7, -415.0) + dir * 95.0
	var A: Node3D = main.action; var h: CharacterBody3D = main.player; var face := func(d: Vector2) -> float: return atan2(-d.x, -d.y)
	var start := t == 0.0
	if start:
		for n in run:
			for o: Dictionary in [n, n.get("crew", {})]:
				A.peds.erase(o); A.cops.erase(o)
				if o.has("node") and is_instance_valid(o.node): A.cars.erase(o.node); o.node.queue_free()
		run = []; h.visible = true; h.process_mode = Node.PROCESS_MODE_INHERIT; h.global_position = Vector3(c.x, 0.1, c.y); h.velocity = Vector3.ZERO; main.city.near(c)
		A.auto.erase("shoot"); A.auto.erase("aim"); Input.action_release("forward"); Engine.time_scale = 1.0
		if cam.get_child_count() == 0:
			var fill := OmniLight3D.new(); fill.light_color = Color("#ffe2c4"); fill.light_energy = 1.1; fill.omni_range = 7.0; fill.shadow_enabled = false; fill.position = Vector3(-0.8, 0.6, 0); cam.add_child(fill)
		for n: Node3D in A.cars + A.traffic.cars.map(func(v: Dictionary) -> Node3D: return v.node) + A.peds.map(func(w: Dictionary) -> Node3D: return w.node):
			if is_instance_valid(n) and Vector2(n.global_position.x, n.global_position.z).distance_to(c) < 45.0: n.visible = false; n.global_position.y = -30.0
	main.health = 100.0; A.cop_t = 99.0; A.block_t = 99.0
	var at := Vector2(h.global_position.x, h.global_position.z); var eye := at; var to := at; var up := 1.3; var look := 1.2; cam.fov = 50.0
	match kind:
		"blast":   # he walks at us and doesn't look back
			if start:
				h.yaw = face.call(dir)
				for v in [[-9.5, -2.6, "taxi"], [-15.0, 2.8, "sedan"], [-24.0, -2.2, "van"]]:
					var n: Node3D = A.add_car(c + dir * v[0] + side * v[1], dir, v[2], 0.0); n.set_meta("keep", true); run.append({"node": n})
			Input.action_press("forward"); h.yaw = face.call(dir)
			for i in 3: if t > [0.5, 1.0, 1.7][i] and not A.D.wrecked(run[i].node): A.D.explode(run[i].node)
			eye = at + dir * 3.4 + side * 0.7; to = at - dir * 2.0; up = 1.05; look = 1.35
		"gun", "cops":
			if start:
				h.yaw = face.call(-dir); A.wanted = 3; A.weapon = "rifle"; A.owned["rifle"] = 90; A.ammo = 30
				for i in 2:
					var p := c - dir * (13.0 + i) + side * (3.4 if i == 0 else -3.0); var v: Dictionary = A._cruiser(p); v.node.rotation.y = face.call(side * (1.0 if i == 0 else -1.0) + dir * 0.4)
					var o: Dictionary = A.add_ped(p + dir * 1.9 + side * (1.2 if i == 0 else -1.2), "cop"); o["props"] = []; A.folk._uniform(o); o["cruiser"] = v; o["grab"] = 0.0; o["gun_t"] = 0.2 + i * 0.25
					v["officer"] = o; v["crew"] = o; A.cops.append(v); run.append(v)
			A.wanted = 3; A.wanted_t = 9.0; A.weapon = "rifle"; A.ammo = 30; h.demo_aim = true
			var lamp := 6.0 if kind == "gun" else 1.5
			for i in 2:
				var on := (int(t * 7.0) + i) % 2 == 0; var v: Dictionary = run[i]
				v.red.light_energy = lamp if on else 0.0; v.blue.light_energy = 0.0 if on else lamp; v.red_m.emission_energy_multiplier = 7.0 if on else 0.2; v.blue_m.emission_energy_multiplier = 0.2 if on else 7.0
			var k := 0 if t < 2.2 else 1; var o: Dictionary = run[k].crew; var hit: bool = t > (1.3 if k == 0 else 3.0) and kind == "gun"
			var q: Vector3 = o.node.global_position if is_instance_valid(o.node) else run[k].node.global_position
			A.auto["aim"] = q + Vector3(0, 1.1, 0) + (Vector3.ZERO if hit else Vector3(side.x, 0, side.y) * (1.3 + sin(t * 23.0) * 0.5)); A.auto["shoot"] = t > 0.25; h.yaw = face.call(Vector2(q.x, q.z) - at)
			if kind == "gun": eye = at + dir * 2.3 + side * 1.3; to = at - dir * 9.0 + side * 0.2; up = 1.6; look = 1.1
			else: eye = c - dir * 12.6 + side * 6.0; to = at + side * 1.6; up = 1.65; look = 1.25; cam.fov = 38.0   # over the near officer's shoulder
		"fight":
			if start:
				A.wanted = 0; h.demo_aim = false; h.yaw = face.call(-dir); var o: Dictionary = A.add_ped(c - dir * 1.2, "", 2); o["hp"] = 60.0; o.dir = dir; o.node.rotation.y = atan2(dir.x, dir.y); run.append(o)
				for b in o.node.find_children("*", "MeshInstance3D", true, false): if b.mesh is BoxMesh: b.visible = false   # nobody boxes holding a tote
			var o: Dictionary = run[0]
			if not o.dead and not o.has("out_t"): o["stun"] = 0.5; o.speed = 0.0
			if t > 0.35 + 0.62 * float(cam.get_meta("blows", 0) if not start else 0) and int(cam.get_meta("blows", 0) if not start else 0) < 3: A.fists.swing(); cam.set_meta("blows", int(cam.get_meta("blows", 0) if not start else 0) + 1)
			eye = c + dir * (1.7 - t * 0.12) + side * 1.0; to = c - dir * 1.4; up = 1.6; look = 1.2
		"ram":
			var block := c + dir * 12.0
			if start:
				var g: Node3D = A.add_car(c - dir * 34.0, dir, "golf", 0.0); g.set_meta("keep", true); Driver.sit(g, Driver.figure(h.model), A); run = [{"node": g}, A._cruiser(block + side * 2.5), A._cruiser(block - side * 2.5)]
				run[1].node.rotation.y = face.call(side - dir * 0.25); run[2].node.rotation.y = face.call(-side - dir * 0.25); h.visible = false; h.process_mode = Node.PROCESS_MODE_DISABLED
			var x := -34.0 + 25.0 * t; var p := c + dir * x; var g: Node3D = run[0].node; g.global_position = Vector3(p.x, 0, p.y); g.rotation.y = face.call(dir) + (sin((x - 9.0) * 0.12) * 0.12 if x > 9.0 else 0.0); h.global_position = Vector3(p.x, 0.2, p.y)
			for i in [1, 2]:
				var on := (int(t * 7.0) + int(i)) % 2 == 0; var v: Dictionary = run[i]
				v.red.light_energy = 6.0 if on else 0.0; v.blue.light_energy = 0.0 if on else 6.0; v.red_m.emission_energy_multiplier = 7.0 if on else 0.2; v.blue_m.emission_energy_multiplier = 0.2 if on else 7.0
				if x > 9.0 and not v.has("hit"):
					v["hit"] = true; var s := 1.0 if i == 1 else -1.0
					A.D.launch(v.node, dir * 13.0 + side * s * 6.0, -2.4 * s, 4.0 + 1.5 * int(i)); A.D.crunch(Vector3(block.x, 0.8, block.y) + Vector3(side.x, 0, side.y) * s, 24.0)
			eye = block + dir * 13.0 + side * 5.2; to = p if x > -8.0 else c - dir * 8.0; up = 0.7; look = 1.0; cam.fov = 46.0
	var shake: Vector3 = Vector3(sin(t * 31.0), sin(t * 37.0 + 1.0), 0) * (0.012 + float(h.shake) * 0.05)
	cam.look_at_from_position(Vector3(eye.x, up, eye.y) + shake, Vector3(to.x, look, to.y) + shake * 0.5)

var moved := 0.0
func _v(a: Array) -> Vector3: return Vector3(a[0], a[1], a[2])

func _process(_dt: float) -> void:
	if main == null or main.city == null or main.state == "boot": return
	if main.state != "play":
		main.new_game(); main.ui.clear(); main.state = "play"; main._freeze(false); main.ui.visible = false
		if main.touch: main.touch.visible = false
		return
	if todo.is_empty(): print("STREETS done"); get_tree().quit(0); set_process(false); return
	var s: Array = todo[0]; frames += 1
	if frames == 1:
		wait = 6.0
		var a := Vector3.ZERO; var b := Vector3.ZERO
		if s[1].is_empty(): var f := _front(); a = f[0]; b = f[1]
		elif s.size() > 4: a = _v(s[1]); b = _v(s[3])
		else: a = Vector3(s[1][0], s[1][1], s[1][2]); b = Vector3(s[2][0], s[2][1], s[2][2])
		cam.look_at_from_position(a, b); cam.current = true
		var back := (a - b); back.y = 0.0
		var at: Vector2 = main.city.open_spot(Vector2(a.x, a.z) + Vector2(back.x, back.z).normalized() * 12.0)
		main.player.global_position = Vector3(at.x, 0.2, at.y); main.player.velocity = Vector3.ZERO  # behind the camera, so the street fills with people and cars
		var hour: float = s[5] if s.size() > 4 else s[3]; main.clock = hour; main._daylight(hour); main.city.near(Vector2(a.x, a.z))
	cam.current = true
	wait -= _dt
	if frames < 24 or wait > 0.0: return
	if "--postcard" in OS.get_cmdline_user_args(): _postcard(_dt); return  # chunks stream in, shadows and the sky's probe settle, people and cars turn up
	if s.size() > 4:
		main.shops.visible = false  # the rings on the ground are for playing
		if moved == 0.0: print("MARK shot_%s %d" % [s[0], Engine.get_process_frames()])
		if s[0] in ["chase", "side", "blast", "gun", "cops", "fight", "ram"]:
			if s[0] in ["chase", "side"]: _chase(s[0], moved)
			else: _act(s[0], moved)
			moved += _dt
			if moved >= s[6]: moved = 0.0; frames = 0; todo.pop_front()
			return
		for n: Node3D in main.action.cars + main.action.traffic.cars.map(func(c: Dictionary) -> Node3D: return c.node) + main.action.peds.map(func(w: Dictionary) -> Node3D: return w.node):
			if is_instance_valid(n) and n.global_position.distance_to(cam.global_position) < 6.0: n.visible = false  # nothing parked on the lens
		moved += _dt; var k: float = moved / s[6]
		cam.look_at_from_position(_v(s[1]).lerp(_v(s[2]), k), _v(s[3]).lerp(_v(s[4]), k))
		if k >= 1.0: moved = 0.0; frames = 0; todo.pop_front()
		return
	get_viewport().get_texture().get_image().save_png(main.qa + "_%s.png" % s[0])
	print("STREETS %s draws %d tris %d vram %.1f MB buffers %.1f MB" % [s[0], Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0, Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED) / 1048576.0])
	todo.pop_front(); frames = 0
