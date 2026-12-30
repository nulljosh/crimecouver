extends Node3D
## The Orchard Store: the glass corner of the mall block at Howe and Georgia, walk-in, with a door you can smash.
## Our own design and mark (three little orchard trees); no real company's logo.

const AT := Vector2(9.0, 15.0)                        # inside the footprint the map draws for it (downtown metres)
const LOT := [Vector2(0, 3), Vector2(18, 3), Vector2(18, 28), Vector2(0, 28)]
const DOOR := Vector2(0.0, 15.0)                      # middle of the doorway, in the Howe Street face
const DOOR_W := 3.6
const TABLES := [Vector2(5.5, 9.5), Vector2(12.0, 9.5), Vector2(5.5, 21.0), Vector2(12.0, 21.0)]
const TOP := 8.2                                      # glass up to here, steel above

var intact := true
var pane: StaticBody3D
var prompt: Label3D

func build(city: Node, h: float) -> void:
	var glass := PackedVector3Array(); var coll := PackedVector3Array(); var inner := PackedVector3Array()
	var a: Vector2 = LOT[0]; var b: Vector2 = LOT[1]; var c: Vector2 = LOT[2]; var d: Vector2 = LOT[3]
	var g0 := Vector2(0, DOOR.y - DOOR_W * 0.5); var g1 := Vector2(0, DOOR.y + DOOR_W * 0.5)
	city._hall_wall(glass, coll, a, b, 0.0, TOP)      # Georgia face
	city._hall_wall(glass, coll, a, g0, 0.0, TOP)     # Howe face, either side of the door
	city._hall_wall(glass, coll, g1, d, 0.0, TOP)
	city._hall_wall(glass, coll, g0, g1, 3.6, TOP)    # over the door
	city._hall_wall(inner, coll, b + Vector2(-0.05, 0), c + Vector2(-0.05, -0.05), 0.0, h)
	city._hall_wall(inner, coll, c + Vector2(-0.05, -0.05), d + Vector2(0, -0.05), 0.0, h)
	_tris(inner, _mat(Color("#e9e7e2"), 0.8))
	_tris(glass, _glass())
	var body := StaticBody3D.new(); var cs := CollisionShape3D.new(); var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true; shape.set_faces(coll); cs.shape = shape; body.add_child(cs); add_child(body)
	# floor, ceiling, roof, and the steel: posts every three metres, a rail at the first floor, a deep band on top
	_box(Vector3(9, 0.03, 15.5), Vector3(18, 0.04, 25), _mat(Color("#cfccc6"), 0.25))
	_box(Vector3(9, TOP, 15.5), Vector3(18, 0.1, 25), _mat(Color("#f4f3ef"), 0.9))
	_box(Vector3(9, h, 15.5), Vector3(18.3, 0.25, 25.3), _mat(Color("#3b4046"), 0.7))
	var steel := _mat(Color("#2e3338"), 0.35); steel.metallic = 0.8
	for x in range(0, 19, 3): _box(Vector3(x, TOP * 0.5, 3.0), Vector3(0.12, TOP, 0.14), steel)
	for z: float in [3.0, 6.0, 9.0, 12.0, DOOR.y - DOOR_W * 0.5, DOOR.y + DOOR_W * 0.5, 19.5, 22.5, 25.5, 28.0]: _box(Vector3(0, TOP * 0.5, z), Vector3(0.14, TOP, 0.12), steel)
	for y: float in [3.6, TOP]:
		_box(Vector3(9, y, 3.0), Vector3(18, 0.1, 0.16), steel); _box(Vector3(0, y, 15.5), Vector3(0.16, 0.1, 25), steel)
	_box(Vector3(9, (TOP + h) * 0.5, 3.0), Vector3(18.2, h - TOP, 0.3), steel)
	_box(Vector3(0, (TOP + h) * 0.5, 15.5), Vector3(0.3, h - TOP, 25.2), steel)
	# the lid: a thin flat roof reaching out past the glass on both street sides
	var roof := _mat(Color("#d9dce0"), 0.3); roof.metallic = 0.7
	_box(Vector3(7.6, h + 0.45, 13.9), Vector3(20.8, 0.35, 28.2), roof)
	# light: strips in the ceiling and two warm lamps
	var strip := _glow(Color("#fff6e6"), 2.2)
	for x: float in [4.0, 9.0, 14.0]: _box(Vector3(x, TOP - 0.08, 15.5), Vector3(0.35, 0.05, 21.0), strip)
	for z: float in [9.0, 21.0]:
		var l := OmniLight3D.new(); l.light_color = Color("#fff0da"); l.light_energy = 1.6; l.omni_range = 13.0; l.position = Vector3(9, 5.5, z); add_child(l)
	# long pale wood tables with laptops and phones lit up on them
	var wood := _mat(Color("#c79f6e"), 0.45); var metal := _mat(Color("#b9bec4"), 0.3); metal.metallic = 0.9
	var screens := [_glow(Color("#6fb7ff"), 1.3), _glow(Color("#ff9a7a"), 1.3), _glow(Color("#9be88f"), 1.3), _glow(Color("#d6a4ff"), 1.3)]
	for i in TABLES.size():
		var t: Vector2 = TABLES[i]
		_solid(Vector3(t.x, 0.86, t.y), Vector3(1.4, 0.1, 4.2), wood)
		for e: float in [-1.7, 1.7]: _box(Vector3(t.x, 0.41, t.y + e), Vector3(1.2, 0.82, 0.12), wood)
		for k in 4:
			var z := t.y - 1.5 + k
			for side: float in [-0.36, 0.36]:
				_box(Vector3(t.x + side, 0.925, z), Vector3(0.34, 0.02, 0.46), metal)
				var lid := _box(Vector3(t.x + side * 0.42, 1.07, z), Vector3(0.015, 0.3, 0.46), screens[(i + k) % 4]); lid.rotation.z = 0.22 * signf(side)
			_box(Vector3(t.x, 0.92, z + 0.45), Vector3(0.16, 0.012, 0.09), screens[(i + k + 1) % 4])
	# the back wall: one big screen, and shelves of white boxes either side
	_box(Vector3(17.85, 3.4, 15.5), Vector3(0.08, 3.4, 8.0), _glow(Color("#3f6fd8"), 0.9))
	_box(Vector3(17.8, 2.9, 15.5), Vector3(0.06, 1.2, 5.0), _glow(Color("#ffb45e"), 1.0))
	var carton := _mat(Color("#f7f7f5"), 0.6)
	for z0: float in [5.0, 22.0]:
		for y in 4:
			_box(Vector3(17.65, 0.9 + y * 0.75, z0 + 2.0), Vector3(0.4, 0.06, 4.4), wood)
			for k in 5: _box(Vector3(17.65, 1.1 + y * 0.75, z0 + 0.3 + k * 0.85), Vector3(0.3, 0.34, 0.62), carton)
	# the name over the door and on the Georgia face: three trees, then the word
	_sign(Vector3(-0.35, 5.4, DOOR.y), -PI / 2)
	_sign(Vector3(9.0, 5.4, 2.65), PI)
	_hang_door()
	prompt = Label3D.new(); prompt.font = load("res://assets/Seawall.ttf"); prompt.text = "E   BREAK IN"; prompt.font_size = 56; prompt.pixel_size = 0.006
	prompt.billboard = BaseMaterial3D.BILLBOARD_ENABLED; prompt.outline_size = 14; prompt.position = Vector3(-0.9, 2.3, DOOR.y); prompt.visible = false; add_child(prompt)

## Two glass leaves that hold until somebody breaks them.
func _hang_door() -> void:
	var steel := _mat(Color("#2e3338"), 0.35); steel.metallic = 0.8; intact = true
	pane = StaticBody3D.new(); pane.set_meta("smash", self); pane.position = Vector3(0, 1.8, DOOR.y); add_child(pane)
	var ps := CollisionShape3D.new(); var bx := BoxShape3D.new(); bx.size = Vector3(0.12, 3.6, DOOR_W); ps.shape = bx; pane.add_child(ps)
	for k: float in [-1.0, 1.0]:
		var leaf := MeshInstance3D.new(); var lm := BoxMesh.new(); lm.size = Vector3(0.04, 3.5, DOOR_W * 0.5 - 0.08); lm.material = _glass(0.3); leaf.mesh = lm; leaf.position.z = k * DOOR_W * 0.25; pane.add_child(leaf)
		var bar := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = Vector3(0.1, 1.1, 0.06); bm.material = steel; bar.mesh = bm; bar.position = Vector3(-0.08, -0.6, k * 0.2); pane.add_child(bar)

## In reach of the door from the street.
func at_door(p: Vector3) -> bool: return intact and Vector2(p.x - DOOR.x, p.z - DOOR.y).length() < 2.6

## A round through the doorway?
func in_door(p: Vector3) -> bool: return intact and absf(p.x - DOOR.x) < 0.4 and absf(p.z - DOOR.y) < DOOR_W * 0.5 and p.y < 3.7

func smash() -> void:
	if not intact: return
	intact = false; prompt.visible = false; pane.queue_free()

## Locks up again once the hero is well away, so it can be done again.
func relock(hero: Vector3) -> void:
	if not intact and Vector2(hero.x - DOOR.x, hero.z - DOOR.y).length() > 150.0: _hang_door()

func _sign(at: Vector3, yaw: float) -> void:
	var n := Node3D.new(); n.position = at; n.rotation.y = yaw; add_child(n)
	var leaf := _glow(Color("#7ed957"), 1.4); var trunk := _glow(Color("#ffffff"), 1.2)
	for i in 3:
		var crown := MeshInstance3D.new(); var s := SphereMesh.new(); s.radius = 0.3 if i == 1 else 0.24; s.height = s.radius * 2.0; s.material = leaf; crown.mesh = s
		crown.position = Vector3(-2.9 + i * 0.55, 0.22 if i == 1 else 0.12, 0); crown.scale.z = 0.25; n.add_child(crown)
		var stem := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = Vector3(0.07, 0.42, 0.05); bm.material = trunk; stem.mesh = bm; stem.position = Vector3(-2.9 + i * 0.55, -0.24, 0); n.add_child(stem)
	var lb := Label3D.new(); lb.font = load("res://assets/Seawall.ttf"); lb.text = "ORCHARD"; lb.font_size = 160; lb.pixel_size = 0.006; lb.modulate = Color.WHITE; lb.outline_size = 0; lb.position = Vector3(0.8, 0, 0); lb.double_sided = false; n.add_child(lb)

func _mat(col: Color, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new(); m.albedo_color = col; m.roughness = rough; m.cull_mode = BaseMaterial3D.CULL_DISABLED; return m

func _glass(alpha := 0.14) -> StandardMaterial3D:
	var m := _mat(Color(0.72, 0.85, 0.95, alpha), 0.04); m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; m.metallic = 0.4; return m

func _glow(col: Color, energy: float) -> StandardMaterial3D:
	var m := _mat(col, 0.5); m.emission_enabled = true; m.emission = col; m.emission_energy_multiplier = energy; return m

func _box(at: Vector3, size: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = size; bm.material = mat; mi.mesh = bm; mi.position = at; add_child(mi); return mi

func _solid(at: Vector3, size: Vector3, mat: Material) -> void:
	_box(at, size, mat)
	var sb := StaticBody3D.new(); var cs := CollisionShape3D.new(); var bx := BoxShape3D.new(); bx.size = size; cs.shape = bx; sb.add_child(cs); sb.position = at; add_child(sb)

func _tris(v: PackedVector3Array, mat: Material) -> void:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for p in v: st.add_vertex(p)
	st.generate_normals(); st.set_material(mat)
	var mi := MeshInstance3D.new(); mi.mesh = st.commit(); add_child(mi)
