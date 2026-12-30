extends Node3D
## The art gallery in the old courthouse: stone walls, the columned front and steps on the Georgia side, copper
## roof and dome. Built on the map's own footprint; `u` runs along the front, `v` toward Georgia Street.

const C := Vector2(-142.0, 43.0)
const K := 0.70710678
const FRONT := 11.0   # u of the portico's middle

var _mats := {}

static func at(u: float, v: float, y: float) -> Vector3: return Vector3(C.x + (u + v) * K, y, C.y + (u - v) * K)

func build(city: Node, poly: PackedVector2Array) -> void:
	var stone := _mat("#cfc8b8"); var base := _mat("#9d978a"); var trim := _mat("#e3ddcf"); var glass := _mat("#1c2630", 0.15); var copper := _mat("#5f9a86", 0.55)
	var coll := PackedVector3Array(); var none := PackedVector3Array()
	var area := 0.0
	for i in poly.size(): area += poly[i].cross(poly[(i + 1) % poly.size()])
	var walls := {base: PackedVector3Array(), stone: PackedVector3Array()}
	for i in poly.size():
		var a := poly[i]; var b := poly[(i + 1) % poly.size()]; var len := a.distance_to(b)
		if len < 0.05: continue
		city._hall_wall(none, coll, a, b, 0.0, 13.0)
		city._wall(walls[base], a, b, 0.0, 3.6); city._wall(walls[stone], a, b, 3.6, 13.0)
		var dir := (b - a) / len; var out := dir.orthogonal() * (1.0 if area > 0.0 else -1.0); var yaw := -dir.angle()
		_box(Vector3((a.x + b.x) * 0.5, 13.3, (a.y + b.y) * 0.5), Vector3(len + 0.6, 0.6, 0.9), trim, yaw)  # cornice
		_box(Vector3((a.x + b.x) * 0.5, 3.6, (a.y + b.y) * 0.5), Vector3(len + 0.3, 0.3, 0.4), trim, yaw)
		var n := int(len / 4.2)
		for w in n:  # a tall window over a small one, a pilaster between
			var p := a + dir * (len * (w + 0.5) / n) + out * 0.05
			_box(Vector3(p.x, 1.8, p.y), Vector3(1.1, 1.3, 0.12), glass, yaw)
			_box(Vector3(p.x, 8.0, p.y), Vector3(1.6, 4.6, 0.12), glass, yaw)
			_box(Vector3(p.x, 10.55, p.y), Vector3(2.1, 0.3, 0.35), trim, yaw)
			var q := a + dir * (len * w / n) + out * 0.12
			_box(Vector3(q.x, 8.0, q.y), Vector3(0.55, 8.6, 0.25), trim, yaw)
	for m in walls: _tris(walls[m], m)
	# a low copper roof: the edges slope up to a flat top set two metres in
	var inner := Geometry2D.offset_polygon(poly, -2.6, Geometry2D.JOIN_MITER)
	_cap(poly, 13.6, copper)
	if not inner.is_empty():
		var top: PackedVector2Array = inner[0]
		_cap(top, 15.0, copper)
		var sides := PackedVector3Array()
		for i in top.size(): city._wall(sides, top[i], top[(i + 1) % top.size()], 13.6, 15.0)
		_tris(sides, copper)
	var body := StaticBody3D.new(); var cs := CollisionShape3D.new(); var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true; shape.set_faces(coll); cs.shape = shape; body.add_child(cs); add_child(body)
	# the front: steps, four columns, a beam with the name, a pediment, and the dome behind
	var yaw := -PI / 4
	for s in 8:
		var y := 3.6 - s * 0.45
		_solid(at(FRONT, 34.6 + s * 0.75, y * 0.5), Vector3(15.0 + s * 0.5, maxf(y, 0.2), 0.8), base, yaw)
	for x: float in [-5.4, -1.9, 1.9, 5.4]:
		var col := CylinderMesh.new(); col.top_radius = 0.55; col.bottom_radius = 0.68; col.height = 8.2; col.radial_segments = 14; col.material = trim
		_add(col, at(FRONT + x, 34.0, 7.9))
		_box(at(FRONT + x, 34.0, 12.2), Vector3(1.6, 0.45, 1.6), trim, yaw)
	_box(at(FRONT, 30.6, 7.9), Vector3(3.2, 8.4, 0.3), glass, yaw)  # the doors
	for x: float in [-3.8, 3.8]: _box(at(FRONT + x, 30.6, 7.9), Vector3(2.2, 6.0, 0.3), glass, yaw)
	_box(at(FRONT, 32.0, 13.1), Vector3(15.0, 1.5, 5.6), trim, yaw)
	var ped := PrismMesh.new(); ped.size = Vector3(15.6, 3.2, 5.6); ped.material = stone
	_add(ped, at(FRONT, 32.0, 15.45)).rotation.y = yaw
	_box(at(FRONT, 27.0, 15.6), Vector3(14.0, 4.4, 5.0), stone, yaw)  # the attic behind
	var drum := CylinderMesh.new(); drum.top_radius = 5.2; drum.bottom_radius = 5.6; drum.height = 3.0; drum.material = stone
	_add(drum, at(FRONT, 21.0, 18.4))
	var dome := SphereMesh.new(); dome.radius = 5.2; dome.height = 4.6; dome.is_hemisphere = true; dome.material = copper
	_add(dome, at(FRONT, 21.0, 19.9))
	var tip := CylinderMesh.new(); tip.top_radius = 0.05; tip.bottom_radius = 0.6; tip.height = 2.2; tip.material = copper
	_add(tip, at(FRONT, 21.0, 25.4))
	var name_ := Label3D.new(); name_.font = load("res://assets/Seawall.ttf"); name_.text = "ART GALLERY"; name_.font_size = 100; name_.pixel_size = 0.009; name_.modulate = Color("#4a463c"); name_.outline_size = 0; name_.double_sided = false
	name_.position = at(FRONT, 34.85, 13.1); name_.rotation.y = 3.0 * PI / 4.0; add_child(name_)
	# the Robson side: a smaller porch of its own
	for x: float in [-4.6, -1.6, 1.6, 4.6]:
		var col := CylinderMesh.new(); col.top_radius = 0.45; col.bottom_radius = 0.55; col.height = 7.4; col.radial_segments = 12; col.material = trim
		_add(col, at(-4.0 + x, -57.4, 7.3))
	for s in 6: _solid(at(-4.0, -58.6 - s * 0.7, (3.6 - s * 0.6) * 0.5), Vector3(11.0 + s * 0.4, maxf(3.6 - s * 0.6, 0.2), 0.75), base, yaw)
	_box(at(-4.0, -56.9, 11.6), Vector3(12.0, 1.3, 2.6), trim, yaw)
	var rp := PrismMesh.new(); rp.size = Vector3(12.4, 2.4, 2.6); rp.material = stone
	_add(rp, at(-4.0, -56.9, 13.45)).rotation.y = yaw
	_box(at(-4.0, -56.25, 7.6), Vector3(5.0, 6.0, 0.15), _mat("#1f6f74"), yaw)
	# the show banners on the wings, and two stone lions' plinths by the steps
	var hues := [["#7a2f3b", "#d9a441"], ["#1f4a63", "#e8e2d2"]]
	for i in 2:
		var u: float = FRONT + (-19.0 if i == 0 else 19.0)
		_box(at(u, 29.35, 8.0), Vector3(9.0, 5.6, 0.15), _mat(hues[i][0]), yaw)
		_box(at(u - 1.4, 29.45, 8.4), Vector3(3.4, 3.4, 0.15), _mat(hues[i][1]), yaw)
		var lu: float = FRONT + (-9.5 if i == 0 else 9.5)
		_solid(at(lu, 37.5, 0.9), Vector3(1.8, 1.8, 3.2), trim, yaw)
		_box(at(lu, 37.6, 2.3), Vector3(1.1, 1.0, 2.2), base, yaw)
		var head := SphereMesh.new(); head.radius = 0.62; head.height = 1.24; head.material = base
		_add(head, at(lu, 38.7, 3.1))

func _mat(hex: String, rough := 0.85) -> StandardMaterial3D:
	if not _mats.has(hex):
		var m := StandardMaterial3D.new(); m.albedo_color = Color(hex); m.roughness = rough; m.cull_mode = BaseMaterial3D.CULL_DISABLED; _mats[hex] = m
	return _mats[hex]

func _add(mesh: Mesh, pos: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new(); mi.mesh = mesh; mi.position = pos; add_child(mi); return mi

func _box(pos: Vector3, size: Vector3, mat: Material, yaw: float) -> void:
	var bm := BoxMesh.new(); bm.size = size; bm.material = mat; _add(bm, pos).rotation.y = yaw

func _solid(pos: Vector3, size: Vector3, mat: Material, yaw: float) -> void:
	_box(pos, size, mat, yaw)
	var sb := StaticBody3D.new(); var cs := CollisionShape3D.new(); var bx := BoxShape3D.new(); bx.size = size; cs.shape = bx; sb.add_child(cs); sb.position = pos; sb.rotation.y = yaw; add_child(sb)

func _tris(v: PackedVector3Array, mat: Material) -> void:
	if v.is_empty(): return
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for p in v: st.add_vertex(p)
	st.generate_normals(); st.set_material(mat)
	var mi := MeshInstance3D.new(); mi.mesh = st.commit(); add_child(mi)

func _cap(poly: PackedVector2Array, y: float, mat: Material) -> void:
	var idx := Geometry2D.triangulate_polygon(poly); var v := PackedVector3Array()
	for i in idx: v.append(Vector3(poly[i].x, y, poly[i].y))
	_tris(v, mat)
