extends Node
## Remote control for `tools/game_mcp.py`: only with `-- --remote`, only from this computer. One JSON object per line in, one out.
const PORT := 8777
var main: Node
var server := TCPServer.new()
var peers: Array = []   # [StreamPeerTCP, text so far]
var held := {}          # action -> seconds left

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if server.listen(PORT, "127.0.0.1") != OK: push_warning("remote: port %d is taken" % PORT)

func _process(dt: float) -> void:
	for a in held.keys():
		held[a] -= dt
		if held[a] <= 0.0: Input.action_release(a); held.erase(a)
	while server.is_connection_available(): peers.append([server.take_connection(), ""])
	for p in peers.duplicate():
		var s: StreamPeerTCP = p[0]; s.poll()
		if s.get_status() != StreamPeerTCP.STATUS_CONNECTED: peers.erase(p); continue
		if s.get_available_bytes() > 0: p[1] += s.get_utf8_string(s.get_available_bytes())
		while "\n" in p[1]:
			var line: String = p[1].get_slice("\n", 0); p[1] = p[1].substr(line.length() + 1)
			var q = JSON.parse_string(line)
			s.put_data((JSON.stringify(run(q) if q is Dictionary else {"error": "not JSON"}) + "\n").to_utf8_buffer())

func run(q: Dictionary) -> Dictionary:
	var A: Node3D = main.action
	if A == null or main.state in ["boot", "intro", "title"]: return {"state": main.state, "error": "the game is not in play yet"}
	match String(q.get("cmd", "state")):
		"state": pass
		"hold":  # keep these down for s seconds: forward, back, left, right, run, jump
			for a in q.get("actions", []):
				if InputMap.has_action(a): Input.action_press(a); held[a] = clampf(float(q.get("s", 1.0)), 0.05, 20.0)
		"use": A.use()
		"shoot": A.auto["shoot"] = true; get_tree().create_timer(0.3).timeout.connect(func(): A.auto.erase("shoot"))
		"punch": A.punch()
		"dodge": A.fists.dodge()
		"map":
			if main.state == "map": main.close_map()
			else: main.open_map()
		"switch":
			var h := String(q.get("who", "")).capitalize()
			if h == "Dad": h = "Brian"
			if not main.HEROES.has(h): return {"error": "nobody called that"}
			if not main.unlocked(h): return {"error": "%s has not joined yet" % h}
			main.switch_to(h)
		"goto":
			var at := find(String(q.get("place", "")))
			if at == Vector2.INF: return {"error": "no such place on this map"}
			main.map.waypoint = at; main.map.update_route()
			if A.car and not A.autopilot: A.toggle_autopilot()
		"autodrive": A.toggle_autopilot()
		"car":  # their own car, brought round to the nearest street
			if A.car: return {"error": "already in a car"}
			var spot: Vector2 = A.here(); var bd := INF
			for r in main.city.road_points_near(A.here(), 120.0): if r.distance_to(A.here()) < bd: bd = r.distance_to(A.here()); spot = r
			var c: Node3D = A.add_car(spot, A.street_dir(spot), main.HEROES[main.who].get("ride", "truck" if main.who == "Brian" else "sedan"))
			A.drive_now(c, 0.0)
		"screenshot":
			var path := ProjectSettings.globalize_path("user://remote.png")
			get_viewport().get_texture().get_image().save_png(path); return {"file": path}
		_: return {"error": "unknown command"}
	var here: Vector2 = A.here()
	return {"state": main.state, "who": main.who, "area": main.area, "at": [snappedf(here.x, 0.1), snappedf(here.y, 0.1)], "street": main.city.street(here), "in_car": A.car != null, "speed_kmh": roundi(absf(A.car_v) * 3.6) if A.car else 0,
		"autodrive": A.autopilot, "health": main.health, "cash": main.cash, "stars": A.wanted, "objective": A.objective(), "jobs_done": A.done}

## The nearest shop or place whose name holds these words.
func find(words: String) -> Vector2:
	var best := Vector2.INF; var bd := INF; var me: Vector2 = main.action.here()
	if words.strip_edges() == "": return best
	for p in main.props.pois:
		if words.to_lower() in String(p[3]).to_lower() and me.distance_to(Vector2(p[0], p[1])) < bd: best = Vector2(p[0], p[1]); bd = me.distance_to(best)
	return best
