extends Node
## QA only (--glitches): twice a second, note anything a player would call a glitch, with where it was and the movie frame,
## so a long drive leaves a list to go through. One line per kind and spot: "GLITCH <kind> <area> (x, z) <detail>".

var main: Node
var found := 0
var _seen := {}
var _wait := 0.0
var _last := Vector3.INF
var _still := 0.0
var _still_at := Vector3.INF

func _process(dt: float) -> void:
	_wait += dt
	if _wait < 0.5 or main.state != "play" or main.action == null or main.player == null: return
	for line: String in scan(_wait):
		var key := line.get_slice(" ", 0) + str((Vector2(main.action.here()) / 40.0).round())
		if _seen.has(key): continue
		_seen[key] = true; found += 1
		print("GLITCH %s | %s %s" % [line, main.area, Vector2(main.action.here()).round()]); main.mark("glitch_" + line.get_slice(" ", 0))
	_wait = 0.0

## Everything wrong right now, as "<kind> <detail>" lines. `dt` is the time since the last look.
func scan(dt := 0.5) -> Array[String]:
	var A: Node3D = main.action; var out: Array[String] = []; var cars: Array[Node3D] = []
	for c in A.cars: if is_instance_valid(c) and c.is_inside_tree(): cars.append(c)
	for list: Array in [A.traffic.cars if A.traffic else [], A.cops]:
		for c: Dictionary in list: if is_instance_valid(c.node) and c.node.is_inside_tree(): cars.append(c.node)
	for i in cars.size():
		var p: Vector3 = cars[i].global_position
		if not p.is_finite(): out.append("nan car"); continue
		if p.y < -0.8: out.append("sunk car %.1f m under the road" % -p.y)
		elif p.y > 12.0: out.append("flying car %.1f m up" % p.y)
		for j in range(i + 1, cars.size()):
			var q: Vector3 = cars[j].global_position
			if Vector2(p.x - q.x, p.z - q.z).length() < 1.4 and absf(p.y - q.y) < 1.0 and cars[i] != cars[j]:
				out.append("overlap two cars %.1f m apart" % Vector2(p.x - q.x, p.z - q.z).length())
	var me: Vector3 = main.player.global_position if A.car == null else A.car.global_position
	if me.y < -1.0: out.append("fell through the ground, y %.1f" % me.y)
	if main.city.blocked(Vector2(me.x, me.z)): out.append("inside a building, %s" % ("on foot" if A.car == null else "in the car"))
	if _last.is_finite() and me.distance_to(_last) > 12.0 + absf(A.car_v) * dt * 2.0: out.append("jump of %.0f m in %.1f s" % [me.distance_to(_last), dt])
	_last = me
	if not _still_at.is_finite() or me.distance_to(_still_at) > 4.0: _still_at = me; _still = 0.0
	elif main.demo and A.car:
		_still += dt
		if _still > 15.0: out.append("stuck in the car for %.0f s" % _still); _still = 0.0
	return out
