extends Node
## Sound: the title theme over loading, opening and title; the rain-and-traffic bed and gulls in the city;
## footsteps paced from the player's speed; UI hover and click. Three buses (Master, Music, SFX) driven by Settings.
## The songs are Joshua's own (tools/make_songs.sh); every other sound is synthesized by tools/make_audio.py. See assets/audio/CREDITS.txt.
## QA never plays out loud: a --qa run is muted unless it is recording a movie (--write-movie mixes to the file only).

const DIR := "res://assets/audio/"

var main: Node
var music: AudioStreamPlayer
var bed: AudioStreamPlayer
var gull: AudioStreamPlayer3D
var steps: Array[AudioStream] = []
var gulls: Array[AudioStream] = []
var ui_player: AudioStreamPlayer
var hover: AudioStream
var click: AudioStream
var _stride := 0.0
var _gull_in := 6.0
var _scene := ""
var score := {}  # mission and chase: a song each (tools/make_songs.sh)

## The car radio: twelve stations, a song each (tools/make_songs.sh: radio_00.ogg..radio_11.ogg, same order).
## , and . tune down and up through them and OFF. A station keeps "broadcasting" while you're away: tuning in
## starts it where the clock says it is, so the songs don't restart every time you get in a car.
const RADIO := [["88.1 RAIN FM", "Laundry on a Sunday"], ["91.7 SEAWALL", "Still Blinking Twelve"], ["94.5 THE PATTULLO", "Everybody Carried That Fridge"],
	["96.9 GRANVILLE STRIP", "Payphone at Two"], ["99.3 FALSE CREEK", "Winter Tires"], ["101.1 EXPO LINE", "Keys to the Valet"],
	["103.5 KITS BEACH", "Leave the Porch Light"], ["105.7 GASTOWN JAZZ", "Blue Hour, Fourth Floor"], ["107.3 NORTH SHORE ROCK", "Weathervane"],
	["100.5 FRASER FUNK", "Who's Got the Broom"], ["93.3 NIGHT MARKET", "Bathtub in the Canal"], ["89.9 RENT DUE", "Ferris Wheel, 4 A.M."]]
var radio: AudioStreamPlayer
var station := 0      # -1 is off; saved in settings as "radio"
var _tuned := -2      # what's actually playing (-2 nothing yet)
var _in_car := false
var tune_snd: AudioStream

## Pick a station (-1 off). `say` shows it on screen, like turning the dial.
func set_station(i: int, say := true) -> void:
	station = clampi(i, -1, RADIO.size() - 1)
	if say and main.ui: main.ui.say("RADIO OFF" if station < 0 else "%s  ·  %s" % RADIO[station])
	if say and tune_snd: ui_player.stream = tune_snd; ui_player.play()
	if _in_car: _tune()

func next_station(step: int) -> void:
	var n := RADIO.size() + 1  # the stations plus OFF
	var at := (station + 1 + step + n) % n
	set_station(at - 1)
	main.set_setting("radio", station)  # saved; its branch tunes silently, so no double announcement

func _tune() -> void:
	if station == _tuned: return
	_tuned = station
	if station < 0: radio.stop(); return
	var path := DIR + "radio_%02d.ogg" % station
	if not ResourceLoader.exists(path): radio.stop(); return
	var st: AudioStreamOggVorbis = load(path); st.loop = true
	radio.stream = st
	radio.play(fmod(Time.get_ticks_msec() / 1000.0 + station * 37.0, maxf(1.0, st.get_length())))

func _unhandled_input(e: InputEvent) -> void:
	if not (e is InputEventKey and e.pressed and not e.echo) or main.state != "play" or main.action == null or main.action.car == null: return
	if e.keycode == KEY_PERIOD: next_station(1); get_viewport().set_input_as_handled()
	elif e.keycode == KEY_COMMA: next_station(-1); get_viewport().set_input_as_handled()

func _ready() -> void:
	for b in ["Music", "SFX"]:
		if AudioServer.get_bus_index(b) < 0:
			AudioServer.add_bus(); var i := AudioServer.bus_count - 1; AudioServer.set_bus_name(i, b); AudioServer.set_bus_send(i, "Master")
	if main.qa != "" and Engine.get_write_movie_path() == "": AudioServer.set_bus_mute(0, true)
	var theme: AudioStreamOggVorbis = load(DIR + "title_theme.ogg"); theme.loop = true
	var rain: AudioStreamOggVorbis = load(DIR + "city_rain.ogg"); rain.loop = true
	music = _player(theme, "Music", -4.0); bed = _player(rain, "SFX", -80.0)
	tune_in()
	ui_player = _player(null, "SFX", -6.0); ui_player.max_polyphony = 4
	radio = _player(null, "Music", -80.0)
	station = int(main.settings.get("radio", 0))
	gull = AudioStreamPlayer3D.new(); gull.bus = "SFX"; gull.unit_size = 25.0; gull.volume_db = -9.0; add_child(gull)
	for k in 4: steps.append(load(DIR + "step_%d.ogg" % k))
	for k in 2: gulls.append(load(DIR + "gull_%d.ogg" % k))
	hover = load(DIR + "ui_hover.ogg"); click = load(DIR + "ui_click.ogg")
	music.play()

## The score and the radio's tuning noise. The browser build fetches the music after you're in the street and asks again (web.gd).
func tune_in() -> void:
	if score.is_empty() and ResourceLoader.exists(DIR + "music_chase.ogg"):
		for k in ["mission", "chase"]:
			var st: AudioStreamOggVorbis = load(DIR + "music_%s.ogg" % k); st.loop = true
			score[k] = _player(st, "Music", -80.0)
	if ResourceLoader.exists(DIR + "radio_tune.ogg"): tune_snd = load(DIR + "radio_tune.ogg")
	if _in_car: _tuned = -2; _tune()

func _player(s: AudioStream, bus: String, db: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new(); p.stream = s; p.bus = bus; p.volume_db = db; add_child(p); return p

## Settings sliders: 0..1, linear, per bus.
func set_volume(bus: String, v: float) -> void:
	var i := AudioServer.get_bus_index(bus)
	if i >= 0: AudioServer.set_bus_volume_db(i, linear_to_db(maxf(v, 0.0001)))

func ui(what: String) -> void:
	ui_player.stream = click if what == "click" else hover; ui_player.volume_db = -4.0 if what == "click" else -12.0; ui_player.play()

func _fade(p: AudioStreamPlayer, db: float, t: float) -> void:
	if not p.playing: p.play()
	create_tween().tween_property(p, "volume_db", db, t)

func _process(dt: float) -> void:
	var s: String = main.state
	var scene := "menu" if s in ["boot", "intro", "title"] else ("pause" if s == "pause" else ("film" if s == "film" else "city"))
	if scene != _scene:
		_scene = scene
		match scene:
			"menu": _fade(music, -4.0, 1.0); _fade(bed, -22.0, 1.5)
			"city": _fade(music, -80.0, 1.5); _fade(bed, -6.0, 1.5)
			"film": _fade(music, -80.0, 0.4); _fade(bed, -80.0, 0.4)
			"pause": _fade(music, -14.0, 0.6); _fade(bed, -20.0, 0.6)
	if scene == "film": return  # it brings its own sound
	if scene == "city": _city(dt)
	var in_car: bool = scene != "menu" and main.action != null and main.action.car != null
	if in_car and not _in_car:
		_in_car = true; _tune()
		if station >= 0 and main.ui: main.ui.say("%s  ·  %s" % RADIO[station])
	elif not in_car and _in_car:
		_in_car = false; _tuned = -2; radio.stop()
	_score(dt, scene)

## One song at a time. Stars bring the chase in from its first bar, louder with each one; a job has its own; in a car with
## neither, it's the radio. On foot with nothing going on, just the city. Pause ducks it, menus mute it.
func _score(dt: float, scene: String) -> void:
	var want := {"mission": -80.0, "chase": -80.0}
	var a = main.action
	if scene != "menu" and a != null:
		var w: int = a.wanted; var on: bool = a.car != null and station >= 0 and radio.stream != null
		if w > 0: want.chase = [-9.0, -6.0, -3.0][mini(w, 3) - 1]
		elif not on and not a.mission.is_empty() and not a.mission.get("passed", false): want.mission = -9.0
		var rw := -6.0 if on and w == 0 else -80.0
		if scene == "pause":
			rw -= 12.0
			for k in want: want[k] -= 12.0
		radio.volume_db = move_toward(radio.volume_db, rw, dt * 40.0)
	for k in score:
		var p: AudioStreamPlayer = score[k]
		if want[k] > -60.0 and p.volume_db < -79.0: p.volume_db = -30.0; p.play()  # comes in on its first bar
		elif want[k] < -60.0 and p.volume_db < -79.0: p.stop()
		p.volume_db = move_toward(p.volume_db, want[k], dt * (90.0 if want[k] > p.volume_db else 18.0))

func _city(dt: float) -> void:
	var p: CharacterBody3D = main.player
	if not p: return
	var v := Vector2(p.velocity.x, p.velocity.z).length()
	if v > 0.6 and p.is_on_floor():
		_stride += v * dt
		var every := 0.75 if v < 4.0 else 1.15
		if _stride >= every:
			_stride = 0.0; _step(p.global_position, v)
	else:
		_stride = 0.55
	_gull_in -= dt
	if _gull_in <= 0.0:
		_gull_in = randf_range(25.0, 55.0)  # now and then, not a constant whoop
		var a := randf() * TAU
		gull.global_position = p.global_position + Vector3(cos(a) * 22.0, 14.0, sin(a) * 22.0)
		gull.stream = gulls[randi() % gulls.size()]; gull.pitch_scale = randf_range(0.9, 1.12); gull.play()

func _step(at: Vector3, speed: float) -> void:
	var sp := AudioStreamPlayer.new(); sp.bus = "SFX"; sp.stream = steps[randi() % steps.size()]
	sp.pitch_scale = randf_range(0.9, 1.1); sp.volume_db = -10.0 if speed < 4.0 else -6.0
	add_child(sp); sp.play(); sp.finished.connect(sp.queue_free)
