extends Node3D
## A real house you can walk round, built from your own Homeqi plan by tools/house.mjs. The plan, where it stands and
## the model are private: they live in the save folder (user://house), never in the repo or an export, and a scripted
## run (tests, public films) leaves the house out unless it asks with --house.
const DIR := "user://house/"
const BIG := 1.2    # game rooms are built bigger than life, so a person and a camera fit in them
const FT := 0.3048 * BIG
const TALK := 1.8   # metres
const LINES := {
	"Dad": ["You eat? There's nothing to eat.", "Three garage doors today. One of them was even the right house.", "Shut the door. You're heating all of Langley."],
	"Sarah": ["Did you just walk in here with your shoes on?", "If you're going out, get milk. Real milk, not the oat thing.", "You look different. Did you get a better model?"],
	"Ben": ["Foosball. Loser sleeps in the truck.", "The truck has a canopy. That's a condo, in this market.", "It's electric. I plugged it into your fan."],
	"Joshua": ["Don't touch my guitar.", "I'm busy. I'm building a game about us."],
}
## Where each of them stands and the filmed walk (--housetour) come with the plan: "spots" and "tour" in house.json, in
## plan feet and floor. A name in the tour means stop there and talk to them.
var main: Node
var d := {}
var T := Transform3D()     # plan feet -> the world
var folk := []             # {name, key, node, solid, tag, i}
var inside := false
var said := 0
var _arm := 0.0
var _fov := 0.0
var _cap: CapsuleShape3D
var door_open := false
var opened := 0
var _hinge: Node3D
var _leaf: Node3D
var _knock := 0.0
var _mapped := false
var _shut: CollisionShape3D
var _door_at := Vector3.ZERO   # the middle of the doorway, in the world

## The front door, hung in the doorway the plan came with: entry is [x, z, out_x, out_z] in plan feet.
func _hang_door(body: StaticBody3D) -> void:
	var out := Vector3(d.entry[2], 0, d.entry[3]); var right := Vector3(out.z, 0, -out.x); var mid := Vector3(d.entry[0], 0, d.entry[1])
	_door_at = T * mid
	_hinge = Node3D.new(); add_child(_hinge); _hinge.transform = T * Transform3D(Basis(Vector3.UP, atan2(out.x, out.z)), mid - right * 1.5)
	_leaf = Node3D.new(); _hinge.add_child(_leaf)
	for part: Array in [[Vector3(3.0, 6.6, 0.16), Vector3(1.5, 3.35, 0), Color("#5a2f27")], [Vector3(0.2, 0.2, 0.45), Vector3(2.7, 3.1, 0), Color("#c9a24a")]]:
		var m := StandardMaterial3D.new(); m.albedo_color = part[2]; var bx := BoxMesh.new(); bx.size = part[0]; bx.material = m
		var mi := MeshInstance3D.new(); mi.mesh = bx; mi.position = part[1]; _leaf.add_child(mi)
	_shut = CollisionShape3D.new(); var sh := BoxShape3D.new(); sh.size = Vector3(3.0, 6.6, 0.3) * FT; _shut.shape = sh
	_shut.position = T * (mid + Vector3(0, 3.35, 0)); _shut.rotation.y = deg_to_rad(float(d.turn)) + atan2(out.x, out.z); body.add_child(_shut)

## Close enough to the shut door, from either side, to open it.
func at_door() -> bool:
	if _hinge == null or door_open or main.player == null: return false
	var v: Vector3 = main.player.global_position - _door_at
	return absf(v.y) < 1.5 and Vector2(v.x, v.z).length() < 1.8

func _swing(open: bool) -> void:
	door_open = open; _shut.set_deferred("disabled", open)
	create_tween().tween_property(_leaf, "rotation:y", 1.9 if open else 0.0, 0.5).set_trans(Tween.TRANS_SINE)
var _lamps: Array[OmniLight3D] = []
var _i := 0; var _wait := -1.0; var _stall := 0.0; var _was := Vector3.ZERO; var _up := false; var _went_in := false; var _bad := 0

static func data() -> Dictionary:
	var a := OS.get_cmdline_user_args()
	if ("--qa" in a and not "--house" in a) or not FileAccess.file_exists(DIR + "house.json"): return {}
	var j = JSON.parse_string(FileAccess.get_file_as_string(DIR + "house.json"))
	return j if j is Dictionary else {}

func build(city: Node) -> void:
	var mid := Vector3.ZERO; var n := 0.0
	for r: Array in d.rooms: mid += Vector3(r[2] + r[4] / 2.0, 0, r[3] + r[5] / 2.0) * r[4] * r[5]; n += r[4] * r[5]
	mid /= n   # grow round the middle of the house, so it stays on its own lot
	T = Transform3D(Basis(Vector3.UP, deg_to_rad(float(d.turn))) * Basis.from_scale(Vector3.ONE * 0.3048), Vector3(float(d.at[0]), 0.04, float(d.at[1]))) * Transform3D(Basis.from_scale(Vector3.ONE * BIG), mid * (1.0 - BIG))
	var doc := GLTFDocument.new(); var st := GLTFState.new()
	if doc.append_from_file(DIR + "house.glb", st) != OK: push_warning("house: no house.glb"); return
	var sc := doc.generate_scene(st) as Node3D; add_child(sc); sc.transform = T
	var body := StaticBody3D.new(); add_child(body)
	var faces := PackedVector3Array(); var h: Array = d.hard
	for i in range(0, h.size(), 3): faces.append(T * Vector3(h[i], h[i + 1], h[i + 2]))
	for r: Dictionary in d.ramps:  # the stairs are walked as a slope
		var b: Array = r.box; var lo := float(r.y0); var hi := float(r.y1); var way := int(r.r)
		var q: Array = [[b[0], lo, b[3]], [b[2], lo, b[3]], [b[2], hi, b[1]], [b[0], hi, b[1]]] if way == 0 else [[b[0], lo, b[1]], [b[2], lo, b[1]], [b[2], hi, b[3]], [b[0], hi, b[3]]] if way == 2 \
			else [[b[0], lo, b[1]], [b[0], lo, b[3]], [b[2], hi, b[3]], [b[2], hi, b[1]]] if way == 1 else [[b[2], lo, b[1]], [b[2], lo, b[3]], [b[0], hi, b[3]], [b[0], hi, b[1]]]
		for k in [0, 1, 2, 0, 2, 3]: faces.append(T * Vector3(q[k][0], q[k][1], q[k][2]))
	var cs := CollisionShape3D.new(); var mesh := ConcavePolygonShape3D.new(); mesh.set_faces(faces); mesh.backface_collision = true; cs.shape = mesh; body.add_child(cs)
	for b: Array in d.blocks:  # furniture, closed doors, railings
		var one := CollisionShape3D.new(); var bx := BoxShape3D.new(); bx.size = Vector3(b[3] - b[0], b[4] - b[1], b[5] - b[2]) * FT; one.shape = bx
		one.position = T * Vector3((b[0] + b[3]) / 2.0, (b[1] + b[4]) / 2.0, (b[2] + b[5]) / 2.0); one.rotation.y = deg_to_rad(float(d.turn)); body.add_child(one)
	_hang_door(body)
	for l: Array in d.lights:
		var o := OmniLight3D.new(); o.position = T * Vector3(l[0], l[1], l[2]); o.omni_range = float(l[3]) * FT * 1.1; o.light_energy = 0.6; o.light_color = Color("#ffe2b8")
		o.distance_fade_enabled = true; o.distance_fade_begin = 45.0; o.shadow_bias = 0.08; add_child(o); _lamps.append(o)
	for q: Array in d.shell:  # on the map's own look-ups, so traffic and people go round it
		var poly := PackedVector2Array()
		for c in [[q[0], q[1]], [q[2], q[1]], [q[2], q[3]], [q[0], q[3]]]: var w := T * Vector3(c[0], 0, c[1]); poly.append(Vector2(w.x, w.z))
		var box := Rect2(poly[0], Vector2.ZERO); for p in poly: box = box.expand(p)
		for gx in range(floori(box.position.x / city.GRID), floori(box.end.x / city.GRID) + 1):
			for gz in range(floori(box.position.y / city.GRID), floori(box.end.y / city.GRID) + 1):
				var g := Vector2i(gx, gz)
				if not city._blocks.has(g): city._blocks[g] = []
				city._blocks[g].append(poly)

## The whole family, once. _process hides whoever you are playing, so there is never a second one of you.
func _family() -> void:
	var h: Node3D = main.action.hero()
	for who: String in d.get("spots", {}):
		var key := "Brian" if who == "Dad" else who
		var s: Array = d.spots[who]; var n: Node3D = (load(main.HEROES[key].scene) as PackedScene).instantiate(); add_child(n)
		n.global_position = T * Vector3(s[0], s[2] * 9.0, s[1]); n.rotation.y = 0.0; main.action.lamplit(n)
		var f := n.find_children("*", "AnimationPlayer", true, false)
		if f.size():
			var ap: AnimationPlayer = f[0]; main.action._clips(ap)
			if h and h.anim.has_animation("Stand"):
				if not ap.has_animation("Stand"): ap.get_animation_library("").add_animation("Stand", h.anim.get_animation("Stand"))
				ap.play("Stand")
		var body := StaticBody3D.new(); var cs := CollisionShape3D.new(); var cap := CapsuleShape3D.new(); cap.radius = 0.25; cap.height = 1.7
		cs.shape = cap; cs.position.y = 0.85; body.add_child(cs); n.add_child(body); main.player.arm.add_excluded_object(body.get_rid())  # solid to him, not to the camera
		var tag := Label3D.new(); tag.text = who; tag.font = load("res://assets/Seawall.ttf"); tag.font_size = 48; tag.outline_size = 12; tag.pixel_size = 0.0035
		tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED; tag.position.y = 2.05; tag.visibility_range_begin = 4.0; n.add_child(tag)
		var more: Dictionary = main.HEROES[key].anims; var sks := n.find_children("*", "Skeleton3D", true, false)
		if more.get("arms_down", false) and sks: main.player.arm_fix_for(sks[0], more.get("arms_wide", 0.2))
		folk.append({"name": who, "key": key, "node": n, "solid": cs, "tag": tag, "i": 0})

func _nearest() -> Dictionary:
	var me: Vector3 = main.player.global_position
	for f in folk:
		var at: Vector3 = f.node.global_position
		if f.node.visible and absf(at.y - me.y) < 1.2 and Vector2(at.x - me.x, at.z - me.z).length() < TALK: return f
	return {}

## Who E would talk to, "" for nobody.
func near() -> String:
	return "" if main.player == null else str(_nearest().get("name", ""))

func talk() -> bool:
	if at_door(): _swing(true); opened += 1; return true
	var f := _nearest()
	if f.is_empty(): return false
	var me: Vector3 = main.player.global_position - f.node.global_position; f.node.rotation.y = atan2(me.x, me.z)
	var lines: Array = LINES[f.name]; main.action._say(String(f.name).to_upper(), lines[f.i % lines.size()]); f.i += 1; said += 1; main.mark("house_talk")
	return true

func _in_room(p: Vector3) -> bool:
	if p.y > 18.0 or p.y < -2.0: return false
	for r: Array in d.rooms: if p.x > r[2] and p.x < r[2] + r[4] and p.z > r[3] and p.z < r[3] + r[5]: return true
	return false

func _process(dt: float) -> void:
	if main.state != "play" or main.player == null or main.action == null or d.is_empty(): return
	if folk.is_empty(): _family()
	var on: bool = main.action.car == null and _in_room(T.affine_inverse() * main.player.global_position)
	if on != inside:  # indoors the camera comes in close and he turns sideways enough for a hallway
		inside = on
		if _cap == null:
			for c in main.player.get_children(): if c is CollisionShape3D: _cap = c.shape
		var p: CharacterBody3D = main.player
		if not on and p.gun: p.gun.visible = true
		if on: _arm = p.arm_len; _fov = p.base_fov; p.arm_len = 2.4; p.base_fov = _fov + 12.0; p.arm.shape.radius = 0.12; p.pitch = -0.27; _cap.radius = 0.25
		else: p.arm_len = _arm; p.base_fov = _fov; p.arm.shape.radius = 0.25; _cap.radius = 0.35
	if on and main.player.gun: main.player.gun.visible = false   # nobody carries a pistol round their own kitchen
	var me: Vector3 = main.player.global_position
	if door_open and me.distance_to(_door_at) > 3.0: _swing(false)  # it swings shut behind you
	for o in _lamps: o.shadow_enabled = on and absf(o.global_position.y - me.y - 1.5) < 1.8 and o.global_position.distance_to(me) < 7.0   # shadows from the lamps near you only
	if on: for r in main._rain_fx: r.visible = false
	var cam := get_viewport().get_camera_3d()
	for f in folk:  # a name over whoever you're not already talking to, and never one filling the lens
		f.node.visible = f.key != main.who; f.solid.disabled = not f.node.visible
		var far: float = f.node.global_position.distance_to(me)
		f.tag.visible = on and far > TALK and far < 6.0 and cam != null and cam.global_position.distance_to(f.tag.global_position) > 3.0
	if "--housetour" in OS.get_cmdline_user_args(): _tour(dt)

## Walks the tour with the same input a player uses, so a wall or a chair in the way shows up as a failure.
func _tour(dt: float) -> void:
	var p: CharacterBody3D = main.player
	if _i == 0 and _wait == -1.0:
		main.action.end_mission(); main.action.dismiss()
		var door := Vector3(d.entry[0], 0, d.entry[1])
		p.global_position = T * (door + Vector3(d.entry[2], 0, d.entry[3]) * 27.0) + Vector3(0, 0.2, 0); p.reset_physics_interpolation()
		var to: Vector3 = T * door - p.global_position; p.yaw = atan2(-to.x, -to.z); p.pitch = 0.0; p.arm_len = 6.0; _wait = 4.0
	if _wait > 0.0: _wait -= dt; Input.action_release("forward"); return
	if _i >= d.tour.size():
		if not _mapped:  # the film ends on the map, so you can see where home is
			_mapped = true; main.open_map(); get_tree().create_timer(3.5).timeout.connect(main.close_map); return
		for c in [[_went_in, "walked in the front door"], [opened >= 2, "opened the door going in and coming out (%d)" % opened], [said >= 3, "talked to the family (%d)" % said], [_up, "went upstairs"], [not inside, "walked back out"], [_bad == 0, "no walls or furniture in the way (%d snags)" % _bad]]:
			print("PASS " if c[0] else "FAIL ", c[1]); _bad += 0 if c[0] else 1
		print("QA ", "FAILED" if _bad else "ALL PASS"); get_tree().quit(1 if _bad else 0); set_process(false); return
	var step = d.tour[_i]
	if step is String and step == "look":   # turn round on the lawn and take the house in
		var back: Vector3 = T * Vector3(d.entry[0], 0, d.entry[1]) - p.global_position
		Input.action_release("forward"); p.arm_len = 7.0; p.yaw = lerp_angle(p.yaw, atan2(-back.x, -back.z), minf(1.0, 2.5 * dt)); p.pitch = lerpf(p.pitch, 0.02, minf(1.0, 2.0 * dt))
		_stall += dt
		if _stall > 5.0: _stall = 0.0; _i += 1
		return
	if step is String:
		for f in folk:
			if f.name == step: var look: Vector3 = f.node.global_position - p.global_position; p.yaw = lerp_angle(p.yaw, atan2(-look.x, -look.z), minf(1.0, 6.0 * dt)); p.model.rotation.y = p.yaw + PI + p.turn
		_stall += dt; Input.action_release("forward")
		if _stall > 1.0 and _stall - dt <= 1.0: main.action.use()
		if _stall > 5.0: _stall = 0.0; _i += 1
		return
	if at_door():  # stand at it a moment, so the film shows it shut, then open it
		_knock += dt; Input.action_release("forward")
		if _knock > 1.2: _knock = 0.0; main.action.use()
		return
	var goal: Vector3 = T * Vector3(step[0], 0, step[1]); var v := goal - p.global_position; v.y = 0.0
	_went_in = _went_in or inside; _up = _up or (inside and p.global_position.y > 2.3)
	if v.length() < 0.3: _i += 1; _stall = 0.0; return
	var want := atan2(-v.x, -v.z); p.yaw = lerp_angle(p.yaw, want, minf(1.0, 5.0 * dt)); p.pitch = lerpf(p.pitch, -0.27 if inside else -0.2, minf(1.0, 2.0 * dt))
	if absf(angle_difference(p.yaw, want)) < 0.35: Input.action_press("forward", 0.5)
	else: Input.action_release("forward")
	_stall += dt
	if _stall > 0.5 and _stall - dt <= 0.5: _was = p.global_position
	if _stall > 3.0:
		if p.global_position.distance_to(_was) < 0.3:
			var at: Vector3 = T.affine_inverse() * p.global_position
			print("SNAG step %d at plan (%.1f, %.1f, h %.1f) heading (%s)" % [_i, at.x, at.z, at.y, step]); _bad += 1
			p.global_position = goal + Vector3(0, float(step[2]) * 9.0 * FT + 0.1, 0); p.reset_physics_interpolation()
		_stall = 0.0
