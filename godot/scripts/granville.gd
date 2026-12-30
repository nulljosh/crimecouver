extends Node3D
## Granville Street's theatre row: neon blade signs on the faces that look over the real street, from Robson south.
## Joke names only.

const NAMES := ["ORPHAN", "VAGUE", "PROXY", "THE COMMODE", "PIZZA", "KARAOKE", "TATTOO", "RECORDS", "PAWN", "LIVE"]
const COLS := ["#ff2e88", "#27e0ff", "#ffd23f", "#7dff6a", "#ff6a2e", "#b86bff"]
const FROM := Vector2(49.2826, -123.1196)   # [lat, lon]: by Robson
const TO := Vector2(49.2776, -123.1260)     # by Davie
const GAP := 17.0

var count := 0

func build(city: Node, a_end: Vector2, b_end: Vector2) -> void:
	var seen := {}; var spots: Array[Vector2] = []
	var run := b_end - a_end
	for cell in city._streets.values():
		for s: Array in cell:
			if s[2] != "Granville Street" or seen.has(s[0]): continue
			seen[s[0]] = true
			var mid: Vector2 = (s[0] + s[1]) * 0.5; var t := (mid - a_end).dot(run) / run.length_squared()
			if t < 0.0 or t > 1.0 or mid.distance_to(a_end + run * t) > 90.0: continue   # not the bridge or the far end
			var dir: Vector2 = (s[1] - s[0]).normalized()
			for k in maxi(1, int(s[0].distance_to(s[1]) / GAP)):
				var p: Vector2 = s[0] + dir * (GAP * (k + 0.5))
				if p.distance_to(s[0]) > s[0].distance_to(s[1]): p = mid
				for side in [-1.0, 1.0]:
					var out: Vector2 = dir.orthogonal() * side
					for i in range(5, 24):   # walk out from the middle of the road to the first wall
						var q := p + out * float(i)
						if city.blocked(q):
							var at := q - out * 1.0
							if spots.all(func(o: Vector2): return o.distance_to(at) > 8.0): spots.append(at); _sign(at, out)
							break

func _sign(at: Vector2, out: Vector2) -> void:
	var col := Color(COLS[count % COLS.size()]); var word: String = NAMES[count % NAMES.size()]; count += 1
	var n := Node3D.new(); add_child(n); n.position = Vector3(at.x, 6.2, at.y); n.rotation.y = -out.angle()   # local x sticks out of the wall
	var h := 0.55 * word.length() + 0.5
	_box(n, Vector3.ZERO, Vector3(1.0, h, 0.16), Color("#14121a"), 0.0)
	for y in [h * 0.5, -h * 0.5]: _box(n, Vector3(0, y, 0), Vector3(1.12, 0.1, 0.22), col, 2.2)
	for x in [-0.53, 0.53]: _box(n, Vector3(x, 0, 0), Vector3(0.08, h, 0.22), col, 2.2)
	for face in [1.0, -1.0]:
		var l := Label3D.new(); l.font = load("res://assets/Seawall.ttf"); l.text = "\n".join(word.split("")); l.font_size = 64; l.pixel_size = 0.0075
		l.line_spacing = -14.0; l.modulate = col.lightened(0.35); l.outline_size = 10; l.outline_modulate = col; l.double_sided = false
		l.position.z = 0.1 * face; l.rotation.y = 0.0 if face > 0 else PI; l.visibility_range_end = 220.0; n.add_child(l)

var _mats := {}
func _box(n: Node3D, at: Vector3, size: Vector3, col: Color, glow: float) -> void:
	var key := "%s %.1f" % [col.to_html(), glow]
	if not _mats.has(key):
		var m := StandardMaterial3D.new(); m.albedo_color = col
		if glow > 0.0: m.emission_enabled = true; m.emission = col; m.emission_energy_multiplier = glow
		_mats[key] = m
	var b := BoxMesh.new(); b.size = size; b.material = _mats[key]
	var mi := MeshInstance3D.new(); mi.mesh = b; mi.position = at; mi.visibility_range_end = 220.0; n.add_child(mi)
