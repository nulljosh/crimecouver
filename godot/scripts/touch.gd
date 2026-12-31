extends Control
## Phone and tablet controls with nothing parked on the screen. Left thumb: a stick appears under it, push past the ring to
## run, tap to jump, yank it into a lower corner at speed for the handbrake. Right thumb: drag to look, tap to shoot, hold
## to raise or lower the gun, tap then hold to keep firing, flick up to jump. One button shows by the right thumb only
## when there is something to do (GET IN, TALK, PULL...). Tap the radar for the map.
## Only on touch devices (iOS, Android, phone browsers) or with --touch. Everything sends the actions the keyboard does.

var main: Node
const HOLD := 0.3    # s: a finger up sooner than this was a tap or a flick
const AIM_AT := 0.4  # s a still right thumb waits before the gun goes up or down
const FLICK := 70.0  # units a quick upward swipe travels to be a jump
const SLOP := 14.0   # units a finger may wander and still be a tap
const RUN_AT := 1.3  # stick deflections (in ring radii) past which you run
var stick_id := -1; var stick_o := Vector2.ZERO; var stick_v := Vector2.ZERO
var look_id := -1
var held := {}      # touch index -> action held until that finger lifts
var taps := {}      # touch index -> {at, age, moved, again, pitch}
var since_tap := 9.0
var pulses := {}    # action -> seconds left of a tap's press
var label := ""     # what the one button says; "" hides it
var font: Font
var on_map := false
var drift := false
var learned := {}  # the two faint hints go once you have moved and shot
static func wanted() -> bool:
	return "--touch" in OS.get_cmdline_user_args() or OS.has_feature("mobile") or OS.has_feature("web_android") or OS.has_feature("web_ios") \
		or OS.has_feature("web") and bool(JavaScriptBridge.eval("navigator.maxTouchPoints > 1 && /Mac/.test(navigator.platform)", true))  # iPadOS Safari says Mac

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); mouse_filter = Control.MOUSE_FILTER_IGNORE  # anchors alone keep the size at zero, and every button lands off the screen
	resized.connect(queue_redraw)
	Engine.set_meta("touch", true)
	for ev in InputMap.action_get_events("shoot"):  # every finger is also a mouse click, which would fire: on touch only a tap on the right does
		if ev is InputEventMouseButton: InputMap.action_erase_event("shoot", ev)
	font = ThemeDB.fallback_font

func _r() -> float: return clampf(minf(size.x, size.y) * 0.075, 34.0, 90.0)

func _top() -> float:  # clear of a notch or island held upright
	var w := get_window(); var inset := float(DisplayServer.get_display_safe_area().position.y) if OS.has_feature("mobile") else 0.0
	return maxf(36.0, inset * size.y / maxf(w.size.y, 1.0) + 32.0)

func _pill() -> Rect2:  # where the right thumb already is, above the lower right corner
	var at := Vector2(size.x * 0.5, size.y - 400.0) if size.y > size.x else Vector2(size.x * 0.72, size.y * 0.42)
	return Rect2(at - Vector2(90.0, 30.0), Vector2(180.0, 60.0))
func _pause() -> Rect2: return Rect2(size.x * 0.5 - 28.0, _top() - 28.0, 56.0, 56.0)
func _who() -> Rect2: return Rect2(size.x * 0.5 + 40.0, _top() - 28.0, 120.0, 56.0)
func _gun() -> Rect2:  # the ammo count, top right: tap it for the next gun
	var u: Node = main.get("ui") if main else null
	var a: Label = u.get("ammo") if u else null
	if a == null or not a.is_visible_in_tree() or a.text == "": return Rect2()
	var r := a.get_global_rect()
	return Rect2(r.end.x - 200.0, r.position.y - 16.0, 200.0, 56.0)
func _close() -> Rect2: return Rect2(size.x * 0.5 - 80.0, size.y - 88.0, 160.0, 60.0)
func _radar(at: Vector2) -> bool:
	var m: Control = main.get("map") if main else null
	return m != null and m.visible and m.get_global_rect().has_point(at)

func _crew() -> bool: return main != null and main.HEROES.keys().filter(func(h): return main.unlocked(h)).size() > 1

func _live() -> bool: return main != null and main.get("state") == "play"

func _input(e: InputEvent) -> void:
	if not _live():
		if stick_id >= 0 or look_id >= 0 or not held.is_empty() or not pulses.is_empty(): _reset()
		if main != null and main.get("state") == "map" and e is InputEventScreenTouch and e.pressed and _close().has_point(e.position):
			main.close_map(); get_viewport().set_input_as_handled()
		return
	if e is InputEventScreenTouch:
		var sh = main.get("shops")
		if e.pressed and sh != null and sh.tap(e.position): get_viewport().set_input_as_handled(); return  # the gun counter's rows
		if e.pressed:
			if label != "" and _pill().has_point(e.position): held[e.index] = "use"; _act("use", true); Input.vibrate_handheld(12)
			elif _gun().has_point(e.position): main.action.next_weapon()
			elif _pause().has_point(e.position): _pulse("ui_cancel")
			elif _crew() and _who().has_point(e.position): _pulse("swap")
			else:
				var p: Node = main.get("player")
				taps[e.index] = {"at": e.position, "age": 0.0, "moved": false, "again": since_tap < 0.35, "pitch": p.get("pitch") if p else 0.0}
				if e.position.x < size.x * 0.45 and stick_id < 0: stick_id = e.index; stick_o = e.position; stick_v = Vector2.ZERO
				elif look_id < 0: look_id = e.index
		else:
			var t = taps.get(e.index)
			if t != null and t.age < HOLD and not e.canceled and not held.has(e.index):  # a swipe the phone took for itself is not a tap
				var d: Vector2 = e.position - t.at
				if e.index != stick_id and d.y < -FLICK and absf(d.x) < -d.y * 0.6:  # a quick flick up jumps, and the camera stays put
					_pulse("jump")
					var p: Node = main.get("player")
					if p: p.set("pitch", t.pitch)
				elif not t.moved:
					if _radar(t.at): _pulse("map")
					elif t.at.x < size.x * 0.45: _pulse("jump")
					else: _pulse("shoot"); since_tap = 0.0; learned["shoot"] = true
			taps.erase(e.index)
			if held.has(e.index): _act(held[e.index], false); held.erase(e.index)
			if e.index == stick_id: stick_id = -1; stick_v = Vector2.ZERO; _move()
			if e.index == look_id: look_id = -1
		get_viewport().set_input_as_handled(); queue_redraw()
	elif e is InputEventScreenDrag:
		var t = taps.get(e.index)
		if t != null and e.position.distance_to(t.at) > SLOP: t.moved = true
		if e.index == stick_id:
			var raw: Vector2 = (e.position - stick_o) / (_r() * 1.4)
			if raw.length() > 1.8:  # the stick follows a thumb that runs far, so turning back is a short trip
				stick_o = e.position - raw.normalized() * _r() * 1.4 * 1.8; raw = raw.normalized() * 1.8
			if raw.length() > 0.3: learned["move"] = true
			stick_v = raw.limit_length(1.0); _move(raw.length() > RUN_AT); queue_redraw()
		elif e.index == look_id:
			var p: Node = main.get("player")
			if p:
				var s: float = p.get("sens")
				p.set("yaw", p.get("yaw") - e.relative.x * 0.007 * s)
				p.set("pitch", clampf(p.get("pitch") - e.relative.y * 0.005 * s, -1.1, 0.35)); p.set("look_t", 0.0)
		get_viewport().set_input_as_handled()

## A tap's press lasts long enough for the game to see it.
func _pulse(a: String) -> void:
	if not pulses.has(a): _act(a, true)
	pulses[a] = 0.15

func _act(a: String, on: bool) -> void:
	var ev := InputEventAction.new(); ev.action = a; ev.pressed = on; ev.strength = 1.0 if on else 0.0
	Input.parse_input_event(ev)

func _move(run := false) -> void:
	var v := stick_v
	for pair in [["right", v.x], ["left", -v.x], ["back", v.y], ["forward", -v.y]]:
		if pair[1] > 0.12: Input.action_press(pair[0], minf(pair[1] * 1.15, 1.0))
		else: Input.action_release(pair[0])
	if run and v.y < 0.3: Input.action_press("run")
	else: Input.action_release("run")
	var act: Node = main.get("action") if main else null  # down into a corner at speed: the handbrake
	if act != null and act.get("car") != null and v.y > 0.5 and absf(v.x) > 0.5 and act.get("car_v") > 6.0: Input.action_press("jump"); drift = true
	elif drift: Input.action_release("jump"); drift = false

func _reset() -> void:
	for i in held: _act(held[i], false)
	for a in pulses: _act(a, false)
	held.clear(); pulses.clear(); taps.clear(); stick_id = -1; look_id = -1; stick_v = Vector2.ZERO; _move(); queue_redraw()

## The canvas a phone lays its menus and buttons out on: 480 units across the short side (720 on a tablet), whatever its pixels.
static func fit(w: Window) -> void:
	var short := minf(w.size.x, w.size.y) / maxf(DisplayServer.screen_get_scale(), 1.0); var n := 720 if short >= 700.0 else 480
	w.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS; w.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND; w.content_scale_size = Vector2i(n, n)

## QA: the pause, hero and use buttons are on the screen, and nothing is parked in the lower right.
func qa_on_screen() -> bool:
	var all := Rect2(Vector2.ZERO, get_viewport_rect().size); var corner := Rect2(size * Vector2(0.7, 0.5), size * Vector2(0.3, 0.5))
	return size.is_equal_approx(all.size) and [_pause(), _who(), _pill(), _close()].all(func(b): return all.encloses(b) and not corner.intersects(b))

## QA hook: push the stick as if a thumb held it.
func qa_stick(v: Vector2) -> void:
	stick_v = v.limit_length(1.0); _move(v.length() > RUN_AT); queue_redraw()

## QA hook: a finger down or up.
func qa_finger(at: Vector2, down: bool, canceled := false) -> void:
	var e := InputEventScreenTouch.new(); e.index = 9; e.position = at; e.pressed = down; e.canceled = canceled; _input(e)

func _process(dt: float) -> void:
	var map_up: bool = main != null and main.get("state") == "map"
	var on := _live() or map_up
	if visible != on: visible = on
	if on_map != map_up: on_map = map_up; queue_redraw()
	for a in pulses.keys():
		pulses[a] -= dt
		if pulses[a] <= 0.0:
			pulses.erase(a)
			if not a in held.values(): _act(a, false)
	if not _live(): return
	since_tap += dt
	for i in taps:  # a right thumb held still: gun up or down; straight after a tap, it keeps firing and can drag to sweep
		var t: Dictionary = taps[i]; t.age += dt
		if i != look_id or t.moved or t.has("done") or held.has(i) or _radar(t.at): continue
		if t.again and t.age >= 0.15: held[i] = "shoot"; _act("shoot", true)
		elif t.age >= AIM_AT: t["done"] = true; _pulse("aim_toggle"); Input.vibrate_handheld(12)
	var act: Node = main.get("action")
	var now: String = act.use_label() if act else ""
	if now != label: label = now; queue_redraw()

func _draw() -> void:
	if on_map: _button(_close(), "CLOSE", false); return
	var r := _r()
	if stick_id >= 0:
		draw_circle(stick_o, r * 1.4, Color(1, 1, 1, 0.08)); draw_arc(stick_o, r * 1.4, 0, TAU, 48, Color(1, 1, 1, 0.75 if Input.is_action_pressed("run") else 0.3), 2.0, true)
		draw_circle(stick_o + stick_v * r * 1.4, r * 0.55, Color(1, 1, 1, 0.45))
	if not learned.has("move") and stick_id < 0: _hint(Vector2(0.17, 0.5), "drag to move")
	if not learned.has("shoot"): _hint(Vector2(0.72, (_pill().end.y + 60.0) / size.y), "drag to look · tap to shoot")  # under the button, upright or sideways
	_button(_pause(), "II", false)
	if _crew(): _button(_who(), str(main.get("who")).to_upper() + " ›", false)
	if label != "": _button(_pill(), label, "use" in held.values())

func _hint(at: Vector2, text: String) -> void:
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x; var p := size * at - Vector2(w * 0.5, 0.0)
	draw_string_outline(font, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, 6, Color(0, 0, 0, 0.45))
	draw_string(font, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(1, 1, 1, 0.75))

func _button(at: Rect2, text: String, down: bool) -> void:
	var box := StyleBoxFlat.new(); box.bg_color = Color(0, 0, 0, 0.65 if down else 0.4)
	box.set_corner_radius_all(int(at.size.y * 0.5)); box.set_border_width_all(2); box.border_color = Color(1, 1, 1, 0.35); box.anti_aliasing = true
	draw_style_box(box, at)
	var fs := 20; var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	draw_string(font, at.get_center() + Vector2(-w * 0.5, fs * 0.36), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1, 0.95))
