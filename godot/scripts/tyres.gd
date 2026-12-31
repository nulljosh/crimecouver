extends Node3D
## What the hero's car leaves behind and how its body moves: tyre marks and smoke while it slides, lean in a turn, a dive
## on the brakes. Owned by action.gd, which works out the slide itself in _drive.

const LIE := 0.095       # on top of the road, which is drawn at city.Y_ROAD (0.08) and up
const KEEP := 600          # marks on the road at once, the oldest reused
var marks := MultiMesh.new()
var made := 0              # marks laid so far (QA)
var smoke: CPUParticles3D
var _last := Vector2.INF   # where the last pair went down
var _lean := Vector3.ZERO
var _v := 0.0              # speed a tick ago

func setup(D: Node3D) -> void:
	var q := PlaneMesh.new(); q.size = Vector2(0.2, 1.0)
	var m := StandardMaterial3D.new(); m.albedo_color = Color(0.02, 0.02, 0.022, 0.55); m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; m.roughness = 0.9; m.render_priority = 1; q.material = m
	marks.transform_format = MultiMesh.TRANSFORM_3D; marks.mesh = q; marks.instance_count = KEEP; marks.visible_instance_count = 0
	var mi := MultiMeshInstance3D.new(); mi.multimesh = marks; mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; mi.custom_aabb = AABB(Vector3(-1e5, -5, -1e5), Vector3(2e5, 10, 2e5)); add_child(mi)
	smoke = D._parts(Color(0.82, 0.82, 0.85, 0.22), 1.5, 28, 1.1); smoke.local_coords = false; smoke.emitting = false
	smoke.direction = Vector3.UP; smoke.spread = 60.0; smoke.gravity = Vector3(0, 0.8, 0); smoke.initial_velocity_min = 0.4; smoke.initial_velocity_max = 1.4
	smoke.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX; smoke.emission_box_extents = Vector3(0.8, 0.05, 0.2); add_child(smoke)

## One tick at the wheel. `side`: sideways speed, `locked`: wheels locked by the brakes or handbrake, `wet`: no smoke in the rain.
func tick(car: Node3D, v: float, side: float, turn: float, locked: bool, wet: float, dt: float) -> void:
	var sliding := absf(side) > 1.8 or (locked and absf(v) > 5.0)
	var rear: Vector3 = car.global_position + car.global_basis.z * 1.4
	smoke.global_position = rear + Vector3(0, 0.2, 0); smoke.global_rotation.y = car.rotation.y; smoke.emitting = sliding and wet < 0.4 and Vector2(v, side).length() > 6.0
	var at := Vector2(rear.x, rear.z)
	if not sliding: _last = Vector2.INF
	elif _last == Vector2.INF or _last.distance_to(at) > 6.0: _last = at
	elif _last.distance_to(at) > 0.45:
		var way := at - _last; var mid := (at + _last) * 0.5; var across := Vector2(car.global_basis.x.x, car.global_basis.x.z) * 0.78
		for s in [-1.0, 1.0]:
			var p: Vector2 = mid + across * s
			marks.set_instance_transform(made % KEEP, Transform3D(Basis(Vector3.UP, atan2(-way.x, -way.y)).scaled_local(Vector3(1, 1, way.length() * 1.08)), Vector3(p.x, LIE, p.y)))
			made += 1
		marks.visible_instance_count = mini(made, KEEP); _last = at
	# the body leans out of the turn and dives on the brakes; a few degrees, on the springs
	if car.get_child_count() == 0 or not car.get_child(0) is Node3D: _v = v; return
	var shell: Node3D = car.get_child(0)
	if not car.has_meta("level"): car.set_meta("level", shell.rotation)
	var push := clampf((v - _v) / maxf(dt, 0.001), -14.0, 14.0); _v = v
	_lean = _lean.lerp(Vector3(push * 0.0025, 0, -clampf(turn * v, -18.0, 18.0) * 0.0026), minf(1.0, 7.0 * dt))
	shell.quaternion = Quaternion.from_euler(_lean) * Quaternion.from_euler(car.get_meta("level"))   # in the car's frame: some models are turned round inside it

## Out of the car: it sits level again.
func rest(car: Node3D) -> void:
	smoke.emitting = false; _last = Vector2.INF; _v = 0.0; _lean = Vector3.ZERO
	if is_instance_valid(car) and car.has_meta("level") and car.get_child_count() > 0 and not car.get_meta("wreck", false): (car.get_child(0) as Node3D).rotation = car.get_meta("level")
