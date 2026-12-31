extends SkeletonModifier3D
## Hands and feet sent where they're needed, over whatever clip is playing: every kind of punch, a kick, and hauling
## someone out of a car. Points are in the person's own space: x their left, y up from the road, z ahead, in metres.
## There is one jab in the clip library, so the rest of the blows are these.

const Driver := preload("res://scripts/driver.gd")
const GUARD := {"L": Vector3(0.14, 1.38, 0.32), "R": Vector3(-0.14, 1.38, 0.28)}
## name: [which limb, twist of the shoulders, [wind up, hit, past it], seconds, clip to use instead]
const BLOWS := {
	"cross": ["L", -0.55, [Vector3(0.22, 1.35, 0.1), Vector3(0.0, 1.52, 0.78), Vector3(-0.05, 1.45, 0.6)], 0.40],
	"hook": ["R", 0.8, [Vector3(-0.5, 1.4, 0.05), Vector3(-0.02, 1.55, 0.55), Vector3(0.35, 1.45, 0.4)], 0.44],
	"lhook": ["L", -0.8, [Vector3(0.5, 1.4, 0.05), Vector3(0.02, 1.52, 0.55), Vector3(-0.35, 1.42, 0.4)], 0.44],
	"body": ["R", 0.5, [Vector3(-0.3, 1.0, 0.0), Vector3(-0.02, 1.08, 0.68), Vector3(0.05, 1.1, 0.5)], 0.42],
	"uppercut": ["R", 0.6, [Vector3(-0.22, 0.85, 0.15), Vector3(-0.02, 1.62, 0.45), Vector3(0.02, 1.85, 0.35)], 0.60],
	"overhand": ["R", 0.9, [Vector3(-0.35, 1.75, -0.15), Vector3(0.0, 1.5, 0.75), Vector3(0.2, 1.1, 0.55)], 0.62],
	"kick": ["F", -0.25, [Vector3(-0.1, 0.55, 0.25), Vector3(-0.03, 0.98, 0.95), Vector3(-0.08, 0.5, 0.45)], 0.66],
}
var who: Node3D            # the person: feet at its origin, facing +z once `turn` is taken off
var turn := 0.0
var blow := ""
var t := 0.0
var hold := []             # world points for the left and right hand while grabbing, or empty

static func on(person: Node3D, model: Node3D, turned := 0.0) -> SkeletonModifier3D:
	var sk: Array = model.find_children("*", "Skeleton3D", true, false)
	if sk.is_empty(): return null
	for c in sk[0].get_children(): if c.get_script() == load("res://scripts/arms.gd"): return c
	var a: SkeletonModifier3D = load("res://scripts/arms.gd").new(); a.who = person; a.turn = turned; a.set_meta("model", model); a.active = false; sk[0].add_child(a); return a

func swing(kind: String) -> float:
	blow = kind; t = 0.0; active = true; return BLOWS[kind][3]

func _process(dt: float) -> void:
	if blow == "": return
	t += dt / float(BLOWS[blow][3])
	if t >= 1.0: blow = ""; active = not hold.is_empty()

## Where the striking hand or foot is at t (0 to 1): back, through, past, home.
static func path(kind: String, at: float) -> Vector3:
	var b: Array = BLOWS[kind]; var p: Array = b[2]; var home: Vector3 = Vector3(-0.1, 0.1, 0.0) if b[0] == "F" else GUARD[b[0]]
	at = maxf(at, 0.0)
	if at < 0.22: return home.lerp(p[0], ease(at / 0.22, -1.6))
	if at < 0.42: return (p[0] as Vector3).lerp(p[1], ease((at - 0.22) / 0.20, 2.0))
	if at < 0.60: return (p[1] as Vector3).lerp(p[2], ease((at - 0.42) / 0.18, 0.6))
	return (p[2] as Vector3).lerp(home, ease((at - 0.60) / 0.40, -1.8))

func _process_modification_with_delta(_dt: float) -> void:
	var sk := get_skeleton()
	if sk == null or not is_instance_valid(who): return
	var yaw: float = (get_meta("model") as Node3D).global_rotation.y - turn; var face := Basis(Vector3.UP, yaw)
	var inv := sk.global_transform.affine_inverse(); var feet := who.global_position; var size := who.global_transform.basis.y.length()
	var world := func(v: Vector3) -> Vector3: return inv * (feet + face * (v * size))
	var way := func(v: Vector3) -> Vector3: return (inv.basis * (face * v)).normalized()
	var arm := func(s: String, to: Vector3) -> void:
		var x := 1.0 if s == "Left" else -1.0
		Driver._reach(sk, s + "Arm", s + "ForeArm", s + "Hand", to, way.call(Vector3(x * 0.7, -0.6, -0.4)))
	if blow != "":
		var b: Array = BLOWS[blow]; var w := sin(PI * clampf(t * 1.25, 0.0, 1.0))
		var spine := sk.find_bone("Spine01")
		if spine >= 0:  # the shoulders go with it
			var up := sk.get_bone_parent(spine); var pg := sk.get_bone_global_pose(up).basis.orthonormalized() if up >= 0 else Basis.IDENTITY
			var axis: Vector3 = way.call(Vector3.UP); var g := sk.get_bone_global_pose(spine).basis.orthonormalized()
			sk.set_bone_pose_rotation(spine, (pg.inverse() * Basis(axis, float(b[1]) * w * (1.0 if t > 0.25 else -0.5)) * g).get_rotation_quaternion())
		var hit := path(blow, t)
		if b[0] == "F":
			Driver._reach(sk, "RightUpLeg", "RightLeg", "RightFoot", world.call(hit), way.call(Vector3(-0.1, 0.6, 1.0)))
			arm.call("Left", world.call(GUARD.L)); arm.call("Right", world.call(GUARD.R))
		else:
			arm.call("Left", world.call(hit if b[0] == "L" else GUARD.L)); arm.call("Right", world.call(hit if b[0] == "R" else GUARD.R))
	elif not hold.is_empty():
		arm.call("Left", inv * (hold[0] as Vector3)); arm.call("Right", inv * (hold[1] as Vector3))
