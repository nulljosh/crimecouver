extends Node
## The loading, opening and menu pictures, shot in the game itself: `--qa <path> --posters` stages each one (heroes, cars,
## hour, rain, lights), waits for the street to settle and saves it. Run it again whenever the graphics improve, then
## `python3 tools/posters.py <path>` puts them in assets/art. Best in the HD renderer at 2560x1440. `--only a,b` takes some.

## name: camera [x, height, z], looks toward [x, height, z], fov, hour, rain, blur past (m), then who stands where:
## [what, metres ahead, metres right, turned from facing the camera (deg), clip, seconds into it, true for a gun in his hand]
const SHOTS := {
	"crew": [[-104, 0.62, 192], [-300, 26, 8], 33.0, 21.3, 0.8, 13.0, [["Ben", 5.0, -0.55, 6, "Casual_Walk", 0.25], ["Joshua", 4.3, 0.36, -2, "Casual_Walk", 0.55], ["Sarah", 4.6, 1.32, -10, "Casual_Walk", 0.1], ["Brian", 5.2, 2.28, -16, "Casual_Walk", 0.7], ["cruiser", 15, -2.9, 16], ["cruiser", 20, 4.6, -12]]],
	"getaway": [[-190, 0.55, -146], [60, 22, 100], 36.0, 18.75, 0.0, 30.0, [["sedan", 7.6, 0.9, 24], ["cruiser", 17, -2.6, 8], ["cruiser", 25, 3.4, -4]]],
	"joshua": [[741, 1.5, -105], [897, 7, -64], 30.0, 20.6, 0.8, 5.0, [["Joshua", 2.3, 0.42, -14, "Casual_Walk", 0.5, true], ["sedan", 12, -2.6, 10]]],
	"ben": [[-141, 1.5, 842], [-250, 7, 958], 30.0, 18.4, 0.0, 5.0, [["Ben", 2.1, 0.42, -26, "Idle", 0.6], ["taxi", 11, -2.4, -24]]],
	"sarah": [[-1672, 1.45, -447], [-1560, 7, -560], 30.0, 18.9, 0.0, 5.0, [["Sarah", 2.0, 0.40, 10, "Idle", 0.4], ["sedan", 12, -2.6, -30]]],
	"dad": [[-903, 1.5, 20], [-1010, 7, -80], 32.0, 7.4, 0.0, 6.0, [["Brian", 2.2, 0.52, -40, "Idle", 0.9], ["truck", 8.5, -1.7, -58]]],
	"run": [[-92, 0.8, 203], [-300, 26, 8], 38.0, 13.6, 0.0, 14.0, [["Joshua", 3.9, 0.55, 8, "Run_02", 0.28], ["cruiser", 14, -2.2, 10]]],
	"skyline": [[-150, 20, 1500], [-150, 62, 500], 42.0, 19.7, 0.0, 0.0, []],
	"night": [[-60, 88, 330], [-280, 36, 20], 52.0, 21.6, 0.0, 0.0, []],
}
var main: Node
var todo: Array = []
var cam: Camera3D
var stage: Node3D
var wait := -1.0

func _ready() -> void:
	var args := OS.get_cmdline_user_args(); var i := args.find("--only")
	var only: PackedStringArray = args[i + 1].split(",") if i >= 0 and i + 1 < args.size() else PackedStringArray()
	for s in SHOTS: if only.is_empty() or s in only: todo.append(s)
	cam = Camera3D.new(); cam.far = 4000.0; cam.attributes = CameraAttributesPractical.new(); add_child(cam)

func _process(dt: float) -> void:
	if main == null or main.city == null or main.state == "boot": return
	if main.state != "play":
		main.new_game(); main.ui.clear(); main.state = "play"; main._freeze(false); main.ui.visible = false; return
	if todo.is_empty(): print("POSTERS done"); set_process(false); get_tree().quit(0); return
	var s: Array = SHOTS[todo[0]]; main.rain = s[4]; main.rain_to = s[4]
	if wait < 0.0: _stage(s); wait = 3.0
	cam.current = true; wait -= dt
	for n: Node3D in main.action.cars + main.action.traffic.cars.map(func(c: Dictionary) -> Node3D: return c.node) + main.action.peds.map(func(w: Dictionary) -> Node3D: return w.node):
		if is_instance_valid(n) and cam.position.distance_to(n.global_position) < 45.0: n.visible = false  # the set is closed
	if wait > 0.0: return
	get_viewport().get_texture().get_image().save_png("%s_%s.png" % [main.qa, todo[0]]); print("POSTERS ", todo.pop_front()); wait = -1.0

func _stage(s: Array) -> void:
	if stage: stage.free()
	stage = Node3D.new(); add_child(stage)
	var a := Vector3(s[0][0], s[0][1], s[0][2]); var b := Vector3(s[1][0], s[1][1], s[1][2]); cam.fov = s[2]; cam.look_at_from_position(a, b)
	var at: CameraAttributesPractical = cam.attributes; at.dof_blur_far_enabled = float(s[5]) > 0.0; at.dof_blur_far_distance = maxf(float(s[5]), 0.1); at.dof_blur_far_transition = float(s[5]) * 1.5; at.dof_blur_amount = 0.06
	var fw := Vector3(b.x - a.x, 0, b.z - a.z).normalized(); var rt := Vector3(-fw.z, 0, fw.x); var back := atan2(fw.x, fw.z)  # a yaw of `back` faces the camera
	main.clock = s[3]; main._daylight(s[3]); main._weather(0.0); main.city.near(Vector2(a.x, a.z))
	var hide := a - fw * 14.0; var spot: Vector2 = main.city.open_spot(Vector2(hide.x, hide.z)); main.player.global_position = Vector3(spot.x, 0.2, spot.y); main.player.velocity = Vector3.ZERO; main.player.visible = false
	var dark: float = main.night
	for w: Array in s[6]:
		var p := Vector3(a.x, 0.0, a.z) + fw * float(w[1]) + rt * float(w[2]); var yaw := back + deg_to_rad(float(w[3]))
		if main.HEROES.has(w[0]):
			var h: CharacterBody3D = preload("res://scripts/player.gd").new(); stage.add_child(h); h.global_position = p; h.yaw = yaw
			h.wear(load(main.HEROES[w[0]].scene), main.HEROES[w[0]].anims); h.process_mode = Node.PROCESS_MODE_DISABLED; h.gun.visible = w.size() > 6
			var clip: String = w[4]
			h.anim.process_mode = Node.PROCESS_MODE_ALWAYS; h.anim.play(clip); h.anim.seek(float(w[5]), true); h.anim.speed_scale = 0.001  # not zero: a still skeleton never runs its arm fix
			if h.skel: h.skel.process_mode = Node.PROCESS_MODE_ALWAYS
			if h.arm_fix: h.arm_fix.influence = 1.0  # player._process does this in play, and it's off here: without it the arms stick out
			# a warm key from one side and a cool rim from behind, like a film set
			_light(p + Vector3(0, 2.3, 0) - fw * 2.2 + rt * 1.7, Color("#ffd9b0"), lerpf(0.5, 1.7, dark) * (0.5 if s[6].size() > 4 else 1.0), 6.0)  # in a group each face gets its neighbours' lights too
			_light(p + Vector3(0, 2.6, 0) + fw * 1.6 - rt * 1.2, Color("#7fb2ff") if dark > 0.3 else Color("#ffc58a"), 2.6, 5.0)
		elif w[0] == "cruiser":
			var c: Dictionary = main.action._cruiser(Vector2(p.x, p.z)); c.node.reparent(stage); c.node.global_position = p; c.node.rotation.y = yaw
			for k in ["red", "blue"]: c[k].light_energy = 5.0; c[k].omni_range = 14.0; c[k + "_m"].emission_energy_multiplier = 6.0
			_beams(c.node, dark, 1.2)
		else:
			var n := Node3D.new(); n.add_child(main.action.car_body(w[0])); stage.add_child(n); n.global_position = p; n.rotation.y = yaw; _beams(n, dark)

func _light(p: Vector3, c: Color, e: float, r: float) -> void:
	var l := OmniLight3D.new(); l.light_color = c; l.light_energy = e; l.omni_range = r; l.light_cull_mask = 2; stage.add_child(l); l.global_position = p

func _beams(n: Node3D, dark: float, power := 3.5) -> void:
	main.action.lamplit(n)
	if dark < 0.2: return
	var nose: float = main.action.D.half(n).z
	for x in [-0.62, 0.62]:
		var s := SpotLight3D.new(); s.position = Vector3(x, 0.72, -nose); s.rotation.x = deg_to_rad(-6.0); s.spot_range = 30.0; s.spot_angle = 26.0; s.light_energy = power; s.light_color = Color(1.0, 0.95, 0.84); n.add_child(s)
		var m := MeshInstance3D.new(); var q := SphereMesh.new(); q.radius = 0.07; q.height = 0.14; var g := StandardMaterial3D.new(); g.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; g.albedo_color = Color(2.0, 1.9, 1.7); q.material = g; m.mesh = q; m.position = Vector3(x * 1.06, 0.66, 0.26 - nose); n.add_child(m)
