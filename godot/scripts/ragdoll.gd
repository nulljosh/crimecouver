extends SkeletonModifier3D
## A body going down: its joints as points held together by sticks, falling under gravity (Verlet, after Jakobsen).
## Where and how hard it was hit decides how it falls, so no two go down alike.
## ponytail: our own 17 points, not PhysicalBone3D, which wants unit-scale skeletons and tuning joint by joint. No
## self-collision and no joint limits past a few spacing rules; go to PhysicalBone3D if limbs through limbs shows.

const NAMES := {
	"hips": ["Hips", "Bip01 Pelvis"], "chest": ["Spine2", "Spine", "Spine1", "Bip01 Spine2", "Bip01 Spine1"], "neck": ["Neck", "neck", "Bip01 Neck"], "head": ["Head", "Bip01 Head"],
	"ls": ["LeftArm", "Bip01 L UpperArm"], "le": ["LeftForeArm", "Bip01 L Forearm"], "lw": ["LeftHand", "Bip01 L Hand"],
	"rs": ["RightArm", "Bip01 R UpperArm"], "re": ["RightForeArm", "Bip01 R Forearm"], "rw": ["RightHand", "Bip01 R Hand"],
	"lh": ["LeftUpLeg", "Bip01 L Thigh"], "lk": ["LeftLeg", "Bip01 L Calf"], "lf": ["LeftFoot", "Bip01 L Foot"],
	"rh": ["RightUpLeg", "Bip01 R Thigh"], "rk": ["RightLeg", "Bip01 R Calf"], "rf": ["RightFoot", "Bip01 R Foot"]}
const STIFF := [["hips", "chest"], ["chest", "head"], ["chest", "ls"], ["chest", "rs"], ["ls", "rs"], ["hips", "lh"], ["hips", "rh"], ["lh", "rh"],
	["chest", "lh"], ["chest", "rh"], ["ls", "hips"], ["rs", "hips"], ["chest", "neck"],
	["ls", "le"], ["le", "lw"], ["rs", "re"], ["re", "rw"], ["lh", "lk"], ["lk", "lf"], ["rh", "rk"], ["rk", "rf"]]
# never closer than this share of where they started: limbs don't fold flat, the head stays off the belly, legs stay apart
const APART := [["lh", "lf", 0.5], ["rh", "rf", 0.5], ["ls", "lw", 0.45], ["rs", "rw", 0.45], ["head", "hips", 0.85], ["lk", "rk", 0.7], ["lf", "rf", 0.6], ["lw", "chest", 0.2], ["rw", "chest", 0.2]]

var at := {}      # joint -> world position
var was := {}     # and a step ago: the difference is its speed
var ground := 0.0
var city: Node
var age := 0.0
var walls := false
var _bone := {}
var _sticks := []   # [a, b, length, push_only]
var _left := 0.0
var _torso0: Basis
var _ribs0: Basis
var _hips0: Basis
var _chest0: Basis

## Lets the body under `n` go, moving at `vel` where it was hit (`hit` metres up). Null if its rig can't (the caller
## keeps its old fall).
static func drop(n: Node3D, vel: Vector3, hit: float, town: Node) -> SkeletonModifier3D:
	var found := n.find_children("*", "Skeleton3D", true, false)
	if found.is_empty() or not n.is_inside_tree(): return null
	var sk: Skeleton3D = found[0]
	var doll = load("res://scripts/ragdoll.gd").new()
	for k in NAMES:
		for name in NAMES[k]:
			if sk.find_bone(name) >= 0: doll._bone[k] = sk.find_bone(name); break
		if not doll._bone.has(k): doll.free(); return null
	for a in n.find_children("*", "AnimationPlayer", true, false): a.pause()
	for c in n.get_children(): if c.has_meta("kit"): c.queue_free()  # it hung in the air where they had stood
	doll.city = town
	doll._start(sk, vel, hit)
	sk.add_child(doll)
	return doll

## Hit again while down: it jumps where the round lands.
func shove(vel: Vector3) -> void:
	age = 0.0
	for k in at: was[k] -= (vel * randf_range(0.3, 0.9) + Vector3(0, randf_range(0.2, 1.2), 0)) / 60.0

## Back on their feet where the body lies: `clip` is a get-up animation, started under the hips.
func get_up(n: Node3D, ap: AnimationPlayer, clip := "", speed := 1.0) -> void:
	var sk := get_skeleton(); var lie: Vector3 = at.hips
	var f: Vector3 = (at.lf + at.rf) * 0.5 - at.head
	active = false; queue_free()
	if not ap: return
	if clip == "" or not ap.has_animation(clip): ap.play(); return
	n.rotation.y = atan2(f.x, f.z)
	ap.get_animation(clip).loop_mode = Animation.LOOP_NONE; ap.play(clip, 0.0, speed); ap.advance(0.0)
	var now: Vector3 = sk.global_transform * sk.get_bone_global_pose(_bone.hips).origin
	n.global_position += Vector3(lie.x - now.x, 0, lie.z - now.z)
	n.reset_physics_interpolation()

func _start(sk: Skeleton3D, vel: Vector3, hit: float) -> void:
	var thrown := vel.length() > 6.0
	vel = vel.limit_length(16.0)
	var spin := vel.cross(Vector3.UP).normalized() * randf_range(-2.0, 2.0)   # some twist round as they go
	var back := -Vector3(vel.x, 0, vel.z).normalized()
	for k in _bone: at[k] = sk.global_transform * sk.get_bone_global_pose(_bone[k]).origin
	ground = minf(at.lf.y, at.rf.y) - 0.08
	walls = city != null and not city.blocked(Vector2(at.hips.x, at.hips.z))
	for k in at:
		var q: Vector3 = at[k]
		var near := clampf(1.0 - absf(q.y - ground - hit) / 1.1, 0.0, 1.0)
		var v := vel * (0.7 + 0.6 * near if thrown else 0.25 + 1.1 * near)
		v += Vector3(randf_range(-0.6, 0.6), randf_range(-0.3, 0.5), randf_range(-0.6, 0.6))
		if not thrown:
			if k in ["lf", "rf"]: v *= 0.15                                   # feet were planted
			elif k in ["lk", "rk"]: v = back * randf_range(0.8, 1.8)          # knees give way
			elif k == "ls": v += spin
			elif k == "rs": v -= spin
		if k in ["le", "lw", "re", "rw"]:   # arms go wherever they go: across the chest, over the head, under him
			v += Vector3(randf_range(-3.5, 3.5), randf_range(-1.5, 2.5), randf_range(-3.5, 3.5))
		elif k in ["lk", "rk"]: v += Vector3(randf_range(-1.5, 1.5), randf_range(0.0, 2.0), randf_range(-1.5, 1.5))   # a knee stays up
		was[k] = q - v / 60.0
	for s in STIFF: _sticks.append([s[0], s[1], (at[s[0]] as Vector3).distance_to(at[s[1]]), false])
	for s in APART: _sticks.append([s[0], s[1], (at[s[0]] as Vector3).distance_to(at[s[1]]) * s[2], true])
	var inv := sk.global_transform.affine_inverse()
	_torso0 = _frame(inv, "hips", "chest", "lh", "rh"); _ribs0 = _frame(inv, "hips", "chest", "ls", "rs")
	_hips0 = sk.get_bone_global_pose(_bone.hips).basis; _chest0 = sk.get_bone_global_pose(_bone.chest).basis

## One sixtieth of a second.
func step() -> void:
	age += 1.0 / 60.0
	for k in at:
		var v: Vector3 = (at[k] - was[k]) * 0.985
		was[k] = at[k]; at[k] += v + Vector3(0, -13.0 / 3600.0, 0)
	for pass_no in 6:
		for s in _sticks:
			var d: Vector3 = at[s[1]] - at[s[0]]; var len := d.length()
			if len < 0.0001 or (s[3] and len >= s[2]): continue
			var fix: Vector3 = d * (0.5 * (len - float(s[2])) / len)
			at[s[0]] += fix; at[s[1]] -= fix
		for k in at:
			if at[k].y < _floor(k): at[k].y = _floor(k)
	for k in at:
		if at[k].y <= _floor(k) + 0.001:   # the road grips, and nothing bounces
			var v: Vector3 = at[k] - was[k]; was[k] = at[k] - Vector3(v.x, 0, v.z) * 0.8
		if walls and is_instance_valid(city) and city.blocked(Vector2(at[k].x, at[k].z)): at[k].x = was[k].x; at[k].z = was[k].z

func _floor(k: String) -> float:
	return ground + (0.11 if k in ["hips", "chest", "head"] else 0.07)

func _frame(inv: Transform3D, low: String, high: String, left: String, right: String) -> Basis:
	var y: Vector3 = (inv * (at[high] as Vector3) - inv * (at[low] as Vector3)).normalized()
	var x: Vector3 = inv * (at[right] as Vector3) - inv * (at[left] as Vector3)
	x = (x - y * x.dot(y)).normalized()
	return Basis(x, y, x.cross(y))

func _point(sk: Skeleton3D, bone: int, tip: int, dir: Vector3) -> void:
	var g := sk.get_bone_global_pose(bone); var now := sk.get_bone_global_pose(tip).origin - g.origin
	if now.length() < 0.000001 or dir.length() < 0.000001: return
	g.basis = Basis(Quaternion(now.normalized(), dir.normalized())) * g.basis; sk.set_bone_global_pose(bone, g)

func _process_modification_with_delta(dt: float) -> void:
	var sk := get_skeleton()
	if not sk: return
	if age < 5.0:   # settled by then: the pose is just held
		_left = minf(_left + dt, 0.1)
		while _left >= 1.0 / 60.0: _left -= 1.0 / 60.0; step()
	var inv := sk.global_transform.affine_inverse()
	var g := sk.get_bone_global_pose(_bone.hips)
	g.basis = _frame(inv, "hips", "chest", "lh", "rh") * _torso0.transposed() * _hips0; g.origin = inv * (at.hips as Vector3)
	sk.set_bone_global_pose(_bone.hips, g)
	var c := sk.get_bone_global_pose(_bone.chest)
	c.basis = _frame(inv, "hips", "chest", "ls", "rs") * _ribs0.transposed() * _chest0
	sk.set_bone_global_pose(_bone.chest, c)
	for s in [["neck", "head", "chest", "head"], ["ls", "le", "ls", "le"], ["le", "lw", "le", "lw"], ["rs", "re", "rs", "re"], ["re", "rw", "re", "rw"],
			["lh", "lk", "lh", "lk"], ["lk", "lf", "lk", "lf"], ["rh", "rk", "rh", "rk"], ["rk", "rf", "rk", "rf"]]:
		_point(sk, _bone[s[0]], _bone[s[1]], inv * (at[s[3]] as Vector3) - inv * (at[s[2]] as Vector3))
