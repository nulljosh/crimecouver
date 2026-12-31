extends CanvasLayer
## Your phone: P or D-pad down. Text somebody and they do something about it. 1 to 3, or D-pad and Cross.
const WAIT := 6.0   # seconds a buddy takes to bring the car
var main: Node
var row := 0
var texts: Array = []   # [label, Callable]
var box: PanelContainer
var on := false
var bringing := false

func buddy() -> String:
	for h in ["Ben", "Joshua"]: if h != main.who: return h
	return "Ben"

func toggle() -> void:
	if not on and (main.state != "play" or main.switching): return
	on = not on; row = 0; show_rows()

func show_rows() -> void:
	if box: box.queue_free(); box = null
	if not on: return
	texts = [["%s: bring my car round" % buddy(), bring_car], ["Mom: what was I doing?", remind], ["Lawyer: make it go away ($500)", lawyer]]
	box = main.ui._card(); box.custom_minimum_size = Vector2(380, 0); add_child(box)
	box.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT); box.grow_horizontal = Control.GROW_DIRECTION_BEGIN; box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	box.offset_right = -40.0; box.offset_bottom = -40.0
	var v := VBoxContainer.new(); v.add_theme_constant_override("separation", 12); box.add_child(v)
	v.add_child(main.ui._label("MESSAGES", 20, Color.WHITE, HORIZONTAL_ALIGNMENT_LEFT))
	for f in main.action.folk.feed.slice(0, 3): v.add_child(main.ui._post(f[0], f[1], 340.0))  # what people are posting about you
	for i in texts.size(): v.add_child(main.ui._label("%d   %s" % [i + 1, texts[i][0]], 18, Color("#ffd23f") if i == row else Color(1, 1, 1, 0.8), HORIZONTAL_ALIGNMENT_LEFT))

func move(by: int) -> void: row = posmod(row + by, texts.size()); show_rows()
func pick(i := -1) -> void:
	var what: Callable = texts[row if i < 0 else i][1]; on = false; show_rows(); what.call()

func bring_car() -> void:
	var A: Node3D = main.action
	if A.car: main.ui.call_card(buddy().to_upper(), "You're sitting in one."); return
	if bringing: main.ui.call_card(buddy().to_upper(), "I'm coming, I'm coming."); return
	bringing = true; main.ui.call_card(buddy().to_upper(), "Two minutes. Don't touch the seat.")
	if main.qa == "": await get_tree().create_timer(WAIT).timeout
	bringing = false
	if A.car or main.state != "play": return
	park()

## Leaves their own car at the kerb a short walk away and puts it on the map.
func park() -> Node3D:
	var A: Node3D = main.action; var me: Vector2 = A.here(); var spot := Vector2.INF; var bd := INF
	for r in main.city.road_points_near(me, 120.0):
		var d: float = absf(r.distance_to(me) - 14.0)
		if d < bd and not A.in_car(r): bd = d; spot = r
	if spot == Vector2.INF: return null
	for old in A.cars.duplicate(): if old.get_meta("mine", "") == main.who and old != A.mission.get("car"): A.cars.erase(old); old.queue_free()
	var c: Node3D = A.add_car(spot, A.street_dir(spot), main.HEROES[main.who].get("ride", "truck" if main.who == "Brian" else "sedan"))
	c.set_meta("mine", main.who); c.set_meta("keep", true)
	main.ui.call_card(buddy().to_upper(), "Parked it round the corner. V on your map."); return c

func remind() -> void:
	var o: String = main.action.objective(); main.ui.call_card("MOM", o if o != "" else "Nothing today. Eat something.")

func lawyer() -> void:
	if main.action.wanted == 0: main.ui.call_card("LAWYER", "You're clean. That's still billable, but no.")
	elif main.cash < 500: main.ui.call_card("LAWYER", "Five hundred. Up front.")
	else: main.cash -= 500; main.action.wanted = maxi(0, main.action.wanted - 2); main.ui.call_card("LAWYER", "Made a call. Keep your head down.")
