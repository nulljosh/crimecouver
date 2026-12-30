extends RefCounted
## The trees' meshes, built once and drawn by the thousand (props.gd). A street maple is a trunk with limbs reaching to
## fifteen clumps of leaf cards; a fir is a mast with whorls of drooping boughs. leaves.gdshader draws the cards.
const LEAVES := preload("res://assets/leaves.webp")
const BARK := preload("res://assets/bark.jpg")
const MID := Vector3(0, 1.5, 0)     # the crown's centre: every card is lit as if on a ball round it
const TRUNK_TO_CROWN := 1.9         # props.gd sets the trunk 1.3 m up and the crown 3.2 m

static func clumps() -> Array:  # [centre, radius], in the crown's space
	var r := RandomNumberGenerator.new(); r.seed = 7; var out := [[Vector3(0, 1.35, 0), 1.05], [Vector3(0.1, 3.05, -0.1), 0.85]]
	for k in 7: out.append([Vector3(cos(k * TAU / 7.0 + r.randf() * 0.4), 0, sin(k * TAU / 7.0)) * r.randf_range(1.25, 1.55) + Vector3(0, r.randf_range(0.35, 1.05), 0), r.randf_range(0.78, 0.98)])
	for k in 5: out.append([Vector3(cos(k * TAU / 5.0 + 0.5), 0, sin(k * TAU / 5.0 + 0.5)) * r.randf_range(0.75, 1.05) + Vector3(0, r.randf_range(1.9, 2.5), 0), r.randf_range(0.75, 0.95)])
	return out

static func _leaf_mat(fir := false) -> ShaderMaterial:
	var m := ShaderMaterial.new(); m.shader = preload("res://scripts/leaves.gdshader"); m.set_shader_parameter("tex", LEAVES); m.set_shader_parameter("fir", 1.0 if fir else 0.0); return m

static func _bark_mat(shy: float) -> ShaderMaterial:
	var m := ShaderMaterial.new(); m.shader = preload("res://scripts/bark.gdshader"); m.set_shader_parameter("tex", BARK); m.set_shader_parameter("shy", shy); return m

## One card: corners a b c d go round, cell is its picture's corner in the sheet, up its way to the light.
static func _card(st: SurfaceTool, q: Array, cell: Vector2, nn: Array, deep: float, own: float) -> void:
	var uv := [Vector2(0, 0.5), Vector2(0.5, 0.5), Vector2(0.5, 0), Vector2(0, 0)]
	for i in [0, 1, 2, 0, 2, 3]: st.set_uv(cell + uv[i]); st.set_uv2(Vector2(deep, own)); st.set_normal(nn[i]); st.add_vertex(q[i])

## `low` is the same crown in a sixth of the cards, for far away.
static func crown(low := false) -> ArrayMesh:
	var r := RandomNumberGenerator.new(); r.seed = 11; var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for c: Array in clumps():
		var n := 4 if low else 25
		for i in n:
			var y := 1.0 - 2.0 * (i + 0.5) / n; var a := i * 2.39996 + r.randf(); var out := Vector3(cos(a) * sqrt(1.0 - y * y), y, sin(a) * sqrt(1.0 - y * y))  # evenly round the clump
			var p: Vector3 = c[0] + out * float(c[1]) * (0.45 if low else r.randf_range(0.45, 0.95)); var half := (1.0 if low else r.randf_range(0.40, 0.56))
			var face := (out + Vector3(r.randf_range(-1, 1), r.randf_range(-0.4, 1), r.randf_range(-1, 1)) * 0.6).normalized()
			var side := face.cross(Vector3.UP if absf(face.y) < 0.9 else Vector3.RIGHT).normalized().rotated(face, r.randf() * TAU); var up := face.cross(side)
			var q := [p - side * half - up * half, p + side * half - up * half, p + side * half + up * half, p - side * half + up * half]
			var deep := clampf(((p - MID) * Vector3(1, 1.15, 1)).length() / 2.1, 0.0, 1.0) * lerpf(0.72, 1.0, clampf((p.y + 0.4) / 2.4, 0.0, 1.0))
			_card(st, q, Vector2(0.5 * (i % 2), 0.0), q.map(func(v: Vector3) -> Vector3: return ((v - MID).normalized() + (v - (c[0] as Vector3)).normalized() * 0.55).normalized()), deep, r.randf())
	st.set_material(_leaf_mat()); return st.commit()

## The shrub in a sidewalk planter (props.PLANTER): leaf cards over a box 1.4 m long, from the rim up.
static func bush() -> ArrayMesh:
	var r := RandomNumberGenerator.new(); r.seed = 2; var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_color(Color(0.3, 0.8, 0.0))  # leaves.gdshader's plain green: no MultiMesh colour here
	for i in 64:
		var p := Vector3(r.randf_range(-0.62, 0.62), 0.0, r.randf_range(-0.24, 0.24)); var tall := 0.42 + 0.16 * sin(p.x * 5.0); p.y = 0.58 + tall * sqrt(r.randf()); var half := r.randf_range(0.13, 0.20)
		var out := Vector3(p.x * 0.8, (p.y - 0.6) * 1.6, p.z * 3.0).normalized(); var face := (out + Vector3(r.randf_range(-1, 1), r.randf_range(-0.2, 1), r.randf_range(-1, 1)) * 0.7).normalized()
		var side := face.cross(Vector3.UP if absf(face.y) < 0.9 else Vector3.RIGHT).normalized().rotated(face, r.randf() * TAU) * half; var up := face.cross(side)
		_card(st, [p - side - up, p + side - up, p + side + up, p - side + up], Vector2(0.5 * (i % 2), 0.0), [out, out, out, out], clampf((p.y - 0.5) / 0.55, 0.15, 1.0), r.randf())
	st.set_material(_leaf_mat()); return st.commit()

## A tapering tube through the points, bark running along it.
static func _limb(st: SurfaceTool, pts: Array, r0: float, r1: float, sides := 7) -> void:
	var rings := []; var run := 0.0
	for i in pts.size():
		var d: Vector3 = ((pts[mini(i + 1, pts.size() - 1)] as Vector3) - (pts[maxi(i - 1, 0)] as Vector3)).normalized()
		var s := d.cross(Vector3.RIGHT if absf(d.x) < 0.8 else Vector3.FORWARD).normalized(); var t := d.cross(s); var rad := lerpf(r0, r1, float(i) / (pts.size() - 1))
		if i > 0: run += (pts[i] as Vector3).distance_to(pts[i - 1])
		var ring := []
		for k in sides + 1: var a := k * TAU / sides; var o := s * cos(a) + t * sin(a); ring.append([pts[i] + o * rad, o, Vector2(float(k) / sides * maxf(1.0, roundf(r0 * 8.0)), run * 0.8)])
		rings.append(ring)
	for i in rings.size() - 1:
		for k in sides:
			for v: Array in [rings[i][k], rings[i][k + 1], rings[i + 1][k + 1], rings[i][k], rings[i + 1][k + 1], rings[i + 1][k]]: st.set_uv(v[2]); st.set_normal(v[1]); st.add_vertex(v[0])

static func trunk() -> ArrayMesh:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES); var fork := Vector3(0.05, 1.15, 0.02); var r := RandomNumberGenerator.new(); r.seed = 3
	_limb(st, [Vector3(0, -1.32, 0), Vector3(0.0, -1.1, 0.0), Vector3(0.03, 0.0, -0.02), fork], 0.21, 0.13, 9)
	for c: Array in clumps():
		var to: Vector3 = (c[0] as Vector3) + Vector3(0, TRUNK_TO_CROWN, 0); var from := fork - Vector3(0, r.randf() * 0.35, 0)
		_limb(st, [from, from.lerp(to, 0.45) + Vector3(0, r.randf_range(0.05, 0.3), 0) + Vector3(r.randf_range(-0.12, 0.12), 0, r.randf_range(-0.12, 0.12)), to], 0.075, 0.02, 5)
	st.set_material(_bark_mat(2.4)); return st.commit()

## A Douglas fir, about 14 m tall at scale 1.
static func fir() -> ArrayMesh:
	var r := RandomNumberGenerator.new(); r.seed = 5; var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES); const TOP := 14.0; const WHORLS := 17
	for w in WHORLS:
		var f := float(w) / (WHORLS - 1); var y := lerpf(1.7, TOP - 0.5, pow(f, 0.9)); var reach := lerpf(3.1, 0.55, pow(f, 0.85)) * r.randf_range(0.88, 1.08); var n := 7 if f < 0.5 else (6 if f < 0.8 else 4)
		for k in n:
			var a := (k + r.randf_range(-0.2, 0.2)) * TAU / n + w * 1.1; var tilt := lerpf(-0.42, 0.75, pow(f, 2.2)) + r.randf_range(-0.1, 0.1)  # low boughs droop, the top reaches up
			var d := Vector3(cos(a) * cos(tilt), sin(tilt), sin(a) * cos(tilt)); var side := Vector3(-sin(a), 0, cos(a)).rotated(d, r.randf_range(-0.5, 0.5)) * reach * 0.5; var foot := Vector3(0, y, 0)
			var tip := foot + d * reach; var up := (Vector3(cos(a), 0.9, sin(a)) * 0.8).normalized()
			_card(st, [foot + side, tip + side, tip - side, foot - side], Vector2(0.5 * (k % 2), 0.5), [(up - d * 0.4).normalized(), up, up, (up - d * 0.4).normalized()], 0.85 * lerpf(0.75, 1.0, f), r.randf())
	st.set_material(_leaf_mat(true)); var m := st.commit()
	var tr := SurfaceTool.new(); tr.begin(Mesh.PRIMITIVE_TRIANGLES); _limb(tr, [Vector3(0, -0.1, 0), Vector3(0, 6, 0), Vector3(0, TOP, 0)], 0.27, 0.03, 6); tr.set_material(_bark_mat(0.0)); return tr.commit(m)
