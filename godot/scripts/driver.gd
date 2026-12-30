extends RefCounted
## People in cars. There is no sitting clip, so the walker and hero models are sat down by turning their bones, and the
## driver's door is cut out of the body and hinged for as long as someone is getting in or out.
## Everything here is in the car node's space: forward is -z, the driver is on -x, y is up from the road.

const Aim := preload("res://scripts/aim.gd")
const SEAT := {"sedan": 0.1, "taxi": 0.1, "golf": 0.05, "lightning": 0.35, "truck": 0.45, "van": 1.25}  # hips, metres ahead of the middle
const DOOR_OPEN := 1.15   # radians

## A copy of a person to sit in a car: no clips, no gun. Hats and hair come along.
static func figure(src: Node3D) -> Node3D:
	var f: Node3D = src.duplicate()
	for n in f.find_children("*", "AnimationPlayer", true, false) + f.find_children("*", "SkeletonModifier3D", true, false):
		n.get_parent().remove_child(n); n.free()
	var sk: Skeleton3D = f.find_children("*", "Skeleton3D", true, false)[0]
	for a in sk.find_children("*", "BoneAttachment3D", false, false):
		if sk.get_bone_name(a.bone_idx).to_lower() == "righthand": a.visible = false
	f.transform = Transform3D.IDENTITY; f.visible = true; f.name = "Driver"
	var to := Transform3D.IDENTITY; var n: Node = sk
	while n != f: to = (n as Node3D).transform * to; n = n.get_parent()
	f.set_meta("skel", sk); f.set_meta("to", to)
	for mi in f.find_children("*", "MeshInstance3D", true, false): mi.visibility_range_end = 90.0
	return f

## k 0 = standing, 1 = sat at the wheel. duck bends him forward to clear the roof on the way in.
static func pose(f: Node3D, k: float, duck := 0.0) -> void:
	var sk: Skeleton3D = f.get_meta("skel"); sk.reset_bone_poses()
	var inv: Basis = (f.get_meta("to") as Transform3D).basis.inverse()
	var to := func(stand: Vector3, sat: Vector3) -> Vector3: return (inv * stand.lerp(sat, k)).normalized()
	if duck > 0.01: Aim._point(sk, "Spine02", "Spine01", (inv * Vector3(0, 1, duck)).normalized())
	for side: Array in [["Left", 1.0], ["Right", -1.0]]:  # the models face +z, so their left is +x
		var s: String = side[0]; var x: float = side[1]
		Aim._point(sk, s + "Arm", s + "ForeArm", to.call(Vector3(x * 0.15, -1, 0), Vector3(x * 0.2, -0.65, 0.75)))
		Aim._point(sk, s + "ForeArm", s + "Hand", to.call(Vector3(x * 0.05, -1, 0.1), Vector3(-x * 0.12, 0.05, 1)))
		Aim._point(sk, s + "UpLeg", s + "Leg", to.call(Vector3(0, -1, 0), Vector3(x * 0.08, -0.05, 1)))
		Aim._point(sk, s + "Leg", s + "Foot", to.call(Vector3(0, -1, 0), Vector3(0, -1, 0.45)))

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

## Where the figure's origin goes to have its hips in a seat (seat -1 the driver's, 1 the passenger's).
static func seat_at(car: Node3D, f: Node3D, action: Node, seat := -1.0) -> Vector3:
	var b := box(car, action); pose(f, 1.0)
	var sk: Skeleton3D = f.get_meta("skel"); var to: Transform3D = f.get_meta("to")
	var hips: Vector3 = to * sk.get_bone_global_pose(sk.find_bone("Hips")).origin
	var head: Vector3 = to * sk.get_bone_global_pose(sk.find_bone("head_end")).origin
	var hip_y := maxf(b.end.y - 0.12 - (head.y - hips.y) * f.scale.y, b.position.y + 0.35)  # the head just under the roof
	var at := Vector3(b.get_center().x + seat * b.size.x * 0.2, hip_y, b.get_center().z - float(SEAT.get(car.get_meta("kind", "sedan"), 0.1)))
	return at - Basis(Vector3.UP, PI) * (hips * f.scale.y)

## Put a figure (made by figure()) in a car, sat down.
static func sit(car: Node3D, f: Node3D, action: Node, seat := -1.0) -> void:
	if f.get_parent() == null: car.add_child(f)
	f.rotation = Vector3(0, PI, 0); f.position = seat_at(car, f, action, seat)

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
	var front: float = mid.z - float(SEAT.get(car.get_meta("kind", "sedan"), 0.1)) - 0.65
	var hinge := Node3D.new(); hinge.position = Vector3(b.position.x + 0.04, 0.0, front); car.add_child(hinge)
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
