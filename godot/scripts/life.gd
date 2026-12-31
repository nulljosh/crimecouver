extends Node3D
## The city notices. Three things that run without you:
## - Witnesses: a crime nobody sees costs nothing. If a cruiser sees it, the stars land at once. Otherwise somebody
##   nearby gets their phone out and calls it in: CALL seconds later the stars land, unless you get to them first (run
##   into them, point a gun at them up close, or worse).
## - Street scenes: every two to four minutes something happens near you (SCENES). None of it needs you.
## - The feed: people post about what you did. New posts slide in on a desktop; the pause screen lists the last few.
## action.gd calls seen(), scare() and tick(); anything may call post(). Filmed and scripted mission runs stage no
## scenes by themselves (the demo bot can't plan for them); `_qa_life` stages each one.

const CALL := 6.0
const SCENES := ["fender", "pullover", "snatch", "bikelane", "busker"]
const Player := preload("res://scripts/player.gd")

var main: Node
var action: Node3D
var city: Node
var calling := {}          # the 911 call going on: {p, node, level, left, tag}
var feed: Array = []       # newest first: [handle, text]
var scene := {}            # the street scene going on: {kind, at, t, cast, lines, i, line_t, cop, bag, props}
var next_in := 100.0
var staged := 0
var _said := {}            # template key -> how many times used, so lines take turns

# --- witnesses ----------------------------------------------------------------------------

## Something happened at `at` that's worth `level` stars. Who saw it?
func seen(level: int, at: Vector3, reach := 40.0) -> void:
	level = mini(level, 5)
	if level <= action.wanted: return
	for c in action.cops + ([scene.cop] if scene.has("cop") else []):
		var cp: Vector3 = c.node.global_position
		if cp.distance_to(at) < 55.0 and action.sees(cp, at): _land(level); return
	if not calling.is_empty(): calling.level = maxi(calling.level, level); return
	var best = null; var bd := reach
	for p in action.peds:
		if p.dead or not p.role in ["", "scene"] or p.get("out_t", 0.0) > 0.0 or p.get("stun", 0.0) > 0.0: continue  # (the officer has a radio: `cop` above)
		var d: float = p.node.global_position.distance_to(at)
		if d < bd and action.sees(p.node.global_position, at): bd = d; best = p
	if best != null: _dial(best, level)

func _land(level: int) -> void:
	_hang_up()
	if level > action.wanted: action.crime(level - action.wanted)

func _dial(p: Dictionary, level: int) -> void:
	var n: Node3D = p.node
	p.speed = 0.0; p.react_t = CALL + 1.0; p.calling = true
	action.phone_out(n, true)
	_clip(p, "Idle")
	calling = {"p": p, "node": n, "level": level, "left": CALL}
	main.mark("call911")   # no words on screen: the phone at their ear says it

func _hang_up() -> void:
	if calling.is_empty(): return
	var p: Dictionary = calling.p; calling.p.calling = false
	if is_instance_valid(calling.node) and not p.dead: p.react_t = 0.01  # _walk puts the phone away and sends them on
	calling = {}

func _call_tick(dt: float) -> void:
	if calling.is_empty(): return
	var p: Dictionary = calling.p
	if p.dead: _hang_up(); return
	var there: bool = is_instance_valid(calling.node) and not calling.node.is_queued_for_deletion()
	if there:
		var h: CharacterBody3D = action.hero(); var to: Vector3 = calling.node.global_position - h.global_position; to.y = 0.0
		calling.node.rotation.y = atan2(-to.x, -to.z)  # keeping an eye on you
		var gun: bool = action.car == null and h.aiming and to.length() < 12.0 and Vector2(-sin(h.yaw), -cos(h.yaw)).dot(Vector2(to.x, to.z).normalized()) > 0.94
		if p.get("bump_t", 0.0) > 0.0 or gun:
			_hang_up(); run_from(p, h.global_position); main.ui.say("They dropped the phone"); return
	calling.left -= dt
	if calling.left <= 0.0: _land(calling.level); post("stars")

## Legs it, away from `from`.
func run_from(p: Dictionary, from: Vector3) -> void:
	var d: Vector3 = p.node.global_position - from; d.y = 0.0
	p.dir = Vector2(d.x, d.z).normalized() if d.length() > 0.01 else p.dir
	p.speed = 4.5; p.react_t = 6.0; p.bump_t = 0.0
	action.phone_out(p.node, false); _clip(p, "Run_02")

# --- street scenes --------------------------------------------------------------------------

## Gunfire or worse nearby: whoever's in the scene drops the act and reacts like everyone else.
func scare(at: Vector3, radius: float) -> void:
	if not scene.is_empty() and scene.at.distance_to(Vector2(at.x, at.z)) < radius: _wrap()

func _quiet() -> bool:
	if action.wanted > 0 or not calling.is_empty() or action.dying or main.demo: return false
	if main.shops and main.shops.inside != "": return false
	return not action.step().get("type", "") in ["kill", "chase", "foot_chase", "ride", "race", "gull", "stars", "lose_stars"]

## A sidewalk spot in your view if there is one, with room round it: [spot, street direction], or [].
func _spot() -> Array:
	var me: Vector2 = action.here(); var cam := get_viewport().get_camera_3d()
	var pts: Array = city.road_points_near(me, 75.0); pts.shuffle(); var spare := []
	for q: Vector2 in pts:
		if q.distance_to(me) < 26.0: continue
		var s: Vector2 = Player.curb(city, q)
		if s == q or city.blocked(s) or action.in_car(s): continue
		var d: Vector2 = action.street_dir(q)
		if city.blocked(s + d * 3.0) or city.blocked(s - d * 3.0): continue
		var here3 := Vector3(s.x, 1.2, s.y)
		if not action.sees(action.hero().global_position, here3): continue
		if cam == null or cam.is_position_in_frustum(here3): return [s, d, q]
		if spare.is_empty(): spare = [s, d, q]
	return spare

func _extra(at: Vector2, face: Vector2, role := "scene") -> Dictionary:
	var p: Dictionary = action.add_ped(at, role); p.speed = 0.0; _clip(p, "Idle")
	p.node.rotation.y = atan2(face.x - at.x, face.y - at.y); scene.cast.append(p); return p

func stage(kind: String) -> bool:
	_wrap()
	var sp := _spot()
	if sp.is_empty(): return false
	var s: Vector2 = sp[0]; var d: Vector2 = sp[1]; var q: Vector2 = sp[2]
	scene = {"kind": kind, "at": s, "t": 45.0, "cast": [], "lines": [], "i": 0, "line_t": 0.5, "props": []}
	match kind:
		"fender":
			_parked(q + d * 2.4, d); _parked(q - d * 2.4, d)
			_extra(s + d, s - d); _extra(s - d, s + d)
			scene.lines = [[0, "You backed into me!"], [1, "I was parked."], [0, "In the middle of the road?"], [1, "It's Vancouver. That's parking."], [0, "I'm calling ICBC."], [1, "See you in eight months."]]
		"pullover":
			_parked(q + d * 4.0, d)
			var side: Vector2 = d.orthogonal() * 3.2
			if city.blocked(q - d * 4.0 + side): side = -side
			var c: Dictionary = action._cruiser(q - d * 4.0 + side); c.node.rotation.y = atan2(-d.x, -d.y); c.h = c.node.rotation.y
			for a in c.node.find_children("*", "AudioStreamPlayer3D", true, false): (a as AudioStreamPlayer3D).stop()  # lights, no siren
			action.cars.append(c.node); scene.cop = c
			_uniform(_extra(s + d * 1.0, s + d * 2.6, "officer")); _extra(s + d * 2.6, s + d)
			scene.lines = [[0, "Know how fast you were going?"], [1, "Nobody goes fast on this street."], [0, "Forty-one. In a thirty."], [1, "That's downhill!"], [0, "Is that a coffee AND a phone?"], [1, "It's a work call."]]
		"snatch":
			_extra(s, s + d); var t := _extra(s + d * 2.0, s + d * 4.0, "snatcher"); t.dir = d; t.run_t = 0.0
			scene.bag = _box(t.node, Vector3(0.12, 0.26, 0.34), Vector3(0.3, 1.0, 0.0), Color("#a03a2c")); scene.thief = t
			scene.lines = [[0, "HEY! My bag!"], [0, "Somebody stop them!"], [0, "It's got my Compass Card in it!"]]
			main.ui.say("Purse snatcher! Run them down")
		"bikelane":
			_parked(q, d); _extra(s + d * 0.9, s - d * 0.9); _extra(s - d * 0.9, s + d * 0.9); _bike(s - d * 1.7 + (q - s).normalized() * 0.5, d)
			scene.lines = [[1, "You're in the bike lane."], [0, "I'm only here two minutes."], [1, "That's what the last eleven said."], [0, "I pay road tax."], [1, "That's not a thing."], [0, "It should be!"]]
		"busker":
			var b := _extra(s, q); scene.t = 90.0
			_box(b.node, Vector3(0.34, 0.42, 0.1), Vector3(0.05, 1.05, 0.2), Color("#b9772f")); _box(b.node, Vector3(0.5, 0.05, 0.05), Vector3(0.42, 1.2, 0.2), Color("#4a2c14"))
			for k in 3: _extra(s + (q - s).normalized() * 2.2 + d * (k - 1) * 1.2, s)
			if ResourceLoader.exists("res://assets/audio/radio_07.ogg"):
				var a := AudioStreamPlayer3D.new(); a.stream = load("res://assets/audio/radio_07.ogg"); a.bus = "SFX"; a.unit_size = 5.0; a.max_distance = 60.0; b.node.add_child(a); a.play(randf() * 20.0)
			scene.lines = [[0, "This one's about my landlord."], [1, "Play Nickelback!"], [0, "No."], [2, "I only have a card."], [0, "I take tap."], [3, "Is this the whole band?"], [0, "The drummer moved to Calgary."]]
	staged += 1; main.mark("scene_" + kind); return true

func _parked(q: Vector2, d: Vector2) -> void:
	var c: Node3D = action.add_car(q, d); action.paint(c, Color(action.traffic.PAINT[randi() % action.traffic.PAINT.size()]))

## The scene's over: the cast go back to being walkers, the cars stay parked and the cruiser drives off with the next cull.
func _wrap() -> void:
	if scene.is_empty(): return
	var old := scene; scene = {}
	for x in old.props: if is_instance_valid(x): x.queue_free()
	for p in old.cast:
		if p.dead or not is_instance_valid(p.node): continue
		p.role = ""
		if p.get("calling", false): continue  # on the phone about you: they finish that first
		p.react_t = 0.01  # _walk sends them on their way
		for a in p.node.find_children("*", "AudioStreamPlayer3D", true, false): a.queue_free()
	if old.has("cop") and is_instance_valid(old.cop.node):
		old.cop.red.light_energy = 0.0; old.cop.blue.light_energy = 0.0

func _scene_tick(dt: float) -> void:
	if scene.is_empty():
		if _quiet(): next_in -= dt
		if next_in <= 0.0:
			next_in = randf_range(120.0, 240.0)
			if not stage(SCENES[staged % SCENES.size()] if staged < SCENES.size() else SCENES[randi() % SCENES.size()]): next_in = 10.0  # no room here: try again soon
		return
	scene.t -= dt
	if scene.t <= 0.0 or scene.at.distance_to(action.here()) > 130.0: _wrap(); return
	if scene.has("cop"):
		var c: Dictionary = scene.cop
		if not is_instance_valid(c.node) or action.D.wrecked(c.node): scene.erase("cop")
		else:
			var on: bool = fmod(action.clock, 0.5) < 0.25
			c.red.light_energy = 2.5 if on else 0.0; c.blue.light_energy = 0.0 if on else 2.5
			c.red_m.emission_energy_multiplier = 4.0 if on else 0.2; c.blue_m.emission_energy_multiplier = 0.2 if on else 4.0
			if action.wanted >= 2 and c.node.global_position.distance_to(action.hero().global_position) < 90.0:  # the traffic stop can wait: that cruiser comes for you
				for a in c.node.find_children("*", "AudioStreamPlayer3D", true, false): (a as AudioStreamPlayer3D).play()
				action.cars.erase(c.node); action.cops.append(c); scene.erase("cop"); _wrap(); return
	if scene.has("thief"): _snatch_tick()
	if scene.is_empty() or scene.lines.is_empty(): return
	scene.line_t -= dt
	if scene.line_t <= 0.0:
		scene.line_t = 3.4; var l: Array = scene.lines[scene.i % scene.lines.size()]; scene.i += 1
		var p: Dictionary = scene.cast[l[0]]
		if not p.dead and is_instance_valid(p.node):
			var t := _label(p.node, l[1], Color("#f3f1ec")); get_tree().create_timer(3.2).timeout.connect(func(): if is_instance_valid(t): t.queue_free())

func _snatch_tick() -> void:
	var t: Dictionary = scene.thief; var tn: Node3D = t.node
	var gap: float = tn.global_position.distance_to(action.hero().global_position)
	if t.dead or (action.car == null and gap < 1.8):
		main.cash += 120; main.ui.say("Bag back.  +$120"); post("hero"); main.mark("bag")
		if not t.dead: t.role = ""; t.speed = 0.0; t.react_t = 4.0; _clip(t, "Idle")
		if is_instance_valid(scene.bag): scene.bag.queue_free()
		scene.erase("thief"); scene.lines = [[0, "Thank you! Nobody ever helps."]]; scene.i = 0; scene.line_t = 0.0; scene.t = 8.0
	elif gap > 95.0: post("snatch"); _wrap()

# --- the feed ------------------------------------------------------------------------------------

const HANDLES := ["@seawall_sam", "@mainst_mike", "@condo_dave", "@bikelane_beth", "@rentisdue604", "@transit_tess", "@davie_dan", "@kits_kim"]
const LOOKS := {"Joshua": "ginger guy in glasses", "Brian": "dad in work boots", "Ben": "guy in a blue cap", "Sarah": "woman with the long hair"}
const POSTS := {
	"kill": ["Somebody just got dropped on {street}. A {look} did it. I'm staying inside.", "Heard shots on {street}. Rent still $2,900."],
	"jack": ["A {look} just took a car on {street}. Didn't even adjust the mirrors.", "Car stolen on {street}. ICBC says eight months."],
	"stars": ["Someone called the cops on {street}. They actually came.", "Sirens on {street} again. Looking for a {look}."],
	"lost": ["Cops lost the {look} near {street}. Of course they did.", "And the police have gone for coffee. {street} is open again."],
	"crash": ["Big crash on {street}. The number 5 bus is now the number never.", "Two cars just became one car on {street}."],
	"boom": ["Something BLEW UP on {street}. My windows!", "Was that thunder? That was not thunder. {street}."],
	"rob": ["The corner store on {street} got held up by a {look}. They have the good chips too.", "Robbery on {street}. Nobody touched the lottery tickets."],
	"hero": ["A {look} just ran down a purse snatcher on {street}. Faith in this city: up 1%.", "Whoever got that bag back on {street}, I owe you a coffee. A small one."],
	"snatch": ["Watched a purse get snatched on {street} and everyone just filmed it. Me too."],
	"canucked": ["They took the {look} to VGH. Wait time is nine hours."],
	"booked": ["They finally booked the {look}. Out by lunch, I bet."],
	"passed": ["No idea what that was about on {street}, but the {look} looked pleased."],
}

func post(key: String) -> void:
	var list: Array = POSTS.get(key, [])
	if list.is_empty(): return
	var i: int = _said.get(key, 0); _said[key] = i + 1
	var where: String = main.last_street if main.last_street != "" else "my street"
	var text: String = list[i % list.size()].format({"street": where, "look": LOOKS.get(main.who, "stranger")})
	if not feed.is_empty() and feed[0][1] == text: return
	feed.push_front([HANDLES[(feed.size() * 3 + i) % HANDLES.size()], text])
	if feed.size() > 12: feed.pop_back()

# --- pieces ---------------------------------------------------------------------------------------

func reset() -> void:
	calling = {}; scene = {}; next_in = 100.0  # action.reset() frees the walkers and cars

func tick(dt: float) -> void:
	_call_tick(dt); _scene_tick(dt)

func _clip(p: Dictionary, clip: String) -> void:
	if p.anim and p.anim.has_animation(clip): p.anim.get_animation(clip).loop_mode = Animation.LOOP_LINEAR; p.anim.play(clip)

func _label(n: Node3D, text: String, col: Color) -> Label3D:
	var old := n.get_node_or_null("Say")
	if old: old.name = "Old"; old.queue_free()
	var l := Label3D.new(); l.name = "Say"; l.text = text; l.modulate = col; l.font = load("res://assets/SeawallText.ttf"); l.font_size = 40; l.pixel_size = 0.0038; l.outline_size = 10; l.outline_modulate = Color(0, 0, 0, 0.9)
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED; l.position.y = 2.2; l.visibility_range_end = 45.0; n.add_child(l); return l

func _box(n: Node3D, size: Vector3, at: Vector3, col: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new(); var b := BoxMesh.new(); b.size = size
	var m := StandardMaterial3D.new(); m.albedo_color = col; m.roughness = 0.8; b.material = m
	mi.mesh = b; mi.position = at; n.add_child(mi)
	if scene.has("props"): scene.props.append(mi)   # (an officer out of a cruiser belongs to no scene)
	return mi

## An officer on foot: the hoodie walker's top goes near black, in a black toque, POLICE across the back.
func _uniform(p: Dictionary) -> void:
	for mi in p.node.find_children("*", "MeshInstance3D", true, false):
		for i in mi.get_surface_override_material_count():
			var sm = mi.get_surface_override_material(i)
			if sm is ShaderMaterial: sm.set_shader_parameter("hue", 0.62); sm.set_shader_parameter("dark", true)
	var sk: Skeleton3D = p.node.find_children("*", "Skeleton3D", true, false)[0]; var at := BoneAttachment3D.new(); at.bone_name = "Spine02" if sk.find_bone("Spine02") >= 0 else sk.get_bone_name(mini(3, sk.get_bone_count() - 1)); sk.add_child(at, true)   # on the back, so it bends with them
	var l := Label3D.new(); l.text = "POLICE"; l.font = main.ui.display; l.font_size = 64; l.outline_size = 0; l.pixel_size = 0.0014; l.double_sided = false; at.add_child(l)
	l.global_transform = p.node.global_transform.orthonormalized() * Transform3D(Basis(Vector3.UP, PI), Vector3(0, 1.17, -0.27))
	if scene.has("props"): scene.props.append(l)

## A bicycle: two wheels, a frame and bars.
func _bike(at: Vector2, d: Vector2) -> void:
	var b := Node3D.new(); add_child(b); b.global_position = Vector3(at.x, 0.0, at.y); b.rotation.y = atan2(-d.x, -d.y); scene.props.append(b)
	var m := StandardMaterial3D.new(); m.albedo_color = Color("#15161a"); var fm := StandardMaterial3D.new(); fm.albedo_color = Color("#2aa198"); fm.roughness = 0.4
	for z in [-0.52, 0.52]:
		var w := MeshInstance3D.new(); var t := TorusMesh.new(); t.inner_radius = 0.3; t.outer_radius = 0.34; t.rings = 20; t.ring_segments = 6; t.material = m; w.mesh = t
		w.rotation.z = PI / 2.0; w.position = Vector3(0, 0.34, z); b.add_child(w)
	for part in [[Vector3(0.04, 0.04, 0.62), Vector3(0, 0.78, 0.0), 0.0], [Vector3(0.04, 0.04, 0.66), Vector3(0, 0.55, -0.16), 0.75], [Vector3(0.04, 0.04, 0.52), Vector3(0, 0.36, 0.26), 0.0], [Vector3(0.04, 0.6, 0.04), Vector3(0, 0.6, 0.2), 0.0], [Vector3(0.5, 0.04, 0.04), Vector3(0, 0.98, -0.4), 0.0], [Vector3(0.14, 0.05, 0.24), Vector3(0, 0.93, 0.22), 0.0], [Vector3(0.04, 0.66, 0.04), Vector3(0, 0.66, -0.45), -0.2]]:
		var f := MeshInstance3D.new(); var x := BoxMesh.new(); x.size = part[0]; x.material = fm; f.mesh = x; f.position = part[1]; f.rotation.x = part[2]; b.add_child(f)
