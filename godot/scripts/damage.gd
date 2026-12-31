extends Node3D
const Driver := preload("res://scripts/driver.gd")
## Car damage and bullet impacts, owned by action.gd.
## Every car has 100 hp (node meta "hp"). Crashes and rounds dent the body where they land (the mesh is copied per car
## and its vertices pushed in), scuff the paint, then smoke under 55, burn under 25 and blow up a few seconds later.
## A wreck is charred, can't be driven and stays where it lands. Knocked cars slide, spin and stop.

const FUSE := 5.0          # seconds a car burns before it goes up
var action: Node3D
var loose: Array = []      # {node, v: Vector2, spin}
var burning: Array = []    # car nodes on fire
var flying: Array = []     # {node, body, y, t, rest}: hit hard enough to leave the ground, the physics engine has them
var holes: Array = []      # bullet hole quads, oldest first
var chained := 0           # knocked cars that hit another car (QA)
var casings := 0           # brass thrown so far (QA)
var crash_snd: AudioStreamPlayer3D
var boom_snd: AudioStreamPlayer3D
var tink_snd: AudioStreamPlayer3D
var wall_snd: AudioStreamPlayer3D
var body_snd: AudioStreamPlayer3D
var ricochet_snd: AudioStreamPlayer3D

func _ready() -> void:
	crash_snd = _snd("crash", 16.0, 0.0); boom_snd = _snd("boom", 30.0, 3.0); tink_snd = _snd("tink", 8.0, -6.0)
	wall_snd = _snd("hit_wall", 8.0, -4.0); body_snd = _snd("hit_body", 6.0, -2.0); ricochet_snd = _snd("ricochet", 9.0, -8.0)
	crash_snd.max_polyphony = 3; tink_snd.max_polyphony = 4

func _snd(name: String, unit: float, db: float) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new(); p.stream = load("res://assets/audio/%s.ogg" % name); p.bus = "SFX"; p.unit_size = unit; p.volume_db = db; add_child(p)
	return p

func hp(n: Node3D) -> float: return float(n.get_meta("hp", 100.0))
## Engine health, apart from the body: hits on the front half hurt it most. Under 40 it loses power and sputters,
## at 0 it stalls and won't drive at all, though the car hasn't caught fire yet.
func engine(n: Node3D) -> float: return float(n.get_meta("engine", 100.0))
func wrecked(n: Node3D) -> bool: return n != null and n.get_meta("wreck", false)

## Half extents of a car's box in its own frame: x across, y full height / 2, z along (forward is -z).
func half(n: Node3D) -> Vector3:
	match String(n.get_meta("kind", "sedan")):
		"van": return Vector3(1.05, 1.15, 2.8)
		"truck": return Vector3(1.0, 0.95, 2.75)
		"boat": return Vector3(1.2, 0.9, 3.4)
		"taxi": return Vector3(0.95, 0.8, 2.3)
	return Vector3(1.0, 0.8, 2.3)

## Distance along a ray (dir normalised) to a car's box, or INF.
func ray_car(from: Vector3, dir: Vector3, n: Node3D) -> float:
	var inv := n.global_transform.affine_inverse()
	var o: Vector3 = inv * from; var d: Vector3 = inv.basis * dir
	var e := half(n); var lo := Vector3(-e.x, 0.15, -e.z); var hi := Vector3(e.x, e.y * 2.0, e.z)
	var t0 := 0.0; var t1 := INF
	for a in 3:
		if absf(d[a]) < 1e-6:
			if o[a] < lo[a] or o[a] > hi[a]: return INF
			continue
		var ta: float = (lo[a] - o[a]) / d[a]; var tb: float = (hi[a] - o[a]) / d[a]
		if ta > tb: var s := ta; ta = tb; tb = s
		t0 = maxf(t0, ta); t1 = minf(t1, tb)
		if t0 > t1: return INF
	return t0

## Damage a car: dent the body at `at` pushed along `push`, scuff the paint, and move it through the stages.
var own_scale := 1.0  # damage to the hero's car; the scripted mission demo crashes constantly, so it gets 0

func hit(n: Node3D, at: Vector3, push: Vector3, dmg: float) -> void:
	if n == null or not is_instance_valid(n) or wrecked(n) or dmg <= 0.0: return
	if n == action.car: dmg *= own_scale
	if int(n.get_meta("plate", 0)) > 0: dmg *= 0.5  # respray armour plating
	var left := maxf(0.0, hp(n) - dmg); n.set_meta("hp", left)
	var front := (at - n.global_position).dot(-n.global_basis.z) > 0.4  # the engine is under the bonnet
	n.set_meta("engine", maxf(0.0, engine(n) - dmg * (1.3 if front else 0.45)))
	dent(n, at, push, clampf(dmg * 0.006, 0.02, 0.28))
	_scuff(n, 1.0 - left / 100.0)
	if left < 55.0 and not n.has_meta("smoke"): n.set_meta("smoke", _smoke(n, Color(0.35, 0.35, 0.36, 0.45), 1.6))
	if left < 25.0 and not n in burning:
		burning.append(n); n.set_meta("fuse", FUSE); n.set_meta("fire", _fire(n))
	if left <= 0.0 and n in burning: n.set_meta("fuse", minf(float(n.get_meta("fuse", FUSE)), 0.6))

## A spent case flies out to the right of the gun, spinning brass, and drops.
var _case_mesh: BoxMesh
func eject(at: Vector3, right: Vector3) -> void:
	casings += 1
	if _case_mesh == null:
		_case_mesh = BoxMesh.new(); _case_mesh.size = Vector3(0.014, 0.014, 0.034)
		var m := StandardMaterial3D.new(); m.albedo_color = Color(0.86, 0.66, 0.3); m.metallic = 0.9; m.roughness = 0.3; m.emission_enabled = true; m.emission = Color(0.25, 0.18, 0.06); _case_mesh.material = m
	var p := CPUParticles3D.new(); p.amount = 1; p.lifetime = 0.7; p.one_shot = true; p.explosiveness = 1.0; p.mesh = _case_mesh
	p.direction = (right + Vector3(0, 1.1, 0)).normalized(); p.spread = 14.0; p.initial_velocity_min = 2.2; p.initial_velocity_max = 3.2
	p.gravity = Vector3(0, -9.8, 0); p.particle_flag_rotate_y = true; p.angular_velocity_min = 400.0; p.angular_velocity_max = 900.0
	add_child(p); p.global_position = at; p.emitting = true
	get_tree().create_timer(1.0).timeout.connect(p.queue_free)

## Push the body's vertices in around a point. Each car gets its own copy of the mesh on its first dent.
func dent(n: Node3D, at: Vector3, push: Vector3, depth: float) -> float:
	var moved := 0.0
	for node in Driver.bodywork(n):
		var m := node as MeshInstance3D
		if m.mesh == null or not m.mesh is ArrayMesh: continue
		if not m.has_meta("own"): m.set_meta("orig", m.mesh); m.mesh = m.mesh.duplicate(); m.set_meta("own", true)  # orig: the respray puts it back
		var mesh: ArrayMesh = m.mesh
		var sc: float = m.global_transform.basis.get_scale().x
		var inv := m.global_transform.affine_inverse()
		var lp: Vector3 = inv * at; var ld: Vector3 = (inv.basis * push).normalized()
		var r := 1.0 / sc; var dd := depth / sc
		var surfaces := []
		for s in mesh.get_surface_count():
			var arr := mesh.surface_get_arrays(s); var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			for i in v.size():
				var dist := v[i].distance_to(lp)
				if dist < r:
					var f := 1.0 - dist / r; var off := ld * dd * f * f * randf_range(0.7, 1.0)
					v[i] += off; moved = maxf(moved, off.length() * sc)
			arr[Mesh.ARRAY_VERTEX] = v
			surfaces.append([mesh.surface_get_primitive_type(s), arr, mesh.surface_get_material(s), m.get_surface_override_material(s) if s < m.get_surface_override_material_count() else null])
		mesh.clear_surfaces()
		for k in surfaces.size():
			mesh.add_surface_from_arrays(surfaces[k][0], surfaces[k][1]); mesh.surface_set_material(k, surfaces[k][2])
			if surfaces[k][3] != null: m.set_surface_override_material(k, surfaces[k][3])
	return moved

## Paint goes duller and darker with damage; a wreck is charred black.
func _scuff(n: Node3D, wear: float) -> void:
	for node in Driver.bodywork(n):
		var m := node as MeshInstance3D
		for s in m.mesh.get_surface_count():
			var base = m.get_meta("paint_%d" % s) if m.has_meta("paint_%d" % s) else null
			if base == null:
				base = m.get_surface_override_material(s) if m.get_surface_override_material(s) else m.mesh.surface_get_material(s)
				if not base is StandardMaterial3D: continue
				m.set_meta("paint_%d" % s, base)
			var mat: StandardMaterial3D = (base as StandardMaterial3D).duplicate()
			mat.albedo_color = mat.albedo_color.lerp(Color("#141312"), 0.9 if wear > 1.0 else clampf(wear, 0.0, 1.0) * 0.55)  # over 1: a burnt-out wreck
			var w := clampf(wear, 0.0, 1.0)  # a wreck passes 1.6: unclamped, metallic went negative and roughness past 1, the lighting returned NaN and glow smeared it into a black disc
			mat.roughness = lerpf(mat.roughness, 1.0, w); mat.metallic = mat.metallic * (1.0 - w)
			m.set_surface_override_material(s, mat)

## Smoke fades in, swells as it rises and thins out: born at full alpha and full size, dark puffs stacked into a solid black ball.
func _smoke(n: Node3D, col: Color, size: float) -> CPUParticles3D:
	var p := _parts(col, size, 18, 3.0); p.local_coords = false
	p.direction = Vector3.UP; p.spread = 30.0; p.gravity = Vector3(0, 1.2, 0); p.initial_velocity_min = 1.2; p.initial_velocity_max = 2.6
	var g := Gradient.new(); g.set_color(0, Color(col.r, col.g, col.b, 0.0)); g.set_color(1, Color(col.r * 1.3, col.g * 1.3, col.b * 1.3, 0.0))
	g.add_point(0.18, col); g.add_point(0.6, Color(col.r * 1.15, col.g * 1.15, col.b * 1.15, col.a * 0.55)); p.color_ramp = g
	var c := Curve.new(); c.add_point(Vector2(0.0, 0.35)); c.add_point(Vector2(1.0, 1.0)); p.scale_amount_curve = c
	n.add_child(p); p.position = Vector3(0, 1.0, -half(n).z + 0.6); p.emitting = true
	return p

func _fire(n: Node3D) -> Node3D:
	var root := Node3D.new(); n.add_child(root); root.position = Vector3(0, 1.0, -half(n).z + 0.7)
	var p := _parts(Color(1.0, 0.55, 0.15, 0.9), 0.7, 26, 0.6); p.local_coords = false
	p.direction = Vector3.UP; p.spread = 25.0; p.gravity = Vector3(0, 2.5, 0); p.initial_velocity_min = 0.8; p.initial_velocity_max = 2.2
	root.add_child(p); p.emitting = true
	var l := OmniLight3D.new(); l.light_color = Color(1.0, 0.55, 0.2); l.light_energy = 2.5; l.omni_range = 9.0; root.add_child(l)
	return root

## A particle emitter of soft square flakes that fade out over their life.
func _parts(col: Color, size: float, amount: int, life: float) -> CPUParticles3D:
	var p := CPUParticles3D.new(); p.amount = amount; p.lifetime = life
	var q := QuadMesh.new(); q.size = Vector2(size, size)
	var mat := StandardMaterial3D.new(); mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.billboard_keep_scale = true  # without it a puff not yet born (size 0) was drawn full size in black: a ball round every new cloud
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; mat.vertex_color_use_as_albedo = true; mat.albedo_texture = _soft(); q.material = mat; p.mesh = q
	var g := Gradient.new(); g.set_color(0, col); g.set_color(1, Color(col.r, col.g, col.b, 0.0)); p.color_ramp = g
	p.scale_amount_min = 0.6; p.scale_amount_max = 1.4
	return p

var _puff: ImageTexture
## A soft-edged puff, ragged like smoke: a plain round dot made every cloud a pile of balls.
func _soft() -> ImageTexture:
	if _puff: return _puff
	var n := FastNoiseLite.new(); n.seed = 7; n.frequency = 0.03; n.fractal_octaves = 4
	var im := Image.create(96, 96, true, Image.FORMAT_RGBA8)
	for y in 96: for x in 96:
		var r := Vector2(x - 47.5, y - 47.5).length() / 47.5; var k := n.get_noise_2d(x, y) * 0.5 + 0.5
		im.set_pixel(x, y, Color(0.72 + 0.28 * k, 0.72 + 0.28 * k, 0.72 + 0.28 * k, smoothstep(1.0, 0.35, r + (0.5 - k) * 0.9) * smoothstep(1.0, 0.8, r)))
	im.generate_mipmaps(); _puff = ImageTexture.create_from_image(im); return _puff

## A one-shot burst: sparks, glass, dust, blood, debris.
func burst(at: Vector3, col: Color, n: int, speed: float, life: float, size: float, fall := 9.8) -> void:
	var p := _parts(col, size, n, life); p.one_shot = true; p.explosiveness = 1.0
	p.direction = Vector3.UP; p.spread = 180.0; p.gravity = Vector3(0, -fall, 0); p.initial_velocity_min = speed * 0.35; p.initial_velocity_max = speed
	add_child(p); p.global_position = at; p.emitting = true
	get_tree().create_timer(life + 0.3).timeout.connect(p.queue_free)

## The fireball: wider than the car from its first frame (a small one was born inside the bodywork and never seen), white
## hot, then orange, then the black smoke it leaves as it rolls upward.
func _ball(at: Vector3) -> void:
	var p := _parts(Color.WHITE, 3.0, 34, 1.5); p.one_shot = true; p.explosiveness = 0.92
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE; p.emission_sphere_radius = 1.3; p.direction = Vector3.UP; p.spread = 110.0; p.gravity = Vector3(0, 3.0, 0)
	p.initial_velocity_min = 2.0; p.initial_velocity_max = 6.5; p.damping_min = 3.0; p.damping_max = 5.0; p.angle_min = 0.0; p.angle_max = 360.0
	var g := Gradient.new(); g.set_color(0, Color(3.0, 1.9, 0.8, 0.95)); g.set_color(1, Color(0.05, 0.05, 0.05, 0.0))
	g.add_point(0.09, Color(2.2, 0.75, 0.12, 0.95)); g.add_point(0.32, Color(1.0, 0.22, 0.03, 0.85)); g.add_point(0.52, Color(0.1, 0.08, 0.07, 0.6)); p.color_ramp = g
	var c := Curve.new(); c.add_point(Vector2(0.0, 0.8)); c.add_point(Vector2(0.3, 1.0)); c.add_point(Vector2(1.0, 1.0)); p.scale_amount_curve = c
	add_child(p); p.global_position = at; p.emitting = true
	get_tree().create_timer(2.0).timeout.connect(p.queue_free)

## Two cars meet: crunch, sparks and glass where they touch, and a jolt for the camera.
func crunch(at: Vector3, speed: float) -> void:
	if speed > 12.0: action.main.mark("crash")
	crash_snd.global_position = at; crash_snd.volume_db = linear_to_db(clampf(speed / 18.0, 0.35, 1.3)); crash_snd.pitch_scale = randf_range(0.9, 1.1); crash_snd.play()
	burst(at, Color(1.0, 0.8, 0.4), 14, 7.0, 0.35, 0.08)
	burst(at, Color(0.8, 0.9, 1.0, 0.9), int(clampf(speed, 6.0, 24.0)), 4.5, 0.9, 0.07)
	if speed > 9.0: burst(at, Color(0.2, 0.2, 0.22), 8, 5.0, 1.2, 0.18)
	_shake(at, clampf(speed / 22.0, 0.15, 0.9))
	if speed > 15.0 and action.hero().global_position.distance_to(at) < 20.0: slowmo(0.4)

## A beat of slow motion for big moments (real seconds, whatever the time scale).
func slowmo(secs: float) -> void:
	if Engine.time_scale < 1.0: return
	Engine.time_scale = 0.35
	get_tree().create_timer(secs, true, false, true).timeout.connect(func(): Engine.time_scale = 1.0)

func _shake(at: Vector3, amount: float) -> void:
	var h: Node3D = action.hero()
	if h and "shake" in h: h.shake = maxf(h.shake, amount * clampf(1.0 - h.global_position.distance_to(at) / 40.0, 0.0, 1.0))

## Send a car sliding (a knocked parked or traffic car), with some spin.
func shove(n: Node3D, v: Vector2) -> void:
	n.set_meta("tow", true)  # knocked: if it stops in a lane, action._populate tows it once it is out of shot
	for l in loose:
		if l.node == n: l.v += v; l.spin += randf_range(-1.0, 1.0) * v.length() * 0.08; return
	loose.append({"node": n, "v": v, "spin": randf_range(-1.0, 1.0) * v.length() * 0.08})

const MASS := {"van": 2.1, "truck": 2.3, "cruiser": 1.9, "taxi": 1.6, "boat": 1.8}   # tonnes; a sedan is 1.5
func mass(n: Node3D) -> float: return MASS.get(String(n.get_meta("kind", "sedan")), 1.5)

## Two cars meet at a point on the road, a moving at va and b at vb. The blow goes through where they touch, so a clip on the
## corner spins a car and a square hit shoves it. b is sent sliding; a's new velocity and spin come back for the driver.
func collide(a: Node3D, va: Vector2, b: Node3D, vb: Vector2, at: Vector2) -> Dictionary:
	var pa := Vector2(a.global_position.x, a.global_position.z); var pb := Vector2(b.global_position.x, b.global_position.z)
	var f := Vector2(-sin(b.rotation.y), -cos(b.rotation.y)); var s := f.orthogonal(); var h := half(b); var r := at - pb
	var n: Vector2 = f * signf(r.dot(f)) if absf(r.dot(f)) / h.z > absf(r.dot(s)) / h.x else s * signf(r.dot(s))   # the side of b that was hit
	n = -n
	if n.dot(pb - pa) < 0.0: n = (pb - pa).normalized()
	r = Vector2(clampf(r.dot(f), -h.z, h.z), clampf(r.dot(s), -h.x, h.x)); r = f * r.x + s * r.y
	var ra := at - pa; var ma := mass(a); var mb := mass(b); var ia := ma * 1.9; var ib := mb * 1.9   # a car's turning weight, for its length
	var closing := (va - vb).dot(n)
	if closing <= 0.0: return {"v": va, "spin": 0.0}
	var j := 1.15 * closing / (1.0 / ma + 1.0 / mb + pow(ra.cross(n), 2.0) / ia + pow(r.cross(n), 2.0) / ib)
	var t := n.orthogonal(); var rub := clampf((va - vb).dot(t) / (1.0 / ma + 1.0 / mb), -0.35 * j, 0.35 * j); var push := n * j + t * rub
	var known = null
	for l in loose: if l.node == b: known = l
	if known == null: known = {"node": b, "v": vb, "spin": 0.0}; loose.append(known); b.set_meta("tow", true)
	known.v += push / mb; known.spin = clampf(known.spin - r.cross(push) / ib, -5.0, 5.0); known.rock = clampf(j / mb * 0.016, 0.0, 0.16); known.t = 0.0
	if push.length() / mb > FLING: launch(b, known.v, known.spin, (known.v as Vector2).length() * 0.2)
	return {"v": va - push / ma, "spin": clampf(ra.cross(push) / ia, -2.2, 2.2)}

const FLING := 14.0   # a car knocked faster than this (a hit at about 90 km/h) leaves the ground instead of sliding

## Hand a car to the physics engine: it flies, rolls, bounces off buildings and lands how it lands.
func launch(n: Node3D, v: Vector2, spin: float, up: float) -> void:
	for l in loose.duplicate(): if l.node == n: loose.erase(l)
	for f in flying: if f.node == n: return
	n.set_meta("tow", true)
	var e := half(n); var b := RigidBody3D.new(); b.mass = mass(n) * 1000.0; b.collision_layer = 0; b.collision_mask = 3; b.continuous_cd = true; b.can_sleep = false
	b.center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM; b.center_of_mass = Vector3(0, e.y * 0.8, 0); b.angular_damp = 0.4
	var pm := PhysicsMaterial.new(); pm.friction = 0.55; pm.bounce = 0.15; b.physics_material_override = pm
	var s := CollisionShape3D.new(); var box := BoxShape3D.new(); box.size = e * 2.0; s.shape = box; s.position.y = e.y; b.add_child(s); add_child(b)
	b.global_position = n.global_position + Vector3(0, 0.05, 0); b.global_rotation = n.global_rotation
	for o in [n, action.car]:   # not off its own box, nor off the car that is still touching it
		if is_instance_valid(o) and (o as Node).has_node("Solid"): b.add_collision_exception_with(o.get_node("Solid"))
	b.linear_velocity = Vector3(v.x, up, v.y)
	var d := Vector3(v.x, 0, v.y).normalized(); var side := absf(d.dot(n.global_basis.x))   # broadside it rolls, end on it mostly slides
	b.angular_velocity = Vector3.UP.cross(d) * v.length() * (0.06 + 0.2 * side) + Vector3.UP * spin
	flying.append({"node": n, "body": b, "y": n.position.y, "t": 0.0, "rest": 0.0})

func _physics_process(dt: float) -> void:
	for f in flying.duplicate():
		if not is_instance_valid(f.node): f.body.queue_free(); flying.erase(f); continue
		var n: Node3D = f.node; var b: RigidBody3D = f.body; f.t += dt
		n.global_position = b.global_position; n.global_rotation = b.global_rotation
		f.rest = f.rest + dt if b.linear_velocity.length() < 0.4 and b.angular_velocity.length() < 0.4 else 0.0
		if f.rest > 0.4 or f.t > 9.0 or b.global_position.y < -1.0 or n == action.car: _land(f)

## It has come to rest. On its wheels it is a car again; on its side or roof it stays there and catches fire.
func _land(f: Dictionary) -> void:
	var n: Node3D = f.node; flying.erase(f); f.body.queue_free()
	if n.global_basis.y.y > 0.8 or n == action.car or n.global_position.y < -1.0:
		n.rotation.x = 0.0; n.rotation.z = 0.0; n.position.y = f.y
	elif not wrecked(n): hit(n, n.global_position + Vector3(0, 0.8, 0), Vector3.DOWN, maxf(1.0, (hp(n) - 20.0) * (2.0 if int(n.get_meta("plate", 0)) > 0 else 1.0)))

## A round lands: on a car (ping, sparks, 8 damage), a pedestrian (a red puff) or the world (dust and a hole).
func impact(at: Vector3, normal: Vector3, what: String, n: Node3D = null) -> void:
	match what:
		"car":
			tink_snd.global_position = at; tink_snd.pitch_scale = randf_range(0.85, 1.2); tink_snd.play()
			burst(at, Color(1.0, 0.85, 0.5), 8, 5.0, 0.25, 0.06)
			hit(n, at, -normal, 8.0)
		"ped":
			body_snd.global_position = at; body_snd.pitch_scale = randf_range(0.9, 1.1); body_snd.play()
			burst(at, Color(0.45, 0.04, 0.05, 0.9), 10, 2.5, 0.45, 0.09)
		_:
			var s := ricochet_snd if randf() < 0.18 else wall_snd  # now and then one sings off
			s.global_position = at; s.pitch_scale = randf_range(0.85, 1.15); s.play()
			burst(at + normal * 0.05, Color(0.7, 0.68, 0.64, 0.8), 9, 2.5, 0.6, 0.12, 4.0)
			_hole(at, normal)

func _hole(at: Vector3, normal: Vector3) -> void:
	var m := MeshInstance3D.new(); var q := QuadMesh.new(); q.size = Vector2(0.11, 0.11); m.mesh = q
	var mat := StandardMaterial3D.new(); mat.albedo_color = Color(0.05, 0.05, 0.05, 0.85); mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; m.material_override = mat; m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(m); m.global_position = at + normal * 0.012
	var up := Vector3.UP if absf(normal.y) < 0.95 else Vector3.FORWARD
	m.look_at(at + normal * 2.0, up); m.rotate_object_local(Vector3.UP, PI)  # the quad faces +z; turn it to face out
	holes.append(m)
	if holes.size() > 40: holes.pop_front().queue_free()

## Up it goes: a fireball, smoke, debris, a flash and a boom; it hops and lands charred. Anyone close gets hurt.
func explode(n: Node3D) -> void:
	if wrecked(n): return
	n.set_meta("wreck", true); n.set_meta("hp", 0.0); burning.erase(n); action.main.mark("boom")
	for k in ["smoke", "fire"]:
		if n.has_meta(k) and is_instance_valid(n.get_meta(k)): (n.get_meta(k) as Node).queue_free()
		n.remove_meta(k)
	var at := n.global_position + Vector3(0, 1.0, 0)
	boom_snd.global_position = at; boom_snd.play()
	_ball(at)
	burst(at, Color(3.0, 2.0, 0.8), 40, 17.0, 0.9, 0.14)
	var f := _fire(n); f.position = Vector3(0, 0.9, 0); f.scale = Vector3.ONE * 1.6; get_tree().create_timer(14.0).timeout.connect(f.queue_free)   # the wreck burns a while
	burst(at, Color(0.12, 0.12, 0.12, 0.8), 16, 6.0, 1.6, 0.25)
	var cloud := _smoke(n, Color(0.2, 0.2, 0.21, 0.5), 2.4); cloud.amount = 24; n.set_meta("smoke", cloud)
	var l := OmniLight3D.new(); l.light_color = Color(1.0, 0.6, 0.25); l.omni_range = 34.0; l.light_energy = 30.0; add_child(l); l.global_position = at
	var tw := create_tween(); tw.tween_property(l, "light_energy", 0.0, 0.9); tw.tween_callback(l.queue_free)
	_scuff(n, 1.6)
	_shake(at, 1.0)
	if action.hero().global_position.distance_to(at) < 30.0: slowmo(0.6)
	action.blown(n, at)
	launch(n, Vector2.from_angle(randf() * TAU) * 2.5, randf_range(-1.0, 1.0), 6.0)

func tick(dt: float) -> void:
	for n in burning.duplicate():
		if not is_instance_valid(n): burning.erase(n); continue
		var f: float = float(n.get_meta("fuse", FUSE)) - dt; n.set_meta("fuse", f)
		if f <= 0.0: explode(n)
	for l in loose.duplicate():
		if not is_instance_valid(l.node) or l.node == action.car: loose.erase(l); continue  # checked first: putting a freed car in a typed var stops the script
		var n: Node3D = l.node
		var p := Vector2(n.global_position.x, n.global_position.z); var nxt: Vector2 = p + l.v * dt
		if action.city.blocked(nxt + l.v.normalized() * 2.2):
			if l.v.length() > 6.0: crunch(n.global_position + Vector3(l.v.normalized().x * 2.2, 0.8, l.v.normalized().y * 2.2), l.v.length()); hit(n, n.global_position + Vector3(0, 0.8, 0), Vector3(-l.v.x, 0, -l.v.y), l.v.length() * 2.0)
			l.v = -l.v * 0.2; nxt = p
		n.global_position = Vector3(nxt.x, n.global_position.y, nxt.y); n.rotation.y += l.spin * dt
		var lf := Vector2(-sin(n.rotation.y), -cos(n.rotation.y)); var on: Vector2 = lf * (l.v as Vector2).dot(lf); var off: Vector2 = l.v - on
		l.v = on.move_toward(Vector2.ZERO, 4.5 * dt) + off.move_toward(Vector2.ZERO, 8.5 * dt); l.spin = move_toward(l.spin, 0.0, 3.2 * dt)   # tyres roll on, but grip sideways
		if l.has("rock") and n.get_child_count() > 0 and n.get_child(0) is Node3D:   # it rocks on its springs
			var shell: Node3D = n.get_child(0); l.t += dt
			if not n.has_meta("level"): n.set_meta("level", shell.rotation)
			shell.rotation = n.get_meta("level") + Vector3(0, 0, l.rock * sin(l.t * 11.0) * exp(-l.t * 3.0))
			if l.t > 1.6: shell.rotation = n.get_meta("level"); l.erase("rock")
		if l.v.length() > 2.5 and loose.size() < 7:   # and into the next one along
			for c: Node3D in action.cars:
				if c == n or c == action.car or loose.any(func(o: Dictionary) -> bool: return is_instance_valid(o.node) and o.node == c): continue
				var cp := Vector2(c.global_position.x, c.global_position.z)
				if cp.distance_to(nxt) > 3.4 or (cp - nxt).dot(l.v) <= 0.0: continue
				var k := collide(n, l.v, c, Vector2.ZERO, (cp + nxt) * 0.5); crunch(Vector3((cp.x + nxt.x) * 0.5, 0.8, (cp.y + nxt.y) * 0.5), l.v.length()); hit(c, c.global_position + Vector3(0, 0.8, 0), Vector3(l.v.x, 0, l.v.y).normalized(), l.v.length()); l.v = k.v; l.spin += k.spin; chained += 1; break
		if l.v.length() < 0.05 and absf(l.spin) < 0.05 and not l.has("rock"): loose.erase(l)
	_separate()

## The one rule for every car: no two share the same space, however they got there (knocked, parked, spawned, driven).
## Yours pushes the rest aside. Traffic runs on rails, so against that anything else gives way.
func _separate() -> void:
	var h: Vector3 = action.hero().global_position; var free := []; var fixed := []
	var near := func(n) -> bool: return is_instance_valid(n) and n.get_meta("kind", "") != "boat" and n.global_position.distance_to(h) < 90.0 and n.global_basis.y.y > 0.8 and not flying.any(func(f: Dictionary) -> bool: return f.node == n)
	for n in action.cars + action.cops.map(func(c: Dictionary): return c.node): if near.call(n): free.append(n)
	for c in action.traffic.cars: if near.call(c.node): fixed.append(c.node)
	for i in free.size():
		var a: Node3D = free[i]
		for j in range(i + 1, free.size()):
			var m := apart(a, free[j])
			if m == Vector2.ZERO: continue
			var mine: bool = a == action.car   # yours stays put, the other one gives way
			if not _nudge(free[j] if mine else a, -m if mine else m): _nudge(a if mine else free[j], m if mine else -m)
		for b: Node3D in fixed:
			var m := apart(a, b)
			if m != Vector2.ZERO: _nudge(a, m)

func _nudge(n: Node3D, m: Vector2) -> bool:
	var to := Vector2(n.global_position.x, n.global_position.z) + m
	if action.city.blocked(to) and not action.city.blocked(to - m): return false   # never into a wall, always out of one
	n.global_position = Vector3(to.x, n.global_position.y, to.y); return true

## The shortest move that takes a's box off b's: zero when they're clear of each other.
func apart(a: Node3D, b: Node3D) -> Vector2:
	var d := Vector2(a.global_position.x - b.global_position.x, a.global_position.z - b.global_position.z); var ha := half(a); var hb := half(b)
	if d.length() > Vector2(ha.x, ha.z).length() + Vector2(hb.x, hb.z).length() or absf(a.global_position.y - b.global_position.y) > 2.0: return Vector2.ZERO
	var fa := Vector2(-sin(a.rotation.y), -cos(a.rotation.y)); var fb := Vector2(-sin(b.rotation.y), -cos(b.rotation.y)); var least := INF; var out := Vector2.ZERO
	for x: Vector2 in [fa, fa.orthogonal(), fb, fb.orthogonal()]:
		var gap := ha.z * absf(x.dot(fa)) + ha.x * absf(x.dot(fa.orthogonal())) + hb.z * absf(x.dot(fb)) + hb.x * absf(x.dot(fb.orthogonal())) - absf(d.dot(x))
		if gap <= 0.0: return Vector2.ZERO
		if gap < least: least = gap; out = x * (gap + 0.01) * (1.0 if d.dot(x) >= 0.0 else -1.0)
	return out

func clear() -> void:
	loose.clear(); burning.clear()
	for f in flying: f.body.queue_free()
	flying.clear()
	for h in holes:
		if is_instance_valid(h): h.queue_free()
	holes.clear()
