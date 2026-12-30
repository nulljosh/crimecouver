extends Node
## Controllers: Xbox, PlayStation, Switch Pro and the Steam Deck's own buttons. main.gd owns one of these.
## The layout is GTA VI's default, for the parts this game has (named here in Xbox letters).
## On foot: left stick walks, L3 sprints (click once, it stays until you stop), right stick looks, hold R3 looks behind, A jumps,
##   LT aims, RT shoots, B reloads, X punches, Y gets in (aiming: next gun), LB next gun.
## In a car: RT gas, LT brake, A handbrake, L3 boost, RB shoots, Y gets out, D-pad left changes the station.
## Anywhere: hold D-pad right then A switches hero, View or the touchpad opens the map, Menu pauses.
## `on` says the controller was the last thing touched: prompts name its buttons then, and keys again after a key press.
const DEAD := 0.18
const BUTTONS := [["run", JOY_BUTTON_LEFT_STICK], ["jump", JOY_BUTTON_A], ["reload", JOY_BUTTON_B], ["use", JOY_BUTTON_Y], ["look_back", JOY_BUTTON_RIGHT_STICK], ["map", JOY_BUTTON_BACK], ["map", JOY_BUTTON_TOUCHPAD], ["ui_accept", JOY_BUTTON_A], ["ui_cancel", JOY_BUTTON_B]]
const SONY := {"A": "Cross", "B": "Circle", "X": "Square", "Y": "Triangle", "LB": "L1", "RB": "R1", "LT": "L2", "RT": "R2", "View": "Create", "Menu": "Options"}
var main: Node
var on := false
var sprint := false  # L3 latches, like a click to sprint should
var device := 0
var row := 0  # the shop row picked with the D-pad
var partner := false  # D-pad right is held: A switches hero
var rest := [Vector2.ZERO, Vector2.ZERO]  # where each stick settles when nobody is touching it
var _still := [Vector2.ZERO, Vector2.ZERO]
var _still_t := [0.0, 0.0]
var _sticks := [Vector2.ZERO, Vector2.ZERO]  # this frame's, after settle()
var _held := {}
var _rows := 0

func _ready() -> void:
	for b in BUTTONS:
		if not InputMap.has_action(b[0]): continue
		var ev := InputEventJoypadButton.new(); ev.button_index = b[1]; ev.device = -1
		if not InputMap.action_has_event(b[0], ev): InputMap.action_add_event(b[0], ev)  # (a scene reload keeps the map)
	on = Engine.get_meta("pad", false)  # a drive into the next town reloads the scene: the controller is still in his hands

func _exit_tree() -> void: _let_go()

## What a button is called on the controller in his hands.
func glyph(b: String) -> String:
	var n := Input.get_joy_name(device).to_lower()
	return SONY.get(b, b) if "dualsense" in n or "dualshock" in n or "ps4" in n or "ps5" in n or "sony" in n or "playstation" in n else b

## "Hold {LT}" with the real names filled in.
func names(t: String) -> String:
	for b in SONY: t = t.replace("{%s}" % b, glyph(b))
	return t

## A prompt for whoever is playing: "(E)" is a key, so it names the button instead.
func prompt(t: String) -> String: return t.replace("(E)", "(%s)" % glyph("Y")) if on else t

func _switch(to: bool, dev := 0) -> void:
	if to: device = dev
	if to == on: return
	on = to; Engine.set_meta("pad", on)
	if not on: _let_go()
	main.pad_changed()

## A worn stick rests off centre and walks the hero by himself (one DualSense here sits at 78% left). A value that holds
## dead still short of the rim is where that stick rests now, and counts as nothing until the stick moves off it.
func settle(i: int, v: Vector2, dt: float) -> Vector2:
	if v.distance_to(_still[i]) > 0.02: _still[i] = v; _still_t[i] = 0.0
	else: _still_t[i] += dt
	if _still_t[i] > 2.0 and v.length() < 0.92: rest[i] = v
	return Vector2.ZERO if rest[i] != Vector2.ZERO and v.distance_to(rest[i]) < 0.12 else v

func _stick(i: int, dt: float) -> Vector2:
	var x := JOY_AXIS_LEFT_X if i == 0 else JOY_AXIS_RIGHT_X; var y := JOY_AXIS_LEFT_Y if i == 0 else JOY_AXIS_RIGHT_Y
	var v := settle(i, Vector2(Input.get_joy_axis(device, x), Input.get_joy_axis(device, y)), dt); var l := v.length()
	return Vector2.ZERO if l < DEAD else v / l * minf(1.0, (l - DEAD) / (0.95 - DEAD))

func _press(a: String, f: float) -> void:
	if f > 0.02: Input.action_press(a, minf(f, 1.0)); _held[a] = true
	elif _held.has(a): Input.action_release(a); _held.erase(a)

func _let_go() -> void:
	for a in _held.keys(): Input.action_release(a)
	_held.clear()
	if main and is_instance_valid(main.get("player")): main.player.pad_aim = false

func _process(dt: float) -> void:
	for i in 2: _sticks[i] = _stick(i, dt)  # watched even while keys are in use, so a resting drift is known before it matters
	if on: tick(dt, _sticks[0], _sticks[1], Input.get_joy_axis(device, JOY_AXIS_TRIGGER_LEFT), Input.get_joy_axis(device, JOY_AXIS_TRIGGER_RIGHT), Input.is_joy_button_pressed(device, JOY_BUTTON_RIGHT_SHOULDER))

## One frame of sticks and triggers. QA calls it with made-up ones.
func tick(dt: float, left: Vector2, right: Vector2, lt: float, rt: float, rb: bool) -> void:
	if main.state == "map":
		_let_go(); var m: Control = main.map
		m.pan += left * m.zoom * 0.9 * dt
		if lt > 0.1 or rt > 0.1: m.zoom_by(pow(3.0, (lt - rt) * dt))
		return
	if main.ui.mode == "credits" and main.ui.credit_roll: main.ui.credit_roll.scroll_vertical += int(signf(left.y + right.y) * ceilf(absf(left.y + right.y) * 900.0 * dt))
	if main.state != "play" or main.player == null or main.action == null: _let_go(); return
	var n: int = main.shops.pad_rows().size() if main.shops else 0
	if n != _rows: _rows = n; row = 0; main.shops.pad_mark(0)  # a counter opened, or a different one
	var driving: bool = main.action.car != null; var p: Node = main.player
	sprint = sprint and (rt > 0.1 if driving else left != Vector2.ZERO)
	_press("run", 1.0 if sprint else 0.0)
	_press("left", -left.x); _press("right", left.x)
	_press("forward", rt if driving else -left.y); _press("back", lt if driving else left.y)
	p.pad_aim = not driving and lt > 0.35
	_press("shoot", 1.0 if (rb if driving else rt > 0.35) else 0.0)
	if right != Vector2.ZERO:  # gentle near the middle for aiming, quick at the edge for turning round
		var v := right * right.length() * (0.5 if p.aiming else 1.0)
		p.yaw -= v.x * 3.2 * p.sens * dt; p.pitch = clampf(p.pitch - v.y * 2.0 * p.sens * dt * (-1.0 if p.inv else 1.0), -1.1, 0.35); p.look_t = 0.0

func _input(e: InputEvent) -> void:
	if e is InputEventJoypadMotion and e.axis <= JOY_AXIS_RIGHT_Y:  # a drifting stick must not steer menus or claim the prompts
		var at := int(e.axis) / 2; var v := Vector2(Input.get_joy_axis(e.device, at * 2), Input.get_joy_axis(e.device, at * 2 + 1))
		if rest[at] != Vector2.ZERO and v.distance_to(rest[at]) < 0.12: get_viewport().set_input_as_handled(); return
	if (e is InputEventJoypadButton and e.pressed) or (e is InputEventJoypadMotion and absf(e.axis_value) > 0.5): _switch(true, e.device)
	elif (e is InputEventKey or e is InputEventMouseButton) and e.pressed or (e is InputEventMouseMotion and e.screen_relative.length() > 6.0): _switch(false)
	if e is InputEventJoypadButton and not e.pressed and e.button_index == JOY_BUTTON_DPAD_RIGHT: partner = false
	if not (e is InputEventJoypadButton and e.pressed): return
	if button(e.button_index): get_viewport().set_input_as_handled()

## The buttons that mean different things in different places. True when this one was used here.
func button(b: JoyButton) -> bool:
	var ui: Node = main.ui
	if main.state == "map":
		match b:
			JOY_BUTTON_A: main.map.drop_pin()
			JOY_BUTTON_Y: main.next_town()
			JOY_BUTTON_START: main.close_map()
			_: return false
		return true
	if b == JOY_BUTTON_START:
		if main.state == "play": main.pause_game()
		elif main.state == "pause" and ui.mode == "pause": main.resume()
		else: return false
		return true
	if String(ui.mode).begins_with("settings_") and b in [JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER]:
		ui.next_tab(-1 if b == JOY_BUTTON_LEFT_SHOULDER else 1); return true
	if main.state != "play" or main.action == null: return false
	var rows: Array = main.shops.pad_rows() if main.shops else []
	if not rows.is_empty():
		match b:
			JOY_BUTTON_DPAD_UP: row = posmod(row - 1, rows.size()); main.shops.pad_mark(row); return true
			JOY_BUTTON_DPAD_DOWN: row = posmod(row + 1, rows.size()); main.shops.pad_mark(row); return true
			JOY_BUTTON_A: (rows[mini(row, rows.size() - 1)] as Button).pressed.emit(); main.shops.pad_mark(row); return true
	var driving: bool = main.action.car != null
	if partner and b == JOY_BUTTON_A: partner = false; main.switch_to(main.next_hero()); return true
	match b:
		JOY_BUTTON_LEFT_STICK: sprint = not sprint
		JOY_BUTTON_DPAD_RIGHT:
			partner = true; main.ui.say(names("Press {A} to play as %s" % main.next_hero()))
		JOY_BUTTON_DPAD_LEFT:
			if not driving: return false
			main.audio.next_station(1)
		JOY_BUTTON_LEFT_SHOULDER: main.action.next_weapon(1)
		JOY_BUTTON_X:
			if driving: return false
			main.action.punch()
		JOY_BUTTON_Y:
			if not main.player.aiming: return false
			main.action.next_weapon(1)
		_: return false
	return true

## A kick in the hands: a shot, a hit, a crash. Only while the controller is what he's playing with.
func buzz(weak: float, strong: float, secs: float) -> void:
	if on and main.settings.get("rumble", true) and main.qa == "": Input.start_joy_vibration(device, weak, strong, secs)
