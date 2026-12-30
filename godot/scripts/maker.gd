extends Node
## Your missions (beta): write a job in plain lines and play it. `parse()` turns the text into the same kind of mission
## action.gd runs for the story (see MISSIONS there), with places looked up on the map of the town you're in: landmarks,
## stations, streets, corners ("Robson and Granville") and every shop and named building. Text only: nothing in a
## mission can run code. Saved as text in user://missions, so a mission is something you can paste to a friend.

const DIR := "user://missions/"
const MAX_STEPS := 30
const MAX_PAY := 2000
const HELP := """steal a car
drive to Canada Place in 2 minutes
walk to the Steam Clock
take out 3 guards at Main Street
chase a car from Robson and Granville
chase someone from the Steam Clock
grab the bag at Science World
get 3 stars
lose the cops
wait 10 seconds at BC Place
Mom: Dinner's at six.
at night     in the rain     pays $500"""
const SAMPLES := {
	"The Steam Clock Job": "title: The Steam Clock Job\nat night\nin the rain\nMom: It's raining. Take a coat.\nsteal a car\ndrive to the Steam Clock in 4 minutes\ntake out 2 guards at the Steam Clock\ngrab the bag\nget 2 stars\nlose the cops\ndrive to Canada Place\nending: Nobody even heard it whistle.\npays $900",
	"Morning Run": "title: Morning Run\nwalk to the Steam Clock\nchase someone from the Steam Clock\ngrab the bag\nMom: Is that somebody's bag?\nwait 5 seconds at Waterfront\nending: Good deed done. Still late for work.\npays $200",
}
## Places people call by a name the map data doesn't have, [lat, lon].
const LANDMARKS := {"steam clock": [49.28442, -123.10888], "canada place": [49.28825, -123.1115], "harbour centre": [49.2846, -123.1116], "bc place": [49.2768, -123.112],
	"science world": [49.2734, -123.1038], "english bay": [49.2863, -123.1432], "granville island": [49.2712, -123.134], "stanley park": [49.2966, -123.1375], "orchard store": [49.28316, -123.11859]}

var main: Node
var names := {}      # lower-case name -> Vector2 on this town's map
var streets := {}    # lower-case street -> [points]
var playing := false
var _over := 0.0

func build(d: Dictionary) -> void:
	names.clear(); streets.clear()  # called again when the whole city takes over in a browser
	for b in d.get("buildings", []):
		if b.get("n", "") != "" and b.p.size() > 0: _name(b.n, Vector2(b.p[0][0], b.p[0][1]))
	for p in d.get("pois", []): if p.size() > 3: _name(p[3], Vector2(p[0], p[1]))
	for p in d.get("parks", []): if p is Dictionary and p.get("n", "") != "": _name(p.n, Vector2(p.p[0][0], p.p[0][1]))
	for s in d.get("stations", []): _name(s[2], Vector2(s[0], s[1])); _name(String(s[2]) + " station", Vector2(s[0], s[1]))
	for r in d.get("roads", []):
		if r.get("n", "") == "" or r.get("k", "") in ["footway", "path", "steps", "cycleway"]: continue
		for key in [plain(r.n), short(r.n)]:
			if not streets.has(key): streets[key] = []
			for q in r.p: streets[key].append(Vector2(q[0], q[1]))
	if main.area == "downtown":
		for k in LANDMARKS: names[k] = main.from_latlon(Vector2(LANDMARKS[k][0], LANDMARKS[k][1]), "downtown")

func _name(n: String, at: Vector2) -> void:
	var k := plain(n)
	if k.length() > 1 and not names.has(k): names[k] = at

static func plain(s: String) -> String:
	s = s.to_lower().strip_edges().trim_suffix(".").replace("’", "'").replace("–", "-")
	return s.trim_prefix("the ").strip_edges()

## "Robson Street" is also just "Robson".
static func short(s: String) -> String:
	var k := plain(s)
	for w in [" street", " st", " avenue", " ave", " road", " rd", " drive", " dr", " boulevard", " blvd", " way", " crescent"]:
		if k.ends_with(w): return k.trim_suffix(w)
	return k

## Where `what` is, or INF. The nearest matching stretch of a street to where you stand.
func find(what: String) -> Vector2:
	var k := plain(what); var me: Vector2 = main.action.here() if main.action and main.player else Vector2.ZERO
	if k in ["here", "me", "my spot"]: return me
	if names.has(k): return names[k]
	for sep in [" and ", " & ", " at "]:
		if not sep in k: continue
		var two := k.split(sep); var a: Array = streets.get(short(two[0]), []); var b: Array = streets.get(short(two[1]), [])
		var best := Vector2.INF; var bd := 40.0
		for p: Vector2 in a: for q: Vector2 in b: if p.distance_to(q) < bd: bd = p.distance_to(q); best = p
		if best != Vector2.INF: return best
	for key in [k, short(k)]:
		if streets.has(key):
			var best := Vector2.INF
			for p: Vector2 in streets[key]: if best == Vector2.INF or p.distance_to(me) < best.distance_to(me): best = p
			return best
	if k.length() >= 4:
		for n in names: if n.begins_with(k): return names[n]
	return Vector2.INF

## The closest name to one we couldn't find, for the error.
func _like(what: String) -> String:
	var k := plain(what); var best := ""; var bs := 0.45
	for list in [LANDMARKS, streets, names]:
		for n: String in list:
			var s := k.similarity(n)
			if s > bs: bs = s; best = n
	return best.capitalize()

static func _num(s: String, lo: int, hi: int, none: int) -> int:
	const WORDS := {"a": 1, "an": 1, "one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "ten": 10}
	if s == "": return none
	return clampi(int(WORDS[s]) if WORDS.has(s) else int(s), lo, hi)

static func _m(pattern: String, line: String) -> RegExMatch:
	var r := RegEx.new(); r.compile("(?i)^" + pattern + "\\.?$"); return r.search(line)

## The text as a mission: {"def": {...}, "errors": ["Line 3: ..."]}. Play it only when errors is empty.
func parse(text: String) -> Dictionary:
	var def := {"title": "YOUR MISSION", "sub": "", "places": {}, "steps": [], "reward": 0, "fail": ["CANUCKED", "BOOKED"], "custom": true}
	var errors: Array = []; var call: Array = []; var has_drop := false; var last := ""; var n := 0
	var place := func(what: String, kerb: bool, line: int) -> String:
		var at := find(what)
		if at == Vector2.INF:
			var like := _like(what); errors.append("Line %d: can't find \"%s\" on this map.%s" % [line, what.strip_edges(), " Did you mean %s?" % like if like != "" else ""]); return ""
		var key := "p%d" % def.places.size(); def.places[key] = [at.x, at.y, "curb"] if kerb else [at.x, at.y]; return key
	var add := func(st: Dictionary, line: String) -> void:
		st["text"] = line.substr(0, 1).to_upper() + line.substr(1, 90)
		if not call.is_empty(): st["call"] = call.duplicate(); call.clear()
		if st.get("at", "") != "": last = st.at
		def.steps.append(st)
	const HOW := "(?: in (\\w+) (seconds?|minutes?))?"
	for raw in text.split("\n"):
		n += 1; var line := raw.strip_edges().replace("’", "'"); var m: RegExMatch
		if line == "" or line.begins_with("#"): continue
		if def.steps.size() >= MAX_STEPS: errors.append("Line %d: that's %d steps, the most a mission can have." % [n, MAX_STEPS]); break
		m = _m("(title|ending): *(.+)", line)
		if m:
			if m.get_string(1).to_lower() == "title": def.title = m.get_string(2).substr(0, 40).to_upper()
			else: def.passed = m.get_string(2).substr(0, 120)
			continue
		m = _m("pays? \\$?([0-9,]+)", line)
		if m: def.reward = clampi(int(m.get_string(1).replace(",", "")), 0, MAX_PAY); continue
		m = _m("at (night|noon|dusk|dawn)", line)
		if m: def.hour = {"night": 22.0, "noon": 12.0, "dusk": 19.3, "dawn": 6.5}[m.get_string(1).to_lower()]; continue
		if _m("in the rain", line): def.rain = true; continue
		m = _m("(?:steal|take|get in|find) (?:a|an|any) (?:car|van|truck|taxi|ride)", line)
		if m: add.call({"type": "steal"}, line + " (E)"); continue
		m = _m("get (\\w+) stars?", line)
		if m: add.call({"type": "stars", "n": _num(m.get_string(1), 1, 5, 1)}, line); continue
		if _m("lose the (?:cops|police|stars|heat)", line): add.call({"type": "lose_stars"}, line); continue
		m = _m("(drive|walk|run|go) to (.+?)" + HOW, line)
		if m:
			var car: bool = m.get_string(1).to_lower() == "drive"; var at: String = place.call(m.get_string(2), not car, n)
			var st := {"type": "drive_to", "at": at, "r": 16.0, "slow": 5.0} if car else {"type": "walk_to", "at": at, "r": 4.0}
			if m.get_string(3) != "": st["time"] = float(_num(m.get_string(3), 1, 3600, 60) * (60 if m.get_string(4).to_lower().begins_with("min") else 1))
			add.call(st, line); continue
		m = _m("(?:take out|fight|shoot|drop|beat) (?:(\\w+) )?(?:guards?|goons?|guys?|vests?|thieves|thief|people) (?:at|by|near|on) (.+)", line)
		if m: add.call({"type": "kill", "at": place.call(m.get_string(2), true, n), "n": _num(m.get_string(1), 1, 6, 1)}, line); has_drop = true; continue
		m = _m("chase (a car|a van|a truck|someone|somebody|a thief|a runner) (?:from|at|near|on) (.+)", line)
		if m:
			if m.get_string(1).to_lower() in ["a car", "a van", "a truck"]:
				add.call({"type": "chase", "at": place.call(m.get_string(2), false, n)}, line + ". Wreck it (red marker)"); def.steps.append({"type": "kill", "at": "drop", "n": 1, "text": "The driver's out and shooting. Drop them"})
			else: add.call({"type": "foot_chase", "at": place.call(m.get_string(2), true, n)}, line)
			has_drop = true; continue
		m = _m("(?:grab|pick up|get|take) (.+?)(?: (?:at|from|by|near) (.+))?", line)
		if m:
			if m.get_string(2) != "": add.call({"type": "pickup", "at": place.call(m.get_string(2), true, n)}, line)
			elif has_drop: add.call({"type": "pickup", "at": "drop"}, line)
			else: errors.append("Line %d: grab it where? Try \"%s at Science World\"." % [n, line])
			continue
		m = _m("(?:wait|stay|hide|hold out)(?: for)? (\\w+) (seconds?|minutes?)(?: (?:at|by|near|on|in) (.+))?", line)
		if m:
			var where: String = place.call(m.get_string(3), true, n) if m.get_string(3) != "" else last
			if where == "" and m.get_string(3) == "": where = "here"; def.places["here"] = "here"  # where you stand when it starts
			add.call({"type": "hold", "at": where, "r": 8.0 if m.get_string(3) != "" else 25.0, "s": float(clampi(_num(m.get_string(1), 1, 3600, 10) * (60 if m.get_string(2).to_lower().begins_with("min") else 1), 1, 180))}, line); continue
		m = _m("([\\w' ]{2,18}): *(.+)", line)
		if m: call.assign([m.get_string(1).to_upper(), m.get_string(2).substr(0, 140)]); continue
		errors.append("Line %d: I don't know how to do \"%s\"." % [n, line.substr(0, 40)])
	if def.steps.is_empty() and errors.is_empty(): errors.append("Write at least one thing to do, like \"steal a car\".")
	elif not call.is_empty() and not def.steps.is_empty(): def.passed = "%s: \"%s\"" % [call[0], call[1]] if not def.has("passed") else def.passed
	return {"def": def, "errors": errors}

func play(text: String) -> Array:
	var got := parse(text)
	if not got.errors.is_empty(): return got.errors
	main.action.run_mission(got.def)
	main.action.mission.intro = true; playing = true; _over = 0.0
	if got.def.has("hour"): main.clock = got.def.hour; main._daylight(main.clock)
	return []

func stop() -> void:
	playing = false; main.action.end_mission(); main.action.hero_changed(main.who)

func _process(dt: float) -> void:  # passed: a breath, then your story picks up where it was
	if not playing or main.action == null or main.state != "play": return
	if not main.action.mission.get("def", {}).get("custom", false): playing = false; return
	if main.action.mission.get("passed", false):
		_over += dt
		if _over > 8.0: stop()

# --- saved missions ------------------------------------------------------------------------------

static func slug(title: String) -> String:
	var out := ""
	for c in title.to_lower().left(40): out += c if c in "abcdefghijklmnopqrstuvwxyz0123456789" else "-"
	while "--" in out: out = out.replace("--", "-")
	return out.trim_prefix("-").trim_suffix("-") if out.replace("-", "") != "" else "mission"

func keep(text: String) -> void:
	DirAccess.make_dir_recursive_absolute(DIR); main.write_file(DIR + slug(parse(text).def.title) + ".txt", text)

func saved() -> Dictionary:  # title -> text
	var out := SAMPLES.duplicate()
	for f in DirAccess.get_files_at(DIR) if DirAccess.dir_exists_absolute(DIR) else PackedStringArray():
		if not f.ends_with(".txt") or out.size() >= 14: continue
		var t := FileAccess.get_file_as_string(DIR + f).left(4000); out[String(parse(t).def.title).capitalize()] = t
	return out

## The page: your missions on the left, the text on the right.
func page(back: Callable) -> void:
	var ui: CanvasLayer = main.ui; ui.mode = "maker"; var v: VBoxContainer = ui._screen(0.8)
	v.add_child(ui._big("YOUR MISSIONS", 52, ui.INK)); v.add_child(ui._label("Beta. Write one thing per line, in order. Any street, shop or landmark in this town works.", 16, Color("#c9ccd2")))
	var row := HBoxContainer.new(); row.add_theme_constant_override("separation", 18); v.add_child(row)
	var list := VBoxContainer.new(); list.custom_minimum_size.x = 220; row.add_child(list)
	var ed := TextEdit.new(); ed.custom_minimum_size = Vector2(460, 330); ed.placeholder_text = HELP; ed.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY; ed.add_theme_font_size_override("font_size", 17); row.add_child(ed)
	var err: Label = ui._label("", 15, Color("#ff8a7a"), HORIZONTAL_ALIGNMENT_LEFT); err.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; err.custom_minimum_size = Vector2(690, 44)
	var all := saved()
	for t in all: list.add_child(ui._button(t, func(): ed.text = all[t]; err.text = "", HORIZONTAL_ALIGNMENT_LEFT))
	list.add_child(ui._button("New", func(): ed.text = "title: "; err.text = ""; ed.grab_focus(), HORIZONTAL_ALIGNMENT_LEFT))
	v.add_child(err)
	var b := HBoxContainer.new(); b.alignment = BoxContainer.ALIGNMENT_CENTER; b.add_theme_constant_override("separation", 12); v.add_child(b)
	b.add_child(ui._button("Play", func():
		var e: Array = play(ed.text)
		if not e.is_empty(): err.text = "\n".join(e.slice(0, 3)); return
		if not ed.text in SAMPLES.values(): keep(ed.text)
		main.resume()))
	b.add_child(ui._button("Copy", func(): DisplayServer.clipboard_set(ed.text); err.text = "Copied. Paste it to a friend."))
	if playing: b.add_child(ui._button("Stop this mission", func(): stop(); main.resume()))
	b.add_child(ui._button("Back", back))
