extends RefCounted
## People in cars. There is no sitting clip, so the walker and hero models are sat down by turning their bones, and the
## driver's door is cut out of the body and hinged for as long as someone is getting in or out.
## Everything here is in the car node's space: forward is -z, the driver is on -x, y is up from the road.

const Aim := preload("res://scripts/aim.gd")
## The middle of each steering wheel, in the model's own units (tools/glass.py and rides.py put them there).
const WHEEL := {"sedan": Vector3(-0.25, 0.115, 0.13), "truck": Vector3(-1.12, 1.28, 0.42), "van": Vector3(-1.62, 1.45, 0.45), "golf": Vector3(-0.66, 1.03, 0.40), "lightning": Vector3(-1.0, 1.47, 0.40)}
const DOOR_OPEN := 1.15   # radians
const T := 2.48           # seconds of the climb in; climbing out plays it backwards
static var _shapes := {}   # per kind of car: [roof over the driver, the door's skin]

## A copy of a person to sit in a car: no clips, no gun. Hats and hair come along.
static func figure(src: Node3D) -> Node3D:
	for n in src.find_children("@*", "", true, false): n.name = String(n.name).replace("@", "_")   # duplicate() loses a node Godot named itself: hats went missing
	var f: Node3D = src.duplicate()
	for n in f.find_children("*", "AnimationPlayer", true, false) + f.find_children("*", "SkeletonModifier3D", true, false):
		n.get_parent().remove_child(n); n.free()
	var sk: Skeleton3D = f.find_children("*", "Skeleton3D", true, false)[0]
	for a in sk.find_children("*", "BoneAttachment3D", false, false):
		if sk.get_bone_name(a.bone_idx).to_lower() == "righthand": a.visible = false
	f.transform = Transform3D.IDENTITY.scaled(src.scale); f.visible = true; f.name = "Driver"
	f.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF  # posed per frame: smoothing between physics ticks made it judder
	var to := Transform3D.IDENTITY; var n: Node = sk
	while n != f: to = (n as Node3D).transform * to; n = n.get_parent()
	f.set_meta("skel", sk); f.set_meta("to", to)
	for mi in f.find_children("*", "MeshInstance3D", true, false): mi.visibility_range_end = 90.0
	return f

## Every mesh of the car itself: dents and paint stay off whoever is sat in it.
static func bodywork(car: Node) -> Array:
	return car.find_children("*", "MeshInstance3D", true, false).filter(func(m: Node) -> bool:
		var p: Node = m.get_parent()
		while p != car:
			if p.name == &"Driver" or p.name == &"Passenger": return false
			p = p.get_parent()
		return true)

## The car body model under a car node, and its box in the car node's space.
static func body(car: Node3D) -> Node3D:
	for c in car.get_children():
		if c is Node3D and c.get_node_or_null("Wheels"): return c
	return null

static func box(car: Node3D, action: Node) -> AABB:
	var m := body(car)
	if m == null: return AABB(Vector3(-0.95, 0.0, -2.3), Vector3(1.9, 1.45, 4.6))
	return m.transform * (action.car_box(m) as AABB)

## The car's measurements: the wheel, where the driver's hips go, the roof over them and the door's hinge line.
static func geom(car: Node3D, action: Node) -> Dictionary:
	if car.has_meta("geom"): return car.get_meta("geom")
	var b := box(car, action); var m := body(car); var kind: String = car.get_meta("kind", "sedan")
	var w := Vector3(b.get_center().x - b.size.x * 0.19, b.position.y + b.size.y * 0.66, b.get_center().z - 0.55)
	if m != null and WHEEL.has(kind): w = m.transform * (WHEEL[kind] as Vector3)
	var seat := Vector3(w.x, w.y - 0.3, w.z + 0.48); var front := seat.z - 0.62
	if not _shapes.has(kind):  # the box's top is a taxi sign or a roof rail, and its side is a mirror: feel for the real body
		var up := _hit(car, m, Vector3(seat.x, b.end.y + 1.0, seat.z), Vector3.DOWN)
		var in_ := _hit(car, m, Vector3(b.position.x - 1.0, clampf(b.position.y + b.size.y * 0.55, 0.8, 1.1), front + 0.84), Vector3.RIGHT)
		_shapes[kind] = [b.end.y + 1.0 - up if up < INF else b.end.y, b.position.x - 1.0 + in_ if in_ < INF else b.position.x + 0.12, _sill(car, m, seat.z - 0.5, b.position.y)]
	var g := {"box": b, "wheel": w, "seat": seat, "roof": _shapes[kind][0], "xe": _shapes[kind][1], "sill": _shapes[kind][2], "front": front}
	car.set_meta("geom", g)
	return g

## The bottom edge of the body beside the pedals: his shoes stay above it.
static func _sill(car: Node3D, m: Node3D, z: float, least: float) -> float:
	var low := INF
	for mi: MeshInstance3D in (m.find_children("*", "MeshInstance3D", true, false) if m != null else []):
		if _under_wheels(mi, m): continue
		var t: Transform3D = mi.transform; var p: Node = mi.get_parent()
		while p != car: t = (p as Node3D).transform * t; p = p.get_parent()
		for s in mi.mesh.get_surface_count():
			for v: Vector3 in t * (mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX] as PackedVector3Array):
				if absf(v.z - z) < 0.6: low = minf(low, v.y)
	return low if low < 0.6 else least

## How far a ray from `from` travels before it meets the body (car space), or INF.
static func _hit(car: Node3D, m: Node3D, from: Vector3, dir: Vector3) -> float:
	var near := INF
	for mi: MeshInstance3D in (m.find_children("*", "MeshInstance3D", true, false) if m != null else []):
		if _under_wheels(mi, m): continue
		var t: Transform3D = mi.transform; var p: Node = mi.get_parent()
		while p != car: t = (p as Node3D).transform * t; p = p.get_parent()
		for s in mi.mesh.get_surface_count():
			var A: Array = mi.mesh.surface_get_arrays(s)
			var V: PackedVector3Array = t * (A[Mesh.ARRAY_VERTEX] as PackedVector3Array)
			var I: PackedInt32Array = A[Mesh.ARRAY_INDEX] if A[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(V.size()))
			for i in range(0, I.size(), 3):
				var at = Geometry3D.ray_intersects_triangle(from, dir, V[I[i]], V[I[i + 1]], V[I[i + 2]])
				if at != null: near = minf(near, from.distance_to(at))
	return near

## Where he stands to open the door (and ends up after getting out), on the road.
static func stand(car: Node3D, action: Node) -> Vector3:
	var g := geom(car, action)
	return car.to_global(Vector3(float(g.xe) - 0.42, 0.0, float(g.front) + 1.38))

## The points to walk to reach that spot from `from`: round the back of the car when he's on the far side.
static func approach(car: Node3D, action: Node, from: Vector3) -> Array:
	var b: AABB = geom(car, action).box; var at := car.to_local(from); var path: Array = []
	if at.x > b.position.x - 0.2 and at.z < b.end.z + 0.3:
		if at.x > b.get_center().x: path.append(car.to_global(Vector3(b.end.x + 0.55, 0.0, b.end.z + 0.55)))
		path.append(car.to_global(Vector3(b.position.x - 0.55, 0.0, b.end.z + 0.55)))
	path.append(stand(car, action))
	return path

## How far the door is open at t.
static func door_at(t: float) -> float: return smoothstep(0.22, 0.75, t) - smoothstep(1.85, 2.18, t)

## The key poses for this person at this car: [t, hips, facing, lean, left foot, right foot, left hand, right hand].
static func plan(car: Node3D, f: Node3D, action: Node) -> Dictionary:
	var g := geom(car, action); var b: AABB = g.box
	var sk: Skeleton3D = f.get_meta("skel"); sk.reset_bone_poses()
	var to: Transform3D = f.get_meta("to"); var s: float = f.scale.x
	var bone := func(n: String) -> Vector3: return (to * sk.get_bone_global_pose(sk.find_bone(n)).origin) * s
	var hips0: Vector3 = bone.call("Hips"); var H := hips0.y; var ankle: float = (bone.call("LeftFoot") as Vector3).y
	var torso: float = (bone.call("head_end") as Vector3).y - H
	var S: Vector3 = g.seat; S.y = maxf(minf(S.y, float(g.roof) - torso - 0.06), b.position.y + 0.3)
	var low := clampf(float(g.roof) - torso * 0.78 - 0.07, S.y, H)  # the highest his hips can pass under the roof edge
	var fl := maxf(maxf(S.y - 0.4, b.position.y + 0.24), float(g.sill) + ankle + 0.04); var xe: float = g.xe; var fr: float = g.front; var W: Vector3 = g.wheel
	var A := Vector3(xe - 0.42, H, fr + 1.38); var B := Vector3(xe - 0.36, H - 0.03, S.z + 0.12)
	var by := func(at: Vector3, yaw: float, v: Vector3) -> Vector3: return at + Basis(Vector3.UP, yaw) * v  # v: x his left, z ahead of him
	var foot := func(at: Vector3, yaw: float, x: float) -> Vector3: var p: Vector3 = by.call(at, yaw, Vector3(x, 0, 0.02)); p.y = ankle; return p
	var side := func(at: Vector3, yaw: float, x: float) -> Vector3: return by.call(at, yaw, Vector3(x, -0.06, 0.05))  # a hand hanging
	var grip := func(open: float, inset: float) -> Vector3:  # a point near the door's back edge, `inset` in from its hinge line
		var turn := Basis(Vector3.UP, -open * DOOR_OPEN)
		return Vector3(xe, clampf(b.position.y + b.size.y * 0.6, 0.85, 1.15), fr) + turn * Vector3(inset, 0.0, 0.84)
	var handle := func(open: float) -> Vector3: return grip.call(open, -0.03)  # outside
	var pull := func(t: float) -> Vector3: return grip.call(door_at(t), 0.3)  # inside, and it goes shut with the door
	var wl := W + Vector3(-0.15, 0.02, 0.04); var wr := W + Vector3(0.15, 0.02, 0.04)
	var in_rf := Vector3(S.x + 0.1, fl, S.z - 0.5); var in_lf := Vector3(S.x - 0.12, fl, S.z - 0.5)
	var keys := [
		[0.00, A, PI, 0.0, foot.call(A, PI, 0.11), foot.call(A, PI, -0.11), side.call(A, PI, 0.24), side.call(A, PI, -0.24)],
		[0.22, A, PI - 0.3, 0.12, foot.call(A, PI - 0.3, 0.11), foot.call(A, PI - 0.3, -0.11), side.call(A, PI - 0.3, 0.24), handle.call(0.0)],
		[0.62, A + Vector3(-0.06, 0, 0.06), PI - 0.2, 0.05, foot.call(A, PI - 0.2, 0.13), foot.call(A, PI - 0.2, -0.11), side.call(A, PI - 0.2, 0.26), handle.call(0.65)],
		[0.95, B, PI - 0.1, 0.18, Vector3(xe - 0.45, ankle, S.z + 0.2), Vector3(xe - 0.14, fl + 0.22, S.z - 0.08), pull.call(0.95) + Vector3(0, 0.1, -0.1), Vector3(xe + 0.1, float(g.roof) - 0.05, S.z - 0.05)],
		[1.28, Vector3(xe + 0.02, minf(lerpf(H, S.y, 0.6), low), S.z + 0.08), PI, 0.75, Vector3(xe - 0.38, ankle, S.z + 0.08), in_rf + Vector3(0, 0.02, 0.05), Vector3(xe - 0.05, S.y + 0.2, S.z - 0.1), wr],
		[1.60, S, PI, 0.12, Vector3(xe - 0.3, ankle + 0.04, S.z - 0.04), in_rf, pull.call(1.6), wr],
		[1.86, S, PI, 0.1, Vector3(xe + 0.03, fl + 0.28, S.z - 0.22), in_rf, pull.call(1.86), wr],
		[2.02, S, PI, 0.09, in_lf.lerp(Vector3(xe + 0.03, fl + 0.2, S.z - 0.3), 0.3), in_rf, pull.call(2.02), wr],
		[2.2, S, PI, 0.08, in_lf, in_rf, pull.call(2.2), wr],
		[T, S, PI, 0.06, in_lf, in_rf, wl, wr]]
	var p := {"keys": keys, "hips0": hips0, "seat": S, "floor": fl}
	f.set_meta("plan", p)
	return p

## Pose him as he is t seconds into the climb, eased through the keys so nothing stops and starts.
static func pose_at(f: Node3D, t: float) -> void:
	var K: Array = f.get_meta("plan").keys; var i := 0
	while i < K.size() - 2 and t > float(K[i + 1][0]): i += 1
	var a: Array = K[i]; var b: Array = K[i + 1]; var pre: Array = K[maxi(i - 1, 0)]; var post: Array = K[mini(i + 2, K.size() - 1)]
	var span: float = float(b[0]) - float(a[0]); var w := clampf((t - float(a[0])) / span, 0.0, 1.0)
	var t0: float = float(pre[0]) - float(a[0]) if i > 0 else -span
	var t1: float = float(post[0]) - float(a[0]) if i + 2 < K.size() else span * 2.0
	var at: Array = []
	for c in range(1, 8):
		if c == 2: at.append(cubic_interpolate_angle_in_time(a[c], b[c], pre[c], post[c], w, span, t0, t1))
		elif c == 3: at.append(maxf(0.0, cubic_interpolate_in_time(a[c], b[c], pre[c], post[c], w, span, t0, t1)))
		elif (a[c] as Vector3).is_equal_approx(b[c]): at.append(a[c])  # planted stays planted
		else:
			var v: Vector3 = (a[c] as Vector3).cubic_interpolate_in_time(b[c], pre[c], post[c], w, span, t0, t1)
			if c == 4 or c == 5: v.y = maxf(v.y, minf(a[c].y, b[c].y))  # no dipping through the road or the sill
			at.append(v)
	_apply(f, at[0], at[1], at[2], at[3], at[4], at[5], at[6])

static func _apply(f: Node3D, hips: Vector3, yaw: float, lean: float, lf: Vector3, rf: Vector3, lh: Vector3, rh: Vector3) -> void:
	var sk: Skeleton3D = f.get_meta("skel"); sk.reset_bone_poses()
	var to: Transform3D = f.get_meta("to"); var turn := Basis(Vector3.UP, yaw)
	f.transform = Transform3D(turn.scaled(f.scale), hips - turn * (f.get_meta("plan").hips0 as Vector3))
	var inv := (f.transform * to).affine_inverse()
	if lean > 0.01:
		_tip(sk, to, "Spine02", "Spine01", lean); _tip(sk, to, "neck", "Head", -lean * 0.6)  # bends at the waist, eyes stay up
	for limb: Array in [["Left", 1.0, lf, lh], ["Right", -1.0, rf, rh]]:  # the models face +z, so their left is +x
		var s: String = limb[0]; var x: float = limb[1]
		_reach(sk, s + "UpLeg", s + "Leg", s + "Foot", inv * (limb[2] as Vector3), inv.basis * (turn * Vector3(x * 0.25, 0.15, 1.0)))
		var foot := sk.find_bone(s + "Foot"); var up := sk.get_bone_parent(foot)
		sk.set_bone_pose_rotation(foot, (sk.get_bone_global_pose(up).basis.orthonormalized().inverse() * sk.get_bone_global_rest(foot).basis.orthonormalized()).get_rotation_quaternion())  # sole flat
		_reach(sk, s + "Arm", s + "ForeArm", s + "Hand", inv * (limb[3] as Vector3), inv.basis * (turn * Vector3(x * 0.6, -0.6, -0.6)))

## Lean the line from a bone to its child forward by `angle` radians.
static func _tip(sk: Skeleton3D, to: Transform3D, bone: String, child: String, angle: float) -> void:
	var cur := to.basis * (sk.get_bone_global_pose(sk.find_bone(child)).origin - sk.get_bone_global_pose(sk.find_bone(bone)).origin)
	Aim._point(sk, bone, child, (to.basis.inverse() * (Basis(Vector3.RIGHT, angle) * cur.normalized())).normalized())

## Two bones reaching for a point (skeleton space), the middle joint bent toward `pole`.
static func _reach(sk: Skeleton3D, upper: String, lower: String, end: String, target: Vector3, pole: Vector3) -> void:
	var a := sk.find_bone(upper); var b := sk.find_bone(lower); var c := sk.find_bone(end)
	if a < 0 or b < 0 or c < 0: return
	var from := sk.get_bone_global_pose(a).origin
	var l1 := sk.get_bone_global_pose(b).origin.distance_to(from); var l2 := sk.get_bone_global_pose(c).origin.distance_to(sk.get_bone_global_pose(b).origin)
	var n := (target - from).normalized()
	var d := clampf(from.distance_to(target), absf(l1 - l2) + l1 * 0.02, (l1 + l2) * 0.999)
	var out := (pole - n * pole.dot(n)).normalized()
	var cs := clampf((l1 * l1 + d * d - l2 * l2) / (2.0 * l1 * d), -1.0, 1.0)
	Aim._point(sk, upper, lower, (n * cs + out * sqrt(1.0 - cs * cs)).normalized())
	Aim._point(sk, lower, end, (from + n * d - sk.get_bone_global_pose(b).origin).normalized())

## Put a figure (made by figure()) in a car, sat down: -1 at the wheel, 1 beside the driver with his hands in his lap.
static func sit(car: Node3D, f: Node3D, action: Node, seat := -1.0) -> void:
	if f.get_parent() == null: car.add_child(f)
	var p := plan(car, f, action)
	if seat < 0.0: pose_at(f, T); return
	var S: Vector3 = p.seat; var h := Vector3(-S.x, S.y, S.z); var fl: float = p.floor
	_apply(f, h, PI, 0.06, Vector3(h.x - 0.12, fl, h.z - 0.45), Vector3(h.x + 0.12, fl, h.z - 0.45), h + Vector3(-0.14, 0.14, -0.3), h + Vector3(0.14, 0.14, -0.3))

static func unseat(car: Node3D) -> void:
	for n in ["Driver", "Passenger"]:
		var f := car.get_node_or_null(n)
		if f: car.remove_child(f); f.queue_free()

## Swing the driver's door: 0 shut (the body goes back as it was), 1 wide open.
static func door(car: Node3D, action: Node, open: float) -> void:
	var cut: Dictionary = car.get_meta("door") if car.has_meta("door") else {}
	if open <= 0.001:
		if cut.is_empty(): return
		for was: Array in cut.was:
			var mi: MeshInstance3D = was[0]
			if not is_instance_valid(mi): continue
			mi.mesh = was[1]
			for i in was[2].size(): mi.set_surface_override_material(i, was[2][i])
		cut.hinge.queue_free(); car.remove_meta("door"); return
	if cut.is_empty(): cut = _cut(car, action)
	if not cut.is_empty(): cut.hinge.rotation.y = -DOOR_OPEN * open

static func _cut(car: Node3D, action: Node) -> Dictionary:
	var m := body(car)
	if m == null or car.get_meta("kind", "") == "boat": return {}
	var b := box(car, action); var mid := b.get_center()
	var front: float = geom(car, action).front
	var hinge := Node3D.new(); hinge.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF; hinge.position = Vector3(float(geom(car, action).xe), 0.0, front); car.add_child(hinge)
	var was: Array = []
	var edges: Array = [Plane(Vector3(0, 0, 1), front), Plane(Vector3(0, 0, -1), -(front + 1.15)), Plane(Vector3(0, 1, 0), b.position.y + b.size.y * 0.2), Plane(Vector3(0, -1, 0), -(b.end.y - 0.07))]  # each faces into the door
	for mi: MeshInstance3D in m.find_children("*", "MeshInstance3D", true, false):
		var t: Transform3D = mi.transform; var p: Node = mi.get_parent()
		while p != car: t = (p as Node3D).transform * t; p = p.get_parent()
		if _under_wheels(mi, m): continue
		var stay := ArrayMesh.new(); var leaf := ArrayMesh.new()
		for s in mi.mesh.get_surface_count():
			var A: Array = mi.mesh.surface_get_arrays(s)
			var V: PackedVector3Array = A[Mesh.ARRAY_VERTEX]
			var I: PackedInt32Array = A[Mesh.ARRAY_INDEX] if A[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(V.size()))
			var keep := PackedInt32Array(); var swing := PackedInt32Array(); var made: Array = []
			for i in range(0, I.size(), 3):
				var tri := [I[i], I[i + 1], I[i + 2]]
				var P := PackedVector3Array([t * V[tri[0]], t * V[tri[1]], t * V[tri[2]]])
				if maxf(P[0].x, maxf(P[1].x, P[2].x)) > mid.x - b.size.x * 0.25 or (P[0].x + P[1].x + P[2].x) / 3.0 > mid.x - b.size.x * 0.34 or edges.any(func(e: Plane) -> bool: return e.distance_to(P[0]) < 0.0 and e.distance_to(P[1]) < 0.0 and e.distance_to(P[2]) < 0.0):
					keep.append_array(PackedInt32Array(tri))  # not the driver's side, or wholly outside the door
				elif edges.all(func(e: Plane) -> bool: return e.distance_to(P[0]) >= 0.0 and e.distance_to(P[1]) >= 0.0 and e.distance_to(P[2]) >= 0.0):
					swing.append_array(PackedInt32Array(tri))
				else:  # it crosses the door's edge: slice it, so the door comes out clean and nothing long comes with it
					var poly: Array = [Vector3(1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, 1)]  # as weights of the three corners
					for e: Plane in edges:
						var cut := _split(poly, P, e)
						_fan(cut[1], tri, V.size(), made, keep); poly = cut[0]
					_fan(poly, tri, V.size(), made, swing)
			if not made.is_empty():
				for a in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TANGENT, Mesh.ARRAY_COLOR, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2]:
					if A[a] == null or A[a].size() == 0: continue
					var src = A[a]; var step: int = src.size() / V.size(); var dst = src.duplicate()
					for nv: Array in made:
						var w: Vector3 = nv[1]
						for k in step:
							var v = src[nv[0][0] * step + k] * w.x + src[nv[0][1] * step + k] * w.y + src[nv[0][2] * step + k] * w.z
							dst.append((v as Vector3).normalized() if a == Mesh.ARRAY_NORMAL else v)
					A[a] = dst
			var mat: Material = mi.get_active_material(s)
			for pair: Array in [[stay, keep, mat], [leaf, swing, mat]]:
				if (pair[1] as PackedInt32Array).is_empty(): continue
				var out := A.duplicate(); out[Mesh.ARRAY_INDEX] = pair[1]
				var into: ArrayMesh = pair[0]; into.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out)
				var use: Material = pair[2]
				if into == leaf and use is BaseMaterial3D: use = use.duplicate(); (use as BaseMaterial3D).cull_mode = BaseMaterial3D.CULL_DISABLED  # its inside shows once it's open
				into.surface_set_material(into.get_surface_count() - 1, use)
		if leaf.get_surface_count() == 0: continue
		var over: Array = []
		for s in mi.get_surface_override_material_count(): over.append(mi.get_surface_override_material(s))
		was.append([mi, mi.mesh, over])
		for s in over.size(): mi.set_surface_override_material(s, null)
		mi.mesh = stay
		var d := MeshInstance3D.new(); d.mesh = leaf; hinge.add_child(d); d.transform = Transform3D(Basis.IDENTITY, -hinge.position) * t
	if was.is_empty(): hinge.queue_free(); return {}
	var cut := {"hinge": hinge, "was": was}; car.set_meta("door", cut)
	return cut

## A flat shape split by a plane: [the part on its front, the part behind].
static func _split(poly: Array, P: PackedVector3Array, e: Plane) -> Array:
	var front: Array = []; var back: Array = []
	for i in poly.size():
		var a: Vector3 = poly[i]; var b: Vector3 = poly[(i + 1) % poly.size()]
		var fa := e.distance_to(P[0] * a.x + P[1] * a.y + P[2] * a.z); var fb := e.distance_to(P[0] * b.x + P[1] * b.y + P[2] * b.z)
		(front if fa >= 0.0 else back).append(a)
		if (fa >= 0.0) != (fb >= 0.0):
			var m := a.lerp(b, fa / (fa - fb)); front.append(m); back.append(m)
	return [front, back]

## New corners for a sliced shape, added after the mesh's own `count`.
static func _fan(poly: Array, tri: Array, count: int, made: Array, into: PackedInt32Array) -> void:
	for k in range(1, poly.size() - 1):
		for w: Vector3 in [poly[0], poly[k], poly[k + 1]]:
			into.append(count + made.size()); made.append([tri, w])

static func _under_wheels(n: Node, top: Node) -> bool:
	while n != top:
		if n.name == &"Wheels": return true
		n = n.get_parent()
	return false
