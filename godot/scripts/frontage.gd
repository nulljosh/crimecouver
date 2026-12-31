extends Node3D
## Street fronts hung on the walls that look over three real streets: Granville's neon blade signs, Robson's shop
## awnings and the glass front of Pacific Centre. Joke names only. Each piece is built with local x running into the wall.

const NEON := ["ORPHAN", "VAGUE", "PROXY", "THE COMMODE", "PIZZA", "KARAOKE", "TATTOO", "RECORDS", "PAWN", "LIVE"]
const SHOPS := ["ARITZILLA", "LULU LEMONADE", "THE GAP TOOTH", "ROOTS CANAL", "H & WHY", "SEPHORIA", "BUBBLE TROUBLE", "FOOT LOCKUP", "ZARATHUSTRA", "SAJE ADVICE"]
const COLS := ["#ff2e88", "#27e0ff", "#ffd23f", "#7dff6a", "#ff6a2e", "#b86bff"]
const CLOTH := ["#7a1f2b", "#1f4b3f", "#22345c", "#2b2b2f", "#8a5a1e", "#b5b1a6"]
## kind: [street, [lat, lon] from, to, metres between]
const RUNS := {
	"neon": ["Granville Street", Vector2(49.2826, -123.1196), Vector2(49.2776, -123.1260), 17.0],
	"shop": ["Robson Street", Vector2(49.2850, -123.1262), Vector2(49.2817, -123.1202), 10.0],
	"mall": ["Granville Street", Vector2(49.2840, -123.1168), Vector2(49.2826, -123.1190), 6.0]}
const KEEP_OFF := Rect2(-4, -1, 26, 33)   # the Orchard Store has its own front

var counts := {"neon": 0, "shop": 0, "mall": 0}
var _mats := {}
var _meshes := {}

func build(city: Node, main: Node) -> void:
	for kind: String in RUNS:
		var r: Array = RUNS[kind]
		for s: Array in _walls(city, r[0], main.from_latlon(r[1], "downtown"), main.from_latlon(r[2], "downtown"), r[3]):
			var out: Vector2 = s[1]; var at: Vector2 = s[0]
			var n := Node3D.new(); add_child(n); n.position = Vector3(at.x, 0, at.y); n.rotation.y = -out.angle()
			call("_" + kind, n, counts[kind]); counts[kind] += 1
		if kind == "mall" and counts.mall > 1:   # its name on the glass of the bay nearest the middle of the block, one each side of the street
			var mid: Vector2 = (main.from_latlon(r[1], "downtown") + main.from_latlon(r[2], "downtown")) * 0.5
			var bays: Array = get_children().slice(-counts.mall)
			bays.sort_custom(func(a: Node3D, b: Node3D) -> bool: return Vector2(a.position.x, a.position.z).distance_squared_to(mid) < Vector2(b.position.x, b.position.z).distance_squared_to(mid))
			var over: Array = bays.filter(func(b: Node3D) -> bool: return absf(angle_difference(b.rotation.y, bays[0].rotation.y)) > PI * 0.5)
			for bay: Node3D in [bays[0]] + over.slice(0, 1):
				_box(bay, Vector3(0.4, 7.4, 0), Vector3(0.12, 1.6, 9.4), Color("#15171b"))
				_word(bay, "PACIFIC CENTS", Vector3(0.3, 7.4, 0), 160, Color("#eef2f5"), 220.0)

## Spots one metre out from the first wall on each side of the street, between two ends of it: [at, towards the wall].
func _walls(city: Node, street: String, a_end: Vector2, b_end: Vector2, gap: float) -> Array:
	var seen := {}; var found: Array = []; var run := b_end - a_end
	for cell in city._streets.values():
		for s: Array in cell:
			if s[2] != street or seen.has(s[0]): continue
			seen[s[0]] = true
			var mid: Vector2 = (s[0] + s[1]) * 0.5; var t := (mid - a_end).dot(run) / run.length_squared()
			if t < 0.0 or t > 1.0 or mid.distance_to(a_end + run * t) > 90.0: continue   # not the bridge or the far end
			var len: float = s[0].distance_to(s[1]); var dir: Vector2 = (s[1] - s[0]) / maxf(len, 0.01)
			for k in maxi(1, int(len / gap)):
				var p: Vector2 = s[0] + dir * minf(gap * (k + 0.5), len * 0.5 if len < gap else len)
				for side in [-1.0, 1.0]:
					var out: Vector2 = dir.orthogonal() * side
					for i in range(5, 24):   # walk out from the middle of the road
						var q := p + out * float(i)
						if city.blocked(q):
							var at := q - out * 1.0
							if not KEEP_OFF.has_point(at) and found.all(func(f: Array): return f[0].distance_to(at) > gap * 0.7): found.append([at, out])
							break
	return found

func _neon(n: Node3D, i: int) -> void:
	var col := Color(COLS[i % COLS.size()]); var word: String = NEON[i % NEON.size()]
	var h := 0.55 * word.length() + 0.5
	_box(n, Vector3(0, 6.2, 0), Vector3(1.0, h, 0.16), Color("#14121a"))
	for y in [h * 0.5, -h * 0.5]: _box(n, Vector3(0, 6.2 + y, 0), Vector3(1.12, 0.1, 0.22), col, 2.2)
	for x in [-0.53, 0.53]: _box(n, Vector3(x, 6.2, 0), Vector3(0.08, h, 0.22), col, 2.2)
	for face in [1.0, -1.0]:
		var l := _word(n, "\n".join(word.split("")), Vector3(0, 6.2, 0.1 * face), 64, col.lightened(0.35), 220.0)
		l.line_spacing = -14.0; l.outline_size = 10; l.outline_modulate = col; l.rotation.y = 0.0 if face > 0 else PI

func _shop(n: Node3D, i: int) -> void:
	var cloth := Color(CLOTH[i % CLOTH.size()])
	var a := _box(n, Vector3(0.3, 3.0, 0), Vector3(1.4, 0.08, 4.4), cloth); a.rotation.z = -0.32   # the awning leans out
	_box(n, Vector3(-0.36, 2.66, 0), Vector3(0.05, 0.28, 4.4), cloth)
	_box(n, Vector3(0.9, 3.75, 0), Vector3(0.1, 0.6, 4.0), Color("#15161a"))
	_word(n, SHOPS[i % SHOPS.size()], Vector3(0.82, 3.75, 0), 56, Color("#f4efe4"), 90.0)

func _mall(n: Node3D, _i: int) -> void:
	_box(n, Vector3(0.75, 4.6, 0), Vector3(0.12, 7.6, 5.9), Color(0.55, 0.72, 0.8, 0.45))          # the glass wall
	for z in [-2.95, 0.0, 2.95]: _box(n, Vector3(0.65, 4.6, z), Vector3(0.14, 7.6, 0.14), Color("#c9ced3"))
	for y in [3.6, 8.45]: _box(n, Vector3(0.65, y, 0), Vector3(0.18, 0.16, 6.0), Color("#c9ced3"))
	var roof := _box(n, Vector3(-0.3, 3.7, 0), Vector3(2.2, 0.07, 5.9), Color(0.6, 0.8, 0.88, 0.4)); roof.rotation.z = 0.12
	_box(n, Vector3(-1.4, 3.56, 0), Vector3(0.1, 0.14, 6.0), Color("#c9ced3"))

## Lettering on the street side of a piece.
func _word(n: Node3D, text: String, at: Vector3, size: int, col: Color, far: float) -> Label3D:
	var l := Label3D.new(); l.font = load("res://assets/Seawall.ttf"); l.text = text; l.font_size = size; l.pixel_size = 0.0075
	l.modulate = col; l.outline_size = 0; l.double_sided = false; l.position = at; l.rotation.y = -PI / 2.0; l.visibility_range_end = far; n.add_child(l); return l

func _box(n: Node3D, at: Vector3, size: Vector3, col: Color, glow := 0.0) -> MeshInstance3D:
	var key := "%s %.1f" % [col.to_html(), glow]
	if not _mats.has(key):
		var m := StandardMaterial3D.new(); m.albedo_color = col
		if col.a < 1.0: m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; m.metallic = 0.3; m.roughness = 0.08
		if glow > 0.0: m.emission_enabled = true; m.emission = col; m.emission_energy_multiplier = glow
		_mats[key] = m
	var mk := "%s %s" % [key, size]
	if not _meshes.has(mk): var b := BoxMesh.new(); b.size = size; b.material = _mats[key]; _meshes[mk] = b   # shared, so they draw together
	var mi := MeshInstance3D.new(); mi.mesh = _meshes[mk]; mi.position = at; mi.visibility_range_end = 220.0; n.add_child(mi); return mi
