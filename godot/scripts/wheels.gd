extends Node3D
## Wheels that turn. The car models come with the wheels moulded into the body, so the triangles inside each tyre's
## circle are cut off once per model, hung on a front and a rear axle, and spun by how far the car has rolled.
## In model space the nose is -X, up is Y and the axles run along Z.

## front x, rear x, tyre radius, inner and outer |z| of the tyre, ground height. Measured off the meshes.
const SPEC := {
	"golf": [-1.38, 1.25, 0.325, 0.68, 0.94, 0.0], "lightning": [-1.98, 1.72, 0.425, 0.77, 1.02, 0.0], "sedan": [-0.559, 0.531, 0.135, 0.265, 0.385, -0.308],
	"taxi": [-0.597, 0.544, 0.140, 0.270, 0.385, -0.365],
	"van": [-1.78, 1.72, 0.46, 0.72, 1.02, 0.0],
	"truck": [-1.78, 1.62, 0.45, 0.70, 1.02, 0.0],
}
static var _cache := {}  # source mesh -> [body, front axle, rear axle]
var axles: Array = []
var radius := 0.135
var last := Vector3.INF

static func fit(model: Node3D, kind: String) -> void:
	if not SPEC.has(kind): return
	var s: Array = SPEC[kind]; var w: Node3D = load("res://scripts/wheels.gd").new()
	w.name = "Wheels"; w.radius = s[2]; w.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		var parts := _cut(mi.mesh, s); mi.mesh = parts[0]
		for k in 2:
			if parts[k + 1].get_surface_count() == 0: continue
			var a := MeshInstance3D.new(); a.mesh = parts[k + 1]; a.position = Vector3(s[k], s[5] + s[2], 0.0); w.add_child(a); w.axles.append(a)
	model.add_child(w)

static func _cut(mesh: Mesh, s: Array) -> Array:
	if _cache.has(mesh): return _cache[mesh]
	var out := [ImporterMesh.new(), ImporterMesh.new(), ImporterMesh.new()]
	var hubs := [Vector3.ZERO, Vector3(s[0], s[5] + s[2], 0.0), Vector3(s[1], s[5] + s[2], 0.0)]
	for surf in mesh.get_surface_count():
		var A := mesh.surface_get_arrays(surf)
		var V: PackedVector3Array = A[Mesh.ARRAY_VERTEX]
		var I: PackedInt32Array = A[Mesh.ARRAY_INDEX] if A[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(V.size()))
		var part := PackedByteArray(); part.resize(V.size())
		for i in V.size():
			var v := V[i]
			if absf(v.z) < s[3] or absf(v.z) > s[4]: continue
			for k in [1, 2]:
				if Vector2(v.x - hubs[k].x, v.y - hubs[k].y).length() <= s[2] * 1.03: part[i] = k
		var tris := [[], [], []]
		for t in range(0, I.size(), 3):
			var k: int = part[I[t]]
			if part[I[t + 1]] != k or part[I[t + 2]] != k: k = 0
			tris[k].append(I[t]); tris[k].append(I[t + 1]); tris[k].append(I[t + 2])
		for k in 3:
			if tris[k].is_empty(): continue
			(out[k] as ImporterMesh).add_surface(Mesh.PRIMITIVE_TRIANGLES, _take(A, V.size(), tris[k], hubs[k]), [], {}, mesh.surface_get_material(surf))
	var done: Array = []
	for im: ImporterMesh in out:
		if im.get_surface_count() > 0: im.generate_lods(25.0, 60.0, [])  # the import's far-off versions, made again
		done.append(im.get_mesh() if im.get_surface_count() > 0 else ArrayMesh.new())
	_cache[mesh] = done
	return done

## The surface arrays for just these triangles, moved so `hub` is the origin.
static func _take(A: Array, count: int, tri: Array, hub: Vector3) -> Array:
	var at := {}; var used: Array = []; var index := PackedInt32Array()
	for i in tri:
		if not at.has(i): at[i] = used.size(); used.append(i)
		index.append(at[i])
	var out: Array = []; out.resize(Mesh.ARRAY_MAX)
	for a in Mesh.ARRAY_MAX:
		if a == Mesh.ARRAY_INDEX or A[a] == null or A[a].size() == 0: continue
		var src = A[a]; var step: int = src.size() / count; var dst = src.slice(0, 0)
		for i in used:
			for c in step: dst.append(src[i * step + c])
		if a == Mesh.ARRAY_VERTEX:
			for i in dst.size(): dst[i] -= hub
		out[a] = dst
	out[Mesh.ARRAY_INDEX] = index
	return out

func _process(_dt: float) -> void:
	var model: Node3D = get_parent()
	var p := model.global_position
	var rolled := 0.0 if last == Vector3.INF else (p - last).dot(-model.global_basis.x.normalized())
	last = p
	if rolled == 0.0 or absf(rolled) > 4.0: return  # parked, or put somewhere else
	for a: Node3D in axles: a.rotate_object_local(Vector3.BACK, rolled / (radius * model.global_basis.get_scale().x))
