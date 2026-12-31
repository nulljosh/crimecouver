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
var main: Node
var todo: Array = []
var cam: Camera3D
var frames := 0
var wait := 0.0

func _ready() -> void:
	var args := OS.get_cmdline_user_args(); var i := args.find("--only")
	var only: PackedStringArray = args[i + 1].split(",") if i >= 0 and i + 1 < args.size() else PackedStringArray()
	for s in (BROOKSWOOD if "brookswood" in args else SPOTS):
		if only.is_empty() or s[0] in only: todo.append(s)
	cam = Camera3D.new(); cam.fov = 62.0; cam.far = 4000.0; add_child(cam)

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
		else: a = Vector3(s[1][0], s[1][1], s[1][2]); b = Vector3(s[2][0], s[2][1], s[2][2])
		cam.look_at_from_position(a, b); cam.current = true
		var back := (a - b); back.y = 0.0
		var at: Vector2 = main.city.open_spot(Vector2(a.x, a.z) + Vector2(back.x, back.z).normalized() * 12.0)
		main.player.global_position = Vector3(at.x, 0.2, at.y); main.player.velocity = Vector3.ZERO  # behind the camera, so the street fills with people and cars
		main.clock = s[3]; main._daylight(s[3]); main.city.near(Vector2(a.x, a.z))
	cam.current = true
	wait -= _dt
	if frames < 24 or wait > 0.0: return
	if "--postcard" in OS.get_cmdline_user_args(): _postcard(_dt); return  # chunks stream in, shadows and the sky's probe settle, people and cars turn up
	get_viewport().get_texture().get_image().save_png(main.qa + "_%s.png" % s[0])
	print("STREETS %s draws %d tris %d vram %.1f MB buffers %.1f MB" % [s[0], Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0, Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED) / 1048576.0])
	todo.pop_front(); frames = 0
