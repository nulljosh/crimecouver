extends CanvasLayer
## Everything you see on top of the city: the loading card, the opening, the title screen, settings, the pause card and the HUD.
## Look: full-screen pictures shot in the game, a heavy condensed wordmark (Seawall, our own face, tools/make_font.py), type
## on a shadow at the edge, a red TIP tag and a thin red bar. SeawallText for everything you read.

const NIGHT := Color("#0c0d10")
const ASPHALT := Color("#15171c")
const CURB := Color("#25272d")
const FOG := Color("#a3a6ad")
const PAPER := Color("#f3f1ec")
const INK := Color("#ffffff")
const RED := Color("#e0362c")
const JAY := Color("#1B5CFF")   # Scold's blue: the opening and the loading screens
const PINK := Color("#f2b8c6")

## The pictures behind the loading card, the opening and the title: all shot in the game (posters.gd, tools/posters.py).
## The first is the loading card's, and the only one the browser has from the start.
const ART := [
	{"name": "", "line": "", "tex": "res://assets/art/crew.jpg"},
	{"name": "JOSHUA", "line": "Quit his job. Loudly.", "tex": "res://assets/art/joshua.jpg"},
	{"name": "SARAH", "line": "Knows every alley in the West End.", "tex": "res://assets/art/sarah.jpg"},
	{"name": "BEN", "line": "Broke in Yaletown.", "tex": "res://assets/art/ben.jpg"},
	{"name": "DAD", "line": "Has a garage door opener for everything.", "tex": "res://assets/art/dad.jpg"},
	{"name": "", "line": "", "tex": "res://assets/art/getaway.jpg"},
	{"name": "", "line": "", "tex": "res://assets/art/skyline.jpg"},
	{"name": "", "line": "", "tex": "res://assets/art/run.jpg"},
	{"name": "", "line": "", "tex": "res://assets/art/night.jpg"},
]

## Loading tips: half are things that help, half are Vancouver. The joke is on the rain, the rent, the traffic and the
## seagulls, never on people having a hard time.
const TIPS := [
	"No witness, no stars. If somebody pulls out a phone, you have a few seconds before the call goes through.",
	"A cruiser that sees it happen doesn't need a phone call.",
	"The respray shop clears your stars for $100, as long as no cruiser is watching you drive in.",
	"New clothes shake one or two stars. So does being very sorry, but only in person.",
	"Park on the pad at home and your car will still be there tomorrow. Nowhere else in Vancouver can promise that.",
	"Tab jumps between Joshua, Dad, Ben and Sarah, wherever in the Lower Mainland they are.",
	"Pause, then Your missions. Write a job in plain English and play it.",
	"The gas station pays more than the corner store. It also explodes.",
	"M opens the map. Click anywhere and the GPS takes you there, bridge traffic included.",
	"The mountains are the real ones. If you can see them, it's about to rain.",
	"If you can't see them, it's raining.",
	"Food on the sidewalk heals you. We know. Eat it anyway.",
	"The middle lane of the Lions Gate changes direction. So do your plans.",
	"Every street here is real. The parking is worse.",
	"Somebody listed your hiding spot as a cozy junior studio. It has three offers.",
	"The Steam Clock whistles every fifteen minutes. Good cover for one gunshot.",
	"The seagulls at English Bay have a crew. Yours is smaller.",
	"Rain makes the road slick. Brake before the corner, then apologise to it.",
	"Four stars closes the bridges. Vancouver was going to do that anyway.",
	"Dad's truck is slow, loud and full of springs. Nobody has ever pulled it over.",
]


var main: Node
var display: Font
var body: Font
var hud: Label
var cross: Label
var money: Label
var ammo: Label  # gun and rounds, small, under the money
var hp_bg: ColorRect
var ar: ColorRect  # body armour, a thin blue bar over health
var hp: ColorRect
var st_bg: ColorRect
var st: ColorRect  # stamina, under health
var toast: Label
var stars: Label
var goal: Label
var big: Label
var keys: Label
var mode := ""
var screen: Control
var _intro: Tween
var _tex := {}
var _tip := 0
var _title_text := ""
var _built := 0

func _ready() -> void:
	layer = 10
	display = load("res://assets/Seawall.ttf")
	body = load("res://assets/SeawallText.ttf")
	_tip = randi() % TIPS.size()
	hud = _label("", 18, PAPER, HORIZONTAL_ALIGNMENT_LEFT); hud.position = Vector2(24, 18)
	hud.add_theme_constant_override("outline_size", 6); hud.add_theme_color_override("font_outline_color", Color(0, 0, 0, .8)); hud.visible = false; add_child(hud)
	hud.add_theme_font_size_override("font_size", 15); hud.modulate.a = 0.9
	stars = _label("", 26, Color("#ffd23f"), HORIZONTAL_ALIGNMENT_RIGHT, display); stars.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT); stars.offset_left = -420; stars.offset_right = -24; stars.offset_top = 12
	money = _label("", 22, Color("#8fe38a"), HORIZONTAL_ALIGNMENT_RIGHT, display); money.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT); money.offset_left = -420; money.offset_right = -24; money.offset_top = 46
	ammo = _label("", 14, PAPER, HORIZONTAL_ALIGNMENT_RIGHT); ammo.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT); ammo.offset_left = -420; ammo.offset_right = -24; ammo.offset_top = 76
	fps = _label("", 16, PAPER, HORIZONTAL_ALIGNMENT_LEFT); fps.position = Vector2(12, 8); fps.visible = false; add_child(fps)
	hp_bg = ColorRect.new(); hp_bg.color = Color(0, 0, 0, 0.6); hp_bg.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	hp_bg.offset_left = 22; hp_bg.offset_right = 242; hp_bg.offset_top = -27; hp_bg.offset_bottom = -19; hp_bg.visible = false; add_child(hp_bg)
	hp = ColorRect.new(); hp.color = Color("#5fd35a"); hp.position = Vector2(1, 1); hp.size = Vector2(218, 6); hp_bg.add_child(hp)
	ar = ColorRect.new(); ar.color = Color("#5ab4ff"); ar.position = Vector2(0, -6); ar.size = Vector2(0, 4); hp_bg.add_child(ar)
	st_bg = ColorRect.new(); st_bg.color = Color(0, 0, 0, 0.6); st_bg.position = Vector2(0, 10); st_bg.size = Vector2(220, 5); hp_bg.add_child(st_bg)
	st = ColorRect.new(); st.color = Color("#f2c94c"); st.position = Vector2(1, 1); st.size = Vector2(218, 3); st_bg.add_child(st)
	goal = _label("", 21, PAPER); goal.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE); goal.offset_top = -118; goal.offset_bottom = -78; _goal_place.call_deferred(); get_viewport().size_changed.connect(_goal_place)
	goal.grow_vertical = Control.GROW_DIRECTION_BEGIN  # a second line (the results on a pass) grows the label up, not off the bottom; one line stays put
	big = _label("", 22, PAPER); big.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE); big.offset_top = 96; big.add_theme_constant_override("outline_size", 5); big.add_theme_color_override("font_outline_color", Color.BLACK)  # quiet: no banner lettering over the street
	keys = _label("", 13, Color(1, 1, 1, .6)); keys.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE); keys.offset_top = -40; keys.offset_bottom = -14
	for l in [stars, goal, big, keys, money, ammo]:
		l.add_theme_constant_override("outline_size", 6); l.add_theme_color_override("font_outline_color", Color(0, 0, 0, .85)); l.visible = false; add_child(l)
	cross = _label("+", 24, Color(1, 1, 1, 0.9)); cross.set_anchors_and_offsets_preset(Control.PRESET_CENTER); cross.add_theme_constant_override("outline_size", 6)
	cross.add_theme_color_override("font_outline_color", Color(0, 0, 0, .8)); cross.visible = false; add_child(cross)
	toast = _label("", 16, PAPER); toast.set_anchors_preset(Control.PRESET_CENTER_BOTTOM); toast.position.y -= 90; toast.modulate.a = 0; add_child(toast)
	get_viewport().size_changed.connect(func(): if mode == "title": title(_title_text))

## In-game HUD: wanted stars top right, the objective along the bottom, mission banners across the middle.
var fps: Label      # Settings > Graphics > Show FPS
var hud_on := true  # Settings > Game > HUD
func street_hud(wanted: int, objective: String, banner: String, hint: String) -> void:
	var on := hud.visible and hud_on
	hud.modulate.a = 0.0  # the hero and street name are for the map only (main.open_map shows them)
	for l in [stars, goal, big, keys, ammo, hp_bg]: l.visible = on
	money.visible = false
	stars.text = "★".repeat(wanted) if wanted > 0 else ""
	if main.touch != null and not (main.pad and main.pad.on): objective = objective.replace("(E)", "(tap CAR)"); hint = ""  # no keys on a phone
	if main.pad: objective = main.pad.prompt(objective)
	if main.touch != null and mode in ["pause", "settings_pause"]: objective = ""  # the menu is on top of it
	goal.text = objective; keys.text = hint
	var parts := banner.split("\n")
	big.text = parts[0] if banner != "" else ""
	if parts.size() > 1 and banner != "": goal.text = "\n".join(parts.slice(1))  # every line under the title (a pass has the results line too)

## Stamina bar on foot: yellow, orange when winded.
func set_stamina(f: float, winded: bool) -> void:
	st.size.x = 218.0 * clampf(f, 0.0, 1.0); st.color = Color("#ff8a3b") if winded else Color("#f2c94c")

## In a car the second bar is the car: its length is the engine, its colour the body (blue fine, orange beat up, red about to go).
func set_car(body: float, eng: float) -> void:
	st.size.x = 218.0 * clampf(eng, 0.0, 1.0); st.color = Color("#5ab4ff") if body > 0.55 else (Color("#ff8a3b") if body > 0.25 else Color("#ff3b30"))

## Health bar under the radar: green, red when low.
func set_health(f: float) -> void:
	hp.size.x = 218.0 * clampf(f, 0.0, 1.0); hp.color = Color("#5fd35a") if f > 0.3 else Color("#ff3b30")

func set_armour(f: float) -> void:
	ar.size.x = 220.0 * clampf(f, 0.0, 1.0); ar.visible = f > 0.0

## Money the way the HUD shows it: $1,234.
func dollars(n: int) -> String:
	var s := str(absi(n)); var out := ""
	while s.length() > 3: out = "," + s.right(3) + out; s = s.left(s.length() - 3)
	return ("-$" if n < 0 else "$") + s + out

# --- pieces ---------------------------------------------------------------

func _spaced(f: Font, px: int) -> FontVariation:
	var v := FontVariation.new(); v.base_font = f; v.spacing_glyph = px; return v

func _label(text: String, size: int, col: Color, align := HORIZONTAL_ALIGNMENT_CENTER, font: Font = null) -> Label:
	var l := Label.new(); l.text = text; l.horizontal_alignment = align
	l.add_theme_font_override("font", font if font else body); l.add_theme_font_size_override("font_size", size); l.add_theme_color_override("font_color", col)
	return l

func _caps(text: String, size: int, col: Color) -> Label:
	return _label(text, size, col, HORIZONTAL_ALIGNMENT_CENTER, _spaced(body, 6))

## Headings: the plain text face at under half the asked size. Only the wordmark keeps the tall logo type (_logo).
func _big(text: String, size: int, col: Color, align := HORIZONTAL_ALIGNMENT_CENTER) -> Label:
	var l := _label(text, int(size * 0.45), col, align, _spaced(body, 2))
	l.add_theme_constant_override("outline_size", 4); l.add_theme_color_override("font_outline_color", Color.BLACK)
	return l

## Tall condensed display type with a hard black outline, like a printed logo.
func _logo(text: String, size: int, col: Color, align := HORIZONTAL_ALIGNMENT_CENTER) -> Label:
	var l := _label(text, size, col, align, _spaced(display, maxi(1, size / 40)))
	l.add_theme_constant_override("outline_size", maxi(4, size / 9)); l.add_theme_color_override("font_outline_color", Color.BLACK)
	return l

func _wordmark(size: int, align := HORIZONTAL_ALIGNMENT_CENTER, top := RED) -> VBoxContainer:
	var v := VBoxContainer.new(); v.alignment = BoxContainer.ALIGNMENT_CENTER; v.add_theme_constant_override("separation", -int(size * 0.36))
	v.add_child(_logo("CRIME", int(size * 1.25), top, align))
	v.add_child(_logo("COUVER", size, INK, align))
	return v

func _rule(w := 260) -> Control:
	var c := CenterContainer.new(); var v := VBoxContainer.new(); v.add_theme_constant_override("separation", 3)
	for i in 2:
		var r := ColorRect.new(); r.color = PINK; r.custom_minimum_size = Vector2(w, 1); v.add_child(r)
	c.add_child(v); return c

func _box(bg: Color, border: Color, pad := 24) -> StyleBoxFlat:
	var s := StyleBoxFlat.new(); s.bg_color = bg; s.border_color = border; s.set_border_width_all(2 if border.a > 0 else 0)
	s.set_content_margin_all(pad); return s

func _card() -> PanelContainer:
	var p := PanelContainer.new(); p.add_theme_stylebox_override("panel", _box(Color(ASPHALT, .94), CURB, 26))
	p.custom_minimum_size = Vector2(380, 0); return p

func _button(text: String, cb: Callable, align := HORIZONTAL_ALIGNMENT_CENTER) -> Button:
	var b := Button.new(); b.text = text; b.custom_minimum_size = Vector2(320, 50); b.focus_mode = Control.FOCUS_ALL; b.alignment = align
	b.add_theme_font_override("font", body); b.add_theme_font_size_override("font_size", 24)
	b.add_theme_color_override("font_color", PAPER); b.add_theme_color_override("font_hover_color", INK); b.add_theme_color_override("font_focus_color", INK)
	b.add_theme_stylebox_override("normal", _box(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 14))
	b.add_theme_stylebox_override("hover", _box(RED, Color(0, 0, 0, 0), 14))
	b.add_theme_stylebox_override("focus", _box(Color(RED, .85), Color(0, 0, 0, 0), 14))
	b.add_theme_stylebox_override("pressed", _box(RED.darkened(.2), Color(0, 0, 0, 0), 14))
	b.mouse_entered.connect(b.grab_focus); b.pressed.connect(cb)
	b.focus_entered.connect(func(): if Time.get_ticks_msec() - _built > 200: _sfx("hover"))
	b.pressed.connect(_sfx.bind("click"), CONNECT_DEFERRED); return b

func _sfx(what: String) -> void:
	if main and main.get("audio"): main.audio.ui(what)

func _screen(shade: float) -> VBoxContainer:
	if _intro and _intro.is_valid(): _intro.kill()
	if screen: screen.queue_free()
	screen = Control.new(); screen.set_anchors_preset(Control.PRESET_FULL_RECT); add_child(screen); move_child(screen, 0); _built = Time.get_ticks_msec()
	var bg := ColorRect.new(); bg.color = Color(NIGHT, shade); bg.set_anchors_preset(Control.PRESET_FULL_RECT); bg.mouse_filter = Control.MOUSE_FILTER_IGNORE; screen.add_child(bg)
	var cc := CenterContainer.new(); cc.set_anchors_preset(Control.PRESET_FULL_RECT); screen.add_child(cc)
	var v := VBoxContainer.new(); v.alignment = BoxContainer.ALIGNMENT_CENTER; v.add_theme_constant_override("separation", 14); cc.add_child(v)
	v.minimum_size_changed.connect(_fit.bind(cc, v)); _fit.call_deferred(cc, v)
	return v

## A menu bigger than the screen (settings on a phone) shrinks to fit it.
func _fit(cc: Control, v: Control) -> void:
	if not is_instance_valid(cc) or not is_instance_valid(v): return
	var s := _size(); var m := v.get_combined_minimum_size(); cc.pivot_offset = s / 2.0
	cc.scale = Vector2.ONE * minf(1.0, minf((s.x - 16.0) / maxf(m.x, 1.0), (s.y - 16.0) / maxf(m.y, 1.0)))

## On a phone the objective keeps clear of the thumbs: between the radar and the buttons, or above them held upright.
func _goal_place() -> void:
	if main.touch == null: return
	var s := _size(); var tall := s.y > s.x; goal.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; goal.add_theme_font_size_override("font_size", 17)
	goal.offset_left = 16.0 if tall else 160.0; goal.offset_right = -16.0 if tall else -300.0
	goal.offset_top = -350.0 if tall else -90.0; goal.offset_bottom = -300.0 if tall else -30.0
	big.offset_top = 250.0 if tall else 96.0; big.add_theme_font_size_override("font_size", 19)

func _focus_first(c: Node) -> void:
	for b in c.find_children("*", "Button", true, false): (b as Button).grab_focus.call_deferred(); return

func _size() -> Vector2:
	return get_viewport().get_visible_rect().size

func _art(i: int) -> Texture2D:
	var a: Dictionary = ART[posmod(i, ART.size())]
	if not _tex.has(a.tex): _tex[a.tex] = load(a.tex)
	return _tex[a.tex]

## One picture filling `r`, pushing in slowly.
func _picture(r: Rect2, i: int, push := 0.06, secs := 14.0) -> Control:
	var cell := Control.new(); cell.position = r.position; cell.size = r.size; cell.clip_contents = true; cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tr := TextureRect.new(); tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	tr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS; tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tr.texture = _art(i); tr.size = r.size; tr.pivot_offset = r.size * Vector2(0.5, 0.42); cell.add_child(tr); cell.set_meta("art", tr); cell.set_meta("i", i)
	if push > 0.0: cell.create_tween().tween_property(tr, "scale", Vector2.ONE * (1.0 + push), secs)
	return cell

## A shadow fading in from one edge, so type reads over any picture. from and to are corners of the rectangle, 0 to 1.
func _shade(r: Rect2, from: Vector2, to: Vector2, dark := 0.9) -> TextureRect:
	var g := Gradient.new(); g.set_color(0, Color(0.02, 0.025, 0.035, dark)); g.set_color(1, Color(0.02, 0.025, 0.035, 0.0))
	var t := GradientTexture2D.new(); t.gradient = g; t.fill_from = from; t.fill_to = to; t.width = 128; t.height = 128
	var tr := TextureRect.new(); tr.texture = t; tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; tr.position = r.position; tr.size = r.size; tr.mouse_filter = Control.MOUSE_FILTER_IGNORE; return tr

## A caption tag in the corner of a panel: red block, condensed white type.
func _tag(text: String, size := 22, col := RED) -> PanelContainer:
	var p := PanelContainer.new(); var sb := _box(col, Color(0, 0, 0, 0), 0); sb.content_margin_left = 12; sb.content_margin_right = 12; sb.content_margin_top = 2; sb.content_margin_bottom = 2
	p.add_theme_stylebox_override("panel", sb); p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(_label(text, size, INK, HORIZONTAL_ALIGNMENT_LEFT, _spaced(display, 2))); return p

## The bottom strip every loading screen has: TIP tag, the joke, and on the right a spinner, a word and a bar.
## UI sized in pixels reads tiny full screen on a 4K or 5K display: k scales the loading card with the screen height (1 at 720p and below).
func _k() -> float:
	return clampf(_size().y / 720.0 if main.touch == null else minf(_size().y / 720.0, _size().x / 1000.0), 1.0, 3.0)

func _tip_bar(h: float, loading: bool) -> Control:
	var s := _size(); var k := _k(); h *= k
	var bar := Control.new(); bar.position = Vector2(0, s.y - h); bar.size = Vector2(s.x, h); bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg := ColorRect.new(); bg.color = Color(0, 0, 0, .55); bg.set_anchors_preset(Control.PRESET_FULL_RECT); bg.mouse_filter = Control.MOUSE_FILTER_IGNORE; bar.add_child(bg)
	var row := HBoxContainer.new(); row.position = Vector2(28 * k, 0); row.size = Vector2(s.x - 56 * k, h); row.add_theme_constant_override("separation", int(16 * k)); row.alignment = BoxContainer.ALIGNMENT_BEGIN
	var slim := main.touch != null and s.x < 700.0; if slim: row.position.x = 12; row.size.x = s.x - 24  # a phone held upright
	var tag := _tag("TIP", 15 if slim else int(20 * k), JAY); tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER; row.add_child(tag)
	var tip := _label(TIPS[_tip], 13 if slim else int(17 * k), PAPER, HORIZONTAL_ALIGNMENT_LEFT); tip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tip.vertical_alignment = VERTICAL_ALIGNMENT_CENTER; tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; tip.size_flags_vertical = Control.SIZE_FILL
	row.add_child(tip); bar.set_meta("tip", tip); bar.add_child(row)
	if loading:
		var spin := Control.new(); spin.custom_minimum_size = Vector2(26, 26) * k; spin.size_flags_vertical = Control.SIZE_SHRINK_CENTER; spin.pivot_offset = Vector2(13, 13) * k
		spin.draw.connect(func():
			spin.draw_arc(Vector2(13, 13) * k, 10 * k, 0, TAU, 32, Color(INK, .18), 3.0 * k, true)
			spin.draw_arc(Vector2(13, 13) * k, 10 * k, 0, TAU * 0.3, 16, INK, 3.0 * k, true))
		spin.create_tween().set_loops().tween_property(spin, "rotation", TAU, 0.9).from(0.0)
		row.add_child(spin); var w := _label("LOADING", int(22 * k), INK, HORIZONTAL_ALIGNMENT_LEFT, _spaced(display, 3)); w.size_flags_vertical = Control.SIZE_SHRINK_CENTER; w.visible = not slim; row.add_child(w)
		bar.set_meta("word", w)
		var track := ColorRect.new(); track.color = Color(INK, .12); track.position = Vector2(0, 0); track.size = Vector2(s.x, 4 * k); bar.add_child(track)
		var fill := ColorRect.new(); fill.color = JAY; fill.size = Vector2(s.x * 0.34, 4 * k); bar.add_child(fill); bar.set_meta("fill", fill)
	return bar

func _next_tip(bar: Control) -> void:
	var tip: Label = bar.get_meta("tip")
	var tw := tip.create_tween(); tw.tween_property(tip, "modulate:a", 0.0, 0.35)
	tw.tween_callback(func(): _tip = (_tip + 1) % TIPS.size(); tip.text = TIPS[_tip])
	tw.tween_property(tip, "modulate:a", 1.0, 0.35)

## Letterbox bars for a mission's opening shot: in, held for `secs`, out. Behind the rest of the HUD.
var _bars: Array[ColorRect] = []
var _bars_tw: Tween
var bars_on := 0.0
func letterbox(secs: float) -> void:
	if main.touch != null: return  # the bars would cover FIRE, RUN and JUMP on a phone
	if _bars.is_empty():
		for i in 2:
			var r := ColorRect.new(); r.color = Color(0, 0, 0, 1); r.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(r); move_child(r, 0); _bars.append(r)
	if _bars_tw and _bars_tw.is_valid(): _bars_tw.kill()
	_bars_tw = create_tween(); _bars_tw.tween_method(_set_bars, bars_on, 1.0, 0.45).set_trans(Tween.TRANS_CUBIC)
	_bars_tw.tween_interval(secs); _bars_tw.tween_method(_set_bars, 1.0, 0.0, 0.45).set_trans(Tween.TRANS_CUBIC)
func _set_bars(f: float) -> void:
	bars_on = f; var vs := get_viewport().get_visible_rect().size; var h := vs.y * 0.11 * f
	_bars[0].position = Vector2.ZERO; _bars[0].size = Vector2(vs.x, h)
	_bars[1].position = Vector2(0, vs.y - h); _bars[1].size = Vector2(vs.x, h)

## A phone call mid-mission (Mom, mostly): a card top left with who's calling and what they say, gone after 6 s.
var phone: PanelContainer
var _phone_tw: Tween
var calls: Array = []  # calls waiting: one ringing while another is up waits its turn
func hang_up() -> void:
	calls.clear()
	if phone: phone.visible = false
	if _phone_tw and _phone_tw.is_valid(): _phone_tw.kill()
func call_card(who: String, line: String) -> void:
	if "--nohud" in OS.get_cmdline_user_args(): return
	if phone != null and phone.visible and phone.modulate.a > 0.99: calls.append([who, line]); return
	if phone == null:
		phone = PanelContainer.new(); phone.position = Vector2(24, 24); phone.custom_minimum_size = Vector2(360, 0)
		if main.touch != null: phone.position = Vector2(16, 112 if _size().x < 700.0 else 16); phone.custom_minimum_size.x = minf(360.0, _size().x - 32.0)
		var sb := StyleBoxFlat.new(); sb.bg_color = Color(0.04, 0.045, 0.06, 0.88); sb.border_color = Color("#5fd35a"); sb.border_width_left = 4
		sb.content_margin_left = 18; sb.content_margin_right = 16; sb.content_margin_top = 10; sb.content_margin_bottom = 12; phone.add_theme_stylebox_override("panel", sb)
		var box := VBoxContainer.new(); box.name = "Box"; phone.add_child(box)
		var top := _label("", 15, Color("#5fd35a"), HORIZONTAL_ALIGNMENT_LEFT); top.name = "Who"; box.add_child(top)
		var body_l := _label("", 18, PAPER, HORIZONTAL_ALIGNMENT_LEFT); body_l.name = "Line"; body_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; body_l.custom_minimum_size = Vector2(320, 0); box.add_child(body_l)
		add_child(phone)
	(phone.get_node("Box/Who") as Label).text = "PHONE   " + who
	(phone.get_node("Box/Line") as Label).text = line
	phone.visible = true; phone.modulate.a = 1.0
	if _phone_tw and _phone_tw.is_valid(): _phone_tw.kill()
	_phone_tw = create_tween(); _phone_tw.tween_property(phone, "modulate:a", 0.0, 0.5).set_delay(6.0)
	_phone_tw.tween_callback(func():
		phone.visible = false
		if not calls.is_empty(): var c: Array = calls.pop_front(); call_card(c[0], c[1]))

## A post about you, sliding in under the ammo count for 7 s. Phones have no room for it: theirs is on the pause screen.
var post_box: PanelContainer
var _post_tw: Tween
func post_card(who: String, text: String) -> void:
	if main.touch != null or not hud_on or "--nohud" in OS.get_cmdline_user_args(): return
	if post_box: post_box.queue_free()
	if _post_tw and _post_tw.is_valid(): _post_tw.kill()
	post_box = PanelContainer.new(); var sb := StyleBoxFlat.new(); sb.bg_color = Color(0.04, 0.045, 0.06, 0.82); sb.set_corner_radius_all(10); sb.set_content_margin_all(12); post_box.add_theme_stylebox_override("panel", sb)
	post_box.set_anchors_preset(Control.PRESET_TOP_RIGHT); post_box.custom_minimum_size.x = 300; post_box.offset_left = -324; post_box.offset_right = -24; post_box.offset_top = 112
	post_box.mouse_filter = Control.MOUSE_FILTER_IGNORE; post_box.add_child(_post(who, text, 276)); add_child(post_box); post_box.modulate.a = 0.0
	_post_tw = create_tween(); _post_tw.tween_property(post_box, "modulate:a", 1.0, 0.25); _post_tw.tween_property(post_box, "modulate:a", 0.0, 0.5).set_delay(7.0); _post_tw.tween_callback(post_box.queue_free)

func _post(who: String, text: String, w: float) -> Control:
	var b := VBoxContainer.new(); b.add_theme_constant_override("separation", 2); b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(_label(who, 13, Color("#7fb2ff"), HORIZONTAL_ALIGNMENT_LEFT))
	var l := _label(text, 15, PAPER, HORIZONTAL_ALIGNMENT_LEFT); l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; l.custom_minimum_size.x = w; b.add_child(l); return b

## The switch wheel: everyone along the bottom, the lit one is who you get on letting go. [name, in the gang, jobs to go]
var _wheel: Control
func hero_wheel(rows: Array, lit: String, pad_on: bool) -> void:
	if _wheel: _wheel.queue_free(); _wheel = null
	if rows.is_empty(): return
	var v := VBoxContainer.new(); add_child(v); _wheel = v; v.add_theme_constant_override("separation", 10)
	v.set_anchors_preset(Control.PRESET_CENTER_BOTTOM); v.grow_horizontal = Control.GROW_DIRECTION_BOTH; v.grow_vertical = Control.GROW_DIRECTION_BEGIN
	v.offset_bottom = -140.0
	var h := HBoxContainer.new(); h.add_theme_constant_override("separation", 12); h.alignment = BoxContainer.ALIGNMENT_CENTER; v.add_child(h)
	for r in rows:
		var p := PanelContainer.new(); var on: bool = r[0] == lit
		p.add_theme_stylebox_override("panel", _box(Color("#ffd23f") if on else Color(ASPHALT, 0.92), CURB, 16)); p.custom_minimum_size = Vector2(150, 64); h.add_child(p)
		var shown: String = "Dad" if r[0] == "Brian" else r[0]
		p.add_child(_label(shown if r[1] else "%s\n%d more job%s" % [shown, r[2], "" if r[2] == 1 else "s"], 24 if on else 18, ASPHALT if on else Color(PAPER, 1.0 if r[1] else 0.45)))
	v.add_child(_label("Let go to switch   ·   " + (main.pad.names("{A} for the next one") if pad_on else "A or D for the next one"), 15, PAPER))

func say(text: String) -> void:
	if "--nohud" in OS.get_cmdline_user_args(): return  # trailer footage: no radio or pickup toasts
	toast.text = text; toast.modulate.a = 1
	create_tween().tween_property(toast, "modulate:a", 0.0, 0.6).set_delay(1.4)

func clear() -> void:
	if _intro and _intro.is_valid(): _intro.kill()
	if screen: screen.queue_free(); screen = null
	mode = ""

func _blank() -> Control:
	if _intro and _intro.is_valid(): _intro.kill()
	if screen: screen.queue_free()
	screen = Control.new(); screen.set_anchors_preset(Control.PRESET_FULL_RECT); add_child(screen); move_child(screen, 0); _built = Time.get_ticks_msec()
	return screen

## The loading card: the crew full screen, the wordmark, the tip strip with its spinner and bar.
## The city builds on this thread, so this is the frame you see until it is done; the intro picks it up from here.
func _loading_card() -> Control:
	var s := _size(); var root := Control.new(); root.set_anchors_preset(Control.PRESET_FULL_RECT); root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var k := _k(); var h := 64.0; root.add_child(_picture(Rect2(Vector2.ZERO, s), 0, 0.0))
	root.add_child(_shade(Rect2(0, s.y * 0.45, s.x, s.y * 0.55), Vector2(0, 1), Vector2(0, 0)))
	var size := int(minf(92.0 * k, s.x * 0.16)); var mark := _wordmark(size, HORIZONTAL_ALIGNMENT_LEFT, JAY); mark.position = Vector2(28.0 * k, s.y - h * k - size * 2.35); mark.size = Vector2(s.x * 0.6, size * 2.1); root.add_child(mark)
	var bar := _tip_bar(h, true); root.add_child(bar); root.set_meta("bar", bar)
	return root

# --- screens ---------------------------------------------------------------

func loading() -> void:
	mode = "loading"; _blank().add_child(_loading_card())

## The studio's card, to Scold's brand kit (the scold repo): Night behind the logo made for dark, "presents" in Crest,
## in Lamp. The logo is used as drawn, with its clear space.
func _scold_card(s: Vector2) -> ColorRect:
	var card := ColorRect.new(); card.name = "Scold"; card.color = Color("#0B1533"); card.set_anchors_preset(Control.PRESET_FULL_RECT)
	var w := minf(s.x * 0.5, 640.0 * _k()); var logo := TextureRect.new(); logo.texture = load("res://assets/scold/logo-on-dark.png")
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.size = Vector2(w, w * 1024.0 / 2850.0); logo.position = Vector2((s.x - w) / 2.0, s.y / 2.0 - logo.size.y * 0.75); card.add_child(logo)
	var word := _label("presents", int(w * 0.085), Color("#FFCA30"), HORIZONTAL_ALIGNMENT_CENTER, load("res://assets/scold/Crest-Heavy.ttf"))
	word.position = Vector2(0, logo.position.y + logo.size.y + w * 0.05); word.size = Vector2(s.x, w * 0.12); card.add_child(word)
	return card

## About nine seconds, any key skips. The loading card finishes, the four of them get a shot and a name each, the getaway,
## then the real city from the air and the wordmark.
func intro() -> void:
	mode = "intro"; var root := _blank(); var s := _size(); var k := _k(); var full := Rect2(Vector2.ZERO, s)
	var shots := []
	for i in [1, 2, 3, 4, 5]:
		var p := _picture(full, i, 0.0); p.modulate.a = 0; root.add_child(p); shots.append(p)
		if ART[i].name == "": continue
		p.add_child(_shade(Rect2(0, s.y * 0.5, s.x, s.y * 0.5), Vector2(0, 1), Vector2(0, 0), 0.85))
		var v := VBoxContainer.new(); v.position = Vector2(56.0 * k, s.y - 230.0 * k); v.size = Vector2(s.x - 112.0 * k, 190.0 * k); v.add_theme_constant_override("separation", -int(8 * k)); p.add_child(v)
		v.add_child(_big(ART[i].name, int(minf(132.0 * k, s.x * 0.2)), JAY if i == 1 else INK, HORIZONTAL_ALIGNMENT_LEFT)); v.add_child(_label(ART[i].line, int(24 * k), PAPER, HORIZONTAL_ALIGNMENT_LEFT))
	var black := _scold_card(s); black.modulate.a = 0; root.add_child(black)
	var place := _tag("VANCOUVER, BRITISH COLUMBIA", int(28 * k), JAY); place.position = Vector2(48 * k, s.y - 100 * k); place.modulate.a = 0; root.add_child(place)
	var scrim := ColorRect.new(); scrim.color = Color(0, 0, 0, .48); scrim.set_anchors_preset(Control.PRESET_FULL_RECT); scrim.modulate.a = 0; root.add_child(scrim)
	var mark := _wordmark(int(minf(150.0 * k, s.x * 0.17)), HORIZONTAL_ALIGNMENT_CENTER, JAY); var cc := CenterContainer.new(); cc.set_anchors_preset(Control.PRESET_FULL_RECT); cc.add_child(mark); cc.modulate.a = 0
	cc.pivot_offset = s / 2; root.add_child(cc)
	var card := _loading_card(); root.add_child(card)
	var bar: Control = card.get_meta("bar"); var fill: ColorRect = bar.get_meta("fill")
	var skip := _label("Tap to skip" if main.touch != null or DisplayServer.is_touchscreen_available() else "Press any key to skip", 13, FOG, HORIZONTAL_ALIGNMENT_RIGHT); skip.position = Vector2(s.x - 240, 14); skip.size.x = 220; root.add_child(skip)
	_intro = create_tween()
	_intro.tween_property(fill, "size:x", s.x, 0.6).set_trans(Tween.TRANS_CUBIC)
	_intro.tween_callback(func(): (bar.get_meta("word") as Label).text = "READY")
	_intro.tween_interval(0.2)
	_intro.tween_callback(func(): black.modulate.a = 1; card.modulate.a = 0)
	_intro.tween_interval(0.8)
	for p: Control in shots:  # hard cuts, each one still moving
		var tr: TextureRect = p.get_meta("art")
		_intro.tween_callback(func(): black.modulate.a = 0; p.modulate.a = 1; tr.scale = Vector2.ONE * 1.10)
		_intro.tween_property(tr, "scale", Vector2.ONE, 0.95).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)
	_intro.tween_callback(func(): for p: Control in shots.slice(0, 4): p.modulate.a = 0)
	_intro.tween_property(shots[4], "modulate:a", 0.0, 0.5)
	_intro.tween_property(place, "modulate:a", 1.0, 0.25)
	_intro.tween_interval(1.0)
	_intro.tween_property(place, "modulate:a", 0.0, 0.3)
	_intro.tween_callback(func(): cc.scale = Vector2(1.25, 1.25))
	_intro.tween_property(cc, "modulate:a", 1.0, 0.12)
	_intro.parallel().tween_property(scrim, "modulate:a", 1.0, 0.4)
	_intro.parallel().tween_property(cc, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_intro.tween_interval(1.8)
	_intro.tween_callback(main.show_title)

## Title: one picture, full screen, changing every few seconds. The wordmark and the menu stand on the shadow down the left
## (below the picture on a phone held upright). Along the bottom, the tip strip.
func title(continue_text: String) -> void:
	mode = "title"; _title_text = continue_text; var root := _blank(); var s := _size()
	var tip_h := 52.0 * _k(); var left := clampf(s.x * 0.36, 400.0, 620.0); var bottom := s.y - tip_h
	var tall: bool = main.touch != null and s.y > s.x; var short: bool = main.touch != null and s.y < 600.0; var top := 0.0
	var pic := Rect2(Vector2.ZERO, s)
	if tall: left = s.x; top = bottom * 0.34; pic = Rect2(0, 0, s.x, s.y * 0.52)
	var bg := ColorRect.new(); bg.color = NIGHT; bg.set_anchors_preset(Control.PRESET_FULL_RECT); bg.mouse_filter = Control.MOUSE_FILTER_IGNORE; root.add_child(bg)
	var reel := Control.new(); reel.set_anchors_preset(Control.PRESET_FULL_RECT); reel.mouse_filter = Control.MOUSE_FILTER_IGNORE; root.add_child(reel)
	reel.add_child(_picture(pic, 0)); var show := root.create_tween().set_loops(); show.tween_interval(8.0); show.tween_callback(_next_picture.bind(reel, pic))
	root.add_child(_shade(Rect2(0, 0, s.x * 0.62, s.y), Vector2(0, 0), Vector2(1, 0), 0.94) if not tall else _shade(Rect2(0, s.y * 0.2, s.x, s.y * 0.8), Vector2(0, 0.42), Vector2(0, 0), 1.0))
	if not OS.has_feature("web"):  # the city behind is covered: don't draw it (a browser is still warming up its shaders on it)
		var vp := get_viewport(); vp.disable_3d = true; root.tree_exiting.connect(func(): vp.disable_3d = false)
	# menu column
	var v := VBoxContainer.new(); var pad := Vector2(56 if not (short or tall) else 28, 14 if short else 44); v.position = Vector2(0, top) + pad; v.size = Vector2(left, bottom - top) - pad * 2.0; v.add_theme_constant_override("separation", 6)
	root.add_child(v)
	if not short: v.add_child(_label("A  SCOLD  GAME", 20, PINK, HORIZONTAL_ALIGNMENT_LEFT, _spaced(body, 5)))
	var size := int(minf(clampf(v.size.x * 0.24, 72.0, 140.0), minf(v.size.x / 4.2, s.y * 0.16))); v.add_child(_wordmark(size, HORIZONTAL_ALIGNMENT_LEFT))
	var gap := Control.new(); gap.size_flags_vertical = Control.SIZE_EXPAND_FILL; v.add_child(gap)
	var b := VBoxContainer.new(); b.add_theme_constant_override("separation", 2); v.add_child(b)
	var L := HORIZONTAL_ALIGNMENT_LEFT
	if continue_text != "":
		b.add_child(_button("Continue", main.continue_game, L))
		var c := _label(continue_text, 16, FOG, L); c.add_theme_constant_override("margin_left", 14); b.add_child(c)
	b.add_child(_button("New game", main.new_game, L))
	var any := false
	for i in main.SLOTS: any = any or not main.slot_info(i).is_empty()
	if any: b.add_child(_button("Load game", func(): settings(title.bind(continue_text), "SAVES"), L))
	b.add_child(_button("Settings", func(): settings(title.bind(continue_text)), L))
	if not (OS.has_feature("web") or OS.has_feature("ios")): b.add_child(_button("Quit", main.quit_game, L))  # browsers and iOS have no quit
	for x in b.get_children(): if x is Button: x.custom_minimum_size.x = 0; x.add_theme_font_size_override("font_size", 32)  # the menu list is the screen: big, like a poster
	if main.touch != null:  # five rows have to fit a phone on its side, and still be easy to hit
		for x in b.get_children():
			if not x is Button: continue
			x.add_theme_font_size_override("font_size", 22 if short else 28); x.custom_minimum_size.y = 40 if short else 54
			for st_name in ["normal", "hover", "focus", "pressed"]:
				var bx: StyleBoxFlat = x.get_theme_stylebox(st_name).duplicate(); bx.content_margin_top = 3; bx.content_margin_bottom = 3; x.add_theme_stylebox_override(st_name, bx)
	var foot := _label("Version " + str(ProjectSettings.get_setting("application/config/version", "")), 15, FOG, L); v.add_child(foot)
	var bar := _tip_bar(tip_h / _k(), false); root.add_child(bar)
	var ver := root.create_tween().set_loops(); ver.tween_interval(7.0); ver.tween_callback(_next_tip.bind(bar))
	_focus_first(b)

## The title's next picture fades in over the last one.
func _next_picture(reel: Control, r: Rect2) -> void:
	var old: Control = reel.get_child(-1); var p := _picture(r, int(old.get_meta("i")) + 1); p.modulate.a = 0; reel.add_child(p)
	var tw := p.create_tween(); tw.tween_property(p, "modulate:a", 1.0, 1.2); tw.tween_callback(old.queue_free)

func pause() -> void:
	mode = "pause"; var v := _screen(0.55)
	if main.touch != null: goal.text = ""
	v.add_child(_big("PAUSED", 72, INK))
	v.add_child(_rule(180))
	var cc := CenterContainer.new(); var card := _card(); cc.add_child(card); v.add_child(cc)
	var b := VBoxContainer.new(); b.add_theme_constant_override("separation", 6); card.add_child(b)
	b.add_child(_button("Resume", main.resume))
	b.add_child(_button("Map", main.open_map))
	b.add_child(_button("Save game", func(): say("Saved to slot %d" % (main.slot() + 1) if main.save_game() else "Could not save")))
	b.add_child(_button("Load game", func(): settings(pause, "SAVES")))
	b.add_child(_button("Your missions (beta)", func(): main.maker.page(pause)))
	b.add_child(_button("Settings", func(): settings(pause)))
	b.add_child(_button("Quit to title", main.to_title))
	if main.action and not main.action.folk.feed.is_empty():  # what people are saying about you
		v.add_child(_caps("THE FEED", 13, Color("#9aa3ad")))
		for f in main.action.folk.feed.slice(0, 2 if _size().y < 600.0 else 4): var fc := CenterContainer.new(); fc.add_child(_post(f[0], f[1], minf(420.0, _size().x - 48.0))); v.add_child(fc)
	_focus_first(b)

func settings(back: Callable, first := "GRAPHICS") -> void:
	var was := mode; mode = "settings_" + was; var v := _screen(0.6 if was == "pause" else 0.7)
	v.add_child(_big("SETTINGS", 72, INK))
	v.add_child(_rule(180))
	var cc := CenterContainer.new(); var card := _card(); cc.add_child(card); v.add_child(cc)
	var box := VBoxContainer.new(); box.add_theme_constant_override("separation", 18); card.add_child(box)
	var tall: bool = main.touch != null and _size().y > _size().x; var tabs: Container = HFlowContainer.new() if tall else HBoxContainer.new()
	tabs.set("alignment", 1); for sep in ["separation", "h_separation", "v_separation"]: tabs.add_theme_constant_override(sep, 10)
	if tall: tabs.custom_minimum_size.x = 480
	box.add_child(tabs)
	var g := GridContainer.new(); g.columns = 2 if tall else 4; g.add_theme_constant_override("h_separation", 24); g.add_theme_constant_override("v_separation", 14); box.add_child(g)
	settings_grid = g
	for t in SETTINGS_TABS:
		var b := _button(t, func(): settings_tab(t)); b.custom_minimum_size = Vector2(150, 40); tabs.add_child(b)
	settings_tab(first)
	var bc := CenterContainer.new(); var two := HBoxContainer.new(); two.add_theme_constant_override("separation", 12); bc.add_child(two); v.add_child(bc)
	var back_b := _button("Back", back); var cred_b := _button("Credits", func(): credits(func(): mode = was; settings(back, settings_on)))
	for x in [back_b, cred_b]: x.custom_minimum_size.x = 200; two.add_child(x)
	back_b.grab_focus.call_deferred()
	set_meta("back", back)

## Who made what, and whose data is in it. Scrolls with the wheel, a finger or a stick.
var credit_roll: ScrollContainer
func credits(back: Callable) -> void:
	mode = "credits"; var v := _screen(0.8); set_meta("back", back)
	v.add_child(_big("CREDITS", 72, INK)); v.add_child(_rule(180))
	var s := _size(); var w := minf(760.0, s.x - 60.0)
	credit_roll = ScrollContainer.new(); credit_roll.custom_minimum_size = Vector2(w, maxf(160.0, s.y - 330.0)); credit_roll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED; v.add_child(credit_roll)
	var list := VBoxContainer.new(); list.add_theme_constant_override("separation", 8); credit_roll.add_child(list)
	var C := preload("res://scripts/credits.gd"); var rows: Array = C.LINES + [["THE ENGINE", C.engine()]]
	for r in rows:
		list.add_child(_label(r[0], 22, Color("#ffd23f"), HORIZONTAL_ALIGNMENT_LEFT, display))
		var t := _label(r[1], 13 if r[0] == "THE ENGINE" else 17, PAPER, HORIZONTAL_ALIGNMENT_LEFT); t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; t.custom_minimum_size.x = w - 20.0; list.add_child(t)
	var bc := CenterContainer.new(); var b := _button("Back", back); bc.add_child(b); v.add_child(bc); b.grab_focus.call_deferred()

const SETTINGS_TABS := ["GRAPHICS", "CONTROLS", "SOUND", "GAME", "SAVES"]
const KEY_ROWS := [["Move", "W A S D"], ["Sprint", "Shift"], ["Aim", "Q or right-click"], ["Shoot", "Click or F"], ["Guns", "1 to 6, X"], ["Car", "E"], ["Auto drive", "G, with a waypoint set"], ["Phone", "P"], ["Punch, dodge", "V, B"], ["Radio", ", and ."], ["Switch hero", "Hold Tab"], ["Look back", "C"], ["Pause", "Esc"], ["Map", "M"], ["Map: move", "Drag or arrows"], ["Map: zoom", "Scroll, pinch, + and -"], ["Map: waypoint", "Click"]]
const TOUCH_ROWS := [["Walk", "Left stick"], ["Look", "Drag on the right"], ["Shoot", "FIRE"], ["Aim", "AIM"], ["Jump", "JUMP"], ["Sprint", "Hold RUN"], ["Car", "CAR"], ["Switch hero", "SWAP"], ["Pause", "II"], ["Map", "MAP, then CLOSE"], ["Map: move", "Drag"], ["Map: waypoint", "Tap"]]  # phones and tablets: the touch.gd buttons
## The CONTROLS page lists the bindings the player actually has: touch buttons on a touch device, keys otherwise.
func controls_rows() -> Array:
	if main.pad and main.pad.on: return PAD_ROWS.map(func(r): return [r[0], main.pad.names(r[1])])
	return TOUCH_ROWS if main.touch != null else KEY_ROWS
const PAD_ROWS := [["Move, steer", "Left stick"], ["Sprint, boost", "L3"], ["Look", "Right stick"], ["Look behind", "Hold R3"], ["Aim, brake", "{LT}"], ["Shoot, gas", "{RT}"], ["Shoot from a car", "{RB}"], ["Next gun", "{LB}"], ["Punch", "{X}"], ["Jump, handbrake", "{A}"], ["Car, doors", "{Y}"], ["Reload", "{B}"], ["Switch hero", "Hold D-pad right"], ["Radio", "D-pad left"], ["Map", "{View}"], ["Pause", "{Menu}"]]
## Up and down walk the settings one at a time: the grid's two columns sent a D-pad all over the place.
func _chain() -> void:
	if not is_instance_valid(settings_grid): return
	var list: Array = settings_grid.get_children().filter(func(c): return c is Control and c.focus_mode == Control.FOCUS_ALL and not c.is_queued_for_deletion())
	for i in list.size():
		var c: Control = list[i]
		if i > 0: c.focus_neighbor_top = c.get_path_to(list[i - 1]); c.focus_previous = c.focus_neighbor_top
		if i < list.size() - 1: c.focus_neighbor_bottom = c.get_path_to(list[i + 1]); c.focus_next = c.focus_neighbor_bottom

## The next settings page along, for a controller's shoulder buttons.
func next_tab(step: int) -> void:
	settings_tab(SETTINGS_TABS[posmod(SETTINGS_TABS.find(settings_on) + step, SETTINGS_TABS.size())])
	for c in settings_grid.get_children():
		if c is Control and c.focus_mode == Control.FOCUS_ALL: c.grab_focus.call_deferred(); return
var settings_grid: GridContainer
var tut_card: PanelContainer
func was_playing() -> bool:
	return mode == "settings_pause"

## The tutorial card, top left under the street name. Empty `step` hides it.
func tutorial(step: Array, i: int, n: int) -> void:
	if tut_card: tut_card.queue_free(); tut_card = null
	if step.is_empty(): return
	tut_card = PanelContainer.new(); tut_card.position = Vector2(22, 112 if main.touch != null and _size().x < 700.0 else 50)  # under the stars and ammo on a narrow screen
	var sb := StyleBoxFlat.new(); sb.bg_color = Color(0.05, 0.06, 0.08, 0.82); sb.set_corner_radius_all(8); sb.set_content_margin_all(14); sb.border_color = Color("#e8323c"); sb.border_width_left = 4
	tut_card.add_theme_stylebox_override("panel", sb)
	var v := VBoxContainer.new(); v.add_theme_constant_override("separation", 4); tut_card.add_child(v)
	v.add_child(_label("%s   %d / %d" % [step[0], i + 1, n], 14, Color("#ffd23f"), HORIZONTAL_ALIGNMENT_LEFT))
	var t := _label(step[1], 16, PAPER, HORIZONTAL_ALIGNMENT_LEFT); t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; t.custom_minimum_size = Vector2(minf(330.0, _size().x - 80.0), 0); v.add_child(t)
	add_child(tut_card); move_child(tut_card, 0)  # under any menu screen
var settings_on := ""
## One page of settings: sliders, switches and pick-one lists, each writing straight to main.set_setting.
func settings_tab(tab: String) -> void:
	_chain.call_deferred()
	var g := settings_grid; settings_on = tab
	for c in g.get_children(): g.remove_child(c); c.queue_free()
	var S: Dictionary = main.settings
	var slider := func(label: String, key: String, lo: float, hi: float, step: float):
		g.add_child(_label(label, 18, PAPER, HORIZONTAL_ALIGNMENT_LEFT))
		var s := HSlider.new(); s.min_value = lo; s.max_value = hi; s.step = step; s.value = S[key]; s.custom_minimum_size = Vector2(200, 28)
		s.value_changed.connect(func(x): main.set_setting(key, x)); g.add_child(s)
	var toggle := func(label: String, key: String):
		g.add_child(_label(label, 18, PAPER, HORIZONTAL_ALIGNMENT_LEFT))
		var c := CheckButton.new(); c.button_pressed = S[key]; c.toggled.connect(func(x): main.set_setting(key, x)); g.add_child(c)
	var pick := func(label: String, key: String, items: Array, values: Array, refresh := false):
		g.add_child(_label(label, 18, PAPER, HORIZONTAL_ALIGNMENT_LEFT))
		var o := OptionButton.new(); o.custom_minimum_size = Vector2(200, 32)
		for it in items: o.add_item(it)
		var at := -1  # settings.json brings numbers back as floats, and Array.find is type-strict
		for vi in values.size():
			if typeof(values[vi]) == typeof(S[key]) and values[vi] == S[key] or (typeof(values[vi]) in [TYPE_INT, TYPE_FLOAT] and typeof(S[key]) in [TYPE_INT, TYPE_FLOAT] and is_equal_approx(float(values[vi]), float(S[key]))): at = vi; break
		o.select(maxi(at, 0))
		o.item_selected.connect(func(i): main.set_setting(key, values[i]); if refresh: settings_tab.call_deferred(tab))
		g.add_child(o)
	match tab:
		"GRAPHICS":
			pick.call("Quality", "quality", ["Low", "Medium", "High"], [0, 1, 2], true)
			if OS.has_feature("pc") and RenderingServer.get_current_rendering_method() != "gl_compatibility":
				g.add_child(_label("HD lighting", 18, PAPER, HORIZONTAL_ALIGNMENT_LEFT))
				var hb := _button("On, turn off" if EnginePick.is_hd() else "Off, turn on", func(): EnginePick.set_hd(not EnginePick.is_hd()); OS.set_restart_on_exit(true, OS.get_cmdline_args()); main.quit_game())
				hb.tooltip_text = "Restarts the game"; hb.custom_minimum_size = Vector2(200, 36); g.add_child(hb)
			pick.call("Render scale", "scale", ["Auto", "50%", "67%", "75%", "100%"], [0.0, 0.5, 0.67, 0.75, 1.0])
			pick.call("Anti-aliasing", "aa", ["Off", "FXAA", "MSAA 2x", "MSAA 4x"], [0, 1, 2, 3])
			slider.call("View distance", "view", 600.0, 3000.0, 100.0)
			toggle.call("Shadows", "shadows")
			pick.call("Frame rate cap", "fps", ["Off", "30", "60", "120"], [0, 30, 60, 120])
			toggle.call("VSync", "vsync")
			toggle.call("Full screen", "fullscreen")
			slider.call("Field of view", "fov", 55.0, 100.0, 1.0)
			toggle.call("Show FPS", "showfps")
		"CONTROLS":
			slider.call("Mouse speed", "sens", 0.3, 3.0, 0.1)
			toggle.call("Invert look", "inv")
			slider.call("Camera distance", "cam", 2.0, 8.0, 0.1)
			toggle.call("Aim assist", "assist")
			if main.pad and main.pad.on: toggle.call("Rumble", "rumble")
			for row in controls_rows():
				g.add_child(_label(row[0], 18, PAPER, HORIZONTAL_ALIGNMENT_LEFT)); g.add_child(_label(row[1], 18, Color("#9aa3ad"), HORIZONTAL_ALIGNMENT_LEFT))
		"SOUND":
			slider.call("Master volume", "master", 0.0, 1.0, 0.05)
			slider.call("Music", "music", 0.0, 1.0, 0.05)
			slider.call("Sound effects", "sfx", 0.0, 1.0, 0.05)
			slider.call("Engine", "engine", 0.0, 1.0, 0.05)
			toggle.call("Mute in background", "mute_bg")
			var names := ["Off"]; var ids := [-1]
			for i in main.audio.RADIO.size(): names.append(main.audio.RADIO[i][0]); ids.append(i)
			pick.call("Radio station", "radio", names, ids)
		"GAME":
			toggle.call("HUD", "hud")
			toggle.call("Minimap", "minimap")
			toggle.call("Live Vancouver weather", "live_weather")
			toggle.call("Play online (others see you)", "online")
			slider.call("Camera shake", "shake", 0.0, 1.5, 0.1)
			g.add_child(_label("Tutorial", 18, PAPER, HORIZONTAL_ALIGNMENT_LEFT))
			var tb := _button("Show it again", func(): main.set_setting("tutorial_done", false); say("The tutorial runs on your next new game")); tb.custom_minimum_size = Vector2(200, 36); g.add_child(tb)
		"NEW GAME":
			g.add_child(_label("All three slots are used. Pick one to replace.", 18, Color("#ffd23f"), HORIZONTAL_ALIGNMENT_LEFT)); g.add_child(Control.new()); g.add_child(Control.new()); g.add_child(Control.new())
			for i in main.SLOTS:
				g.add_child(_label("Slot %d" % (i + 1), 18, PAPER, HORIZONTAL_ALIGNMENT_LEFT))
				g.add_child(_label(main.slot_text(i), 16, Color("#9aa3ad"), HORIZONTAL_ALIGNMENT_LEFT))
				var nb := _button("Start here", func(): main.new_in(i)); nb.custom_minimum_size = Vector2(130, 36); g.add_child(nb); g.add_child(Control.new())
		"SAVES":
			var playing: bool = main.player != null and was_playing()
			var cur: int = main.slot()
			for i in main.SLOTS:
				g.add_child(_label("Slot %d%s" % [i + 1, "  ·  current" if i == cur and playing else ""], 18, PAPER, HORIZONTAL_ALIGNMENT_LEFT))
				var info: Dictionary = main.slot_info(i)
				g.add_child(_label(main.slot_text(i), 16, Color("#9aa3ad"), HORIZONTAL_ALIGNMENT_LEFT))
				var sv := _button("Save", func(): main.save_to(i); settings_tab.call_deferred("SAVES")); sv.custom_minimum_size = Vector2(110, 36); sv.disabled = not playing; g.add_child(sv)
				var ld := _button("Load", func(): main.load_from(i)); ld.custom_minimum_size = Vector2(110, 36); ld.disabled = info.is_empty(); g.add_child(ld)

func _unhandled_input(e: InputEvent) -> void:
	var key: bool = (e is InputEventKey and e.pressed and not e.echo) or (e is InputEventMouseButton and e.pressed) or ((e is InputEventScreenTouch or e is InputEventJoypadButton) and e.pressed)
	if mode == "intro" and key:
		if _intro: _intro.kill()
		main.show_title(); get_viewport().set_input_as_handled()
	elif (mode.begins_with("settings_") or mode == "credits") and e.is_action_pressed("ui_cancel"):
		(get_meta("back") as Callable).call(); get_viewport().set_input_as_handled()
	elif mode == "pause" and e.is_action_pressed("ui_cancel"):
		main.resume(); get_viewport().set_input_as_handled()
