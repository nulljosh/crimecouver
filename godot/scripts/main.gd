extends Node3D
## Crimecouver, native. Builds the real downtown map, plays the opening over it, then the title screen.
## In game: Tab switches between Joshua and Dad, Esc pauses. Saves and settings live in user://.
## QA: Godot --path godot -- --qa /tmp/shot   (walks through intro, title, play and pause, writes _1.._6.png, quits)

const Pick := preload("res://scripts/engine_pick.gd")  # not the autoload's name: tools run with -s can't see autoloads
const HEROES := {
	"Joshua": {"scene": "res://assets/joshua.glb", "ride": "golf", "at": Vector2(-4, 19),
		"anims": {"idle": "Idle", "walk": "Casual_Walk", "run": "Run_02", "jump": "Regular_Jump", "shoot": "Walk_Forward_While_Shooting_inplace"}},
	"Brian": {"scene": "res://assets/dad.glb", "at": Vector2(-2668, 1636),
		"anims": {"idle": "Idle", "walk": "Casual_Walk", "run": "Run_02", "jump": "Regular_Jump", "shoot": "Walk_Forward_While_Shooting_inplace", "anims_from": "res://assets/joshua.glb"}},
	# Joshua's brother: Yaletown, grey hoodie, blue snapback (player._hat). Same rig, so Joshua's clips again.
	"Ben": {"scene": "res://assets/ben.glb", "ride": "lightning", "at": Vector2(-203, 978),
		"anims": {"idle": "Idle", "walk": "Casual_Walk", "run": "Run_02", "jump": "Regular_Jump", "shoot": "Walk_Forward_While_Shooting_inplace", "anims_from": "res://assets/joshua.glb", "hat": "#0d4a87", "hat_back": true, "hat_fit": Vector3(0.885, 0.9, 0.955), "hat_tilt": 0.24, "hat_ahead": -0.012, "hair_fit": 1.08}},
	# Joshua's sister: the West End, long brown hair. Same rig again.
	"Sarah": {"scene": "res://assets/sarah.glb", "at": Vector2(-959, 579),
		"anims": {"idle": "Idle", "walk": "Casual_Walk", "run": "Run_02", "jump": "Regular_Jump", "shoot": "Walk_Forward_While_Shooting_inplace", "anims_from": "res://assets/joshua.glb", "arms_down": true, "arms_wide": 0.14}},
}
# QA only (`--demo --as Ben`): Ben has no missions yet, so the demo drives him around on the step runner.
var SAVE := "user://save.json"  # the current slot's file; QA runs use their own file so they never touch a real save
const SLOTS := 3  # slot 1 is the old save.json, so existing saves carry over
var tut := -1       # first-run tutorial step, -1 when it isn't running
var carry_guns := {}  # owned guns waiting to be restored by _start (from a handoff or a save)
var carry_weapon := "pistol"
var tut_t := 0.0
var tut_on := false   # this card is up (it waits until its moment)
var tut_from := Vector3.ZERO
const CFG := "user://settings.json"

var house: Node3D            # your own home, if this Mac has one (house.gd)
var city: Node3D
var player: CharacterBody3D
var touch: Control  # on-screen controls, only on touch devices
var pad: Node  # controllers (pad.gd)
var ui: CanvasLayer
var web: Node      # web.gd, in the browser build only: light start, streets first and the rest of the city behind, the page around it
var audio: Node
var action: Node3D
var sun: DirectionalLight3D
var env: Environment
var drone: Camera3D
var state := "boot"
var who := "Joshua"
var spots := {}
var hero_areas := {}  # which town each hero is in (their spot is in that town's coordinates)
var settings := {"sens": 1.0, "view": 1800.0, "shadows": true, "fullscreen": false, "master": 0.8, "music": 0.7, "sfx": 0.8, "inv": false, "fov": 70.0, "cam": 4.2, "minimap": true,
	"quality": 1, "scale": 0.0, "aa": 2, "fps": 0, "vsync": true, "showfps": false, "shake": 1.0, "assist": true, "rumble": true, "hud": true, "mute_bg": true, "engine": 0.8, "radio": 0, "taught": false, "live_weather": true, "online": false}
## Graphics presets: render scale (0 = auto), anti-aliasing, shadows, view distance.
const QUALITY := [{"scale": 0.67, "aa": 1, "shadows": false, "view": 1000.0}, {"scale": 0.0, "aa": 2, "shadows": true, "view": 1800.0}, {"scale": 1.0, "aa": 3, "shadows": true, "view": 2800.0}]
var view_now := 1800.0  # the view distance in use: settings.view, or less while a browser build is still stepping up (web.gd)
var map: Control   # radar + big map (minimap.gd)
var props: Node3D  # props.gd: trees, lamps, signals, hydrants, signs
var cash := 0      # dollars: mission rewards, saved with the game
var armour := 0.0  # body armour from the gun store: soaks damage before health
var maker: Node    # maker.gd: missions players write in plain lines (beta)
var shops: Node3D  # shops.gd: gun store, respray, cash drops (town maps only)
var net: Node3D    # net.gd: other players, when Play online is on
var outfits := {}  # hero -> cap colour bought at a clothes store ("" = bare head)
var hair := {}     # hero -> haircut from the barber (a player.HAIR key, "" = his own)
var garage := {}   # the car kept at a safehouse: {area, kind, paint, engine_lvl, plate, x, z, h}
var health := 100.0
var played := 0.0
var drone_t := 0.0
var qa := ""
var qa_t := 0.0
var demo := false   # --demo: the QA run plays Dad's mission start to finish (for the video)
var demo_t := -1.0

func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF  # (physics interpolation is on: the hero, the cars and the cruisers opt in, action.smooth(); everything moved per frame stays as it is)
	DisplayServer.window_set_title("Crimecouver")
	if OS.has_feature("web") or "--weblight" in OS.get_cmdline_user_args(): web = preload("res://scripts/web.gd").new(); web.main = self; add_child(web)
	if "--qa" in OS.get_cmdline_user_args() and Engine.get_write_movie_path() != "" and DisplayServer.window_get_mode() != DisplayServer.WINDOW_MODE_FULLSCREEN:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_MINIMIZED)  # recording QA: keep the window out of sight
	if not "--qa" in OS.get_cmdline_user_args() and DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_WINDOWED:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_MAXIMIZED)  # open big; QA runs keep their fixed off-screen 1280x720
	for a in [["forward", KEY_W], ["back", KEY_S], ["left", KEY_A], ["right", KEY_D], ["run", KEY_SHIFT], ["jump", KEY_SPACE], ["swap", KEY_TAB], ["map", KEY_M], ["look_back", KEY_C], ["aim_toggle", KEY_Q], ["autodrive", KEY_G], ["phone", KEY_P], ["punch", KEY_V], ["dodge", KEY_B]]:
		if InputMap.has_action(a[0]): continue  # a scene reload (area handoff) keeps the map
		InputMap.add_action(a[0]); var ev := InputEventKey.new(); ev.physical_keycode = a[1]; InputMap.action_add_event(a[0], ev)
	var args := OS.get_cmdline_user_args(); var i := args.find("--qa")
	if "--remote" in args and not has_node("Remote"): var rc: Node = load("res://scripts/remote.gd").new(); rc.name = "Remote"; rc.main = self; add_child(rc)
	if i >= 0 and i + 1 < args.size(): qa = args[i + 1]; SAVE = "user://qa_save.json"; DirAccess.remove_absolute(SAVE); HANDOFF = "user://qa_handoff.json"
	if qa != "": seed(hash(" ".join(args)))  # QA plays one fixed world per command line (traffic, parked cars, people): a failure replays the same way
	demo = "--demo" in args
	if qa == "": settings.merge(drop_wrong(read_json(CFG), settings), true)  # tests and filmed takes run on the defaults: a muted game made a silent film
	var desktop: bool = not (OS.has_feature("web") or OS.has_feature("mobile"))
	if desktop: fs_default(settings)
	if desktop and qa == "": desktop_scale(get_tree().root)
	if preload("res://scripts/touch.gd").wanted(): preload("res://scripts/touch.gd").fit(get_tree().root)
	_sky()
	ui = preload("res://scripts/ui.gd").new(); ui.main = self; add_child(ui)
	if web: web.art()
	var TouchUI := preload("res://scripts/touch.gd")
	if TouchUI.wanted(): touch = TouchUI.new(); touch.main = self; var tl := CanvasLayer.new(); tl.layer = 4; add_child(tl); tl.add_child(touch)  # phones and tablets: stick, look drag, buttons
	audio = preload("res://scripts/audio.gd").new(); audio.main = self; add_child(audio)
	for k in ["master", "music", "sfx"]: audio.set_volume(k.capitalize() if k != "sfx" else "SFX", settings[k])
	ui.loading()
	await get_tree().process_frame; await get_tree().process_frame
	if qa != "" and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw; get_viewport().get_texture().get_image().save_png(qa + "_0.png")
	if web: _web_areas = await web.areas_text()
	_pick_area()
	var map_data: Dictionary = await web.first_map() if web else read_map(_file_text(area))
	while map_data.is_empty():  # no file, half a file or a failed download: say so and try again, the save and handoff stay as they are
		print("FAIL the map of ", area, " is missing or damaged")
		if qa != "": get_tree().quit(1); return
		ui.say("Could not load the map. Trying again.")
		await get_tree().create_timer(5.0).timeout
		map_data = await web.first_map() if web else read_map(_file_text(area))
	if web == null: whole_map(area, map_data, func(j: String) -> Dictionary: return read_map(_file_text(j)))
	var t0 := Time.get_ticks_msec()
	city = preload("res://scripts/city.gd").new(); add_child(city)
	var home_d: Dictionary = preload("res://scripts/house.gd").data()
	if home_d.get("area", "") == area: city.home_lot = Vector2(home_d.lot[0], home_d.lot[1])
	city.build(map_data)
	if city.home_lot != Vector2.INF: house = preload("res://scripts/house.gd").new(); house.main = self; house.d = home_d; add_child(house); house.build(city)
	if "--tour" in OS.get_cmdline_user_args(): set_meta("roads", map_data.get("roads", []))  # the tour looks for a freeway
	print("city built in ", Time.get_ticks_msec() - t0, " ms")
	props = preload("res://scripts/props.gd").new(); add_child(props); props.build(city); props.pois = map_data.get("pois", []); props.landmarks_signs(props.pois); props.towers = city.named
	props.highway(city, _towns(), float(areas.get(area, {}).get("scale", 1.0)) if areas.has(area) else 1.0)
	action = preload("res://scripts/action.gd").new(); action.main = self; action.city = city; add_child(action)
	print("boot action ", Time.get_ticks_msec() - t0, " ms")
	loot = preload("res://scripts/loot.gd").new(); loot.main = self; loot.action = action; add_child(loot); loot.build(city)
	if area != "corridor":
		shops = preload("res://scripts/shops.gd").new(); shops.main = self; shops.action = action; shops.city = city; add_child(shops); shops.build(map_data.get("pois", []))
	print("boot loot ", Time.get_ticks_msec() - t0, " ms")
	map = preload("res://scripts/minimap.gd").new(); ui.add_child(map); ui.move_child(map, 0); map.build(map_data, self)
	maker = preload("res://scripts/maker.gd").new(); maker.main = self; add_child(maker); maker.build(map_data)
	print("boot map ", Time.get_ticks_msec() - t0, " ms")
	net = preload("res://scripts/net.gd").new(); net.main = self; add_child(net)
	pad = preload("res://scripts/pad.gd").new(); pad.main = self; add_child(pad)
	props.furniture(map.astar, city)
	print("boot furniture ", Time.get_ticks_msec() - t0, " ms")
	for h in HEROES: spots[h] = city.open_spot(HEROES[h].at)
	drone = Camera3D.new(); drone.far = 4000; drone.fov = 55; add_child(drone); drone.current = true
	if phone_web(): settings.merge(QUALITY[0], true); settings["view"] = 800.0
	for k in settings: set_setting(k, settings[k], false)
	get_viewport().size_changed.connect(_render_scale)
	if web:
		await web.start()
		if web.play and handoff.is_empty(): web.straight_in(); return
	if not handoff.is_empty(): _from_handoff(); return
	if "--play" in OS.get_cmdline_user_args(): _play_now(); return  # straight into the game, no intro or menu
	_dusk(true); state = "intro"; print("boot intro ", Time.get_ticks_msec() - t0, " ms")
	await get_tree().process_frame; await get_tree().process_frame  # let the long post-load frame pass, or the opening's tweens jump to the end
	if state == "intro": ui.intro()

func _sky() -> void:
	env = Environment.new(); var sky := Sky.new(); var mat := ShaderMaterial.new(); mat.shader = preload("res://scripts/sky.gdshader")
	sky.sky_material = mat; sky.radiance_size = Sky.RADIANCE_SIZE_256; env.background_mode = Environment.BG_SKY; env.sky = sky
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL  # _daylight changes the sky every 4 s: spread the light probe's redraw over several frames, not one long one
	# The Mobile renderer only keeps light up to 2.0, so white has to sit at or under 2 or the image goes flat.
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY; env.tonemap_mode = Environment.TONE_MAPPER_ACES; env.tonemap_white = 2.0; env.tonemap_exposure = 0.78
	env.adjustment_enabled = true
	# Contrast takes a fixed bite out of the darks. The browser's shade is dim already, and the full amount turned it pure black.
	env.adjustment_contrast = 1.04 if RenderingServer.get_current_rendering_method() == "gl_compatibility" else 1.12; env.adjustment_saturation = 1.12
	env.glow_enabled = true; env.glow_hdr_threshold = 0.9; env.glow_intensity = 0.55; env.glow_bloom = 0.0; env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	# Neutral fill so shaded streets read as daylight, not blue murk; the sky still tints it a little.
	env.ambient_light_color = Color("#c9ccd0"); env.ambient_light_sky_contribution = 0.45; env.ambient_light_energy = 1.1
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.fog_enabled = true; env.fog_light_color = Color("#c4d4e4"); env.fog_mode = Environment.FOG_MODE_DEPTH; env.fog_density = 1.0; env.fog_depth_curve = 1.4; env.fog_sky_affect = 0.2; _haze()
	if RenderingServer.get_current_rendering_method() == "forward_plus": _full_look()
	var we := WorldEnvironment.new(); we.environment = env; add_child(we)
	sun = DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-40, -35, 0); sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 120.0; sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	if env.ssao_enabled: sun.directional_shadow_max_distance = 260.0; sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS; sun.light_angular_distance = 0.5
	sun.light_energy = 2.0; sun.shadow_bias = 0.08; sun.shadow_normal_bias = 2.5; add_child(sun)  # bias: bright facades showed shadow acne

## Godot's full renderer (`--rendering-method forward_plus`): bounced light, reflections, soft contact shadows and air
## you can see. Too heavy for the 8 GB iMac, so the game still ships on Mobile; the reel films both to compare.
func _full_look() -> void:
	# No SDFGI: it swaps the sky's light for its own, and a street canyon of dark walls comes out black. The rest is what you notice.
	env.ssao_enabled = true; env.ssao_radius = 1.4; env.ssao_intensity = 1.8; env.ssao_power = 1.4; env.ssil_enabled = true; env.ssil_intensity = 0.8
	env.ssr_enabled = true; env.ssr_max_steps = 96; env.ssr_fade_in = 0.1; env.ssr_fade_out = 2.0; env.ssr_depth_tolerance = 0.4
	env.volumetric_fog_enabled = true; env.volumetric_fog_density = 0.0; env.volumetric_fog_length = 120.0; env.volumetric_fog_sky_affect = 0.0; env.volumetric_fog_ambient_inject = 0.25
	RenderingServer.environment_set_ssao_quality(RenderingServer.ENV_SSAO_QUALITY_HIGH, false, 0.5, 2, 50.0, 300.0)
	RenderingServer.environment_glow_set_use_bicubic_upscale(true)
	RenderingServer.directional_shadow_atlas_set_size(8192, true); RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_HIGH)

## Haze: the streets stay clear and only the far end of the view fades, fully gone where the city stops being drawn. Rain pulls it in.
func _haze(far := 1.0) -> void:
	env.fog_depth_begin = view_now * 0.1 * (1.0 - maxf(rain, fog_wx)); env.fog_depth_end = view_now * far * (1.0 - 0.6 * rain) * (1.0 - 0.75 * fog_wx) * (1.0 - 0.4 * snow)

## Sun flare and vignette, under the HUD. Buildings and hills hide the sun; rain and night put it out.
var flare: ColorRect
var flare_now := 0.0
func _flare(dt: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null: return
	if flare == null:
		var cl := CanvasLayer.new(); cl.layer = -9; add_child(cl)   # over the sharpening pass, under the HUD
		flare = ColorRect.new(); flare.set_anchors_preset(Control.PRESET_FULL_RECT); flare.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var fm := ShaderMaterial.new(); fm.shader = load("res://scripts/flare.gdshader"); flare.material = fm; cl.add_child(flare)
	var far := cam.global_position + sun.global_transform.basis.z * 900.0; var size := get_viewport().get_visible_rect().size
	var want := 0.0; var uv := Vector2(0.5, 0.5)
	if not cam.is_position_behind(far) and night < 0.5:
		uv = cam.unproject_position(far) / size
		var edge := maxf(absf(uv.x - 0.5), absf(uv.y - 0.5))
		want = clampf((0.85 - edge) / 0.35, 0.0, 1.0) * (1.0 - rain)
		if want > 0.0 and not get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(cam.global_position, far)).is_empty(): want = 0.0   # ponytail: trees have no collision, so they don't hide it
	flare_now = move_toward(flare_now, want, dt * 5.0)
	var m: ShaderMaterial = flare.material; var c: Color = sun.light_color
	m.set_shader_parameter("sun", uv); m.set_shader_parameter("power", flare_now); m.set_shader_parameter("aspect", size.x / maxf(size.y, 1.0)); m.set_shader_parameter("tint", Vector3(c.r, c.g, c.b))

## The mountains take the same sun, sky and weather as the street.
func _far_light() -> void:
	if props == null or props.far_mat == null: return
	var m: ShaderMaterial = env.sky.sky_material; var t: ShaderMaterial = props.far_mat; var hz: Color = (m.get_shader_parameter("horizon_color") as Color).lerp(env.fog_light_color, 0.65)  # far ridges take the air's colour, not the sunset's
	var c: Color = sun.light_color.srgb_to_linear() * sun.light_energy
	t.set_shader_parameter("sun_dir", sun.global_transform.basis.z); t.set_shader_parameter("sun_col", Vector3(c.r, c.g, c.b))
	t.set_shader_parameter("haze", Vector3(hz.r, hz.g, hz.b)); t.set_shader_parameter("clear_km", lerpf(38.0, 6.0, rain))

## Day and night. `clock` is the hour (0-24); a whole day passes in 24 real minutes. Each key hour sets the sky,
## clouds, fog, sun (the moon at night), ambient light and `night` (0 day .. 1 night), a global the building
## shader lights windows with; props light the street lamps from it. Between keys everything blends.
var clock := 13.0
const DAY_MIN := 24.0  # real minutes per game day
const DAY_KEYS := [  # hour, sky top, horizon, cloud light, cloud shade, fog, sun colour, sun energy, ambient, night
	[0.0, "#0a1222", "#1b2740", "#3a4256", "#121825", "#172036", "#a9bcff", 0.45, 0.72, 1.0],
	[5.0, "#16233f", "#3d4664", "#4f5670", "#1c2233", "#2a3450", "#b4c0ff", 0.45, 0.74, 0.9],
	[5.9, "#2c3f6c", "#8a6f78", "#97858e", "#3a4058", "#5d6a8c", "#ffc8a0", 0.06, 0.68, 0.6],  # sun takes over from the moon
	[6.5, "#4a6aa0", "#f2a070", "#ffd0b8", "#6f7a99", "#9fb0cc", "#ffc8a0", 1.2, 0.8, 0.3],
	[8.5, "#2f62a3", "#c4d4e4", "#fdfcf8", "#9aa6b8", "#c4d4e4", "#fff2e2", 2.0, 1.1, 0.0],
	[17.0, "#2f62a3", "#c4d4e4", "#fdfcf8", "#9aa6b8", "#c4d4e4", "#fff2e2", 2.0, 1.1, 0.0],
	[19.0, "#5a6fa8", "#f39a63", "#ffd9c9", "#6f7a99", "#9fb0cc", "#ffe0c4", 1.5, 0.85, 0.3],
	[20.0, "#2f3d6e", "#a0707a", "#a8889a", "#3c4260", "#59668a", "#ffc8a8", 0.06, 0.66, 0.65],  # the moon takes over from the sun
	[20.5, "#1f2c55", "#5a5e86", "#6a6f8a", "#2a3044", "#3a4666", "#b8c4ff", 0.45, 0.74, 0.8],
	[22.0, "#0a1222", "#1b2740", "#3a4256", "#121825", "#172036", "#a9bcff", 0.45, 0.72, 1.0],
	[24.0, "#0a1222", "#1b2740", "#3a4256", "#121825", "#172036", "#a9bcff", 0.45, 0.72, 1.0]]
var night := 0.0
var _sky_t := 0.0
var pink := false        # this sunrise or sundown comes up pink instead of gold
var _golden := false
## Weather. `rain` 0 dry .. 1 pouring, easing toward `rain_to`. With Live weather on it is the rain falling on the real
## Vancouver right now; with it off, or offline, every 3 game hours the forecast changes, and in
## Vancouver it rains about 40% of the time. Rain greys the sky, closes the clouds, thickens the fog, dims the sun,
## turns up the rain bed and draws streaks round the camera. `wet` is a global for shaders that want it.
var rain := 0.0
var rain_to := 0.0
var snow := 0.0
var snow_to := 0.0
var fog_wx := 0.0
var fog_to := 0.0
var cover := 0.55   # how much of the sky is cloud
var cover_to := 0.55
var _wx_t := 0.0
var _rain_fx: Array[MeshInstance3D] = []
func _weather(dt: float) -> void:
	_wx_t -= dt * 24.0 / (DAY_MIN * 60.0)
	if _wx_t <= 0.0:
		_wx_t = 3.0; rain_to = 1.0 if randf() < 0.4 else 0.0; snow_to = 0.0; fog_to = 0.0; cover_to = 0.55
		if settings.live_weather and not live.is_empty(): rain_to = live.rain; snow_to = live.snow; fog_to = live.fog; cover_to = live.cloud
		if qa != "" and not "--rain" in OS.get_cmdline_user_args(): rain_to = 0.0  # QA stays dry unless asked: checks compare shots
	var md: Dictionary = action.mission.get("def", {}) if action else {}
	if md.get("rain", false) and not action.mission.get("passed", false): rain_to = 1.0  # a rain mission holds its rain whatever the forecast (QA's dry rule included)
	rain = move_toward(rain, rain_to, dt / 45.0)  # it rolls in over 45 s
	snow = move_toward(snow, snow_to, dt / 45.0); fog_wx = move_toward(fog_wx, fog_to, dt / 45.0); cover = move_toward(cover, cover_to, dt / 45.0)
	var cam := get_viewport().get_camera_3d()
	for i in _rain_fx.size():
		var r: MeshInstance3D = _rain_fx[i]; r.visible = maxf(rain, snow) > 0.02
		if r.visible and cam: r.global_position = cam.global_position + Vector3(0, -4, 0)
		(r.material_override as ShaderMaterial).set_shader_parameter("amount", maxf(rain, snow))
		(r.material_override as ShaderMaterial).set_shader_parameter("flake", 1.0 if snow > rain else 0.0)
	if audio and audio.bed and state == "play" and rain > 0.0: audio.bed.volume_db = lerpf(-6.0, -1.0, rain)  # dry it stays where audio.gd left it

## The real weather in the town you're in, from Environment Canada (free for games that are sold too, with a credit):
## asked once the city is up and every 15 minutes after. Only the middle of the town is sent, never where the player is.
## Empty until it answers. QA never asks.
const WX_URL := "https://api.weather.gc.ca/collections/citypageweather-realtime/items?f=json&limit=20&bbox=%.2f,%.2f,%.2f,%.2f"
var live := {}
func _live_weather() -> void:
	var http := HTTPRequest.new(); http.timeout = 10.0; add_child(http)
	var town: Array = areas[area].origin if areas.has(area) else [49.2833, -123.1187]
	var url := WX_URL % [float(town[1]) - 0.3, float(town[0]) - 0.2, float(town[1]) + 0.3, float(town[0]) + 0.2]
	http.request_completed.connect(func(res: int, code: int, _h: PackedStringArray, body: PackedByteArray) -> void:
		if res != HTTPRequest.RESULT_SUCCESS or code != 200: return
		var now := sky_near(body.get_string_from_utf8(), float(town[0]), float(town[1]))
		if now.is_empty(): return
		if now != live: _wx_t = 0.0  # it changed outside: roll it in now
		live = now)
	var ask := func() -> void: if settings.live_weather: http.request(url)
	var t := Timer.new(); t.wait_time = 900.0; t.autostart = true; t.timeout.connect(ask); add_child(t); ask.call()

## The sky at the station nearest lat, lon that says what it sees. Empty if none does, or it isn't an answer.
static func sky_near(text: String, lat: float, lon: float) -> Dictionary:
	var js := JSON.new(); if js.parse(text) != OK: return {}  # (parse_string prints an engine error, and those fail the web build)
	if not js.data is Dictionary or not js.data.get("features") is Array: return {}
	var best := {}; var near := INF
	for f in js.data.features:
		var at: Array = f.get("geometry", {}).get("coordinates", [])
		var said: Variant = f.get("properties", {}).get("currentConditions", {})
		var words := str(said.get("condition", {}).get("en", "")) if said is Dictionary and said.get("condition") is Dictionary else ""
		if at.size() < 2 or words == "": continue
		var d := Vector2((float(at[0]) - lon) * 0.65, float(at[1]) - lat).length()
		if d < near: near = d; best = sky_from(words)
	return best

## Environment Canada's words for the sky as rain, snow, fog and cloud, each 0 to 1.
static func sky_from(words: String) -> Dictionary:
	var sky := words.to_lower()
	var said := func(list: Array) -> bool: return list.any(func(w): return w in sky)
	var hard := 1.0 if said.call(["heavy", "storm"]) else (0.35 if said.call(["light", "drizzle", "flurr"]) else 0.65)
	var snows: bool = said.call(["snow", "flurr", "blizzard", "ice pellets"])
	var rains: bool = said.call(["rain", "drizzle", "sleet", "hail"]) or (not snows and said.call(["shower", "precipitation", "storm"]))
	var fog := 1.0 if "fog" in sky else (0.6 if said.call(["mist", "haze", "smoke"]) else 0.0)
	var cloud := 0.55
	if rains or snows or fog > 0.0: cloud = 0.98
	elif "mostly cloudy" in sky: cloud = 0.82
	elif said.call(["partly cloudy", "mix of sun"]): cloud = 0.65
	elif said.call(["mainly", "few clouds"]): cloud = 0.45
	elif said.call(["cloudy", "overcast"]): cloud = 0.98
	elif said.call(["sunny", "clear", "fair"]): cloud = 0.3
	return {"rain": hard if rains else 0.0, "snow": hard if snows else 0.0, "fog": fog, "cloud": cloud}

func _rain_build() -> void:
	for k in 2:  # a near and a far ring of streaks: parallax sells the depth
		var m := CylinderMesh.new(); m.top_radius = 4.0 + k * 9.0; m.bottom_radius = m.top_radius; m.height = 22.0
		m.cap_top = false; m.cap_bottom = false; m.radial_segments = 24; m.rings = 1
		var mat := ShaderMaterial.new(); mat.shader = preload("res://scripts/rain.gdshader")
		mat.set_shader_parameter("cols", 420.0 + k * 480.0); mat.set_shader_parameter("speed", 9.0); mat.set_shader_parameter("height", m.height)
		var mi := MeshInstance3D.new(); mi.mesh = m; mi.material_override = mat; mi.visible = false
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; mi.extra_cull_margin = 100.0
		add_child(mi); _rain_fx.append(mi)
func _daylight(h: float) -> void:
	h = fposmod(h, 24.0); var i := 0
	while i < DAY_KEYS.size() - 2 and h >= float(DAY_KEYS[i + 1][0]): i += 1
	var a: Array = DAY_KEYS[i]; var b: Array = DAY_KEYS[i + 1]
	var t := clampf((h - float(a[0])) / maxf(float(b[0]) - float(a[0]), 0.001), 0.0, 1.0)
	var c := func(k: int) -> Color: return Color(a[k]).lerp(Color(b[k]), t)
	var f := func(k: int) -> float: return lerpf(float(a[k]), float(b[k]), t)
	var m: ShaderMaterial = env.sky.sky_material
	m.set_shader_parameter("top_color", c.call(1)); m.set_shader_parameter("horizon_color", c.call(2))
	m.set_shader_parameter("cloud_light", c.call(3)); m.set_shader_parameter("cloud_shade", c.call(4))
	night = f.call(9); m.set_shader_parameter("stars", smoothstep(0.6, 1.0, night))
	env.fog_light_color = c.call(5); _haze()
	env.ambient_light_energy = f.call(8); env.tonemap_exposure = lerpf(0.78, 1.02, night)
	env.ambient_light_color = Color("#c9ccd0").lerp(Color("#8796bb"), night)  # moonlit streets read blue, not black
	sun.light_color = c.call(6); sun.light_energy = f.call(7)
	# The sun crosses east to west, never quite flat (or shadows run for blocks); the moon does the same at night.
	# They swap at 5:54 and 20:00, the two keys where the light is almost nothing, so shadows never jump.
	var up := h >= 5.9 and h < 20.0
	var arc := (h - 5.9) / 14.1 if up else fposmod(h - 20.0, 24.0) / 9.9
	sun.rotation_degrees = Vector3(-(10.0 + sin(arc * PI) * (40.0 if up else 36.0)), lerpf(-110.0, 70.0, arc), 0)  # tops out at 50: the look was tuned at 40, higher goes flat
	# golden hour: a band of colour low in the sky, warmer light and longer haze. Each one is rolled gold or pink.
	var warm := clampf(1.3 - minf(absf(h - 6.6) / 1.1, absf(h - 19.1) / 1.3) * 1.3, 0.0, 1.0)
	if warm > 0.0 and not _golden:
		var args := OS.get_cmdline_user_args(); pink = "--pink" in args or ("--qa" not in args and randf() < 0.4)
	_golden = warm > 0.0
	warm *= (1.0 - maxf(rain, snow)) * (1.0 - fog_wx)
	m.set_shader_parameter("glow", warm * 0.9); m.set_shader_parameter("glow_color", Color("#ff5c9d" if pink else "#ff8a2a"))
	if warm > 0.0:
		m.set_shader_parameter("top_color", c.call(1).lerp(Color("#6a55a6" if pink else "#3f63a8"), warm * 0.8))
		m.set_shader_parameter("horizon_color", c.call(2).lerp(Color("#ff9fc0" if pink else "#ffb057"), warm * 0.85))
		m.set_shader_parameter("cloud_light", c.call(3).lerp(Color("#ffc4dc" if pink else "#ffd28a"), warm))
		m.set_shader_parameter("cloud_shade", c.call(4).lerp(Color("#8b5f94" if pink else "#8a5f6e"), warm * 0.8))
		env.fog_light_color = c.call(5).lerp(Color("#d99ab8" if pink else "#e0a878"), warm * 0.55)
		sun.light_color = c.call(6).lerp(Color("#ff9ab4" if pink else "#ffae5c"), warm * 0.8)
	var wet := maxf(rain, snow)
	var dull := clampf((cover - 0.55) / 0.43, 0.0, 1.0)   # an overcast day: less sun, even when it's dry
	sun.light_energy *= 1.0 - 0.35 * dull
	if wet > 0.0:  # grey it all down
		var grey := Color("#6f7884").lerp(Color("#141a24"), night)
		m.set_shader_parameter("top_color", c.call(1).lerp(grey.darkened(0.15), wet)); m.set_shader_parameter("horizon_color", c.call(2).lerp(grey.lightened(0.15), wet))
		m.set_shader_parameter("cloud_light", c.call(3).lerp(grey.lightened(0.25), wet)); m.set_shader_parameter("cloud_shade", c.call(4).lerp(grey.darkened(0.3), wet))
		env.fog_light_color = c.call(5).lerp(grey, wet)
		sun.light_energy = f.call(7) * (1.0 - 0.65 * wet); env.ambient_light_energy = f.call(8) * (1.0 - 0.15 * wet)
	m.set_shader_parameter("cover", lerpf(cover, 0.98, wet))
	RenderingServer.global_shader_parameter_set("night", night); RenderingServer.global_shader_parameter_set("wet", rain)
	if props: props.set_night(maxf(night, rain * 0.35))  # lamps come on early under a dark sky
	if env.volumetric_fog_enabled: env.volumetric_fog_density = 0.0035 * night + 0.006 * rain + 0.004 * clampf(1.0 - absf(sun.rotation_degrees.x + 16.0) / 14.0, 0.0, 1.0)  # beams hang in damp air and in a low sun, not at noon
	_far_light()

## The opening and title sit in a pink Vancouver dusk; the game itself follows the clock.
func _dusk(on: bool) -> void:
	for r in _rain_fx: r.visible = false
	var m: ShaderMaterial = env.sky.sky_material
	var hz := Color("#f39a63") if on else Color("#c4d4e4")  # sunset orange; the fog stays cool so the city never goes pink
	m.set_shader_parameter("top_color", Color("#5a6fa8") if on else Color("#2f62a3")); m.set_shader_parameter("horizon_color", hz)
	m.set_shader_parameter("cloud_light", Color("#ffd9c9") if on else Color("#fdfcf8")); m.set_shader_parameter("cloud_shade", Color("#6f7a99") if on else Color("#9aa6b8"))
	env.fog_light_color = Color("#9fb0cc") if on else hz; _haze(2.0 if on else 1.0)
	sun.light_color = Color("#ffe0c4") if on else Color("#fff2e2"); sun.light_energy = 1.5 if on else 2.0; sun.rotation_degrees = Vector3(-18 if on else -40, -35, 0)
	_far_light()

# --- flow ------------------------------------------------------------------

func show_title() -> void:
	_dusk(true)
	state = "title"; ui.hud.visible = false; drone.current = true; Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if player: player.visible = false; _freeze(true)
	ui.title(_save_summary())

const FILM := "res://assets/intro.ogv"  # cut by tools/make_intro.py; the browser build leaves it out
func new_game() -> void:
	if qa == "" and not Engine.has_meta("vv_newslot"):  # a new game takes the first empty slot (or the oldest when all three are used)
		var pick := -1
		for i in SLOTS:
			if slot_info(i).is_empty(): pick = i; break
		if pick < 0: ui.settings(show_title, "NEW GAME"); return  # all three used: the player picks which one to replace
		use_slot(pick); Engine.set_meta("vv_newslot", true)
		if not settings.get("taught", false): Engine.set_meta("vv_tutorial", true)
	var first := area if qa != "" else ("brookswood" if areas.has("brookswood") else home_area())  # Joshua starts at home (a scripted run: where --area put him)
	if area != first and not areas.is_empty() and qa == "": _reload_to({"area": first, "fresh": true}); return  # (QA can start anywhere with --area)
	if qa == "" and not has_meta("filmed") and ResourceLoader.exists(FILM): set_meta("filmed", true); state = "film"; ui.film(FILM, new_game); return  # the story so far, once per new game
	hero_areas.clear(); for h in HEROES: hero_areas[h] = first if h == "Joshua" else home_area()
	spots.clear()
	for h in HEROES:  # someone in another town keeps their own address for when it loads
		spots[h] = preload("res://scripts/player.gd").curb(city, city.open_spot(HEROES[h].at if area == "downtown" else Vector2.ZERO)) if hero_areas[h] == area or qa != "" else HEROES[h].at
	if web: web.new_game()
	who = "Joshua"; played = 0.0; clock = 13.0; rain = 0.0; rain_to = 0.0; _wx_t = 3.0; cash = 0; armour = 0.0; garage = {}; outfits = {}; hair = {}; health = 100.0; action.done = []; crew = []; carry_guns = {}; carry_weapon = "pistol"; _start()
	if Engine.has_meta("vv_newslot"): Engine.remove_meta("vv_newslot")
	if Engine.has_meta("vv_tutorial"): Engine.remove_meta("vv_tutorial"); tutorial_start()

## Up to 6.2 a hero joined after 3, 6 and 9 jobs: nobody loses one by updating.
static func legacy_crew(s: Dictionary) -> Array:
	return s.crew if s.has("crew") else ["Ben", "Brian", "Sarah"].slice(0, s.get("done", []).size() / 3)

func continue_game() -> void:
	var s := read_save(SAVE)
	if s.is_empty(): new_game(); return
	if tut >= 0: tut = -1; ui.tutorial([], 0, 0)  # a tutorial in progress doesn't follow you into a save
	carry_guns = s.get("guns", {}); carry_weapon = s.get("weapon", "pistol")
	clock = float(s.get("clock", 13.0)); rain_to = float(s.get("rain", 0.0)); rain = rain_to; _wx_t = 3.0; armour = float(s.get("armour", 0.0)); garage = s.get("garage", {}); outfits = s.get("outfits", {}); hair = s.get("hair", {})
	who = s.get("who", "Joshua"); played = s.get("played", 0.0); cash = int(s.get("cash", 0)); action.done = s.get("done", ["dads_drive"] if cash >= 500 else []).map(func(d): return "genius_bar" if d == "seed_round" else d)  # no "done" before 2.5.0; Seed Round became Genius Bar in 2.9.0
	for h in s.get("spots", {}): spots[h] = Vector2(s.spots[h][0], s.spots[h][1])
	crew = legacy_crew(s)
	hero_areas.clear(); for h in HEROES: hero_areas[h] = saved_town(s, h)
	if hero_areas.get(who, area) != area or (web and web.far(spots.get(who, Vector2.ZERO))): _reload_to({"area": hero_areas.get(who, area), "resume": true}, false); return
	if web: web.fresh = false; await web.ready_for(who, false)
	_start()
	lessons()

func lessons() -> void:
	if qa == "" and not settings.get("taught", false) and action.done.size() < HOME_JOBS: tutorial_start()

func _start() -> void:
	_dusk(false)
	if _rain_fx.is_empty():
		_rain_build()
		if qa == "": _live_weather()
	var ua := OS.get_cmdline_user_args()
	if "--rain" in ua: rain = 1.0; rain_to = 1.0; _wx_t = 99.0
	if "--snow" in ua: snow = 1.0; snow_to = 1.0; cover = 0.98; cover_to = 0.98; _wx_t = 99.0
	if "--fog" in ua: fog_wx = 1.0; fog_to = 1.0; cover = 0.98; cover_to = 0.98; _wx_t = 99.0
	var hi := ua.find("--hour")
	if hi >= 0 and hi + 1 < ua.size() and not has_meta("hour_set"): clock = ua[hi + 1].to_float(); set_meta("hour_set", true)
	_daylight(clock)
	if not player:
		player = preload("res://scripts/player.gd").new(); add_child(player)
	player.visible = true
	for k in ["sens", "inv", "fov", "cam", "shake"]: set_setting(k, settings[k], false)
	action.reset()
	if not carry_guns.is_empty():  # guns and rounds survive a town handoff, a Tab across towns and a save
		action.owned = {}; for g in carry_guns: if action.WEAPONS.has(g): action.owned[g] = int(carry_guns[g])
		if not action.owned.has("pistol"): action.owned["pistol"] = action.MAG
		action.weapon = carry_weapon if action.owned.has(carry_weapon) else "pistol"; action.ammo = int(action.owned[action.weapon])
		carry_guns = {}
	_become(who, false)
	ui.clear(); ui.hud.visible = true; state = "play"; _freeze(false)
	_grab()

func pause_game() -> void:
	ui.street_hud(0, "", "", "")  # nothing from the street over the pause menu
	state = "pause"; _freeze(true); Input.mouse_mode = Input.MOUSE_MODE_VISIBLE; ui.pause()

## The big map: M in the street, or Map in the pause menu. Time stops while you read it.
func open_map() -> void:
	ui.clear(); state = "map"; _freeze(true); Input.mouse_mode = Input.MOUSE_MODE_VISIBLE; map.show_full(true)
	for l in [ui.hud, ui.stars, ui.goal, ui.big, ui.keys, ui.cross, ui.money, ui.ammo, ui.hp_bg]: l.visible = false
	ui.money.text = ui.dollars(cash); ui.money.visible = true  # money, hero and street show on the map only, like GTA's pause map
	ui.hud.visible = true; ui.hud.modulate.a = 0.95

func close_map() -> void:
	map.show_full(false); ui.hud.visible = true; ui.hud.modulate.a = 0.0; ui.money.visible = false; resume()

## `-- --play`: straight into the last save. `--mission <id>` also switches to its hero and starts that job.
func _play_now() -> void:
	continue_game()
	var ua := OS.get_cmdline_user_args(); var i := ua.find("--mission")
	var t := ua.find("--town")  # `--town brookswood`: Joshua starts at home out there
	if t >= 0 and areas.has(ua[t + 1]) and area != ua[t + 1]:
		hero_areas["Joshua"] = ua[t + 1]; spots["Joshua"] = Vector2.ZERO
		await get_tree().create_timer(1.0).timeout; switch_to("Joshua"); return
	if i < 0 or not action.MISSIONS.has(ua[i + 1]): return
	var h: String = action.MISSIONS[ua[i + 1]].get("hero", "")
	await get_tree().create_timer(1.0).timeout
	if h != who: await switch_to(h); await get_tree().create_timer(0.5).timeout
	action.end_mission(); action.start_mission(ua[i + 1])

func resume() -> void:
	ui.clear(); state = "play"; _freeze(false); _grab()

func to_title() -> void:
	save_game()
	if tut >= 0: tut = -1; ui.tutorial([], 0, 0)
	show_title()

func quit_game() -> void:
	if player and not state in ["title", "film"]: save_game()
	get_tree().quit()

func _freeze(on: bool) -> void:
	if not player: return
	player.set_physics_process(not on and not (action and action.car)); player.set_process_unhandled_input(not on)
	if player.anim: player.anim.speed_scale = 0.0 if on else 1.0

## Tab order: Joshua, Dad, Ben, Sarah, back to Joshua.
## The story: three jobs in Brookswood teach the game, then Brookswood is open to drive around. Two jobs downtown and Ben
## joins, then Dad, then Sarah, three apart. The whole map is open from the first minute: what holds you back out there is
## money. Prices climb with the town, Brookswood cheapest, downtown five times that.
const DEAR := {"brookswood": 1.0, "downtown": 5.0, "ambleside": 5.0, "lonsdale": 4.0, "metrotown": 3.5, "newwest": 2.5}
func dear(price: int, town := "") -> int: return price if qa != "" and town == "" else int(round(price * float(DEAR.get(area if town == "" else town, 1.5))))  # (the checks count in Brookswood prices)
const HOME_JOBS := 3
const UNLOCK := {"Joshua": 0, "Ben": 5, "Brian": 8, "Sarah": 11}  # jobs passed before each one joins (Mom later)
var crew := []   # who an older save already had, from when fewer jobs were enough
func joined(h: String) -> bool: return h == who or h in crew or (action != null and (action.done.size() >= int(UNLOCK.get(h, 0)) or action.done.any(func(id): return action.MISSIONS.get(id, {}).get("hero", "") == h)))  # (an older save keeps who it had)
func story_done() -> bool: return action.MISSIONS.keys().all(func(id): return id in action.done)
func unlocked(h: String) -> bool: return qa != "" or joined(h)

func texts() -> Node:
	if not has_node("Phone"): var ph: Node = load("res://scripts/phone.gd").new(); ph.name = "Phone"; ph.main = self; add_child(ph)
	return get_node("Phone")

func next_hero(from := "") -> String:
	var ks: Array = HEROES.keys(); var i := ks.find(who if from == "" else from)
	for k in range(1, ks.size() + 1):
		var h: String = ks[(i + k) % ks.size()]
		if unlocked(h) and h != who: return h
	return who

var picking := ""  # who is lit on the wheel while Tab or D-pad right is held
## Open the wheel on the next one along, or move it on.
func pick_hero() -> void:
	if state != "play" or switching: return
	picking = next_hero(picking)
	ui.hero_wheel(HEROES.keys().map(func(h): return [h, unlocked(h), int(UNLOCK.get(h, 0)) - action.done.size()]), picking, pad != null and pad.on)

func pick_done() -> void:
	var to := picking; picking = ""; ui.hero_wheel([], "", false)
	if to != "" and to != who and state == "play": switch_to(to)

## A while after a pass, the next person turns up to be talked to.
func _next_contact() -> void:
	if qa != "": return
	var was: String = who
	await get_tree().create_timer(9.0).timeout
	var id: String = action.next_for(who)
	if who != was or id == "" or state != "play" or not action.mission.get("passed", false): return
	action.end_mission(); action.offer(id)

## A job just passed: say so when it brings someone in.
func job_done() -> void:
	_next_contact()
	if qa == "" and (action.done.size() == HOME_JOBS or story_done()):
		await get_tree().create_timer(7.0).timeout
		if story_done(): action._say("THAT'S EVERYONE'S STORY", "The city is yours. Buy all of it.")
		else:
			action._say("BROOKSWOOD IS YOURS", "Go anywhere. The next job is downtown, and nothing there is cheap.")
			if area == "brookswood" and gps_town == "": gps_town = "downtown"
	for h in UNLOCK:
		if qa != "" or int(UNLOCK[h]) == 0 or int(UNLOCK[h]) != action.done.size(): continue
		await get_tree().create_timer(7.0).timeout
		action._say("%s IS IN" % ("DAD" if h == "Brian" else String(h).to_upper()), "Hold %s to switch." % ("D-pad right" if pad.on else "Tab"))

## The switch: the camera lifts out of the street to the sky over the city, slides across to the next hero and drops
## down behind him. (Headless QA swaps at once.)
var switching := false
func switch_to(name: String) -> void:
	if switching or state != "play" or action.entering: return  # not mid-climb: the other hero would end up in the seat
	if shops: shops.leave()  # he waits at the store's door, not in its room
	if web and (not await web.ready_for(name, true) or switching or who == name): return
	if qa != "" and Engine.get_write_movie_path() == "":
		if hero_areas.get(name, area) != area: _reload_to({"area": hero_areas[name], "switch": name}); return
		_become(name); return
	if web and hero_areas.get(name, area) == area: web.place(name)
	switching = true; _freeze(true)
	var cam: Camera3D = get_viewport().get_camera_3d()
	var from: Transform3D = cam.global_transform if cam else drone.global_transform
	drone.global_transform = from; drone.current = true
	var high := 160.0
	var up := Transform3D(Basis.from_euler(Vector3(-PI / 2 + 0.05, player.yaw, 0)), Vector3(from.origin.x, high, from.origin.z))
	var tw := create_tween(); tw.tween_property(drone, "global_transform", up, 0.7).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	await tw.finished
	if hero_areas.get(name, area) != area:  # he's in another town: load it under the camera
		_reload_to({"area": hero_areas[name], "switch": name}); return
	_become(name); drone.current = true; _freeze(true)
	var p := player.global_position
	var over := Transform3D(Basis.from_euler(Vector3(-PI / 2 + 0.05, player.yaw, 0)), Vector3(p.x, high, p.z))
	tw = create_tween(); tw.tween_property(drone, "global_transform", over, clampf(from.origin.distance_to(p) / 1500.0, 0.5, 1.4)).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	await tw.finished
	var behind: Camera3D = player.arm.get_child(0)
	tw = create_tween(); tw.tween_property(drone, "global_transform", behind.global_transform, 0.7).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	await tw.finished
	behind.current = true; _freeze(false); switching = false; mark("switch_" + name)

func _become(name: String, keep := true) -> void:
	if action and action.car: action.use(true)  # hop out before swapping
	if keep and player: spots[who] = Vector2(player.global_position.x, player.global_position.z)
	who = name
	var h: Dictionary = HEROES[name]
	player.wear(load(h.scene), h.anims)
	if outfits.has(name): player.set_hat(str(outfits[name]))
	if hair.has(name): player.set_hair(str(hair[name]))
	var p: Vector2 = spots[name]; city.near(p)
	player.global_position = Vector3(p.x, 0.2, p.y); player.velocity = Vector3.ZERO; player.stop_fling(); player.face_open(city)
	player.cam_pivot.global_position = player.global_position + Vector3(0, 1.6, 0)
	player.arm.get_child(0).current = true
	action.hero_changed(name)

# --- saves and settings --------------------------------------------------------

## A JSON file from user:// as a Dictionary, {} when it's missing or damaged (a power cut mid-write leaves half a file).
static func read_json(path: String) -> Dictionary:
	var js := JSON.new(); if js.parse(FileAccess.get_file_as_string(path)) != OK: return {}  # (parse_string prints an engine error, and those fail the web build)
	return js.data if js.data is Dictionary else {}

## A town map from its JSON text, {} when it isn't a whole map.
static func read_map(text: String) -> Dictionary:
	var js := JSON.new(); if js.parse(text) != OK or not js.data is Dictionary: return {}
	for k in ["origin", "buildings", "roads", "water", "parks"]:
		if not js.data.get(k) is Array: return {}
	preload("res://scripts/parody.gd").rename(js.data)  # no real chain on a sign
	return js.data

## The list of towns from its JSON text, {} when it's missing or damaged: the game then plays on the one map it loads.
static func read_areas(text: String) -> Dictionary:
	var js := JSON.new(); if js.parse(text) != OK or not js.data is Dictionary or not js.data.has("downtown"): return {}
	for a in js.data.values():
		if not (a is Dictionary and a.get("name") is String and a.get("origin") is Array and a.origin.size() == 2 and a.get("bounds") is Array and a.bounds.size() == 4): return {}
	return js.data

## Writes a user:// file. False when it can't (a full or locked disk, browser storage blocked): writing to the
## missing file would stop the script halfway.
static func write_file(path: String, text: String) -> bool:
	var f := FileAccess.open(path, FileAccess.WRITE)
	return f != null and f.store_string(text)

## The town a save has this hero in. One this version doesn't have (renamed or removed) is downtown.
func saved_town(s: Dictionary, h: String) -> String:
	var a: String = s.get("areas", {}).get(h, s.get("area", "downtown"))
	return fit_area(a if areas.is_empty() or areas.has(a) else "downtown")

## A save or settings file from another version, or edited by hand, can hold a value of the wrong kind, which stops
## the script that reads it. Drop those: every reader has a default for a missing one.
static func drop_wrong(d: Dictionary, like: Dictionary) -> Dictionary:
	var num := [TYPE_INT, TYPE_FLOAT]
	for k in d.keys():
		if like.has(k) and typeof(d[k]) != typeof(like[k]) and not (typeof(d[k]) in num and typeof(like[k]) in num): d.erase(k)
	return d

const SAVE_LIKE := {"area": "", "who": "", "played": 0.0, "time": 0.0, "street": "", "spots": {}, "cash": 0, "done": [], "areas": {},
	"guns": {}, "weapon": "", "clock": 0.0, "rain": 0.0, "armour": 0.0, "garage": {}, "outfits": {}, "hair": {}, "crew": []}

## A saved game, with anything that would stop the game taken out.
static func read_save(path: String) -> Dictionary:
	var s := drop_wrong(read_json(path), SAVE_LIKE)
	if s.has("who") and not HEROES.has(s.who): s.erase("who")
	if s.has("done"): s.done = s.done.filter(func(d): return d is String)
	for h in s.get("spots", {}).keys():
		var p = s.spots[h]
		if not (HEROES.has(h) and p is Array and p.size() == 2 and p[0] is float and p[1] is float): s.spots.erase(h)
	for h in s.get("areas", {}).keys(): if not s.areas[h] is String: s.areas.erase(h)
	for g in s.get("guns", {}).keys(): if not s.guns[g] is float: s.guns.erase(g)
	for h in s.get("outfits", {}).keys():
		var cap = s.outfits[h]
		if not (cap is String and (cap == "" or Color.html_is_valid(cap))): s.outfits.erase(h)
	if s.has("garage"):
		var car := drop_wrong(s.garage, {"kind": "", "paint": "", "engine_lvl": 0, "plate": 0})
		if car.has("paint") and not Color.html_is_valid(car.paint): car.erase("paint")
		if not (car.get("area") is String and car.get("x") is float and car.get("z") is float and car.get("h") is float): s.erase("garage")
	return s

func slot_path(i: int) -> String:
	return "user://qa_save%s.json" % ("" if i == 0 else "_%d" % i) if qa != "" else "user://save%s.json" % ("" if i == 0 else "_%d" % i)

func slot_info(i: int) -> Dictionary:
	return read_save(slot_path(i))

func slot() -> int:
	return int(Engine.get_meta("vv_slot")) if Engine.has_meta("vv_slot") else newest_slot()

## The slot to continue from: the most recently saved one.
func newest_slot() -> int:
	var best := 0; var bt := -1.0
	for i in SLOTS:
		var t: float = slot_info(i).get("time", -1.0)
		if t > bt: bt = t; best = i
	return best

func use_slot(i: int) -> void:
	Engine.set_meta("vv_slot", i); SAVE = slot_path(i)

func slot_text(i: int) -> String:
	var s := slot_info(i)
	if s.is_empty(): return "Empty"
	var name: String = "Dad" if s.get("who") == "Brian" else s.get("who", "Joshua")
	return "%s, %s · %d min · %s" % [name, s.get("street", "the street"), int(s.get("played", 0.0) / 60.0), ui.dollars(int(s.get("cash", 0)))]

## Save into slot i from Settings > Saves.
func save_to(i: int) -> void:
	use_slot(i); ui.say("Saved to slot %d" % (i + 1) if save_game() else "Could not save")

## New game into a chosen slot (when all three are used), replacing what was there.
func new_in(i: int) -> void:
	use_slot(i); Engine.set_meta("vv_newslot", true)
	if not settings.get("taught", false): Engine.set_meta("vv_tutorial", true)
	ui.clear(); new_game()

## Load slot i from the title or Settings > Saves.
func load_from(i: int) -> void:
	if slot_info(i).is_empty(): return
	use_slot(i); ui.clear(); continue_game()

func save_game() -> bool:
	if not player: return false
	spots[who] = Vector2(player.global_position.x, player.global_position.z)
	if shops and shops.inside != "": spots[who] = shops.door  # a save made in a store puts him back at its door
	var out := {"area": area, "who": who, "played": played, "time": Time.get_unix_time_from_system(), "street": city.street(spots[who]), "spots": {}, "cash": cash, "done": action.done, "areas": hero_areas,
		"guns": action.owned, "weapon": action.weapon, "clock": clock, "rain": rain_to, "armour": armour, "garage": garage, "outfits": outfits, "hair": hair, "crew": HEROES.keys().filter(joined)}
	for h in spots: out.spots[h] = [spots[h].x, spots[h].y]
	return write_file(SAVE, JSON.stringify(out))

func _save_summary() -> String:
	var s := read_save(SAVE)
	if s.is_empty(): return ""
	var name: String = "Dad" if s.get("who") == "Brian" else s.get("who", "Joshua")
	var mins := int(s.get("played", 0.0) / 60.0)
	return "%s on %s, %d min played" % [name, s.get("street", "the street") if s.get("street", "") != "" else "the street", mins]

func set_setting(k: String, v, store := true) -> void:
	settings[k] = v
	match k:
		"sens": if player: player.sens = v
		"inv": if player: player.inv = v
		"fov": if player: player.base_fov = v
		"cam": if player: player.arm_len = v
		"view": view_now = v; city.set_view(v); drone.far = v + 600.0; _haze()
		"shadows": sun.shadow_enabled = v
		"fullscreen": DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if (v and qa == "") or "--fullscreen" in OS.get_cmdline_args() else (DisplayServer.WINDOW_MODE_WINDOWED if qa != "" else DisplayServer.WINDOW_MODE_MAXIMIZED))  # windowed means a big window
		"quality":  # only when picked in the menu: at launch the saved scale, AA, view and shadows win
			if store:
				for qk in QUALITY[int(v)]: set_setting(qk, QUALITY[int(v)][qk], true)
		"scale":
			if store and web and web.lvl == 0: web.lvl = 1  # picked in the menu: it counts now, not after the light start
			_render_scale()
		"aa":
			var vp := get_viewport(); var a := clampi(int(v), 0, 3)
			vp.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X][a]
			vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if a == 1 else Viewport.SCREEN_SPACE_AA_DISABLED
		"fps": if qa == "": idle(idling)  # (QA runs as fast as it can)
		"vsync": if qa == "": DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if v else DisplayServer.VSYNC_DISABLED)
		"showfps": if ui: ui.fps.visible = v
		"shake": if player: player.shake_scale = v
		"assist": if action: action.assist = v and qa == ""  # (QA aims exactly; it tests assist by hand)
		"hud": if ui: ui.hud_on = v
		"engine": if action: action.engine.volume_db = linear_to_db(maxf(v, 0.001)) - 6.0
		"radio": if audio and audio.radio: audio.set_station(int(v), false)
		"master": audio.set_volume("Master", v)
		"music": audio.set_volume("Music", v)
		"sfx": audio.set_volume("SFX", v)
	if store and qa == "": write_file(CFG, JSON.stringify(settings))  # a test run never writes over your settings

## Render scale: the 3D view draws at a fraction of the window and FSR sharpens it back up. Auto aims for about 1440
## lines, so a 5K iMac draws at under half its native size (the HUD stays sharp at full size).
var sharpen: ColorRect  # a full-screen unsharp mask over the 3D view, under the HUD
## Auto render scale is dynamic resolution: it starts at about 1440 lines (an exact 2x on a 5K iMac) and, when the
## frame rate sags below 50, drops in 5% steps toward 720 lines, climbing back once there's headroom over 70.
## A full-screen 5K window on a small GPU is fragment-bound, so fewer pixels is the one fix that always works.
var dyn_lo := 0.0           # the lowest the current window may go (720 lines), 0 until the first pass
var dyn_s := 0.0            # the scale right now
var dyn_t := 0.0; var dyn_frames := 0
func _dyn_top() -> float: return clampf((720.0 if web and web.lvl == 0 else 1440.0) / maxf(1.0, float(DisplayServer.window_get_size().y)), 0.4, 1.0)
func _dyn_res(dt: float) -> void:
	if idling > 0 or float(settings.get("scale", 0.0)) > 0.0 or (qa != "" and not "--dyn" in OS.get_cmdline_user_args()): return  # a fixed scale, or QA (its shots stay comparable; --dyn tests it)
	dyn_t += dt; dyn_frames += 1
	if dyn_t < 1.0: return
	var fps := dyn_frames / dyn_t; dyn_t = 0.0; dyn_frames = 0
	if qa != "": print("DYN fps %.0f scale %.2f proc %.1f ms phys %.1f ms draws %d prims %dk nodes %d" % [fps, dyn_s, Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000, Performance.get_monitor(Performance.OBJECT_NODE_COUNT)])
	var top := _dyn_top(); var lo := clampf(720.0 / maxf(1.0, float(DisplayServer.window_get_size().y)), 0.25, 1.0)
	if dyn_s <= 0.0 or dyn_s > top: dyn_s = top
	var cap: float = float(Engine.max_fps) if Engine.max_fps > 0 else 60.0
	if fps < minf(50.0, cap * 0.85) and dyn_s > lo: dyn_s = maxf(lo, dyn_s - (0.05 if fps > cap * 0.65 else 0.15))
	elif fps > minf(70.0, cap * 0.97) and dyn_s < top: dyn_s = minf(top, dyn_s + 0.05)
	else: return
	var vp := get_viewport(); vp.scaling_3d_scale = dyn_s
	if sharpen: sharpen.visible = dyn_s < 0.99 or settings.get("aa", 2) == 1

func _render_scale() -> void:
	if sharpen == null and RenderingServer.get_current_rendering_method() != "gl_compatibility":  # WebGL can't read back the screen it's drawing (glBlitFramebuffer errors on phones), so the browser and old-GPU build skip the pass
		var cl := CanvasLayer.new(); cl.layer = -10; add_child(cl)
		sharpen = ColorRect.new(); sharpen.set_anchors_preset(Control.PRESET_FULL_RECT); sharpen.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var sm := ShaderMaterial.new(); sm.shader = load("res://scripts/sharpen.gdshader"); sharpen.material = sm; cl.add_child(sharpen)
	var vp := get_viewport(); var s: float = settings.get("scale", 0.0)
	if s <= 0.0: s = clampf(_dyn_top(), dyn_lo, _dyn_top()) if dyn_lo > 0.0 else _dyn_top()  # Auto starts at its best and _dyn_res trims it
	if web and web.lvl == 0: s = minf(s, _dyn_top())
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR  # FSR is Forward+ only; the Mobile renderer upscales bilinear, so sharpen.gdshader puts the edges back
	vp.scaling_3d_scale = s
	if sharpen: sharpen.visible = s < 0.99 or settings.get("aa", 2) == 1  # the pass is only worth it after an upscale or FXAA

## Nobody is playing (the Mac app is behind another window, the landing page hasn't been clicked): draw a few frames a
## second and leave the graphics card alone. An app left open in the back held most of it for 13 hours (2026-12-25).
var idling := 0
func idle(fps: int) -> void:
	idling = fps; var most := int(settings.get("fps", 0)); Engine.max_fps = most if fps == 0 else mini(fps, most) if most > 0 else fps
	dyn_t = 0.0; dyn_frames = 0

func _notification(what: int) -> void:
	if qa == "" and not (OS.has_feature("web") or OS.has_feature("mobile")):
		if what == NOTIFICATION_APPLICATION_FOCUS_OUT: idle(10)
		elif what == NOTIFICATION_APPLICATION_FOCUS_IN: idle(0)
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and settings.get("mute_bg", true) and qa == "": AudioServer.set_bus_mute(0, true)
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN and qa == "" and not (web and web.asleep): AudioServer.set_bus_mute(0, false)

## The lessons, one card at a time through the first three jobs: walking and driving in the first, the map and the police in
## the second, a gun in the third. A card waits until it is needed (_tutorial) and goes when you have done the thing, or after a while.
const TUTORIAL := [
	["WALK", "W A S D to walk, Shift to run. Running uses stamina, the yellow bar."],
	["TALK", "Someone near you has a job. Walk up to the name over their head and press E."],
	["GET A CAR", "Walk up to a car and press E. Press E again to get out."],
	["DRIVE", "W and S for gas and brake, A and D to steer. , and . change the radio station."],
	["THE MAP", "M opens the map: drag to move, scroll to zoom, click to set a waypoint."],
	["THE COPS", "Stars mean they are after you. Get out of their sight and stay there until the stars go."],
	["LOOK AND SHOOT", "Move the mouse to look. Hold right-click or Q to aim, click or F to shoot."],
	["STAY ALIVE", "Blue rings are guns, green rings are food. Tab switches hero, Esc pauses. Welcome to Vancouver."]]

## The same steps on a phone or tablet, naming touch.gd's thumbs and buttons instead of keys.
const TUTORIAL_TOUCH := [
	["WALK", "Drag with your left thumb to walk, push past the ring to sprint, tap or swipe up to jump. Sprinting uses stamina, the yellow bar."],
	["TALK", "Someone near you has a job. Walk up to the name over their head and tap TALK."],
	["GET A CAR", "Walk up to a car and tap GET IN. Stop and tap GET OUT."],
	["DRIVE", "Drag up for gas, down to brake, left and right to steer. Push past the ring to go faster, pull into a corner to drift."],
	["THE MAP", "Tap the radar: drag to move, tap to set a waypoint, CLOSE to go back."],
	["THE COPS", "Stars mean they are after you. Get out of their sight and stay there until the stars go."],
	["LOOK AND SHOOT", "Drag on the right to look, tap to shoot. Hold still to raise or lower your gun, tap then hold to keep firing."],
	["STAY ALIVE", "Blue rings are guns, green rings are food. Tap your name to switch hero, the ammo to change guns, II pauses. Welcome to Vancouver."]]

## And on a controller.
const TUTORIAL_PAD := [
	["WALK", "Left stick to walk, click L3 to sprint. Sprinting uses stamina, the yellow bar."],
	["TALK", "Someone near you has a job. Walk up to the name over their head and press {Y}."],
	["GET A CAR", "Walk up to a car and press {Y}. Press {Y} again to get out."],
	["DRIVE", "{RT} for gas, {LT} to brake, left stick to steer, {A} for the handbrake."],
	["THE MAP", "{View} opens the map: left stick to move, {LT} and {RT} to zoom, {A} sets a waypoint."],
	["THE COPS", "Stars mean they are after you. Get out of their sight and stay there until the stars go."],
	["LOOK AND SHOOT", "Right stick to look. Hold {LT} to aim, {RT} to shoot. {LB} changes guns, {X} punches."],
	["STAY ALIVE", "Blue rings are guns, green rings are food. Hold right on the D-pad to switch hero. {Menu} pauses. Welcome to Vancouver."]]

func tutorial_cards() -> Array:
	if pad and pad.on: return TUTORIAL_PAD.map(func(c): return [c[0], pad.names(c[1])])
	return TUTORIAL_TOUCH if touch else TUTORIAL

## He picked up the controller, or went back to the keys: everything on screen that names a button changes with him.
func pad_changed() -> void:
	if tut >= 0 and tut_on: ui.tutorial(tutorial_cards()[tut], tut, TUTORIAL.size())
	if shops: shops.pad_mark(pad.row)
	if ui.settings_on == "CONTROLS" and String(ui.mode).begins_with("settings_"): ui.settings_tab.call_deferred("CONTROLS")

func tutorial_start() -> void:
	tut = [0, 4, 6][mini(action.done.size(), 2)]; tut_t = 0.0; tut_on = false; tut_from = player.global_position if player else Vector3.ZERO  # carry on a save where its jobs left off

func tutorial_done() -> void:
	tut = -1; ui.tutorial([], 0, 0); set_setting("taught", true)

func _tutorial(dt: float) -> void:
	var jobs: int = action.done.size()
	while not tut_on and [false, not action.mission.is_empty(), action.car != null, false, false, false, false, false][tut]: tut += 1  # they worked it out before the card came
	if not tut_on:
		if not [true, not action.contact.is_empty(), not action.mission.is_empty(), action.car != null, jobs >= 1, action.wanted > 0, action.step().get("type", "") == "kill", jobs >= HOME_JOBS][tut]: return
		tut_on = true; tut_t = 0.0; ui.tutorial(tutorial_cards()[tut], tut, TUTORIAL.size())
	tut_t += dt
	var ok := false
	match tut:
		0: ok = player.global_position.distance_to(tut_from) > 6.0 or not action.mission.is_empty()
		1: ok = not action.mission.is_empty()
		2: ok = action.car != null
		3: ok = action.car != null and absf(action.car_v) > 8.0
		4: ok = state == "map"
		5: ok = action.wanted == 0
		6: ok = player.aiming and tut_t > 2.0
		7: ok = tut_t > 9.0
	if ok or tut_t > 25.0:
		tut += 1; tut_on = false; ui.tutorial([], 0, 0)
		if tut >= TUTORIAL.size(): tutorial_done()

# --- per frame -------------------------------------------------------------------

func _unhandled_input(e: InputEvent) -> void:
	if state == "map" and (e.is_action_pressed("ui_cancel") or e.is_action_pressed("map")): close_map(); get_viewport().set_input_as_handled(); return
	if state == "map" and e is InputEventKey and e.pressed and not e.echo and (e as InputEventKey).keycode == KEY_T: next_town(); get_viewport().set_input_as_handled(); return
	if e.is_action_released("swap"): pick_done(); return
	if state != "play": return
	if e.is_action_pressed("map"): open_map(); get_viewport().set_input_as_handled(); return
	if texts().on and e is InputEventKey and e.pressed and e.physical_keycode in [KEY_1, KEY_2, KEY_3]: texts().pick(e.physical_keycode - KEY_1); get_viewport().set_input_as_handled(); return
	if e.is_action_pressed("ui_cancel") and not e is InputEventJoypadButton: pause_game(); get_viewport().set_input_as_handled()
	elif e is InputEventMouseButton and e.pressed: _grab()
	elif e.is_action_pressed("punch"): action.punch()
	elif e.is_action_pressed("dodge"): action.fists.dodge()
	elif e.is_action_pressed("phone"): texts().toggle()
	elif e.is_action_pressed("autodrive"): action.toggle_autopilot()
	elif e.is_action_pressed("swap"): pick_hero()
	elif picking != "" and (e.is_action_pressed("left") or e.is_action_pressed("right")): pick_hero()

var last_street := ""

## --lapse N (QA): a time-lapse that renders only every Nth frame and saves it as a JPEG next to the QA path, so a
## long drive films in a fraction of the time (the frames in between run unrendered, near headless speed).
var lapse_n := 0; var lapse_f := 0
func _lapse() -> void:
	if lapse_n == 0:
		var args := OS.get_cmdline_user_args(); var i := args.find("--lapse")
		lapse_n = maxi(2, int(args[i + 1])) if i >= 0 and i + 1 < args.size() else -1
		if lapse_n > 0: Engine.max_physics_steps_per_frame = 16  # run with a low --fixed-fps: every physics tick still happens
	if lapse_n < 0: return
	lapse_f += 1
	if lapse_f % lapse_n == 0:
		get_viewport().get_texture().get_image().save_jpg(qa + "_lapse_%06d.jpg" % (lapse_f / lapse_n), 0.88)
		RenderingServer.render_loop_enabled = false
	elif lapse_f % lapse_n == lapse_n - 1: RenderingServer.render_loop_enabled = true  # this frame draws; the next one saves it

## A time-lapse demo drives from the physics tick (60 Hz) instead: the frame rate drops to a few per second so
## the in-between work is cheap, and the autopilot still steers and brakes 60 times a second.
func _physics_process(dt: float) -> void:
	if qa != "" and demo and lapse_n > 0: _demo(dt)

func _process(dt: float) -> void:
	if qa != "": _lapse()
	if action: RenderingServer.global_shader_parameter_set("sig_clock", action.clock)  # signal lamps follow the cycle traffic obeys
	if state == "play" and action and map: _town_gps(dt)
	_dyn_res(dt)
	_flare(dt)
	if state in ["intro", "title"] and drone: _fly(dt)
	if tut >= 0 and state in ["play", "map"] and player and not (web and web.asleep): _tutorial(dt)
	if state == "play":
		played += dt
		if qa == "" or "--hour" in OS.get_cmdline_user_args(): clock = fposmod(clock + dt * 24.0 / (DAY_MIN * 60.0) * (0.25 if qa != "" and Engine.get_write_movie_path() != "" else 1.0), 24.0)  # QA keeps 1 pm unless --hour
		_sky_t -= dt; _weather(dt)
		if _sky_t <= 0.0: _sky_t = 4.0; _daylight(clock)  # every 4 s: each change redraws the sky's light probe, too costly per frame on phones
		var st: String = city.street(action.here())   # the car's street while driving
		if st != "": last_street = st
		ui.hud.text = "%s  ·  %s" % [("Dad" if who == "Brian" else who).to_upper(), last_street]
		ui.money.text = ui.dollars(cash)
		ui.ammo.text = "" if action.car and not player.driveby else ("%s  RELOADING" % action.WEAPONS[action.weapon].name.to_upper() if action.reload_t > 0.0 else "%s  %d / %d" % [action.WEAPONS[action.weapon].name.to_upper(), action.ammo, action.mag()]); ui.set_health(health / 100.0); ui.set_armour(armour / 100.0)
		if action.car: ui.set_car(action.D.hp(action.car) / 100.0, action.D.engine(action.car) / 100.0)
		else: ui.set_stamina(player.stamina / 100.0, player.winded)
		if ui.fps.visible: ui.fps.text = "%d FPS" % Engine.get_frames_per_second()
		ui.street_hud(action.wanted, action.talk_prompt(), action.banner if action.banner_t > 0.0 else "", "")  # controls live in Settings > Controls only
		ui.cross.visible = player.driveby if action.car else player.aiming
		if int(played) % 60 == 0 and int(played - dt) % 60 != 0: save_game()
		_edge(dt)
	if qa != "" and not qa_done and not (demo and lapse_n > 0) and not (house and "--housetour" in OS.get_cmdline_user_args()): (_demo(dt) if demo else _qa(dt))
	if city and state != "boot":  # last, once everything above has moved him
		var cam := get_viewport().get_camera_3d(); var eye: Vector3 = cam.global_position if cam else Vector3.ZERO
		var hero: Vector3 = player.global_position if player else eye
		city.stream(Vector2(eye.x, eye.z), Vector2(hero.x, hero.z))

## QA: distance from the nearest drivable centreline.
func _off_road(p: Vector2) -> float:
	var bd := INF
	for list in city._drive.values():
		for sg in list: bd = minf(bd, p.distance_to(Geometry2D.get_closest_point_to_segment(p, sg[0], sg[1])))
	return bd

## QA: the hero stands on the ground with arms down (no T-pose, no sinking). Heights are above his feet.
func _qa_body(check: Callable) -> void:
	var b: Dictionary = player.body
	if b.is_empty(): check.call(false, "%s has a posed skeleton" % who); return
	check.call(absf(b.sole) < 0.08, "%s's soles on the ground (%.2f m)" % [who, b.sole])
	check.call(b.hands < b.hip + 0.1, "%s's arms hang down, no T-pose (hands %.2f m, hips %.2f m)" % [who, b.hands, b.hip])

## The opening and the title screen float over downtown: one slow glide in, then a wide, slow circle.
const FLY := Vector3(-250, 0, 250)  # what the title's camera circles
func _fly(dt: float) -> void:
	drone_t += dt
	var c := FLY
	if state == "intro":
		var k := clampf(drone_t / 11.0, 0.0, 1.0); k = k * k * (3.0 - 2.0 * k)
		drone.global_position = (Vector3(900, 260, 1100) if web == null else Vector3(350, 200, 800)).lerp(Vector3(-150, 110, 520), k)  # (a browser has the streets round the middle first)
		drone.look_at(c.lerp(Vector3(-200, 20, 0), k))
	else:
		var a := drone_t * 0.035
		drone.global_position = c + Vector3(cos(a) * 560, 190, sin(a) * 560)
		drone.look_at(c + Vector3(0, 40, 0))

## --tour: a screenshot at each landmark and scenery spot of this map, full res, for eyeballing (not PASS/FAIL).
## Stops: Waterfront Station from the street and inside its hall, Science World, then a freeway and the woods.
func _tour(dt: float) -> void:
	qa_t += minf(dt, 0.1)
	if not has_meta("tour"):
		if qa_t < 2.0: return
		new_game(); ui.clear(); state = "play"; _freeze(false); player.qa_forward = false
		var stops := []
		if area == "downtown":
			stops.append(["waterfront_street", Vector2(498, -190), 0.0, -0.12])
			stops.append(["waterfront_hall", Vector2(498, -262), 0.0, 0.05])
			stops.append(["waterfront_hall_back", Vector2(470, -300), PI * 0.8, 0.02])
			stops.append(["science_world", Vector2(1092, 1200), 0.0, 0.12])
		for r in get_meta("roads", []):  # a freeway: stand on its shoulder looking along it
			if r.get("k", "") == "motorway" and r.p.size() > 3:
				var p0 := Vector2(r.p[1][0], r.p[1][1]); var p1 := Vector2(r.p[2][0], r.p[2][1]); var d := (p1 - p0).normalized()
				stops.append(["freeway", p0 - d * 30.0 + d.orthogonal() * float(r.get("w", 10.0)) * 0.5, atan2(-d.x, -d.y), -0.05]); break
		var open := Vector2.INF  # woods: the nearest open land off a road
		for k in 400:
			var q := Vector2(randf_range(-3000, 3000), randf_range(-3000, 3000))
			if city.open_land(q, 30.0): open = q; break
		if open != Vector2.INF: stops.append(["woods", open, 0.0, -0.05])
		set_meta("tour", stops); set_meta("tour_i", 0); set_meta("tour_t", qa_t)
		return
	var stops: Array = get_meta("tour"); var i: int = get_meta("tour_i")
	if i >= stops.size(): print("TOUR done ", stops.size(), " stops"); get_tree().quit(0); return
	var st: Array = stops[i]; var t0: float = get_meta("tour_t")
	if qa_t - t0 < 0.1:
		player.global_position = Vector3(st[1].x, 0.3, st[1].y); player.velocity = Vector3.ZERO; player.yaw = st[2]; player.pitch = st[3]
		player.cam_pivot.global_position = player.global_position + Vector3(0, 1.6, 0)
	if qa_t - t0 > 3.0:
		if DisplayServer.get_name() != "headless": get_viewport().get_texture().get_image().save_png(qa + "_tour_%s.png" % st[0])
		print("TOUR ", st[0], " at ", st[1], " fps ", Engine.get_frames_per_second())
		set_meta("tour_i", i + 1); set_meta("tour_t", qa_t)

func _qa(dt: float) -> void:
	if "--tour" in OS.get_cmdline_user_args(): _tour(dt); return
	if web and (state == "boot" or web.part): return  # still loading, or the rest of the city is
	if "--posters" in OS.get_cmdline_user_args():  # the menu's own pictures, staged in the city (posters.gd)
		if not has_node("Posters"): var po: Node = load("res://scripts/posters.gd").new(); po.name = "Posters"; po.main = self; add_child(po)
		return
	if "--streets" in OS.get_cmdline_user_args():  # fixed street views for before and after pictures (streetshots.gd drives itself)
		if not has_node("Streets"): var sh: Node = load("res://scripts/streetshots.gd").new(); sh.name = "Streets"; sh.main = self; add_child(sh)
		return
	qa_t += minf(dt, 0.1)  # the first frame after loading can be seconds long
	var headless := DisplayServer.get_name() == "headless"
	var at := func(s: float) -> bool: return qa_t >= s and qa_t - minf(dt, 0.1) < s
	var shot := func(n: String):
		if not headless: get_viewport().get_texture().get_image().save_png(qa + n)
		print("qa ", n, " ", state, " fps ", Engine.get_frames_per_second(), " mem ", int(OS.get_static_memory_usage() / 1048576.0), " MB")
	var check := func(ok: bool, what: String):
		print("PASS " if ok else "FAIL ", what)
		if not ok: set_meta("failed", true)
	if touch and at.call(9.5):
		touch.qa_stick(Vector2(0, -1)); check.call(Input.get_action_strength("forward") > 0.9 and Engine.get_meta("touch", false), "touch stick pushes forward"); touch.qa_stick(Vector2.ZERO)
		check.call(touch.qa_on_screen(), "touch buttons are on the screen, none in the lower right (%s)" % touch.size)
		touch.qa_stick(Vector2(0, -1.5)); var ran := Input.is_action_pressed("run"); touch.qa_stick(Vector2.ZERO); check.call(ran and not Input.is_action_pressed("run"), "pushing past the ring sprints, letting go stops")
		check.call(tutorial_cards().size() == TUTORIAL.size() and "tap GET IN" in str(tutorial_cards()[2][1]), "the tutorial names touch buttons, not keys")
		check.call(ui.controls_rows().any(func(r): return r[1] == "Tap on the right"), "the controls page names touch buttons on a touch device")
	if at.call(2.0): shot.call("_1.png"); check.call(state == "intro", "opening plays after the city loads")
	if at.call(2.05): check.call(ui.find_child("Scold", true, false) != null, "the Scold card is in the opening")
	if at.call(5.5):
		var g: Node3D = action.car_body("golf"); var own: Dictionary = action.plate_panels(g); var rear: Node3D = g.get_node_or_null("PlateRear")
		print("DBGPLATE ", own, " rear ", rear, " ", rear.position if rear else 0, " ", rear.get_child_count() if rear else -1)
		check.call(own.size() == 2 and rear != null and rear.get_child_count() == 1 and absf(rear.position.y - (own[1.0] as AABB).get_center().y) < 0.001, "the licence numbers sit on the car's own plates"); g.free()
	if at.call(6.0):
		shot.call("_2.png"); show_title(); check.call(state == "title" and ui.mode == "title", "title screen shows")
		var byl: Array = ui.find_children("*", "Label", true, false).filter(func(l): return l.text == "A  SCOLD  GAME")
		var bigb: Array = ui.find_children("*", "Button", true, false).filter(func(b): return b.get_theme_font_size("font_size") >= 28)
		var fs := {"fullscreen": false}; fs_default(fs); var fs_off := {"fullscreen": false, "fs2": true}; fs_default(fs_off)
		var sw := Window.new(); desktop_scale(sw); var scaled: bool = sw.content_scale_mode == Window.CONTENT_SCALE_MODE_CANVAS_ITEMS and sw.content_scale_size == Vector2i(1280, 720); sw.free()
		var lying: bool = touch != null and ui._size().y < 600.0  # a phone on its side has no room for the byline
		check.call(touch != null or (lying or (byl.size() == 1 and int(byl[0].get_theme_font_size("font_size")) >= 20)) and bigb.size() >= 2 and fs.fullscreen and not fs_off.fullscreen and scaled, "the title reads at a glance (byline %d px, %d menu items at 28 px+), the desktop UI scales from 1280x720, and the game opens full screen until you turn it off" % [int(byl[0].get_theme_font_size("font_size")) if byl.size() > 0 else 0, bigb.size()])
		var tb: Control = ui._tip_bar(64.0, true); var tl: Label = tb.get_meta("tip"); var kk: float = ui._k()
		check.call(tl.get_theme_font_size("font_size") == (13 if touch != null and ui._size().x < 700.0 else int(17 * kk)) and is_equal_approx(tb.size.y, 64.0 * kk), "the loading tip scales with the screen (x%.2f: %d px text)" % [kk, tl.get_theme_font_size("font_size")]); tb.free()
	if at.call(6.9):
		var had := [Engine.max_fps, settings.get("fps", 0)]; var caps := []
		for f in [0, 60, 5]: settings["fps"] = f; idle(10); caps.append(Engine.max_fps); idle(0); caps.append(Engine.max_fps)
		settings["fps"] = had[1]; Engine.max_fps = had[0]; check.call(caps == [10, 0, 10, 60, 5, 5], "in the background it draws 10 frames a second, and goes back to yours (%s)" % str(caps))
	if web and at.call(7.0): web.qa(check)
	if touch and at.call(7.2):
		var menu: Array = ui.find_children("*", "Button", true, false).filter(func(b): return b.is_visible_in_tree()); var room := Rect2(Vector2.ZERO, ui._size() - Vector2(0, 52.0 * ui._k()))
		check.call(menu.size() >= 2 and menu.all(func(b): return room.encloses(b.get_global_rect())), "every title button fits on the phone")
	if at.call(8.0):
		shot.call("_3.png"); new_game(); player.qa_forward = true; set_meta("p0", player.global_position)
		check.call(state == "play" and who == "Joshua", "new game starts as Joshua")
		for h in spots: check.call(_off_road(spots[h]) > 3.0, "%s spawns off the road centre (%.1f m)" % [h, _off_road(spots[h])])
		var sr: Dictionary = action.mission
		check.call(sr.get("id", "") == "genius_bar" and action.objective() == "Steal a car (E)", "new game starts Genius Bar for Joshua")
		var sc: Vector2 = sr.at.clock; var ap: Vector2 = sr.at.store; var lo: Vector2 = sr.at.loft
		check.call(sc.distance_to(Vector2(715, -129)) < 40.0 and ap.distance_to(Vector2(8, 16)) < 80.0 and lo.distance_to(sc) < 30.0, "Genius Bar places: Apple Store %s, Steam Clock %s, loft %.0f m from the clock" % [ap.round(), sc.round(), lo.distance_to(sc)])
		var leg: PackedVector2Array = map.astar.get_point_path(map.nearest(ap), map.nearest(sc))
		check.call(leg.size() > 3, "GPS has a road route from the Apple Store to the Steam Clock (%d points)" % leg.size())
	if qa_t > 8.6 and qa_t < 10.9 and state == "play":  # steady walking frames, traffic and peds on, for the BENCH
		var now := Time.get_ticks_usec(); var ft: Array = get_meta("ft", [])
		if has_meta("ft_at"): ft.append((now - get_meta("ft_at")) / 1000.0)  # wall clock between frames: what a player feels
		set_meta("ft_at", now); set_meta("ft", ft)
	if at.call(9.5): _qa_body(check)
	if at.call(9.6):  # the street HUD is the radar, health, stars and objective: money, hero, street and keys are for the map and Settings
		check.call(not ui.money.visible and ui.hud.modulate.a < 0.01 and ui.keys.text == "", "street HUD hides money, hero, street and key hints")
		open_map(); check.call(ui.money.visible and ui.hud.visible and ui.hud.modulate.a > 0.9, "the map shows money, hero and street")
		var z0: float = map.zoom; map.zoom_by(1.0 / 1.2); check.call(map.zoom < z0, "the map zooms in (%.0f to %.0f m)" % [z0, map.zoom]); map.zoom_by(1.2)
		var k := InputEventKey.new(); k.keycode = KEY_RIGHT; k.pressed = true; map._input(k)
		check.call(map.pan.x > 0.0, "arrow keys move the map (%.0f m east)" % map.pan.x)
		map.pan = Vector2.ZERO; map._set_waypoint(map.size * 0.5 + Vector2(map.size.x * 0.12, 0))
		map.update_route(); check.call(map.waypoint != Vector2.INF and map.route.size() > 1, "a click sets a waypoint and the GPS routes to it (%d points)" % map.route.size())
		map._set_waypoint(map.size * 0.5 + Vector2(map.size.x * 0.12, 0)); check.call(map.waypoint == Vector2.INF, "clicking the waypoint again clears it")
		map.queue_redraw(); close_map()
		check.call(not ui.money.visible and ui.hud.modulate.a < 0.01, "closing the map hides them again")
	if at.call(10.0): player.qa_jump = true; set_meta("y0", player.global_position.y)
	if at.call(10.3): check.call(player.global_position.y - get_meta("y0") > 0.4, "Space jumps (%.2f m up)" % (player.global_position.y - get_meta("y0")))
	if touch and at.call(10.6):  # after the Space jump has been measured: a flick jumps too
		var right: Vector2 = touch.size * Vector2(0.75, 0.7)
		var down := func(a: String) -> bool: Input.flush_buffered_events(); return Input.is_action_pressed(a)
		touch.since_tap = 9.0; touch.qa_finger(right, true); touch._process(0.45); var aimed: bool = down.call("aim_toggle") and not down.call("shoot"); touch.qa_finger(right, false); touch._process(0.2)
		check.call(aimed and not down.call("shoot"), "a still thumb raises the gun and fires nothing")
		if player.aim_lock: player.aim_lock = false
		touch.qa_finger(right, true); touch.qa_finger(right, false); var fired: bool = down.call("shoot"); touch._process(0.2)
		check.call(fired and not down.call("shoot"), "a tap on the right shoots once")
		touch.qa_finger(right, true); touch._process(0.2); var firing: bool = down.call("shoot"); touch.qa_finger(right, false)
		check.call(firing and not down.call("shoot"), "tap then hold keeps firing until the thumb lifts")
		touch.qa_finger(right, true); touch.qa_finger(right + Vector2(0, -120), false); var jumped: bool = down.call("jump"); touch._process(0.2)
		check.call(jumped and not down.call("shoot"), "a flick up jumps")
		touch.qa_finger(right, true); touch.qa_finger(right, false, true)
		check.call(not down.call("shoot") and not down.call("jump"), "a touch the phone cancels does nothing")
		action.entering = true; action.hang = 1.0; var said: String = action.use_label(); action.entering = false; action.hang = 0.0
		check.call(said == "PULL", "a driver who hangs on puts PULL on the screen")
		var from: Vector2 = touch.size * Vector2(0.2, 0.7); var dr := InputEventScreenDrag.new(); dr.index = 9; dr.position = from + Vector2(300, 0)
		touch.qa_finger(from, true); touch._input(dr); var far: bool = touch.stick_o.x > from.x and Input.is_action_pressed("run"); touch.qa_finger(dr.position, false)
		check.call(far and not Input.is_action_pressed("run"), "the stick follows a thumb that runs far")
		var gun: Rect2 = touch._gun()
		if gun.has_area():
			touch.qa_finger(gun.get_center(), true); touch.qa_finger(gun.get_center(), false)
			check.call(not down.call("shoot") and not down.call("jump"), "tapping the ammo count changes guns, it doesn't fire")
	if at.call(11.0):
		shot.call("_4.png"); player.qa_forward = false
		var moved: float = player.global_position.distance_to(get_meta("p0"))
		check.call(moved > 3.0, "Joshua walks (%.1f m in 3 s)" % moved)
		if area == "corridor": check.call(props.hw_lights > 500 and props.hw_signs.size() > 20, "Highway 1 has light standards (%d) and green signs to the towns (%d)" % [props.hw_lights, props.hw_signs.size()])
		if area == "corridor": check.call(city.pm_towers == 2, "the Port Mann stands on two towers with stay cables (%d)" % city.pm_towers)
		if area == "brookswood":
			var signed: int = city.named.filter(func(n): return not city.blocked(n[1])).size(); var east: int = city.named.filter(func(n): return n[1].x > 1000.0).size()
			check.call(signed >= 15 and east >= 5, "Brookswood's landmarks wear their names (%d signs clear of the walls, %d out by 208 Street)" % [signed, east])
			var yards: int = city._live.values().filter(func(v: Array) -> bool: return v.size() > 2 and v[2].multimesh.instance_count > 0).size()
			check.call(yards > 0, "homes have shrubs and hedges out front (%d blocks of them up)" % yards)
		if area in ["downtown", "brookswood", "langley"]:
			var bays := []
			for v: Array in city.stalls.values(): bays.append_array(v)
			check.call(bays.size() > 200 and bays.all(func(b: Array) -> bool: return not city.blocked(b[0]) and not city.in_road(b[0], 0.0)), "parking lots have painted stalls, clear of walls and lanes (%d)" % bays.size())
		check.call(city.awnings > 200 and city.balconies > 200,"shopfronts have awnings (%d) and apartments balconies (%d)" % [city.awnings, city.balconies])
		var c0 := clock; _daylight(23.0)
		var lamps: float = props.lamp_mat.emission_energy_multiplier if props.lamp_mat else 0.0
		check.call(night > 0.95 and sun.light_energy < 0.5 and lamps > 5.0, "at 11 pm it is night: moonlight %.2f, street lamps %.1f, windows lit (night %.2f)" % [sun.light_energy, lamps, night])
		var hc: Node3D = action.car  # night: the car you're in lights the road
		if action.cars.size() > 0: action.car = action.cars[0]
		action.headlights()
		var beams: Node3D = action.lamps
		check.call(action.car == null or (beams != null and beams.visible and beams.get_parent() == action.car and (beams.get_child(0) as SpotLight3D).light_energy > 2.5), "at night your car's headlights light the road ahead")
		_daylight(13.0); action.headlights()
		check.call(action.car == null or (beams != null and not beams.visible), "and they're off by day")
		action.car = hc; action.headlights()
		check.call(night < 0.01 and sun.light_energy > 1.9 and sun.rotation_degrees.x < -45.0, "at 1 pm the sun is high again (%.0f deg)" % -sun.rotation_degrees.x)
		_daylight(19.0); check.call(night > 0.2 and night < 0.5, "7 pm is dusk, between the two (night %.2f)" % night)
		_daylight(19.1); check.call(float(env.sky.sky_material.get_shader_parameter("glow")) > 0.5 and not pink, "sundown puts a gold band low in the sky")
		var r0 := rain; rain = 1.0; _weather(0.0); _daylight(13.0)
		var sm: ShaderMaterial = env.sky.sky_material
		check.call(float(sm.get_shader_parameter("cover")) > 0.95 and _rain_fx.size() == 2 and _rain_fx[0].visible and sun.light_energy < 1.0 and env.fog_depth_end < 0.5 * view_now, "rain closes the sky, dims the sun, thickens the fog and falls round the camera (sun %.2f)" % sun.light_energy)
		rain = r0; _weather(0.0)
		clock = c0; _daylight(clock)
		var o := {}; _carry(o, false); check.call(is_equal_approx(float(o.get("clock", -1.0)), clock) and o.has("rain_to"), "the time and the weather ride along to the next town (%.1f h)" % clock)
		check.call(city.street(Vector2(player.global_position.x, player.global_position.z)) != "", "HUD names the street")
		check.call(next_hero() == "Brian", "Tab goes Joshua to Dad")
		_become("Ben"); Input.action_press("look_back"); set_meta("arm", player.arm_len); player.arm_len = 1.5; player.pitch = -0.05  # close-up of his face
		var hat: Node = player.model.find_child("Hat", true, false) if player.model else null
		check.call(who == "Ben" and player.model != null and hat != null, "Ben plays, in his blue snapback")
		if hat != null:  # how far the cap leans on his level head: his own hat_tilt, however he is standing when it goes on
			var hsk: Skeleton3D = player.skel; var lean: float = ((hsk.global_transform.basis * hsk.get_bone_global_rest(hsk.find_bone("Head")).basis * (hat as Node3D).transform.basis).y.normalized()).angle_to(player.model.global_transform.basis.y.normalized())
			check.call(absf(lean - float(HEROES["Ben"].anims.hat_tilt)) < 0.03, "Ben's cap sits as it was fitted, not tipped back off his hair (leans %.2f)" % lean)
		check.call(next_hero() == "Sarah", "Tab goes from Ben to Sarah")
		_become("Sarah"); check.call(player.model != null and player.anim != null and player.anim.has_animation("Run_02") and player.gun != null, "Sarah plays, with the moves and the gun of the others")
		check.call(next_hero() == "Joshua", "Tab goes from Sarah back to Joshua"); _become("Ben")
	if at.call(11.6):
		shot.call("_8.png"); Input.action_release("look_back"); player.arm_len = get_meta("arm")
		_become("Brian"); check.call(who == "Brian" and player.model != null, "Tab switches to Dad")
		check.call(action.mission.get("id", "") == "dads_drive", "switching to Dad drops Genius Bar and starts Dad's Hard Drive")
	if at.call(12.0):
		_qa_body(check)
		# walk Dad straight at the nearest wall: he should stop at it, not pass through
		var c: Vector2 = city.open_spot(Vector2(8, 16)); var to := Vector2.ZERO
		for i in 32:
			var d := Vector2.from_angle(i * TAU / 32.0)
			for r in range(1, 24):
				if not city.blocked(c + d * r * 0.5): continue
				if to == Vector2.ZERO or r * 0.5 < to.length(): to = d * r * 0.5
				break
		if to.length() > 2.0: c += to - to.normalized() * 2.0; to = to.normalized() * 2.0  # 2 m out: a 1 s walk would carry him 0.4 m inside
		player.global_position = Vector3(c.x, 0.2, c.y); player.velocity = Vector3.ZERO; set_meta("wall", to)
		if to != Vector2.ZERO: player.yaw = atan2(-to.x, -to.y)
		player.qa_forward = true
	if at.call(13.0):
		var wp := Vector2(player.global_position.x, player.global_position.z); var cp: Vector3 = player.cam.global_position
		if get_meta("wall") != Vector2.ZERO: check.call(not city.blocked(wp), "Dad stops at a building wall (%.1f m away at start)" % get_meta("wall").length())
		check.call(not city.blocked(Vector2(cp.x, cp.z)), "camera stays outside buildings")
		player.qa_forward = false; shot.call("_5.png"); pause_game(); set_meta("p1", player.global_position); cash = 1234; action.done = ["genius_bar"]
		save_game(); check.call(FileAccess.file_exists(SAVE) and _save_summary().begins_with("Dad"), "save writes Dad's position")
		var bad := slot_path(2); var safe := true
		for txt in ["", "{\"who\": \"Bri", "null", "[1]"]:
			FileAccess.open(bad, FileAccess.WRITE).store_string(txt); safe = safe and read_json(bad) == {} and slot_info(2).is_empty()
		FileAccess.open(bad, FileAccess.WRITE).store_string(JSON.stringify({"who": "Nobody", "time": "noon", "cash": 70, "done": [1, "genius_bar"], "spots": {"Ben": [1]}, "areas": {"Ben": 4}, "guns": {"smg": null}, "garage": {"area": "downtown"}}))
		var odd_save := slot_info(2)
		check.call(odd_save == {"cash": 70.0, "done": ["genius_bar"], "spots": {}, "areas": {}, "guns": {}}, "a save with values of the wrong kind loads without them (%s)" % str(odd_save))
		FileAccess.open(bad, FileAccess.WRITE).store_string(JSON.stringify({"outfits": {"Joshua": "plaid", "Brian": 4, "Ben": "", "Sarah": "#00205b"}, "garage": {"area": "downtown", "paint": "plaid", "x": 1.0, "z": 2.0, "h": 0.0}}))
		var odd_paint := slot_info(2)
		check.call(odd_paint == {"outfits": {"Ben": "", "Sarah": "#00205b"}, "garage": {"area": "downtown", "x": 1.0, "z": 2.0, "h": 0.0}}, "a save with a colour that isn't one loads without it (%s)" % str(odd_paint))
		var odd_set := drop_wrong({"view": null, "sens": "fast", "shadows": 1.0, "fov": 80.0, "fs2": true}, settings)
		check.call(odd_set == {"fov": 80.0, "fs2": true}, "settings of the wrong kind fall back to the defaults (%s)" % str(odd_set))
		DirAccess.remove_absolute(bad)
		check.call(safe and read_json(bad) == {} and read_json(SAVE).get("who", "") == "Brian", "a damaged or missing save or settings file reads as empty, a good one still loads")
		var good_save := SAVE; var good_handoff := HANDOFF; var nowhere := "user://no_such_folder/file.json"
		SAVE = nowhere; var saved := save_game(); SAVE = good_save
		HANDOFF = nowhere; _stash_handoff({"area": "downtown", "cash": 5}); HANDOFF = good_handoff
		check.call(not saved and Engine.get_meta("vv_handoff", {}) == {"area": "downtown", "cash": 5.0}, "a file that can't be written doesn't stop the game, and the next town still gets its handoff")
		if Engine.has_meta("vv_handoff"): Engine.remove_meta("vv_handoff")
		check.call(saved_town({"areas": {"Ben": "atlantis"}}, "Ben") == "downtown" and saved_town({"area": "lonsdale"}, "Ben") == "lonsdale", "a saved town this version doesn't have loads downtown")
		var whole := "{\"origin\": [49.0, -123.0], \"buildings\": [], \"roads\": [], \"water\": [], \"parks\": []}"
		check.call(["", "{\"origin\": [49.0", "<html></html>", "null", "{}"].all(func(t): return read_map(t).is_empty()) and not read_map(whole).is_empty(), "a missing or damaged town map is turned away, a whole one is read")
		var towns := "{\"downtown\": {\"origin\": [49.0, -123.0], \"bounds\": [-1, -1, 1, 1], \"name\": \"Downtown\"}}"
		check.call(["", "{\"downtown\": {", "<html></html>", "null", "{}", "{\"downtown\": {\"name\": \"Downtown\"}}"].all(func(t): return read_areas(t).is_empty()) and read_areas(towns).has("downtown"), "a missing or damaged list of towns reads as empty, a whole one is read")
		var all_towns := areas; areas = {}; action.banner = ""; next_town()
		check.call(action.banner == "GPS OFF" and town_name() == area.to_upper(), "with no list of towns the GPS and the town's name still work")
		var W: Node = preload("res://scripts/web.gd").new(); W.main = self; var was_handoff := handoff; handoff = {"lat": 49.3, "lon": -123.1}
		var start: Vector2 = W._where(); handoff = was_handoff; W.free()
		check.call(start == (HEROES.Joshua.at if area == "downtown" else Vector2.ZERO), "with no list of towns a browser arriving from another map still picks where to start (%s)" % start)
		areas = all_towns
		var gone := Node3D.new(); add_child(gone); action.D.shove(gone, Vector2(1, 0)); gone.free(); action.D.tick(0.0)
		check.call(action.D.loose.all(func(l): return is_instance_valid(l.node)), "a sliding car that leaves the map doesn't stop the damage script")
	if at.call(14.0):
		check.call(player.global_position == get_meta("p1") and ui.mode == "pause", "pause freezes the player")
		shot.call("_6.png"); resume(); to_title(); continue_game()
		check.call(who == "Brian" and state == "play", "continue restores the save")
		check.call(cash == 1234 and ui.dollars(cash) == "$1,234", "cash survives save and Continue ($1,234)")
		check.call(action.done == ["genius_bar"] and action.next_for("Joshua") == "burrard_bridge", "passed missions survive Continue and don't start again (Joshua is on to the bridge)")
		map._process(0.0); check.call(map.size_px.x > 1000 and map.visible, "radar shows the city map (%dx%d px)" % [map.size_px.x, map.size_px.y])
		if area == "downtown":  # west Kits comes from the kits map: Balaclava Street at 2nd, by road to the Burrard Bridge
			var wk := Vector2(-3999.5, 1454.0); var wr: PackedVector2Array = map.astar.get_point_path(map.nearest(wk), map.nearest(Vector2(-1646, 1022)))
			check.call(city.street(wk) == "Balaclava Street" and _inside(wk, area, 80.0) and wr.size() > 3 and wr[0].distance_to(wk) < 120.0, "all of Kitsilano is on the downtown map, joined by road (%s, %d points)" % [city.street(wk), wr.size()])
			# buildings stream: the far corner of the map isn't up until someone goes there, and comes down once he leaves
			var here2: Vector2 = action.here(); var fk := Vector2i.ZERO
			for k: Vector2i in city._blds: if city._mid(k).distance_to(here2) > city._mid(fk).distance_to(here2): fk = k
			var up: int = city._live.size(); var was_up: bool = city._live.has(fk)
			city.near(city._mid(fk)); var came: bool = city._live.has(fk)
			city._at = Vector2i.MAX; city.stream(here2, here2)
			check.call(up > 0 and up < city._blds.size() and not was_up and came and not city._live.has(fk) and city._live.has(city._key(here2.x, here2.y, city.CHUNK)), "buildings load round the player, not all at once (%d of %d pieces up)" % [up, city._blds.size()])
		# two small maps joined to a 200 m square, one south of it, one west of that: how East Van and the rest will join
		var jd := {"origin": [49.0, -123.0], "buildings": [], "parks": [], "pois": [], "water": [], "roads": [{"p": [[0.0, 90.0], [0.0, 110.0]]}]}
		var south := {"origin": [49.0, -123.0], "roads": [{"p": [[0.0, 90.0], [0.0, 110.0]]}, {"p": [[0.1, 110.0], [0.0, 200.0]]}],
			"pois": [[0.0, 50.0, "cafe", "in"], [0.0, 150.0, "cafe", "out"]], "water": [[[-10.0, 50.0], [10.0, 50.0], [10.0, 150.0], [-10.0, 150.0]]]}
		for layer in ["lots", "woods", "fields"]: south[layer] = [[[0.0, 40.0], [20.0, 40.0], [20.0, 60.0]], [[0.0, 140.0], [20.0, 140.0], [20.0, 160.0]]]  # one downtown has already, one it doesn't
		var west := {"origin": [49.0, -123.0], "roads": [{"p": [[-50.0, 250.0], [-150.0, 250.0]]}, {"p": [[-150.0, 250.0], [-200.0, 250.0]]}]}
		_join(jd, south, [[-100.0, -100.0, 100.0, 100.0]], []); _join(jd, west, [[-100.0, -100.0, 100.0, 100.0], [-100.0, 0.0, 100.0, 300.0]], [])
		check.call(jd.roads.size() == 3 and jd.roads[1].p[0] == [0.0, 110.0] and jd.pois.size() == 1 and jd.water.size() == 1 and jd.water[0].all(func(q): return q[1] > 99.9), "maps join on any side, one after another: nothing twice, road ends meet, water cut at the seam (%d roads, %d shops, %d water)" % [jd.roads.size(), jd.pois.size(), jd.water.size()])
		check.call(["lots", "woods", "fields"].all(func(l): return jd[l].size() == 1 and jd[l][0][0] == [0.0, 140.0]), "a joined map brings its parking lots, woods and fields, once each")
		# No real chain on a sign: jokes instead, the same after a second pass, and local shops, streets and stations left alone
		var Pj := preload("res://scripts/parody.gd"); var real := ["Starbucks Reserve", "Tim Hortons", "TD Canada Trust", "TD", "McDonald’s", "RBC Royal Bank", "Apple Store", "Louis Vuitton", "Zara", "Holiday Inn Express & Suites Langley", "BMW Langley", "Bank of Montreal", "Tesla Vancouver"]
		check.call(real.all(func(n): return Pj.shop(n) != n and Pj.shop(Pj.shop(n)) == Pj.shop(n)) and ["Bell Street Cafe", "Lee's Donuts", "Vancity Barber Shop", "Fairmont Medical Building", "Omega Cafe", "Pandora Apartments", "The Salvation Army"].all(func(n): return Pj.shop(n) == n), "chains get joke names, local shops keep theirs (%s)" % ", ".join(real.map(func(n): return Pj.shop(n))))
		check.call(Pj.tower("Royal Bank Tower") == "Royal Bunk Tower" and Pj.tower("Marine Building") == "Marine Building" and Pj.tower("Waterfront Station") == "Waterfront Station", "bank towers too, landmarks not")
		if not OS.has_feature("mobile"): check.call(OS.get_user_data_dir().ends_with("odot/app_userdata/Vancouver Vice"), "saves from before the new name are still found (%s)" % OS.get_user_data_dir().get_file())
		var left: Array = props.pois.filter(func(q): return Pj.shop(str(q[3])) != str(q[3])).map(func(q): return q[3])
		check.call(props.pois.size() > 100 and left.is_empty(), "no real chain left on this map's %d shops %s" % [props.pois.size(), str(left.slice(0, 5))])
		open_map(); check.call(state == "map" and map.full, "M opens the big map")
		# (With no window the screen is 64 px, so the check sets a real size.) Close up, the part you look at is drawn again at the screen's own sharpness; zoomed right out it isn't needed
		var zm: float = map.zoom; var was_size: Vector2 = map.size; map.size = Vector2(1280, 720); map.zoom = 400.0; map._process(0.0); var close: float = map.fine_mpp; var over: Rect2 = map.fine_at
		map.pan = Vector2(900, 0); map._process(0.0); var moved_on: bool = map.fine_at != over and map.fine_at.has_point(action.here() + map.pan)
		map.zoom = 9000.0; map._process(0.0); var far_out: float = map.fine_mpp; map.pan = Vector2.ZERO; map.zoom = zm; map.size = was_size; map._process(0.0)
		check.call(close > 0.0 and close < 0.5 and over.has_point(action.here()) and moved_on and far_out == 0.0 and map.fine.size.x <= map.FINE, "the big map is sharp close up (%.2f m a pixel, was %.1f)" % [close, map.mpp])
		var z0: float = map.zoom; var wheel := InputEventMouseButton.new(); wheel.button_index = MOUSE_BUTTON_WHEEL_UP; wheel.pressed = true; map._input(wheel)
		var pinch := InputEventMagnifyGesture.new(); pinch.factor = 2.0; map._input(pinch); var z1: float = map.zoom
		var minus := InputEventKey.new(); minus.keycode = KEY_MINUS; minus.pressed = true; map._input(minus)
		check.call(z1 < z0 * 0.9 and map.zoom > z1 * 1.2, "big map zooms: wheel and pinch in %.0f -> %.0f m, minus key back to %.0f m" % [z0, z1, map.zoom])
		set_setting("fov", 80.0, false); check.call(player.base_fov == 80.0, "field of view setting applies")
		set_setting("fov", settings.fov, false)
		var cfg := func() -> String: return FileAccess.get_file_as_string(CFG) if FileAccess.file_exists(CFG) else ""
		var cfg0: String = cfg.call(); var fov0: float = settings.fov
		set_setting("fov", fov0 + 1.0); check.call(cfg.call() == cfg0, "a test run never writes over your settings"); set_setting("fov", fov0, false)
	if at.call(15.0):
		shot.call("_7.png"); close_map(); check.call(state == "play" and not map.full, "the map closes back to the street")
		cash = 500; action.hurt(40.0); check.call(health == 60.0, "damage lowers health (60)")
		action.hurt(100.0); var at_v := Vector2(player.global_position.x, player.global_position.z)
		check.call(health == 100.0 and cash == 400 and at_v.distance_to(action.VGH) < 150.0, "CANUCKED: back at VGH, healed, -$100 (%.0f m)" % at_v.distance_to(action.VGH))
		check.call(action.death_fx != null and action.death_fx.get_node("Title").text == "CANUCKED" and not action.dying, "the CANUCKED screen is built (grey-out shader and title)")
		var odds_still: float = action.aim_odds(0.3); action.car = Node3D.new(); action.car_v = 20.0; var odds_fast: float = action.aim_odds(0.3); action.car.free(); action.car = null; action.car_v = 0.0
		check.call(is_equal_approx(odds_still, 0.3) and odds_fast < 0.11, "cops miss a fast car more: a hit is %.0f%% on foot, %.0f%% at 20 m/s" % [odds_still * 100.0, odds_fast * 100.0])
		var cash0: int = cash; player.set_physics_process(false); player.set_process_unhandled_input(false); action.entering = true; Engine.time_scale = 0.3  # died mid-climb, frozen: the next death must hand control back
		action.hurt(200.0); cash = cash0  # (this extra death's fee would throw off the BOOKED check's cash)
		check.call(player.is_physics_processing() and player.is_processing_unhandled_input() and not action.entering and Engine.time_scale == 1.0 and player.visible, "after CANUCKED you can always move again, even if you died climbing into a car")
		var q := InputEventAction.new(); q.action = "aim_toggle"; q.pressed = true; player._unhandled_input(q)
		check.call(player.aim_lock, "Q toggles aiming without the right mouse button")
		player.aim_lock = false
		map.waypoint = at_v + Vector2(400, -300); map.update_route()
		var r: PackedVector2Array = map.route
		check.call(r.size() > 3 and r[0].distance_to(at_v) < 60.0 and r[r.size() - 1].distance_to(map.waypoint) < 80.0, "GPS routes along roads to a waypoint (%d points)" % r.size())
		map.waypoint = Vector2.INF
		if areas.size() > 2:  # T on the big map: GPS to the nearest other town, the route runs toward it
			next_town(); var gt: String = gps_town; var gr: PackedVector2Array = map.route
			var toward: Vector2 = from_latlon(Vector2(areas[gt].origin[0], areas[gt].origin[1]), area) if gt != "" else Vector2.ZERO
			check.call(gt != "" and gr.size() > 3 and gr[gr.size() - 1].distance_to(toward) < at_v.distance_to(toward), "T on the big map routes the GPS toward another town (%s, %d points)" % [gt, gr.size()])
			gps_town = ""; map.waypoint = Vector2.INF; map.update_route()
		action.wanted = 2; action.cops.append(action._cruiser(at_v + Vector2(5, 0)))
		for i in 4: action._police(1.0)
		var bv := Vector2(player.global_position.x, player.global_position.z)
		check.call(action.wanted == 0 and cash == 200 and bv.distance_to(action.VPD) < 150.0, "BOOKED next to a stopped cruiser: VPD on Cambie, -$200 (%.0f m)" % bv.distance_to(action.VPD))
		_qa_bump(check)
		_qa_loot(check)
		_qa_runner(check)
		_qa_traffic(check)
		_qa_signals(check)
		_qa_jam(check)
		_qa_shops(check)
		_qa_solid(check)
		_qa_shore(check)
		_qa_damage(check)
		_qa_police(check)
		_qa_life(check)
		_qa_maker(check); _qa_looks(check); _qa_crowd(check)
		_qa_stores(check)
		_qa_online(check)
		_qa_pad(check)
		var ft: Array = get_meta("ft", [0.0]); var mean := 0.0; var peak := 0.0
		for f in ft: mean += f / ft.size(); peak = maxf(peak, f)
		print("BENCH play frames %.1f ms mean, %.1f ms worst over %d frames (wall clock, headless: scripts and physics)" % [mean, peak, ft.size()])
		if DisplayServer.get_name() == "headless": check.call(mean < 16.0, "play frames average under 16 ms (%.1f ms)" % mean)  # rendered runs sit at the 60 Hz vsync
		var tris := 0; var meshes := 0
		for c in city.get_children():
			if c is MeshInstance3D and c.mesh is ArrayMesh: meshes += 1; tris += c.mesh.surface_get_array_len(0) / 3
		var t0 := Time.get_ticks_usec(); var here_v: Vector2 = action.here()
		for i in 20: action.street_dir(here_v + Vector2(i * 37.0, -i * 23.0)); city.open_spot(here_v + Vector2(-i * 41.0, i * 19.0)); city.road_points_near(here_v, 120.0)
		var us := (Time.get_ticks_usec() - t0) / 20.0
		print("BENCH spawn lookups %.2f ms per street_dir + open_spot + road_points_near" % (us / 1000.0))
		check.call(us < 2000.0, "spawn lookups stay under 2 ms (%.2f ms)" % (us / 1000.0))
		print("BENCH meshes ", meshes, " triangles ", tris, " mem ", int(OS.get_static_memory_usage() / 1048576.0), " MB")
		qa_done = true; _qa_last.call(check)  # .call: it takes several frames, and _qa must not

## Stamina, pickups and guns.
## Hit hard enough, a car leaves the ground, rolls, and stops where it lands: broadside at 100 km/h, in real physics frames.
func _qa_tumble(check: Callable) -> void:
	var A: Node = action; var D: Node = A.D
	var at: Vector2 = city.open_spot(Vector2(120.0, -60.0)); city.near(at)
	var c: Node3D = A.car_body("sedan"); A.add_child(c); A.cars.append(c); c.global_position = Vector3(at.x, 0, at.y); c.rotation.y = PI / 2.0; c.set_meta("keep", true)   # not towed mid-air
	var from := c.global_position; var up := 0.0; var tip := 1.0; var n := 0
	player.global_position = from + Vector3(0, 0.2, 3.4)   # stands in for the car that hits it
	D.collide(player, Vector2(0, -34), c, Vector2.ZERO, at + Vector2(0, 1.0))
	var flew: bool = D.flying.size() == 1 and not D.loose.any(func(l): return l.node == c)
	while n < 720 and is_instance_valid(c) and D.flying.any(func(f): return f.node == c):
		await get_tree().physics_frame
		n += 1; up = maxf(up, c.global_position.y); tip = minf(tip, c.global_basis.y.y)
	var ended: bool = is_instance_valid(c) and D.flying.is_empty()
	check.call(flew and ended and up > 0.4 and tip < 0.5 and c.global_position.y > -0.5 and c.global_position.y < 2.5 and c.global_position.distance_to(from) > 4.0, "a car hit broadside at 120 km/h flies (%.1f m up), rolls and comes to rest %.0f m away after %.1f s" % [up, c.global_position.distance_to(from), n / 60.0])
	check.call(c.global_basis.y.y > 0.99 or c in D.burning or D.wrecked(c), "on its wheels it is a car again, on its roof it burns")

## The last check, on its own frames: booked while walking up to a car. Then the result.
var qa_done := false
func _qa_last(check: Callable) -> void:
	var A: Node = action
	var wc: Node3D = A.car_body("sedan"); A.add_child(wc); A.cars.append(wc)
	var spot: Vector2 = city.open_spot(Vector2(120.0, -60.0)); var by := Vector3(spot.x, 0.0, spot.y)
	wc.global_position = by
	A.car = null; city.near(spot); player.global_position = by + Vector3(4.0, 0.3, 0.0); A.climb_anyway = true
	A._get_in(player, wc)  # not awaited: it is cut short on purpose
	await get_tree().physics_frame
	A.booked()
	for i in 3: await get_tree().physics_frame  # the walk notices within one; wait longer and earlier checks' timers fire on freed things
	A.climb_anyway = false
	check.call(player.visible and not A.entering and A.car == null and player.global_position.distance_to(by) > 20.0, "booked on the way to a car: he stays on his feet at the station, not pulled back")
	await _qa_tumble(check)
	print("QA ", "FAILED" if has_meta("failed") else "ALL PASS")
	get_tree().quit(1 if has_meta("failed") else 0)

func _qa_loot(check: Callable) -> void:
	var A: Node3D = action; var P: CharacterBody3D = player
	P.stamina = 100.0; P.winded = false
	for i in 540: P.stamina_tick(1.0 / 60.0, true, true)
	check.call(P.stamina < 5.0 and P.stamina > 0.0, "9 s of sprinting nearly empties stamina (%.0f)" % P.stamina)
	for i in 120: P.stamina_tick(1.0 / 60.0, true, true)
	check.call(P.winded, "run it dry and you're winded (walk only)")
	for i in 300: P.stamina_tick(1.0 / 60.0, false, false)
	check.call(not P.winded and P.stamina > 40.0 and P.stamina < 70.0, "it comes back slowly: %.0f after 5 s standing" % P.stamina)
	P.stamina = 100.0; P.winded = false
	check.call(loot.spots.size() > 50, "pickups across the map: %d spots" % loot.spots.size())
	var food := Vector2i.MAX; var gun := Vector2i.MAX
	for k in loot.spots:
		if loot.spots[k].kind == "food" and food == Vector2i.MAX: food = k
		if loot.spots[k].kind == "gun" and loot.spots[k].what == "shotgun" and gun == Vector2i.MAX: gun = k
	health = 100.0
	check.call(not loot.take(food), "food stays put when you're at full health")
	health = 50.0; loot.take(food)
	check.call(health == 90.0 and loot.taken.has(food), "a %s heals 40 (health %.0f) and comes back later" % [loot.spots[food].what, health])
	health = 100.0
	check.call(gun != Vector2i.MAX, "shotguns lie around too")
	if gun == Vector2i.MAX: return
	loot.take(gun)
	check.call(A.weapon == "pistol" and int(A.owned.get("shotgun", 0)) == 6, "a shotgun pickup goes in the bag, full, without swapping guns (%s)" % A.weapon)
	A.pick_weapon("shotgun")
	check.call(A.weapon == "shotgun" and A.ammo == 6, "3 takes it out (%s %d)" % [A.weapon, A.ammo])
	var before: int = A.kills; A.cool = 0.0; A.reload_t = 0.0
	var brass: int = A.D.casings
	A.shoot()
	check.call(A.ammo == 5 and A.cool > 0.5, "the shotgun fires 8 pellets and pumps (%.2f s)" % A.cool)
	check.call(player.gun_flash != null and player.gun_flash.visible, "the muzzle flashes")
	check.call(A.D.casings == brass + 1, "each shot throws a spent case out of the gun (%d)" % (A.D.casings - brass))
	var looks := {}  # every gun is its own model, and the one you pick is the one in his hand
	for w in A.ORDER:
		player.set_gun(w); var sig := ""
		for c in player.gun.get_children(): if c.name != "Flash": sig += "%s%.2f " % [c.mesh.get_class(), c.position.y]
		looks[sig] = w
	check.call(looks.size() == A.WEAPONS.size() and player.GUNS.size() == A.WEAPONS.size(), "%d guns, %d different models" % [A.WEAPONS.size(), looks.size()])
	player.set_gun("rifle"); player.mag_in(false); var out_ok: bool = not player.gun.get_node("Mag").visible; player.mag_in(true)
	check.call(out_ok and player.gun.get_node("Mag").visible, "the magazine comes out for a reload and goes back in")
	player.set_gun(A.weapon)
	A.pick_weapon("pistol")
	check.call(A.weapon == "pistol" and A.ammo > 0 and player.gun_name == "pistol", "1 switches back to the pistol")
	A.next_weapon()
	check.call(A.weapon == "shotgun" and A.ammo == 5, "X cycles to the shotgun, its rounds kept (%d)" % A.ammo)
	A.pick_weapon("pistol"); A.kills = before

## Walking into people: you can't pass through them; running knocks them back and they stop and turn.
func _qa_bump(check: Callable) -> void:
	var A: Node3D = action
	if A.car: check.call(false, "bump test needs the hero on foot"); return
	var h: CharacterBody3D = player; var fw := Vector3(-sin(player.yaw), 0, -cos(player.yaw))
	var p: Dictionary = A.add_ped(Vector2(h.global_position.x, h.global_position.z) + Vector2(fw.x, fw.z) * 0.3)
	var n: Node3D = p.node; n.global_position.y = 0.0
	var before: int = A.bumps
	h.velocity = fw * 6.0; A._bump(p, n)
	var gap := Vector2(n.global_position.x - h.global_position.x, n.global_position.z - h.global_position.z).length()
	check.call(A.bumps == before + 1 and p.get("bump_t", 0.0) > 0.0, "running into a walker bumps them (%d bump, stops %.1f s)" % [A.bumps - before, p.get("bump_t", 0.0)])
	check.call(gap >= A.BUMP_R - 0.05, "you can't walk through people (%.2f m apart after the bump)" % gap)
	# he walks into you while you stand there: he steps round, no shove, no jab (Dad got mobbed winding a spring)
	h.velocity = Vector3.ZERO; p.bumped_at = -99.0; p.bump_t = 0.0; var stood := h.global_position; var b1: int = A.bumps
	n.global_position = stood + fw * 0.4; p.dir = Vector2(-fw.x, -fw.z)
	for k in 30: A._bump(p, n)
	check.call(A.bumps == b1 and h.global_position.distance_to(stood) < 0.01 and n.global_position.distance_to(stood) > 0.4, "a walker who meets you standing still steps round you, no fight")
	h.velocity = Vector3.ZERO; p.dead = true; n.visible = false

## The mission runner's newer steps on a throwaway mission: hold, stars, lose_stars, and a timer that runs out.
func _qa_runner(check: Callable) -> void:
	var A: Node3D = action; var me: Vector2 = A.here(); ui.hang_up()
	A.run_mission({"title": "QA", "places": {"spot": "here", "far": [me.x + 900.0, me.y]}, "steps": [
		{"type": "hold", "at": "spot", "r": 30.0, "s": 1.0, "text": "Hold the spot", "call": ["MOM", "Are you eating?"]},
		{"type": "stars", "n": 2}, {"type": "lose_stars"},
		{"type": "walk_to", "at": "far", "r": 5.0, "time": 0.5, "text": "Run"}]})
	check.call(ui.phone != null and ui.phone.visible and (ui.phone.get_node("Box/Who") as Label).text.ends_with("MOM"), "a step's phone call shows the caller card (Mom)")
	ui.call_card("DAD", "Second call."); check.call(ui.calls.size() == 1 and (ui.phone.get_node("Box/Line") as Label).text != "Second call.", "a second call waits for the first to hang up")
	ui.calls.clear()
	var d0: Array = A.done.duplicate(); A.done = ["genius_bar", "dads_drive"]
	check.call(A.story_line().begins_with("STORY  2 / %d" % A.MISSIONS.size()) and "Joshua 1/" in A.story_line() and "Ben 0/" in A.story_line(), "the map shows story progress (%s)" % A.story_line())
	A.done = d0
	var calls := 0
	for mid in A.MISSIONS: for st in A.MISSIONS[mid].steps: if st.has("call"): calls += 1
	check.call(calls >= 8, "Mom calls during the story missions (%d calls)" % calls)
	var kinds := ["steal", "drive_to", "walk_to", "smash", "kill", "chase", "foot_chase", "pickup", "stars", "lose_stars", "hold", "gull", "switch", "race", "ride"]
	var odd := []  # every step is a kind the runner knows, at a place the mission names ("drop" only after something drops it)
	for mid in A.MISSIONS:
		var md: Dictionary = A.MISSIONS[mid]; var have: Array = md.get("places", {}).keys()
		for st in md.steps:
			if not st.type in kinds or (st.has("at") and not st.at in have): odd.append("%s %s %s" % [mid, st.type, st.get("at", "")])
			if st.type in ["kill", "chase", "foot_chase"]: have.append("drop")
	check.call(odd.is_empty(), "every mission step is a known kind at a named place (%d missions%s)" % [A.MISSIONS.size(), (": " + ", ".join(odd)) if odd else ""])
	var was_car: Node3D = A.car; var bumper := Node3D.new(); A.add_child(bumper)
	var m0: Vector2 = A.here(); bumper.global_position = Vector3(m0.x, 0, m0.y); A.car = bumper; A.car_h = 0.0; A.car_v = 10.0
	var jumper: Dictionary = A.add_ped(m0 + Vector2(0.2, -8.0))
	check.call(A._dodge(jumper, jumper.node, 0.1) and absf(jumper.dodge.x) > 0.9, "somebody in front of your car dives out of the way")
	A.car = was_car; A.car_v = 0.0; A.peds.erase(jumper); jumper.node.queue_free(); bumper.queue_free()
	A.car = null; A.hero().punch_t = 0.0
	var tough: Dictionary = A.add_ped(m0 + Vector2(1.0, 0.0), "tough"); var F: Node = A.fists; F.connect_blow(tough, 0)
	check.call(F.hp(tough) == 80.0 and not tough.dead and tough.has("fight") and tough.stun > 0.0, "a punch lands: he staggers, stays up and squares up (%d health left)" % F.hp(tough))
	var hp0 := health; tough.stun = 0.0; tough.swing_t = 0.0
	for i in 40: F.tick(tough, tough.node, 0.05)
	check.call(health < hp0 and F.taken > 0, "he hits back (%d health lost)" % (hp0 - health)); health = hp0
	tough["wind"] = 0.3; F.dodge(); check.call(F.counter_t > 0.0 and not tough.has("wind"), "a dodge at the right moment beats his swing"); F.dodge_t = 0.0; F.counter_t = 0.0
	A.peds.erase(tough); tough.node.queue_free()
	var soft: Dictionary = A.add_ped(m0 + Vector2(1.0, 0.0)); var k0: int = A.kills
	for i in 4: soft.node.global_position = Vector3(m0.x + 1.0, 0, m0.y); F.connect_blow(soft, 2)
	var down: bool = soft.get("out_t", 0.0) > 0.0 and not soft.dead and A.kills == k0
	soft.out_t = 0.01; F.tick(soft, soft.node, 0.05); check.call(down and soft.get("out_t", 0.0) <= 0.0 and F.hp(soft) > 0.0, "enough punches knock somebody out, and they get up again")
	A.peds.erase(soft); soft.node.queue_free(); A.wanted = 0; A.car = was_car
	var body: Dictionary = A.add_ped(m0 + Vector2(1.0, 0.0)); var from_x: float = body.node.global_position.x
	var doll = A.Ragdoll.drop(body.node, Vector3(3, 0, 0), 1.4, A.city)
	if doll: for i in 180: doll.step()
	check.call(doll != null and doll.at.hips.y < doll.ground + 0.4 and doll.at.head.y < doll.ground + 0.5 and doll.at.hips.x > from_x + 0.2, "a shot body folds to the ground, shoved away from the shooter")
	A.peds.erase(body); body.node.queue_free()
	A.autopilot = true; Input.action_press("left"); A._autopilot(0.1); Input.action_release("left")
	check.call(not A.autopilot and not A.auto.has("throttle"), "touching the wheel takes over from auto drive")
	_qa_go_round(check)
	check.call(house == null, "a scripted run leaves your own house out")
	var hs: Node3D = preload("res://scripts/house.gd").new(); hs.main = self; hs.d = {"entry": [0, 0, 0, 1], "turn": 0.0}; hs.T = Transform3D(Basis(), player.global_position); add_child(hs); hs.set_process(false)
	var hb := StaticBody3D.new(); hs.add_child(hb); hs._hang_door(hb)
	check.call(hs.at_door() and hs.talk() and hs.door_open and not hs.at_door(), "a front door: shut until you press E, then open")
	hs.queue_free()
	var pf: CPUParticles3D = action.D._parts(Color.WHITE, 1.0, 1, 1.0)
	check.call(pf.mesh.material.billboard_keep_scale, "an unborn smoke puff is invisible, not a black ball"); pf.free()
	var in0: Node3D = A.car; A.car = null; var ride: Node3D = texts().park()
	check.call(ride != null and ride.get_meta("kind", "") == HEROES[who].get("ride", ride.get_meta("kind", "")) and ride.get_meta("mine", "") == who and Vector2(ride.global_position.x, ride.global_position.z).distance_to(A.here()) < 40.0, "texting a buddy leaves your own car nearby and marks it on the map")
	if ride: A.cars.erase(ride); ride.queue_free()
	A.car = in0
	if area == "downtown":  # the Orchard Store: walls stop you, E breaks the door and starts the job, the tables can be reached
		var st = city.store; var was: Dictionary = A.mission
		var shut: Array = HEROES.keys().filter(func(n: String): var at: Vector2 = city.open_spot(HEROES[n].at); return Geometry2D.is_point_in_polygon(at, st.LOT) or city.blocked(at))
		check.call(shut.is_empty(), "nobody starts inside a wall or a locked store%s" % ("" if shut.is_empty() else " (%s)" % ", ".join(shut)))
		var fr: Dictionary = city.frontage.counts if city.frontage else {}
		check.call(fr.get("neon", 0) >= 20 and fr.get("shop", 0) >= 15 and fr.get("mall", 0) >= 4, "Granville has its neon, Robson its awnings and Pacific Centre its glass (%s)" % str(fr))
		check.call(st != null and st.intact and city.blocked(Vector2(9.0, 3.0)) and city.blocked(Vector2(0.0, 24.0)) and not city.blocked(st.TABLES[0] + Vector2(1.6, 0.0)), "the Orchard Store stands at Howe and Georgia: glass walls, an open floor")
		var here_was: Vector3 = player.global_position
		player.global_position = Vector3(st.DOOR.x - 1.2, 0.2, st.DOOR.y); A.mission = {}; A.use()
		check.call(not st.intact and A.mission.get("id", "") == "after_hours", "E at the door smashes it and starts After Hours")
		A.end_mission(); st.relock(Vector3(999, 0, 999)); check.call(st.intact, "it locks up again once you're long gone")
		A.mission = was; player.global_position = here_was
	var keep: Dictionary = A.mission; A.mission = {}; A.offer("genius_bar")  # (the job under test carries on after)
	check.call(not A.contact.is_empty() and A.contact.name in A.objective(), "a job waits with a person to talk to (%s)" % A.objective())
	var room: float = A.here().distance_to(A.contact.at); check.call(room > 5.0 and room < 40.0, "they wait beside you, not inside you (%.1f m away)" % room)
	A.talk()
	check.call(A.mission.get("id", "") == "genius_bar" and A.contact.is_empty(), "talking to them starts it")
	A.end_mission(); A.mission = keep
	var d1: Array = A.done.duplicate(); A.done = ["no_pay_no_door", "sliding_doors", "smart_garage"]
	check.call(A.next_for("Ben") == "door_hangers", "Ben's fourth job comes after Smart Garage (%s)" % A.next_for("Ben"))
	var home_jobs: Array = A.MISSIONS.keys().filter(func(k): return A.MISSIONS[k].get("town", "") == "brookswood")
	check.call(home_jobs.size() == HOME_JOBS and not A.next_for("Joshua") in home_jobs, "three Brookswood jobs open the story, and only out there (%d)" % home_jobs.size())
	A.done = []; check.call(A.next_for("Sarah") == "guest_wifi", "Sarah's story starts with Guest Wi-Fi (%s)" % A.next_for("Sarah"))
	A.done = d1
	A._mission(0.6); check.call(A.mission.step == 0 and A.objective() == "Hold the spot  1s", "hold counts down in the objective (%s)" % A.objective())
	A._mission(0.6); check.call(A.mission.step == 1, "hold: 1 s inside the marker finishes the step")
	A._mission(0.1); check.call(A.wanted >= 2 and A.mission.step == 2, "stars step raises the wanted level (%d)" % A.wanted)
	A._mission(0.1); check.call(A.mission.step == 2, "lose_stars waits while you're wanted")
	A.wanted = 0; A._mission(0.1); check.call(A.mission.step == 3 and A.objective() == "Run   0:01", "lose_stars passes at zero stars, timer shows (%s)" % A.objective())
	A._mission(0.3); A._mission(0.3); check.call(A.mission.fails == 1 and A.mission.step == 0 and A.banner.begins_with("MISSION FAILED"), "timer runs out: MISSION FAILED, back to step one")
	A.end_mission(); check.call(A.mission.is_empty(), "end_mission clears it")
	# a pickup prop, freed by the pickup: no looping tween may outlive it (a release build spins on one forever)
	var tw0: int = get_tree().get_processed_tweens().size()
	A.run_mission({"title": "QA", "places": {"spot": "here"}, "steps": [{"type": "pickup", "at": "spot"}, {"type": "hold", "at": "spot", "r": 30.0, "s": 99.0}]})
	var prop: Node3D = A.mission.get("prop"); var r0: float = prop.rotation.y if prop else 0.0
	A.hero().global_position = Vector3(A.mission.at.spot.x, A.hero().global_position.y, A.mission.at.spot.y)
	check.call(prop != null and get_tree().get_processed_tweens().size() == tw0, "the pickup prop spins without a looping tween (%d tweens, %d before)" % [get_tree().get_processed_tweens().size(), tw0])
	A._mission(0.1); check.call(prop != null and not is_equal_approx(prop.rotation.y, r0) and A.mission.step == 1 and not A.mission.has("prop"), "the prop turns, and walking onto it picks it up (step %d)" % A.mission.step)
	A.end_mission()
	# the results line on a pass: time on the job, retries (a fail keeps the clock), the story count
	A.run_mission({"title": "QA", "passed": "QA line", "places": {"spot": "here"}, "steps": [{"type": "hold", "at": "spot", "r": 30.0, "s": 2.0}]})
	A._mission(1.5); A._fail("QA"); A._mission(1.0); A._mission(1.1)
	var res: String = A.banner
	ui.street_hud(0, "", res, ""); var shown: String = ui.goal.text
	check.call(shown.count("\n") == 1 and shown.begins_with("QA line") and "STORY" in shown, "the HUD shows every line under MISSION PASSED (%d lines)" % (shown.count("\n") + 1))
	check.call(res.begins_with("MISSION PASSED") and "0:03" in res and "1 retry" in res and ("STORY %d / %d" % [A.done.size(), A.MISSIONS.size()]) in res, "a pass shows the results line (%s)" % res.replace("\n", " | "))
	A.end_mission()
	# a friend along for the ride (Sarah): she waits, won't get in with cops on you, hides in the car, gets out, and two stars lose her
	A.run_mission({"title": "QA", "friend": ["res://assets/sarah.glb", "spot"], "places": {"spot": "here"}, "steps": [
		{"type": "drive_to", "at": "spot", "r": 60.0, "board": true}, {"type": "drive_to", "at": "spot", "r": 60.0, "clean": 2, "alight": true}, {"type": "hold", "at": "spot", "r": 90.0, "s": 99.0}]})
	var sis: Node3D = A.mission.get("friend"); A.wanted = 0; A._mission(0.1)
	check.call(sis != null and sis.visible and A.mission.step == 0, "Sarah waits on the kerb and won't get in with no car")
	var sis_mesh: Array = sis.find_children("*", "MeshInstance3D", true, false) if sis else []; var sis_ap: Array = sis.find_children("*", "AnimationPlayer", true, false) if sis else []
	check.call(sis_mesh.size() > 0 and (sis_mesh[0] as MeshInstance3D).mesh.get_surface_count() == 3 and sis_ap.size() > 0 and (sis_ap[0] as AnimationPlayer).has_animation("Casual_Walk"), "Sarah is her own model: body, face and hair, with the borrowed walk")
	var fc: Node3D = A.add_car(A.here(), Vector2(0, 1)); A.drive_now(fc, 0.0); A.wanted = 1; A._mission(0.1)
	check.call(A.mission.step == 0, "nor with a star on you")
	A.wanted = 0; A._mission(0.1); check.call(A.mission.step == 1 and not sis.visible, "Sarah gets in the car")
	A.wanted = 2; A._mission(0.1); check.call(A.mission.fails == 1 and A.mission.step == 0 and A.mission.friend.visible, "two stars and she's out: back to step one, she's on the kerb again")
	A.wanted = 0; A._mission(0.1); A._mission(0.1); var s0: Vector3 = A.mission.friend.global_position; A._mission(1.0)
	check.call(A.mission.step == 2 and A.mission.friend.visible and A.mission.friend.global_position.distance_to(s0) > 1.0, "dropped off, she walks away down the pavement")
	A.use(true); A.car = null; A.cars.erase(fc); fc.queue_free(); A.end_mission()
	# a foot chase: he bolts up the street, tires, and you catch him; past 90 m he's gone
	A.run_mission({"title": "QA", "places": {"spot": "here"}, "steps": [{"type": "foot_chase", "at": "spot"}, {"type": "pickup", "at": "drop"}]})
	var rr: Dictionary = A.mission.get("runner", {}); var rn0: Vector3 = rr.node.global_position if rr else Vector3.ZERO
	for i in 30: A._walk(0.1)
	var ran: float = rr.node.global_position.distance_to(rn0) if rr else 0.0; var sp: float = rr.get("speed", 0.0)
	A.hero().global_position = rr.node.global_position + Vector3(1.0, 0, 0) if rr else A.hero().global_position
	A._mission(0.1)
	check.call(rr and ran > 12.0 and sp < 5.6 and A.mission.step == 1 and A.mission.at.has("drop") and rr.role == "" and not rr.dead, "a foot chase: he runs (%.0f m in 3 s, slowing to %.1f), you catch him, he drops it" % [ran, sp])
	A.end_mission(); A.run_mission({"title": "QA", "places": {"spot": "here"}, "steps": [{"type": "foot_chase", "at": "spot"}]})
	var r2: Dictionary = A.mission.runner; r2.node.global_position = A.hero().global_position + Vector3(95, 0, 0); A._mission(0.1)
	check.call(A.mission.fails == 1 and A.banner.begins_with("MISSION FAILED"), "a foot chase fails when he's 90 m clear")
	var r3: Dictionary = A.mission.get("runner", {})  # the retry's fresh runner
	A.end_mission(); check.call(r3 and r3 != r2 and r3.node.is_queued_for_deletion() and not r3 in A.peds, "ending the mission clears a runner still running")
	# the ride: Dad drives the mission car down the street, pulls up beside the vest until he's down, then gets there
	A.run_mission({"title": "QA", "places": {"spot": "here", "far": "down_street"}, "car": ["spot", "far"], "steps": [{"type": "steal", "this": true}, {"type": "ride", "at": "far", "n": 1, "v": 11.0}]})
	var vc: Node3D = A.mission.car; A.drive_now(vc, 0.0); A._mission(0.1)
	var rd: Dictionary = A.mission.get("ride", {}); var vests: Array = A.mission.get("thieves", []); var vest: Dictionary = vests[0] if vests else {}
	var v0: Vector3 = vc.global_position; var pulled := false; var tried := false; var kept := false
	for i in 1200:
		A.clock += 0.05; A.traffic.tick(0.05); A._ride(0.05)
		if not tried and A.car_v > 1.0: tried = true; A.use(); kept = A.car == vc  # rolling: he won't let you out
		if vest and i > 20 and A.car_v < 0.05 and vest.node.global_position.distance_to(vc.global_position) < 16.0: pulled = true; break
	var by: float = vest.node.global_position.distance_to(vc.global_position) if vest else INF
	check.call(rd and vest and vc.global_position.distance_to(v0) > 3.0 and pulled and tried and kept, "a ride: Dad drives off (%.0f m), won't let you out rolling, and pulls up %.0f m from the vest" % [vc.global_position.distance_to(v0), by])
	A.use(); var hopped: bool = A.car == null
	A.drive_now(vc, 0.0)
	check.call(hopped and A.car == vc, "stopped beside him, you can hop out (and back in)")
	if vest: A.kill(vest, A.hero().global_position)
	for i in 1200:
		A.clock += 0.05; A.traffic.tick(0.05); A._ride(0.05)
		if rd and rd.d >= rd.len: break
	A._mission(0.1)
	check.call(rd and rd.d >= rd.len - 0.5 and A.mission.get("passed", false) and not A.mission.has("ride"), "with the vest down he drives on and the ride passes (%.0f of %.0f m)" % [rd.get("d", 0.0), rd.get("len", 0.0)])
	if A.car: A.use(true)
	A.end_mission()
	if shops:  # the vest's cash drop stays on the ground; clear it so the cash check sees only its own
		for d in shops.drops: d.node.queue_free()
		shops.drops.clear()
	var looks := {}; var two_sided := 0; var holes := 0; var jabs := 0
	for i in 12:
		var cp: Dictionary = A.add_ped(A.here() + Vector2(40, 0), "thief"); looks[cp.node.scene_file_path.get_file()] = true
		if cp.anim and cp.anim.has_animation("Right_Jab_from_Guard") and cp.anim.has_animation("Casual_Walk") and cp.anim.has_animation("Run_02"): jabs += 1  # walkers carry Joshua's walk, run and jab
		for mi in cp.node.find_children("*", "MeshInstance3D", true, false):  # thin-shell clothes: a dressed top must keep both sides or the torso shows through
			for k in mi.mesh.get_surface_count():
				var bm = mi.mesh.surface_get_material(k); var om = mi.get_surface_override_material(k)
				if bm is BaseMaterial3D and bm.cull_mode == BaseMaterial3D.CULL_DISABLED and om is ShaderMaterial:
					two_sided += 1
					if not "cull_disabled" in (om as ShaderMaterial).shader.code: holes += 1
		cp.node.queue_free(); A.peds.erase(cp)
	check.call(two_sided > 0 and holes == 0, "recoloured walkers draw both sides of their clothes, so no see-through torsos (%d surfaces)" % two_sided)
	check.call(looks.keys().all(func(f): return f in ["ped_m.glb", "ped_b.glb", "ped_s.glb"]), "Pierce's people wear the hoodie, the bomber or the suit, never hi-vis (%s)" % ", ".join(looks.keys()))
	check.call(jabs == 12, "every walker carries Joshua's walk, run and jab clips (%d of 12)" % jabs)
	# the finale's epilogue: after the pass, each line takes the screen in turn, letterboxed, then it's done
	A.epilogue = []; A.run_mission({"title": "QA", "places": {"spot": "here"}, "epilogue": [["ONE", "a"], ["TWO", "b"]], "steps": [{"type": "hold", "at": "spot", "r": 30.0, "s": 0.5}]})
	A._mission(0.6); var e_pass: String = A.banner; var e_left: int = A.epilogue.size()
	A.banner_t = 0.0; A._epilogue(); var e1: String = A.banner; A.banner_t = 0.0; A._epilogue(); var e2: String = A.banner
	check.call(e_pass.begins_with("MISSION PASSED") and e_left == 2 and e1 == "ONE\na" and e2 == "TWO\nb" and A.epilogue.is_empty() and ui._bars.size() == 2, "the finale's epilogue plays line by line after the pass (%s, %s)" % [e1.replace("\n", " "), e2.replace("\n", " ")])
	A.end_mission(); A.banner_t = 0.0
	A.end_mission(); A.wanted = 0; A.banner_t = 0.0; A.banner = ""
	A.crime(1)
	check.call(A.banner == "", "no chatter on screen when the stars come (%s)" % A.banner.replace("\n", " "))
	A.wanted = 0; A.banner_t = 0.0; A.banner = ""
	# a rain mission rains from its first frame and holds through a forecast change (films run under QA's dry rule)
	A.run_mission({"title": "QA", "rain": true, "places": {"spot": "here"}, "steps": [{"type": "hold", "at": "spot", "r": 30.0, "s": 99.0}]})
	var r_in := rain; _wx_t = 0.0; _weather(0.01)
	check.call(r_in > 0.99 and rain_to == 1.0 and rain > 0.99, "a rain mission opens in the rain and the forecast can't dry it (%.2f, to %.1f)" % [r_in, rain_to])
	A.end_mission(); rain = 0.0; rain_to = 0.0; _wx_t = 3.0; _weather(0.0)
	var sky := func(w: String) -> float: return float(sky_from(w).rain) if w != "" else -1.0
	var wx := [sky.call("Mostly Cloudy"), sky.call("Mist"), sky.call("Light Rainshower"), sky.call("Rain"), sky.call("Heavy Rain"), sky.call(""), float(sky_near("<html>", 0.0, 0.0).get("rain", -1.0)), float(sky_near('{"error":true}', 0.0, 0.0).get("rain", -1.0))]
	var flurry := sky_from("Light Snow"); var murk := sky_from("Fog Patches"); var near := sky_near('{"features":[{"geometry":{"coordinates":[-122.3,49.0]},"properties":{"currentConditions":{"condition":{"en":"Sunny"}}}},{"geometry":{"coordinates":[-122.66,49.1]},"properties":{"currentConditions":{"condition":{"en":"Mostly Cloudy"}}}}]}', 49.08, -122.67)
	check.call(flurry.snow == 0.35 and flurry.rain == 0.0 and murk.fog == 1.0 and near.cloud == 0.82 and sky_near("<html>", 0.0, 0.0).is_empty(), "snow, fog and cloud come from the nearest station's words")
	check.call(wx == [0.0, 0.0, 0.35, 0.65, 1.0, -1.0, -1.0, -1.0], "Vancouver's real weather: cloud is dry, light rain is light, heavy rain pours, a bad answer is ignored (%s)" % str(wx))
	# a hold step with a door: a parkade door goes up on the wall and rolls up as the hold runs, then stays up
	A.run_mission({"title": "QA", "places": {"spot": "here"}, "steps": [{"type": "hold", "at": "spot", "r": 30.0, "s": 2.0, "door": true}, {"type": "hold", "at": "spot", "r": 30.0, "s": 99.0}]})
	var door: Dictionary = A.mission.get("door", {}); var shut: float = door.panel.scale.y if door else 0.0
	A._mission(1.0); var half: float = door.panel.scale.y if door else 0.0
	A._mission(1.1); var open: float = door.panel.scale.y if door else 0.0
	check.call(door and is_equal_approx(shut, 1.0) and half < 0.7 and open < half and A.mission.step == 1, "a gate hold rolls the parkade door up (%.2f, %.2f, %.2f)" % [shut, half, open])
	var dn: Node3D = door.node if door else null
	A.end_mission(); check.call(dn != null and dn.is_queued_for_deletion(), "the door goes when the mission ends")

## Traffic, simulated 10 s in fixed steps: cars spawn, drive, stay out of buildings and off each other; E pulls a driver out.
## Traffic lights: a car on a long approach stops at the stop line on red and drives through on green.
func _qa_signals(check: Callable) -> void:
	var A: Node3D = action; var T: Node3D = A.traffic; var g: AStar2D = map.astar
	var pick := []
	for id in g.get_point_ids():
		if T.sig_ref(id) == null: continue
		for n in g.get_point_connections(id):
			if g.get_point_position(n).distance_to(g.get_point_position(id)) > 45.0 and g.get_point_connections(n).size() < 3: pick = [n, id]; break
		if not pick.is_empty(): break
	if pick.is_empty(): check.call(false, "a junction with a long approach for the signal test"); return
	T.clear(); var c: Dictionary = T.spawn(pick[0])
	if c.is_empty(): check.call(false, "a car for the signal test"); return
	c.a = pick[0]; c.b = pick[1]; c.t = 0.0; c.c = T._next(c.a, c.b); c.v = c.cruise
	var jp: Vector2 = g.get_point_position(pick[1]); var d: Vector2 = (jp - g.get_point_position(pick[0])).normalized()
	var ax := 0 if absf(d.dot(T.sig_ref(pick[1]))) > 0.707 else 1; var off: float = T.sig_off(jp); var c0: float = A.clock
	A.clock = fposmod((12.5 if ax == 0 else 0.5) - off, 24.0) + 240.0  # just turned red for this axis: 11 s of red left
	for i in 900: T._step(c, 1.0 / 30.0)  # 30 s: long approaches run 150 m (the clock is held, so it stays red)
	var gap: float = (1.0 - c.t) * g.get_point_position(c.a).distance_to(jp) if c.b == pick[1] else -1.0
	check.call(c.b == pick[1] and gap > 7.0 and gap < 13.0 and c.v < 0.5, "traffic stops at a red light (%.1f m short of the junction, %d signal poles)" % [gap, props.signals])
	var way := PackedVector2Array([jp - d * 45.0, jp]); var red: float = T.red_on(way, 0, jp - d * 40.0, 10.0)
	A.clock = fposmod((1.0 if ax == 0 else 13.0) - off, 24.0) + 240.0  # green
	check.call(red > 25.0 and red < 35.0 and T.red_on(way, 0, jp - d * 40.0, 10.0) == INF, "auto drive sees the same light (stop in %.0f m), and goes on green" % red)
	for i in 300: T._step(c, 1.0 / 30.0)
	check.call(not (c.a == pick[0] and c.b == pick[1]), "and drives on when it turns green")
	A.clock = c0; T.clear()

## 4.0: the gun store sells guns and armour for cash, armour soaks hits, the respray fixes and repaints a car and
## clears stars for $100 (not when broke), and a body's cash goes in your pocket when you walk over it.
func _qa_shops(check: Callable) -> void:
	var A: Node3D = action; var S: Node3D = shops
	check.call(S != null and S.gun_at.is_finite() and S.spray_at.is_finite() and not city.blocked(S.gun_at) and S.gun_at.distance_to(S.spray_at) > 100.0,
		"a gun store (%s) on the sidewalk and a respray %.0f m away" % [S.gun_name, S.gun_at.distance_to(S.spray_at)])
	var c0 := cash; var p0 := player.global_position; var w0: Dictionary = A.owned.duplicate()
	cash = 100
	check.call(not S.buy(0) and cash == 100 and not A.owned.has("smg"), "the counter wants cash: no SMG for $100")
	cash = 2000; armour = 0.0
	var ok: bool = S.buy(0) and S.buy(5)
	check.call(ok and A.owned.has("smg") and armour == 100.0 and cash == 1450, "$300 buys an SMG and $250 body armour ($%d left)" % cash)
	health = 100.0; A.hurt(30.0)
	check.call(health == 100.0 and armour == 70.0, "armour takes the hit first (health %.0f, armour %.0f)" % [health, armour])
	A.hurt(90.0)
	check.call(armour == 0.0 and health == 80.0, "then health (%.0f)" % health)
	health = 100.0
	player.global_position = Vector3(S.gun_at.x, p0.y, S.gun_at.y); S._process(0.05)
	check.call(S.open and S._panel.visible, "walk into the gun store's door and the counter opens")
	player.global_position = Vector3(S.gun_at.x + 5.0, p0.y, S.gun_at.y); S._process(0.05)
	check.call(not S.open and not S._panel.visible, "step out and it closes")
	var c: Node3D = A.add_car(S.spray_at, S.spray_dir)
	A.D.hit(c, c.global_position + Vector3(0.8, 0.8, 0), Vector3(-1, 0, 0), 50.0)
	var dented: bool = false
	for m in c.find_children("*", "MeshInstance3D", true, false): dented = dented or m.has_meta("orig")
	A.wanted = 2; cash = 50
	check.call(not S.respray(c) and A.wanted == 2, "no respray when you're broke")
	cash = 500
	var fixed: bool = S.respray(c) and A.wanted == 0 and cash == 400 and A.D.hp(c) == 100.0 and A.D.engine(c) == 100.0 and not c.has_meta("smoke")
	for m in c.find_children("*", "MeshInstance3D", true, false): fixed = fixed and not m.has_meta("orig")
	check.call(dented and fixed and c.has_meta("paint"), "the respray: dents out, smoke gone, new paint (%s), no stars, -$100" % c.get_meta("paint", "?"))
	A.cars.erase(c); c.queue_free()
	S.drop(A.here() + Vector2(40, 0), 60); var cd: Node3D = S.drops[-1].node
	check.call(cd.find_children("*", "Label3D", true, false).is_empty() and cd.find_children("*", "MeshInstance3D", true, false).size() >= 4 and cd.position.y < 0.1, "a body drops bundles of bills on the ground, not a floating $ (%d meshes)" % cd.find_children("*", "MeshInstance3D", true, false).size())
	cd.queue_free(); S.drops.pop_back()
	cash = 0; S.drop(A.here() + Vector2(0.3, 0), 25); S._process(0.05)
	check.call(cash == 25 and S.drops.is_empty(), "walk over a body's cash and it's yours ($%d)" % cash)
	check.call(S.stores.size() >= 3, "corner stores to hold up: %d" % S.stores.size())
	if S.stores.size() >= 2:
		var st: Dictionary = S.stores[0]; var at: Vector2 = st.at
		player.global_position = Vector3(at.x, p0.y, at.y); cash = 0; A.wanted = 0
		var go: bool = S.try_rob()
		check.call(go and A.wanted == 1 and S._panel.visible and not S._btns[0].visible, "E in a 24/7's doorway: a hold-up, the alarm is a star")
		for i in 100: S._process(0.1)
		check.call(S.robbing.is_empty() and cash == int(st.take) and A.wanted >= 2, "stay 8 s and the till is yours ($%d), 2 stars" % cash)
		check.call(S.try_rob() and cash == int(st.take), "the same store is cleaned out for a while")
		var st2: Dictionary = S.stores[1]; var at2: Vector2 = st2.at
		player.global_position = Vector3(at2.x, p0.y, at2.y); cash = 0; S.try_rob()
		for i in 30: S._process(0.1)
		player.global_position = Vector3(at2.x + 6.0, p0.y, at2.y); S._process(0.1)
		check.call(S.robbing.is_empty() and cash > 0 and cash < int(st2.take) * 0.5, "walk off early and keep what you have ($%d of $%d)" % [cash, st2.take])
		st.cool = 0.0; st2.cool = 0.0; A.wanted = 0; A.heat = 0
		var st3: Dictionary = S.stores[2]; player.global_position = Vector3(st3.at.x, p0.y, st3.at.y); A.car = null
		S.go_in(); player.global_position = Vector3(st3.at.x, S.ROOM_Y + 0.05, st3.at.y + 0.6); player.aiming = true
		var quiet: bool = S.robbing.is_empty(); var went: bool = S.threaten(); var early: bool = S.grab()
		check.call(quiet and went and S.hands_up() and not early, "a stick-up: aim, threaten, hands go up, and nothing leaves the till from this side")
		player.global_position = Vector3(st3.at.x + 1.2, S.ROOM_Y + 0.05, st3.at.y - 2.2); cash = 0; S.grab(); var one: float = S.rob_cash
		for i in 7: S.grab()
		check.call(one > 0.0 and one < float(st3.take) * 0.3 and S.robbing.is_empty() and cash == int(st3.take), "behind the counter it comes out a handful at a time ($%d of $%d a go)" % [one, st3.take])
		if S.inside != "": S.leave()
		st3.cool = 0.0; A.wanted = 0; A.heat = 0; cash = 0
	# gas stations: on a clear lot by a big road, a bigger hold-up (3 stars), pumps that blow and come back
	check.call(not S.gas.is_empty(), "GASTOWN GAS stations beside the big roads: %d" % S.gas.size())
	check.call(area == "downtown" or S.gas.all(func(g): return not city.on_lot(g.at + g.out * 7.0)), "no station in a store's parking lot")
	if not S.gas.is_empty():
		var g: Dictionary = S.gas[0]; var gst: Dictionary = g.store; var gat: Vector2 = gst.at
		var lot := true
		for p in g.pumps: lot = lot and not city.blocked(Vector2(p.at.x, p.at.z)) and city.road_dist(Vector2(p.at.x, p.at.z), 8.0) >= 7.0
		check.call(lot and not city.blocked(gat), "the station sits on open ground, off the road")
		player.global_position = Vector3(gat.x, p0.y, gat.y); cash = 0; A.wanted = 0
		S.try_rob(); for i in 100: S._process(0.1)
		check.call(cash == int(gst.take) and cash >= 400 and A.wanted >= 3, "hold up the gas kiosk: $%d, 3 stars" % cash)
		gst.cool = 0.0; A.wanted = 0; A.heat = 0
		var pa: Dictionary = g.pumps[0]; var pb: Dictionary = g.pumps[1]
		player.global_position = Vector3(gat.x, p0.y, gat.y) + Vector3(g.out.x, 0, g.out.y) * 30.0
		var hit: bool = S.shot(pa.at + Vector3(0.2, 0.3, 0))
		check.call(hit and not pa.node.visible and not pb.node.visible and A.wanted >= 2 and S.pumps_blown == 2, "shoot a pump: it blows and takes the other one with it")
		for i in 130: S._process(1.0)
		check.call(pa.node.visible and pb.node.visible and pa.back <= 0.0, "the pumps are back after 2 minutes")
		A.wanted = 0; A.heat = 0; A.wanted_t = 0.0
	# clothes: a cap per hero, saved; a new look loses 2 stars with no cruiser near
	check.call(S.threads.size() >= 2, "RAIN CITY THREADS clothes stores: %d" % S.threads.size())
	if not S.threads.is_empty():
		var ct: Vector2 = S.threads[0]
		player.global_position = Vector3(ct.x, p0.y, ct.y); cash = 100; A.wanted = 2; S._process(0.05)
		check.call(S.wear_open and S._cbtns[0].visible and not S._btns[0].visible, "in a THREADS doorway the cap rows show")
		var cops0: Array = A.cops.duplicate(); A.cops.clear()
		S.dress(3)
		var hats: Array = player.model.find_children("Hat", "", true, false)
		check.call(cash == 40 and A.wanted == 0 and str(outfits.get(who, "")) == "#b3122e" and hats.size() == 1, "buy the red snapback: $60, it's on, the cops lost you")
		A.cops = cops0; S.dress(5)
		check.call(player.model.find_children("Hat", "", true, false).is_empty() and str(outfits.get(who, "x")) == "", "bare head: the cap comes off")
		cash = 60; S.dress(0); save_game()
		var sv2 = JSON.parse_string(FileAccess.get_file_as_string(SAVE))
		check.call(typeof(sv2) == TYPE_DICTIONARY and str(sv2.get("outfits", {}).get(who, "")) == "#00205b", "the cap is in the save")
		outfits.erase(who); A.wanted = 0; A.heat = 0
		player.set_hat(String(HEROES[who].anims.get("hat", "")))
	player.global_position = Vector3(S.gun_at.x, p0.y, S.gun_at.y); cash = 500; S._process(0.05)
	S._btns[1].pressed.emit()
	check.call(cash == 0 and A.owned.has("shotgun"), "the counter's rows are buttons: a tap buys the shotgun")
	# safehouses: a save at the door, the garage car kept, refused with stars
	check.call(S.homes.size() == (HEROES.size() if area == "downtown" else 1) and not city.blocked(S.homes[0].at), "a HOME door for each hero (%d)" % S.homes.size())
	var hm: Dictionary = S.homes[0]; var hat: Vector2 = hm.at
	var gc: Node3D = A.add_car(hm.pad, hm.dir); gc.global_position = Vector3(hm.pad.x, 0, hm.pad.y); A.paint(gc, Color("#0f3d8c")); gc.set_meta("paint", "0f3d8c"); gc.set_meta("engine_lvl", 1)
	A.wanted = 1; player.global_position = Vector3(hat.x, p0.y, hat.y); S._home_in = false; S._process(0.05)
	check.call(S.saves == 0, "the HOME door won't save with a star on you")
	A.wanted = 0; player.global_position = Vector3(hat.x + 6.0, p0.y, hat.y); S._process(0.05); health = 40.0
	player.global_position = Vector3(hat.x, p0.y, hat.y); S._process(0.05)
	var sv = JSON.parse_string(FileAccess.get_file_as_string(SAVE))
	check.call(S.saves == 1 and health == 100.0 and typeof(sv) == TYPE_DICTIONARY and sv.get("garage", {}).get("paint", "") == "0f3d8c" and int(sv.garage.get("engine_lvl", 0)) == 1,
		"walk in HOME: saved, health back to 100, the car on the pad kept (paint, engine)")
	A.cars.erase(gc); gc.queue_free(); S._garage_done = false; S._process(0.05)
	var back := false
	for gk in A.cars: back = back or (gk.has_meta("keep") and Vector2(gk.global_position.x, gk.global_position.z).distance_to(hm.pad) < 2.0 and int(gk.get_meta("engine_lvl", 0)) == 1)
	check.call(back, "the garage car waits on its pad next time")
	# respray upgrades: the rows show in the bay, engine and plating fit, plating halves damage
	var uc: Node3D = A.add_car(S.spray_at, S.spray_dir); uc.global_position = Vector3(S.spray_at.x, 0, S.spray_at.y)
	A.car = uc; A.car_v = 0.0; player.global_position = Vector3(S.spray_at.x, p0.y, S.spray_at.y); S._bay_done = true; S._process(0.05)
	check.call(S.bay_open and S._ubtns[0].visible and not S._btns[0].visible, "in the respray bay the upgrade rows show")
	cash = 3600
	var up: bool = S.upgrade(0) and S.upgrade(0) and not S.upgrade(0) and S.upgrade(1)
	check.call(up and int(uc.get_meta("engine_lvl", 0)) == 2 and int(uc.get_meta("plate", 0)) == 1 and cash == 0, "engine 1 and 2 ($800, $1,600), then maxed, then plating ($1,200): $%d left" % cash)
	A.car = null
	var h0: float = A.D.hp(uc); A.D.hit(uc, uc.global_position + Vector3(0.8, 0.8, 0), Vector3(-1, 0, 0), 40.0)
	check.call(is_equal_approx(A.D.hp(uc), h0 - 20.0), "armour plating halves a 40 hit (hp %.0f)" % A.D.hp(uc))
	A.cars.erase(uc); uc.queue_free(); S._process(0.05); garage = {}
	cash = c0; armour = 0.0; A.owned = w0; player.global_position = p0

## Stores you walk into: E at each door puts you in that store's own room, its counter sells there, the save keeps the
## door, and the mat puts you back on the street.
func _qa_stores(check: Callable) -> void:
	var A: Node3D = action; var S: Node3D = shops
	if S == null: return
	var p0 := player.global_position; var c0 := cash; var w0: Dictionary = A.owned.duplicate(); var gun0: String = A.weapon
	A.wanted = 0; A.heat = 0
	var doors := {"guns": S.gun_at}
	if not S.threads.is_empty(): doors["clothes"] = S.threads[0]
	for p in S.parlours: if not doors.has(p.kind): doors[p.kind] = p.at
	if not S.stores.is_empty(): doors["store"] = S.stores[0].at
	check.call(["guns", "clothes", "barber", "cafe", "pawn", "store"].all(func(k): return doors.has(k)) and (area != "brookswood" or doors.has("eds")), "a gun store, corner store, clothes store, barber, cafe and pawn shop to walk into: %s" % str(doors.keys()))
	for k in doors:
		var at: Vector2 = doors[k]
		player.global_position = Vector3(at.x, 0.3, at.y); S._process(0.05)
		var shown: bool = S._panel.visible
		check.call(shown and S.go_in() and S.inside == k and player.global_position.y > 100.0 and S._room.get_child_count() > 15, "%s: E at the door and you're inside" % k)
		player.global_position = Vector3(at.x, S.ROOM_Y + 0.1, at.y); S._process(0.05); cash = 1000; health = 40.0
		match k:
			"guns": check.call(S.open and S.buy(0) and cash == 700, "the gun counter sells inside")
			"clothes": check.call(S.wear_open and S._cbtns[0].visible, "the caps are on sale inside")
			"barber":
				check.call(S._sbtns[0].visible and S.serve(0) and cash == 960 and player.model.find_children("Haircut", "", true, false).size() == 1, "the barber cuts a mohawk")
				save_game(); var sv = JSON.parse_string(FileAccess.get_file_as_string(SAVE))
				check.call(typeof(sv) == TYPE_DICTIONARY and sv.get("hair", {}).get(who, "") == "mohawk" and Vector2(sv.spots[who][0], sv.spots[who][1]).distance_to(at) < 0.1, "the haircut is in the save, and so is the shop's door")
				check.call(S.serve(4) and player.model.find_children("Haircut", "", true, false).is_empty(), "and gives him his own hair back")
			"store":
				S.leave(); player.global_position = Vector3(at.x, 0.3, at.y); S.stores[0].cool = 0.0; A.wanted = 0; S._process(0.05); S.go_in()
				player.global_position = Vector3(at.x, S.ROOM_Y + 0.1, at.y + 0.6); player.yaw = 0.0; player.aiming = true; player.shoot_t = 0.5; S._process(0.05)
				var shot: bool = not S.robbing.is_empty() and A.wanted >= 2
				player.global_position = Vector3(at.x + 1.2, S.ROOM_Y + 0.1, at.y - 2.2); for i in 8: S.grab()
				player.aiming = false; player.shoot_t = 0.0; check.call(shot and S.robbing.is_empty() and cash > 1000 and S.inside == "store", "shoot the clerk and the till is yours, at 2 stars ($%d)" % (cash - 1000))
				A.wanted = 0; A.heat = 0; S.stores[0].cool = 0.0
			"eds":
				check.call(S.serve(1) and cash == 960 and health > 40.0, "Ed's sells you a bong ($%d)" % (1000 - cash))
				S.blocked_you = false; S.pitches = 0; S.pitch_t = 0.0; var c0z: Vector3 = S._clerk_n.position
				for i in 200: S._process(0.05)
				check.call(S.pitches >= 2 and S._clerk_n.position.distance_to(c0z) > 1.0, "Eddie pitches bongs and follows you round the shop (%d lines)" % S.pitches)
				S.leave(); check.call(S.inside == "eds" and S.half_off, "and stops you at the door once, at half price")
			"cafe": check.call(S.serve(0) and health > 40.0 and cash < 1000, "a coffee costs money and tops up health (%.0f)" % health)
			"pawn":
				A.give_weapon("smg"); A.pick_weapon("smg")
				check.call(S.serve(0) and not A.owned.has("smg") and A.weapon == "pistol" and cash > 1000, "the pawn shop buys the SMG in his hand ($%d)" % (cash - 1000))
				check.call(not S.serve(0), "but not one he hasn't got")
		player.global_position = Vector3(at.x, S.ROOM_Y + 0.1, at.y + 5.4); S._process(0.05)
		check.call(S.inside == "" and player.global_position.y < 1.0 and A.here().distance_to(at) < 0.1, "%s: walk onto the mat and you're back on the street" % k)
	outfits.erase(who); hair.erase(who); player.set_hat(String(HEROES[who].anims.get("hat", "")))
	A.owned = w0; A.pick_weapon(gun0); cash = c0; health = 100.0; player.global_position = p0; S._process(0.05)

## Other players, with the relay's messages handed in by hand (QA never goes online).
func _tris(x: MeshInstance3D) -> int:
	var n := 0
	for k in x.mesh.get_surface_count(): n += (x.mesh.surface_get_arrays(k)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
	return n

## A controller, with made-up sticks and buttons: everything a key does has to work without one.
func _qa_pad(check: Callable) -> void:
	var held := func(a: String) -> bool: return InputMap.action_get_events(a).any(func(e): return e is InputEventJoypadButton)
	var bare: Array = ["run", "jump", "reload", "use", "look_back", "map", "ui_accept", "ui_cancel"].filter(func(a): return not held.call(a))
	check.call(bare.is_empty() and not pad.on, "every action has a controller button, and keys are named until he touches one (missing: %s)" % str(bare))
	var keys_say: String = pad.prompt("Steal a car (E)"); pad._switch(true)
	check.call(keys_say == "Steal a car (E)" and pad.prompt("Steal a car (E)") == "Steal a car (%s)" % pad.glyph("Y") and pad.glyph("RT") in tutorial_cards()[6][1] and ui.controls_rows()[0][1] == "Left stick", "touching the controller changes the prompts, tutorial and controls page to its buttons")
	var A := action; var car0 = A.car; var yaw0: float = player.yaw; var pitch0: float = player.pitch; var N := Vector2.ZERO
	A.car = null; pad.tick(0.1, Vector2(0.5, -1), Vector2(1, 0), 1.0, 1.0, false)
	check.call(Input.get_action_strength("forward") > 0.9 and absf(Input.get_action_strength("right") - 0.5) < 0.01 and Input.is_action_pressed("shoot") and player.pad_aim and player.yaw < yaw0 - 0.1, "on foot the sticks walk and look, the triggers aim and shoot")
	A.car = Node3D.new(); pad.tick(0.1, Vector2(-1, -1), N, 0.0, 0.7, false)
	var gas := Input.get_action_strength("forward"); var aimed: bool = player.pad_aim; var shot0 := Input.is_action_pressed("shoot"); pad.tick(0.1, N, N, 0.6, 0.0, true)
	check.call(absf(gas - 0.7) < 0.01 and not aimed and not shot0 and Input.get_action_strength("back") > 0.5 and Input.get_action_strength("forward") == 0.0 and Input.is_action_pressed("shoot"), "in a car the triggers are gas and brake and RB shoots (gas %.2f)" % gas)
	A.car.free(); A.car = car0; player.yaw = yaw0; player.pitch = pitch0; pad._let_go()
	check.call(not Input.is_action_pressed("forward") and not Input.is_action_pressed("back") and not Input.is_action_pressed("shoot") and not player.pad_aim, "letting go lets go of everything")
	var drift := Vector2(-0.78, 0.02); var seen: Vector2 = pad.settle(0, drift, 0.1)
	for k in 30: seen = pad.settle(0, drift, 0.1)
	var pushed: Vector2 = pad.settle(0, Vector2(0, -1), 0.1); var back_again: Vector2 = pad.settle(0, drift, 0.1)
	for k in 30: pad.settle(0, Vector2.ZERO, 0.1)
	check.call(seen == Vector2.ZERO and pushed == Vector2(0, -1) and back_again == Vector2.ZERO and pad.settle(0, drift, 0.1) == Vector2.ZERO, "a drifting stick is ignored until it is really pushed")
	pad.button(JOY_BUTTON_LEFT_STICK); var sp1: bool = pad.sprint; pad.button(JOY_BUTTON_LEFT_STICK)
	pad.button(JOY_BUTTON_DPAD_RIGHT); var held_right: bool = pad.partner and picking != "" and picking != who; picking = who; var up_ev := InputEventJoypadButton.new(); up_ev.button_index = JOY_BUTTON_DPAD_RIGHT; pad._input(up_ev)
	check.call(sp1 and not pad.sprint and held_right and not pad.partner, "L3 toggles the sprint, and D-pad right opens the hero wheel only while it is held")
	var was_done: Array = action.done; var was_who := who; who = "Joshua"; action.done = []; var was_crew := crew; crew = []; var early := joined("Ben") or joined("Brian")
	action.done = ["a", "b", "c", "d", "e"]; var later: bool = joined("Ben") and not joined("Brian")
	action.done = ["a", "b", "c"]; crew = legacy_crew({"done": action.done}); check.call(joined("Ben") and not joined("Brian") and legacy_crew({"done": action.done, "crew": []}).is_empty(), "an older save keeps the heroes it had"); crew = []
	action.done = action.MISSIONS.keys(); var whole: bool = story_done() and joined("Sarah"); action.done = was_done; who = was_who; crew = was_crew
	check.call(not early and later and whole and dear(100, "downtown") == 500 and dear(100, "brookswood") == 100, "heroes join one by one as jobs get done, and downtown costs more than home")
	var spots := 0; var bad := 0   # nobody is put down on the road, in a wall or on the strip between two halves of a street
	for q: Vector2 in city.road_points_near(action.here(), 260.0):
		var ws: Vector2 = action.walk_spot(q)
		if ws == Vector2.INF: continue
		spots += 1; var o2: Vector2 = (ws - q).normalized()
		if city.in_road(ws) or city.blocked(ws): bad += 1
		else:
			for k in range(1, 12):
				if city.blocked(ws + o2 * k): break
				if city.in_road(ws + o2 * k): bad += 1; break
	check.call(spots > 10 and bad == 0, "people are put on real sidewalks, never the median (%d spots, %d bad)" % [spots, bad])
	var Arms: Script = load("res://scripts/arms.gd"); var reach := []
	for k in Arms.BLOWS: reach.append(Arms.path(k, 0.42).z)
	var threw := {}; for i in 40: action.fists._throw(player, player.model, player.turn, player.anim, action.fists.OPEN + action.fists.FINISH); threw[action.fists.thrown] = true
	check.call(reach.min() > 0.4 and threw.size() == 8, "eight different blows, and each one reaches (%d thrown, shortest %.2f m)" % [threw.size(), reach.min()])
	# the lessons: each card waits for its moment, and all eight come up in order across the first three jobs
	var L: Node3D = action; var ls_job: Dictionary = L.mission; var ls_who: Dictionary = L.contact; var ls_car: Node3D = L.car; var ls_stars: int = L.wanted; var ls_state := state; var ls_up := []; var early_up := false
	var ls_note := func() -> void: _tutorial(0.01); if tut_on: ls_up.append(tut)
	L.done = []; L.mission = {}; L.contact = {}; L.car = null; L.wanted = 0; tutorial_start(); ls_note.call(); tut_from = Vector3(1e4, 0, 0); _tutorial(0.01)
	_tutorial(0.01); early_up = tut_on; L.contact = {"id": "x", "name": "Mom", "at": Vector2.ZERO, "node": null}; ls_note.call()
	L.mission = {"step": 0, "def": {"steps": [{"type": "kill"}]}}; _tutorial(0.01); ls_note.call()
	var ride := Node3D.new(); L.car = ride; _tutorial(0.01); ls_note.call(); L.car_v = 12.0; _tutorial(0.01); L.car_v = 0.0; L.car = null; ride.free()
	L.done = ["a"]; ls_note.call(); state = "map"; _tutorial(0.01); state = ls_state; L.wanted = 1; ls_note.call(); L.wanted = 0; _tutorial(0.01)
	L.done = ["a", "b"]; ls_note.call(); _tutorial(30.0); L.done = ["a", "b", "c"]; ls_note.call()
	check.call(ls_up == range(TUTORIAL.size()) and not early_up, "the eight lessons come up in order, each when it is needed %s" % str(ls_up))
	tut = -1; tut_on = false; ui.tutorial([], 0, 0); L.done = was_done; L.mission = ls_job; L.contact = ls_who; L.car = ls_car; L.wanted = ls_stars
	check.call(player.anim.has_animation("Hop") and player.map.jump == "Hop", "the jump starts at the push off and lets the physics do the lifting")
	check.call(player.anim.has_animation("Stand") and player.map.idle == "Stand", "standing still is a stand, not the boxer's guard")
	var heard := {}
	for w in action.ORDER: heard[action.shot_snds[w].resource_path] = true
	check.call(heard.size() == action.ORDER.size() and action.shot_snds.reload.get_length() > 0.5 and action.D.wall_snd.stream != null and action.D.body_snd.stream != null, "every gun has its own report, and rounds are heard where they land")
	player.punch_t = 0.0; pad.button(JOY_BUTTON_X); check.call(player.punch_t > 0.0 and player.anim.current_animation == "Right_Jab_from_Guard", "Square punches"); player.punch_t = 0.0
	var fc: Node3D = action.car; var fv: float = action.car_v; var seat := Node3D.new(); action.add_child(seat); action.car = seat; action.car_v = 20.0; pad._feel(0.1, true); action.car = fc; action.car_v = fv; seat.queue_free()
	check.call(pad.feeling.length() > 0.1, "the controller feels the road at speed (%s)" % pad.feeling)
	pad.button(JOY_BUTTON_START); var p1 := state; pad.button(JOY_BUTTON_START); check.call(p1 == "pause" and state == "play", "Menu pauses and carries on")
	var way0: Vector2 = map.waypoint; map.waypoint = Vector2.INF; open_map(); pad.tick(0.5, Vector2(1, 0), N, 0.0, 0.0, false); var over: Vector2 = A.here() + map.pan; var z0: float = map.zoom; pad.tick(0.2, N, N, 0.0, 1.0, false); pad.button(JOY_BUTTON_A)
	check.call(map.pan.x > 50.0 and map.zoom < z0 and map.waypoint.distance_to(over) < 1.0, "on the map the stick moves, RT zooms in and A drops a waypoint on the crosshair")
	map.waypoint = way0; map.zoom = z0; pad.button(JOY_BUTTON_START); check.call(state == "play" and not map.full, "Menu closes the map")
	if shops:
		var open0: bool = shops.open; var cash0 := cash; var bag: Dictionary = A.owned.duplicate(); cash = 9999; shops.open = true; shops._show(); pad.tick(0.0, N, N, 0.0, 0.0, false)
		var n: int = shops.pad_rows().size(); pad.button(JOY_BUTTON_DPAD_DOWN); pad.button(JOY_BUTTON_A)
		check.call(n >= 6 and pad.row == 1 and cash == 9999 - dear(shops.GOODS[1][1]) and A.owned.has(shops.GOODS[1][0]), "at a counter the D-pad picks a row and A buys it (%d rows, row %d, $%d left)" % [n, pad.row, cash])
		shops.open = open0; cash = cash0; A.owned = bag; shops._show()
	var turned: Array = []; var share: Array = []
	for kind in ["sedan", "taxi", "van", "truck", "golf", "lightning"]:
		var m: Node3D = action.car_body(kind); add_child(m); var w: Node = m.get_node_or_null("Wheels")
		if w and w.axles.size() >= 2:
			w._process(0.0); var was: Basis = w.axles[0].basis; m.global_position -= m.global_basis.x.normalized(); w._process(0.0)
			if not w.axles[0].basis.is_equal_approx(was): turned.append(kind)
			var all := 0; var wheel := 0
			for x: MeshInstance3D in m.find_children("*", "MeshInstance3D", true, false): all += _tris(x)
			for x in w.axles: wheel += _tris(x)
			share.append("%s %d of %d" % [kind, wheel, all])
		m.queue_free()
	check.call(turned.size() == 6, "wheels turn when a car rolls (%s; wheel triangles %s)" % [", ".join(turned), ", ".join(share)])
	pad._switch(false)
	pause_game(); ui.settings(ui.pause); ui.next_tab(1); var tab: String = ui.settings_on; ui.credits(ui.pause)
	var words := "\n".join(ui.screen.find_children("*", "Label", true, false).map(func(l): return l.text))
	check.call(tab == "CONTROLS" and ["OpenStreetMap", "ODbL", "Environment and Climate Change Canada", "Higgsfield", "Seawall", "Permission is hereby granted"].all(func(w): return w in words), "the credits name the map, the weather, the AI tools, the font and Godot's licence (%d letters)" % words.length())
	resume()

func _qa_online(check: Callable) -> void:
	check.call(net.ws == null and net.others.is_empty(), "a test run never goes online")  # (the setting itself comes from this machine's settings file)
	if not areas.has("downtown"): return
	var there: Vector2 = net.convert_spot(Vector2(420.0, -310.0), area, "downtown")
	check.call(net.convert_spot(there, "downtown", area).distance_to(Vector2(420.0, -310.0)) < 0.1 and absf(angle_difference(net.turn_heading(net.turn_heading(0.7)), 0.7)) < 0.001 and absf(net.turn_heading(0.0) + PI / 2.0) < 0.001, "a spot and a heading survive the trip to another player's map and back")
	var w: Dictionary = net.mine()
	var msg := {"t": "p", "id": "qa1", "x": w.x + 6.0, "z": w.z, "a": 0.0, "d": false, "n": "Ben 12"}
	net.take(JSON.stringify(msg)); net.tick(0.1)
	var o: Dictionary = net.others.get("qa1", {}); var body: Node3D = o.get("node")
	var spot: Vector2 = net.convert_spot(Vector2(msg.x, msg.z), "downtown", area)
	check.call(body != null and spot.distance_to(action.here()) > 2.0 and Vector2(body.position.x, body.position.z).distance_to(spot) < 0.1 and o.anim != null and body.find_children("*", "Label3D", true, false).any(func(l): return l.text == "Ben 12"), "another player stands where they say they are, name overhead")
	var p0: Vector3 = player.global_position; var open := Vector3.ZERO  # a side with room to be pushed to
	for d in [Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD, Vector3.BACK]:
		if not city.blocked(Vector2(p0.x + d.x * 0.4, p0.z + d.z * 0.4)): open = d; break
	body.global_position = Vector3(p0.x, 0.0, p0.z) - open * 0.3; net.keep_apart()
	var apart := Vector2(player.global_position.x - body.global_position.x, player.global_position.z - body.global_position.z).length()
	check.call(open != Vector3.ZERO and apart >= action.BUMP_R - 0.05, "you can't walk through another player (%.2f m apart)" % apart)
	player.global_position = p0
	msg.d = true; net.take(JSON.stringify(msg)); net.tick(0.1)
	check.call(o.node != null and o.node != body and o.anim == null, "they get in a car and you see the car")
	msg.x = w.x + 5000.0; net.take(JSON.stringify(msg)); net.tick(0.1)
	check.call(o.node == null and net.others.size() == 1, "a player across town has no body")
	for junk in ["{not json", "[1]", "{\"t\": \"p\", \"id\": \"qa2\", \"x\": null, \"z\": 1, \"a\": 0}"]: net.take(junk)
	check.call(net.others.size() == 1, "broken messages are ignored")
	net.take("{\"t\": \"bye\", \"id\": \"qa1\"}"); check.call(net.others.is_empty(), "a player who leaves is gone")

## The jam breaker: a traffic car stuck 8 s behind your car backs off to give you room; one stuck far away leaves.
func _qa_jam(check: Callable) -> void:
	var A: Node3D = action; var T: Node3D = A.traffic; var g: AStar2D = map.astar
	var e := []
	for id in g.get_point_ids():
		for n in g.get_point_connections(id):
			if g.get_point_position(n).distance_to(g.get_point_position(id)) > 50.0: e = [id, n]; break
		if not e.is_empty(): break
	check.call(not e.is_empty(), "a 50 m street for the jam test")
	if e.is_empty(): return
	var c: Dictionary = T.spawn(e[0]); c.b = e[1]; c.c = T._next(c.a, c.b); c.t = 0.3; c.v = 0.0
	var L: float = g.get_point_position(e[0]).distance_to(g.get_point_position(e[1]))
	var p0: Vector2 = T.rail(c); var d: Vector2 = T._dir(c); var blk: Vector2 = p0 + d * 7.0
	var bc: Node3D = A.add_car(blk, d.orthogonal()); bc.global_position = Vector3(blk.x, 0, blk.y); bc.rotation.y = atan2(-d.x, -d.y) + PI / 2  # across the lane
	var hp0 := player.global_position; player.global_position = Vector3(blk.x, hp0.y, blk.y) + Vector3(d.orthogonal().x, 0, d.orthogonal().y) * 6.0
	c.node.global_position = Vector3(p0.x, 0, p0.y); c.stuck_t = 0.0; c.blocked_t = -99.0
	for i in 300: c.blocked_t = -99.0; T._step(c, 0.05)  # 15 s: it creeps up, stops, waits 8 s, then backs off (no U-turn in this test)
	var gap: float = T.rail(c).distance_to(blk)
	check.call(gap > 8.0 and not c.get("gone", false), "a car stuck 8 s behind your car backs off to give you room (%.1f m from it, was 7)" % gap)
	player.global_position = Vector3(blk.x, hp0.y, blk.y) + Vector3(d.orthogonal().x, 0, d.orthogonal().y) * 80.0
	c.stuck_t = 8.5; c.give_t = 0.0; c.v = 0.0; c.wait = 1.0; T._step(c, 0.05); T.tick(0.0)  # wait: held still this step, as in a jam
	check.call(not c in T.cars, "a car stuck out of your sight leaves the map (the jam clears)")
	# boxed in right beside you: it backs off and tries again; on the third go it leaves if you can't see it, on the fifth anyway
	var c2: Dictionary = T.spawn(e[0]); c2.b = e[1]; c2.c = T._next(c2.a, c2.b); c2.t = 0.3
	player.global_position = Vector3(blk.x, hp0.y, blk.y) + Vector3(d.orthogonal().x, 0, d.orthogonal().y) * 6.0
	var left_at := 0
	for k in 5:
		c2.stuck_t = 8.5; c2.give_t = 0.0; c2.v = 0.0; c2.wait = 1.0; T._step(c2, 0.05)
		if c2.get("gone", false): left_at = k + 1; break
	var cam := get_viewport().get_camera_3d(); var seen: bool = cam != null and cam.is_position_in_frustum(c2.node.global_position)
	T.tick(0.0)
	check.call(left_at == (5 if seen else 3) and not c2 in T.cars, "a car boxed in beside you leaves after %d tries %s (on try %d)" % [5 if seen else 3, "in view" if seen else "out of view", left_at])
	A.cars.erase(bc); bc.queue_free(); player.global_position = hp0
	# a car knocked out of traffic and left across a lane gets towed: 20 s out of shot, or 2 min in shot
	var kc: Node3D = A.add_car(blk, d.orthogonal()); kc.set_meta("tow", true); var t0: int = A.towed
	player.global_position = Vector3(blk.x, hp0.y, blk.y) + Vector3(d.orthogonal().x, 0, d.orthogonal().y) * 30.0  # near (the 160 m cull is not the tow)
	var cam2 := get_viewport().get_camera_3d(); var shot: bool = cam2 != null and cam2.is_position_in_frustum(kc.global_position)
	for i in 22: A.spawn_t = 0.0; A._populate(1.0)
	var gone20: bool = not kc in A.cars
	for i in 100: if kc in A.cars: A.spawn_t = 0.0; A._populate(1.0)
	check.call(gone20 == (not shot) and not kc in A.cars and A.towed == t0 + 1 and A.city.road_dist(blk, 3.0) <= 2.6, "a car knocked into a lane gets towed (%s, gone after 20 s: %s)" % ["in shot" if shot else "out of shot", gone20])
	var pc: Node3D = A.add_car(blk, d.orthogonal()); pc.global_position = Vector3(blk.x, 0, blk.y)  # parked, no tow mark
	var pa: Array = T.ahead(blk - d * 6.0, d, 16.0, c)
	check.call(pc.get_meta("tow", false) and pa[3] == "parked", "a parked car left in a lane that traffic is stuck behind gets marked for the tow truck (%s)" % str(pa))
	A.cars.erase(pc); pc.queue_free()
	# the street fills one walker or parked car at a time: 12 s of physics ticks
	var most := 0; var made := 0; A.spawn_t = 0.0
	for i in 720:
		var had: int = A.peds.size() + A.cars.size(); A._populate(1.0 / 60.0)
		var more: int = A.peds.size() + A.cars.size() - had; most = maxi(most, more); made += maxi(0, more)
	var tight := 0; var kerbed := 0
	for n in A.cars:
		if is_instance_valid(n) and n.get_meta("kerb", false) and n != A.car and not n.get_meta("tow", false):
			kerbed += 1; if A.city.road_dist(Vector2(n.global_position.x, n.global_position.z), 9.0) < 3.15: tight += 1
	check.call(kerbed > 0 and tight <= kerbed / 5, "parked cars leave the lane free (%d parked, %d too close)" % [kerbed, tight])
	check.call(made > 0 and most == 1, "walkers and parked cars arrive one at a time, never a batch in one frame (%d made, %d at most in a tick)" % [made, most])
	var mm := InputEventMouseMotion.new(); mm.relative = Vector2(1, 0); mm.screen_relative = Vector2(4, 0); var y0: float = player.yaw; var pt0: float = player.pitch; var lt0: float = player.look_t; player.apply_look(mm); var dy: float = y0 - player.yaw; player.yaw = y0; player.pitch = pt0; player.look_t = lt0  # leave the camera exactly as it was: later checks aim off it
	check.call(is_equal_approx(dy, 4.0 * 0.004 * player.sens), "mouse look reads screen pixels, so the desktop UI scale doesn't slow the camera (%.4f rad for 4 px)" % dy)
	player.global_position = hp0

func _qa_traffic(check: Callable) -> void:
	var A: Node3D = action; var T: Node3D = A.traffic; T.clear()
	for k in ["taxi", "van", "truck"]:  # the made bodies load and fit the street: right length, wheels on the ground
		var body: Node3D = A.car_body(k); var box: AABB = A.car_box(body); var want: float = A.BODIES[k][1]; var long := maxf(box.size.x, box.size.z) * body.scale.x
		check.call(body.scene_file_path.ends_with(k + ".glb") and absf(long - want) < 0.1 and absf(box.position.y * body.scale.y + body.position.y) < 0.05, "%s body loads at %.1f m, wheels on the ground" % [k, long])
		body.free()
	T.populate(A.here(), 10)
	var n: int = T.cars.size()
	var clk0: float = A.clock
	for i in 200:
		A.clock += 0.05  # the lights cycle as they do in play
		for c in T.cars: T._step(c, 0.05)
	A.clock = clk0
	var moved := 0; var inside := 0; var close := 0; var waiting := 0
	for c in T.cars:
		var p := Vector2(c.node.global_position.x, c.node.global_position.z)
		if c.moved > 20.0: moved += 1
		elif c.get("queued", false): waiting += 1  # stopped at a red light, or in the queue behind one: working as meant
		if city.blocked(p): inside += 1
		for o in T.cars:
			if o != c and Vector2(o.node.global_position.x, o.node.global_position.z).distance_to(p) < 2.2:
				close += 1; print("  on top: ", p.round(), " going ", T._dir(c).snapped(Vector2(0.01, 0.01)), " at ", snappedf(c.v, 0.1), " m/s, moved ", snappedf(c.moved, 0.1), " m, edge ", c.a, ">", c.b, " and ", Vector2(o.node.global_position.x, o.node.global_position.z).round(), " going ", T._dir(o).snapped(Vector2(0.01, 0.01)), " edge ", o.a, ">", o.b, ", queued ", c.get("queued", false), "/", o.get("queued", false))  # this fails about one browser-mode run in several: say which two
	check.call(n >= 8, "traffic spawns on the streets (%d cars)" % n)
	var empty: int = T.cars.filter(func(c): return c.node.get_node_or_null("Driver") == null).size()
	check.call(n > 0 and empty == 0, "someone is at the wheel of every traffic car (%d empty)" % empty)
	if n > 0:
		var d: Node3D = T.cars[0].node; var D: Script = A.Driver; var fig: Node3D = d.get_node("Driver")
		var b: AABB = D.box(d, A); var sk: Skeleton3D = fig.get_meta("skel")
		var head: Vector3 = fig.transform * (fig.get_meta("to") as Transform3D) * sk.get_bone_global_pose(sk.find_bone("head_end")).origin
		check.call(head.y < b.end.y and head.y > b.position.y + 0.6 and head.x < 0.0, "the driver sits on the left, head under the roof (%.2f of %.2f m)" % [head.y, b.end.y])
		var g: Dictionary = D.geom(d, A); var low := 99.0; var tall := -99.0
		var put := func(n: String) -> Vector3: return fig.transform * (fig.get_meta("to") as Transform3D) * sk.get_bone_global_pose(sk.find_bone(n)).origin
		for k in 49:
			D.pose_at(fig, k * D.T / 48.0)
			low = minf(low, minf(put.call("LeftFoot").y, put.call("RightFoot").y))
			tall = maxf(tall, put.call("Head").y)
		var hands: float = maxf(put.call("LeftHand").distance_to(g.wheel), put.call("RightHand").distance_to(g.wheel))
		check.call(low > -0.02 and tall < 2.3 and hands < 0.45, "climbing in: feet stay on top of the road, he ends with both hands by the wheel (lowest %.2f, hands %.2f m)" % [low, hands])
		var out := []   # shoes hung out under the Golf (2026-12-31)
		for kind in D.WHEEL:
			var kc: Node3D = A.add_car(A.here(), Vector2.RIGHT, kind); var kf: Node3D = D.figure(player.model); D.sit(kc, kf, A); var ks: Skeleton3D = kf.get_meta("skel"); var sill: float = D.geom(kc, A).sill
			for bn in ["LeftToeBase", "RightToeBase", "LeftFoot", "RightFoot"]:
				if ks.find_bone(bn) >= 0 and (kf.transform * (kf.get_meta("to") as Transform3D) * ks.get_bone_global_pose(ks.find_bone(bn)).origin).y < sill + 0.02: out.append("%s %s" % [kind, bn])
			A.cars.erase(kc); kc.free()
		check.call(out.is_empty(), "nobody's shoes hang out under the car they drive (%s)" % str(out))
		var path: Array = D.approach(d, A, d.to_global(Vector3(3.0, 0.0, 0.0)))
		check.call(path.size() == 3 and path.all(func(q: Vector3): return absf(d.to_local(q).x) > 0.9 or d.to_local(q).z > 1.5), "from the far side he walks round the back of the car, not through it")
		var mine: Array = D.bodywork(d)
		check.call(not mine.is_empty() and mine.all(func(mi): return not fig.is_ancestor_of(mi)), "dents and paint stay off the driver")
		var whole: Array = d.find_children("*", "MeshInstance3D", true, false).map(func(mi): return mi.mesh)
		D.door(d, A, 1.0)
		var open: bool = d.has_meta("door") and (d.get_meta("door").hinge as Node3D).get_child_count() > 0
		D.door(d, A, 0.0)
		check.call(open and not d.has_meta("door") and d.find_children("*", "MeshInstance3D", true, false).filter(func(mi): return mi.mesh in whole).size() >= whole.size() - 1, "the driver's door swings out of the body and shuts again")
	check.call(moved + waiting >= ceili(n * 0.75), "traffic drives: %d of %d cars went 20 m+ in 10 s, %d more wait at a red" % [moved, n, waiting])
	check.call(inside == 0, "no traffic car inside a building (%d)" % inside)
	check.call(int(city.stats.get("roofs", 0)) > 50, "houses wear pitched roofs, not flat boxes (%d)" % int(city.stats.get("roofs", 0)))
	check.call(close == 0, "no two traffic cars on top of each other (%d)" % (close / 2))
	if n > 0:
		var c: Dictionary = T.cars[0]; var peds_before: int = A.peds.size()
		var tnodes: Array = T.cars.map(func(x): return x.node)  # in a queue the car in the next lane can be nearer: E rightly takes that one
		player.global_position = c.node.global_position + Vector3(1.5, 0.2, 0.0); A.use()
		var took: bool = A.car != null and A.car in tnodes and not T.cars.any(func(x): return x.node == A.car)
		check.call(took and A.peds.size() == peds_before + 1, "E pulls the driver out of a traffic car and he runs (%s)" % ("the one beside him" if A.car == c.node else "the nearer one in the next lane" if took else "got %s, entering %s, walkers +%d" % [A.car, A.entering, A.peds.size() - peds_before]))
		if A.car: A.use()
	T.clear()

## Cars are solid: the hero walks straight at a parked car and at a traffic car (real physics steps, no push-out
## helper) and stops at the box on his own side; getting out with a car parked tight on the kerb side puts him clear of
## both; a walker heading into a car turns round.
func _qa_solid(check: Callable) -> void:
	var A: Node3D = action; var T: Node3D = A.traffic; var D: Node3D = A.D; var h: CharacterBody3D = player
	if A.car: A.use(true)
	var others: Array = A.cars.duplicate() + T.cars.map(func(c): return c.node) + A.cops.map(func(k): return k.node)
	others += A.peds.filter(func(p): return not p.dead).map(func(p): return p.node)  # a walker in the way stopped him a metre short (flaky, 2026-12-12)
	var spot := Vector2.INF
	for q in city.road_points_near(A.here(), 90.0):
		var qv: Vector2 = q; var free := true
		for k in 24:
			var r := Vector2.from_angle(k * TAU / 24.0)
			if city.blocked(qv + r * 3.5) or city.blocked(qv + r * 7.0): free = false; break
		for o in others:
			if is_instance_valid(o) and Vector2(o.global_position.x, o.global_position.z).distance_to(qv) < 14.0: free = false
		if free: spot = qv; break
	if spot == Vector2.INF: check.call(false, "open street for the car collision test"); return
	var dir: Vector2 = A.street_dir(spot)
	var place := func(n: Node3D, at: Vector2) -> void:  # and push the new spot to physics now: this test steps it by hand inside one frame
		n.global_position = Vector3(at.x, 0, at.y); n.rotation.y = atan2(-dir.x, -dir.y); (n.get_node("Solid") as Node3D).force_update_transform()
	var local := func(n: Node3D, p: Vector3) -> Vector3: return n.global_transform.affine_inverse() * p
	var inside := func(n: Node3D, p: Vector3, pad: float) -> bool:
		var e: Vector3 = D.half(n); var l: Vector3 = local.call(n, p)
		return absf(l.x) < e.x + pad and absf(l.z) < e.z + pad
	var walk_at := func(n: Node3D) -> Vector3:  # from 2.5 m off its left flank, 2 s straight at its middle: 4.8 m, through it if it weren't solid
		var start: Vector3 = n.global_position - n.global_transform.basis.x * (D.half(n).x + 2.5)
		h.global_position = start + Vector3(0, 0.1, 0); h.velocity = Vector3.ZERO
		var to: Vector3 = n.global_position - start; h.yaw = atan2(-to.x, -to.z); h.qa_forward = true
		for i in 120: h._physics_process(1.0 / 60.0)
		h.qa_forward = false; h.velocity = Vector3.ZERO
		return local.call(n, h.global_position)
	var pc: Node3D = A.add_car(spot, dir); place.call(pc, spot)
	var l: Vector3 = walk_at.call(pc); var ex: float = D.half(pc).x
	# He rests 0.5 to 0.65 m off the door depending on the street (curb, camber, angle): seen 0.52, 0.55 and 0.61 on 2026-12-10.
	check.call(l.x < -ex - 0.25 and l.x > -ex - 0.75 and not inside.call(pc, h.global_position, 0.25), "walking into a parked car stops at its side (%.2f m from the door, not inside)" % (-l.x - ex))
	if l.x < -ex - 0.75: print("stopped short at ", h.global_position, " car ", pc.global_position, " blocked ", h.get_slide_collision_count(), " ", h.get_slide_collision(0).get_collider() if h.get_slide_collision_count() > 0 else null)
	A.cars.erase(pc); pc.free()
	var tc: Dictionary = T.spawn(map.nearest(spot))
	if tc.is_empty(): check.call(false, "a traffic car for the collision test"); return
	var tn: Node3D = tc.node; place.call(tn, spot)
	l = walk_at.call(tn); ex = D.half(tn).x
	check.call(l.x < -ex - 0.25 and l.x > -ex - 0.75 and not inside.call(tn, h.global_position, 0.25), "walking into a traffic car stops at its side (%.2f m from the door, not inside)" % (-l.x - ex))
	var bc: Node3D = A.add_car(spot, dir); place.call(bc, spot + Vector2(tn.global_transform.basis.x.x, tn.global_transform.basis.x.z) * (D.half(tn).x + D.half(bc).x + 0.3))
	A.drive_now(tn, 0.0); A.use(true)
	var hp: Vector3 = h.global_position
	check.call(A.car == null and not inside.call(tn, hp, 0.3) and not inside.call(bc, hp, 0.3) and not city.blocked(Vector2(hp.x, hp.z)), "a car parked tight on the kerb side: you step out the other side, clear of both (%.1f m from the car)" % Vector2(hp.x - tn.global_position.x, hp.z - tn.global_position.z).length())
	var fw: Vector3 = -tn.global_transform.basis.z; var front: Vector3 = tn.global_position + fw * (D.half(tn).z + 1.6)
	var pd: Dictionary = A.add_ped(Vector2(front.x, front.z)); pd.dir = Vector2(-fw.x, -fw.z); pd.speed = 1.4
	var walked_in := false
	for i in 150:
		A._walk(1.0 / 60.0)
		if inside.call(tn, pd.node.global_position, 0.0): walked_in = true
	check.call(not walked_in, "a walker heading into a car turns round, never through it")
	pd.dead = true; pd.node.visible = false
	A.cars.erase(bc); bc.free(); T.clear()
	# a car walled in on both ends: take it and it's out on the road, and it drives
	var wall := Vector2.INF
	for r in range(6, 60, 3):
		for k in 24:
			var w: Vector2 = spot + Vector2.from_angle(k * TAU / 24.0) * r
			if city.blocked(w) and city.blocked(w + dir * 2.4) and city.blocked(w - dir * 2.4): wall = w; break
		if wall != Vector2.INF: break
	if wall == Vector2.INF: check.call(false, "a wall for the stuck car test"); return
	var wc: Node3D = A.add_car(spot, dir); place.call(wc, wall)
	h.global_position = wc.global_position + Vector3(1.5, 0.1, 0); A.use()
	var wp := Vector2(wc.global_position.x, wc.global_position.z)
	check.call(A.car == wc and not city.blocked(wp) and city.road_dist(wp) < 2.5, "a car walled in on both ends comes out onto the lane when you take it (%.1f m from the centreline)" % city.road_dist(wp))
	A.auto.throttle = 1.0
	for i in 90: A._drive(1.0 / 60.0)
	A.auto.erase("throttle")
	if A.car == null or Vector2(wc.global_position.x, wc.global_position.z).distance_to(wp) <= 5.0: print("   stuck: v %.1f, engine %.0f, wall ahead %s, traffic %d" % [A.car_v, D.engine(wc), city.blocked(Vector2(wc.global_position.x, wc.global_position.z) + Vector2(-sin(A.car_h), -cos(A.car_h)) * 2.5), T.cars.size()])
	check.call(A.car == wc and Vector2(wc.global_position.x, wc.global_position.z).distance_to(wp) > 5.0, "and it drives away (%.1f m in 1.5 s)" % Vector2(wc.global_position.x, wc.global_position.z).distance_to(wp))
	if A.car: A.use(true)
	A.wanted = 0; A.cars.erase(wc); wc.free()

## You can't drive on water: flat out at the shore from 20 m back, the car stops at the edge.
func _qa_shore(check: Callable) -> void:
	if area != "downtown": return  # not every town has a shore
	var A: Node3D = action; var p0 := player.global_position; var stars: int = A.wanted
	A.traffic.clear()
	var from := Vector2.INF; var dir := Vector2.ZERO
	for i in 14400:
		var q := Vector2(i % 120 - 60, i / 120 - 60) * 25.0
		if city.wet(q) or city.blocked(q): continue
		for d: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
			if not city.open_water(q + d * 20.0): continue
			var free := true
			for k in 14:
				if city.blocked(q + d * k * 2.0) or (k < 5 and city.open_water(q + d * k * 2.0)): free = false; break  # 8 m of dry run-up
			for o in A.cars:
				if is_instance_valid(o) and Vector2(o.global_position.x, o.global_position.z).distance_to(q) < 40.0: free = false
			if free: from = q; dir = d; break
		if dir != Vector2.ZERO: break
	if dir == Vector2.ZERO: check.call(false, "a shore for the water test"); return
	var c: Node3D = A.add_car(from, dir); c.global_position = Vector3(from.x, 0, from.y); c.rotation.y = atan2(-dir.x, -dir.y)
	A.drive_now(c, 0.0); A.auto.throttle = 1.0; A.auto.steer = 0.0
	var swam := false; var gone := 0.0
	for i in 240:
		A._drive(1.0 / 60.0)
		var at := Vector2(c.global_position.x, c.global_position.z)
		gone = maxf(gone, at.distance_to(from))
		if city.open_water(at): swam = true
	var astray := 0; var np := 0
	for v: Array in props.posts.values():
		for q: Vector2 in v:
			np += 1
			if city.in_road(q, 0.0): astray += 1; print("astray ", q)
	check.call(np > 500 and astray == 0, "no tree or pole stands in a road (%d checked, %d astray)" % [np, astray])
	var tree := Vector2.INF
	for q: Vector2 in props.posts.values().reduce(func(acc: Array, v: Array) -> Array: return acc if acc.size() > 400 else acc + v, []):
		if tree == Vector2.INF and range(-8, 3).all(func(k: int) -> bool: return not city.blocked(q + Vector2(0, k * 1.5)) and not city.wet(q + Vector2(0, k * 1.5)) and props.posts_near(q + Vector2(0, k * 1.5)).all(func(o: Vector2) -> bool: return o == q or absf(o.x - q.x) > 2.5) and A.cars.all(func(n) -> bool: return not is_instance_valid(n) or n == c or Vector2(n.global_position.x, n.global_position.z).distance_to(q + Vector2(0, k * 1.5)) > 7.0)): tree = q
	if tree != Vector2.INF:  # drive straight at one from 10 m north of it (heading PI faces +z)
		c.global_position = Vector3(tree.x, 0, tree.y - 10.0); A.car_h = PI; A.car_v = 12.0; c.set_meta("wheel", 0.0)
		for i in 60: A._drive(1.0 / 60.0)
		check.call(c.global_position.z < tree.y - 2.0, "a tree stops a car (%.1f m short)" % (tree.y - c.global_position.z))
	else: check.call(false, "a tree to drive into")
	c.set_meta("wheel", 0.0); A.car_v = 15.0; A.auto.steer = 1.0; var h0: float = A.car_h; A._drive(1.0 / 60.0)
	check.call(absf(angle_difference(h0, A.car_h)) * 60.0 < 0.2 * A.turn_rate(15.0), "the wheel turns, it doesn't snap")
	# the slide: held round a bend it stays on its line, on the handbrake the back steps out, leaves marks, and grips again
	var road: Vector2 = city.open_spot(Vector2(120.0, -60.0)); var slid: Callable = func(hand: bool) -> float:
		c.global_position = Vector3(road.x, 0, road.y); A.car_h = 0.0; A.car_v = 17.0; A.car_side = 0.0; c.set_meta("wheel", 1.0); A.auto.throttle = 1.0; A.auto.steer = 1.0; A.auto.hand = hand
		var most := 0.0
		for i in 30: A._drive(1.0 / 60.0); most = maxf(most, absf(A.car_side))
		return most
	var laid: int = A.tyres.made; var held: float = slid.call(false); var let_go: float = slid.call(true); var marked: int = A.tyres.made - laid
	A.auto.hand = false; A.auto.steer = 0.0; for i in 90: A._drive(1.0 / 60.0)
	check.call(held < 0.5 and let_go > 3.0 and marked > 4 and absf(A.car_side) < 0.1, "a bend holds the road (%.1f m/s sideways), the handbrake lets the back out (%.1f), leaves %d tyre marks, and it grips again" % [held, let_go, marked])
	check.call(A.tyres.LIE > city.Y_ROAD + 0.0005 * 8.0 + 0.004, "tyre marks lie on top of the road, not under it")
	var side_on: Dictionary = A.add_ped(road + Vector2(1.8, 0.0), ""); c.global_position = Vector3(road.x, 0, road.y); A.car_h = 0.0; A.car_v = 0.5; A.car_side = 10.0; c.set_meta("wheel", 0.0); A.auto.throttle = 0.0
	check.call(A._dodge(side_on, side_on.node, 0.01), "a car sliding at you sideways is still a car coming at you")
	side_on.dodge_t = 0.0; side_on.node.global_position = Vector3(road.x + 1.8, 0, road.y); A.car_side = 10.0; A._drive(1.0 / 60.0); check.call(side_on.dead, "and it runs you over")
	A.auto.erase("hand"); A.car_side = 0.0
	A.auto.erase("throttle"); A.auto.erase("steer")
	check.call(not swam and gone > 1.0 and gone < 20.0, "the shore stops a car: no driving on water (%.1f m, then the edge)" % gone)
	if A.car: A.use(true)
	A.wanted = stars; A.cars.erase(c); c.free(); player.global_position = p0

## Guns and crashes: rounds stop at walls and hit cars, crashes dent both cars, a burning car blows up, wrecks stay put.
func _qa_damage(check: Callable) -> void:
	var A: Node3D = action; var D: Node3D = A.D; var T: Node3D = A.traffic; T.clear()
	var me: Vector2 = A.here(); var dir: Vector2 = A.street_dir(me)
	var far: Vector2 = me + dir * 30.0
	for k in 12:  # a stretch of open street 30 m out
		if not city.blocked(far) and not city.blocked(far + dir * 14.0): break
		far = me + dir * (30.0 + k * 6.0)
	var a: Node3D = A.add_car(far, dir); a.global_position = Vector3(far.x, 0, far.y); a.rotation.y = atan2(-dir.x, -dir.y)
	var b: Node3D = A.add_car(far + dir * 9.0, dir); b.global_position = Vector3(far.x + dir.x * 9.0, 0, far.y + dir.y * 9.0); b.rotation.y = a.rotation.y
	# 1. a round along the street from behind car a hits a's back, not the far car or the road
	var eye := a.global_position + Vector3(-dir.x * 12.0, 1.0, -dir.y * 12.0)
	var r: Dictionary = A.shot_ray(eye, Vector3(dir.x, 0, dir.y), 60.0)
	check.call(r.kind == "car" and r.get("car") == a and absf(eye.distance_to(r.at) - (12.0 - D.half(a).z)) < 0.4, "a round stops at the first car's bumper (%s at %.1f m)" % [r.kind, eye.distance_to(r.at)])
	# 2. rounds stop at walls: aim at the nearest building face
	var wall_hit := false; var wall_d := 0.0
	for k in 16:
		var ang := k * TAU / 16.0; var wd := Vector2(cos(ang), sin(ang)); var d := 4.0
		while d < 60.0 and not city.blocked(me + wd * d): d += 1.0
		if d < 60.0:
			var w: Dictionary = A.shot_ray(Vector3(me.x, 3.0, me.y), Vector3(wd.x, 0, wd.y), 90.0)
			wall_hit = w.kind == "world" and Vector2(w.at.x, w.at.z).distance_to(me) < d + 3.0; wall_d = Vector2(w.at.x, w.at.z).distance_to(me)
			break
	check.call(wall_hit, "rounds stop at the building, they don't go through it (%.0f m)" % wall_d)
	# 3. a 30-point hit dents the body and scuffs it
	var dent: float = D.dent(a, a.global_position + Vector3(dir.x * 2.2, 0.8, dir.y * 2.2), Vector3(-dir.x, 0, -dir.y), 0.15)
	D.hit(a, a.global_position + Vector3(0, 0.8, 0), Vector3.DOWN, 30.0)
	check.call(dent > 0.08 and absf(D.hp(a) - 70.0) < 0.1, "a crash dents the body %.0f cm, hp 100 -> %.0f" % [dent * 100.0, D.hp(a)])
	# 4. drive into car b at 20 m/s: both crumple, b gets knocked down the street
	# clear the lane: walkers and parked cars move on real frames between QA steps, and one in the way took the hit instead (a flaky fail on main)
	var mid := Vector3(far.x + dir.x * 4.5, 0, far.y + dir.y * 4.5)
	for c in A.cars.duplicate():  # moved out of the world first: queue_free waits for the frame end and the drive below is synchronous
		if c != a and c != b and is_instance_valid(c) and c.global_position.distance_to(mid) < 20.0: A.cars.erase(c); c.global_position.y = -200.0; c.queue_free()
	for p in A.peds.duplicate():
		if p.node.global_position.distance_to(mid) < 20.0: A.peds.erase(p); p.node.global_position.y = -200.0; p.node.queue_free()
	for tc in A.traffic.cars.duplicate():  # moving traffic too: it took the hit on the web build (2026-12-30, hp 56 and 100, slid 0 m)
		if tc.node != b and tc.node.global_position.distance_to(mid) < 20.0: A.traffic.cars.erase(tc); tc.node.global_position.y = -200.0; tc.node.queue_free()
	for k in A.cops.duplicate():
		if k.node.global_position.distance_to(mid) < 20.0: A.cops.erase(k); k.node.global_position.y = -200.0; k.node.queue_free()
	var b0 := b.global_position; var hp_a: float = D.hp(a)
	A.car = a; A.car_h = a.rotation.y; A.car_v = 20.0; A.auto.throttle = 1.0; A.auto.steer = 0.0
	for k in 40: A._drive(1.0 / 60.0); D.tick(1.0 / 60.0)
	for k in 60: D.tick(1.0 / 60.0)
	A.auto.erase("throttle"); A.auto.erase("steer")
	check.call(D.hp(b) < 100.0 and D.hp(a) < hp_a and b.global_position.distance_to(b0) > 2.0, "a 20 m/s crash: both cars crumple (hp %.0f and %.0f), the other one slides %.0f m" % [D.hp(a), D.hp(b), b.global_position.distance_to(b0)])
	A.car = null; A.car_v = 0.0
	# 5. weight: square on, the speed is shared and nothing spins; on the corner the car turns; a van gives way less; one knocks into the next
	D.loose.clear(); var made := []
	for i in 4:
		var m := Node3D.new(); add_child(m); m.global_position = Vector3(0, -300, -4.4 * i if i < 3 else 60.0); made.append(m)
	made[3].set_meta("kind", "van"); made[3].global_position.z = -4.4
	var kn: Callable = func(target: Node3D, off: float) -> Dictionary: D.loose.clear(); var o: Dictionary = D.collide(made[0], Vector2(0, -20), target, Vector2.ZERO, Vector2(off, -2.2)); o.b = D.loose[0].duplicate(); return o
	var square: Dictionary = kn.call(made[1], 0.0); var corner: Dictionary = kn.call(made[1], 0.9); var heavy: Dictionary = kn.call(made[3], 0.0)
	check.call(absf(square.v.y + square.b.v.y + 20.0) < 0.1 and absf(square.b.spin) < 0.01 and square.b.v.y < -10.0, "a square hit shares the speed (20 becomes %.1f and %.1f m/s) and spins nothing" % [-square.v.y, -square.b.v.y])
	check.call(absf(corner.b.spin) > 0.5 and absf(heavy.b.v.y) < absf(square.b.v.y) - 1.0, "a hit on the corner spins the car (%.1f rad/s), and a van moves less than a sedan (%.1f against %.1f m/s)" % [corner.b.spin, -heavy.b.v.y, -square.b.v.y])
	for m: Node3D in made: D.loose.clear(); m.queue_free()
	var o0: Vector2 = A.here(); var pile := []   # four cars dropped on the same few metres: they end up side by side, not inside each other
	for k in 4: var pc: Node3D = A.add_car(o0 + Vector2(k * 0.8, k * 1.1), Vector2.from_angle(k * 0.7), "sedan", 0.0); pile.append(pc)
	var tight: int = 0; for k in 30: D.tick(1.0 / 60.0)
	for i in 4: for j in range(i + 1, 4): if D.apart(pile[i], pile[j]).length() > 0.1: tight += 1
	check.call(tight == 0, "no car sits inside another (%d pairs left touching%s)" % [tight, "" if tight == 0 else ", at %s, wall %s, %s" % [o0, city.blocked(o0), pile.map(func(q: Node3D) -> Vector3: return q.global_position)]])
	for m: Node3D in pile: A.cars.erase(m); m.queue_free()
	var same: bool = true
	for k in 6: var pw: Dictionary = A.add_ped(o0 + Vector2(3 + k, 3), "cop"); same = same and String(pw.node.scene_file_path) == A.PEDS[A.who(1)]; A.peds.erase(pw); pw.node.queue_free()
	check.call(same, "every police officer is built as an officer, never a random walker")
	var kids0: int = D.get_child_count(); D._ball(Vector3(o0.x, 1.0, o0.y)); var ball: CPUParticles3D = D.get_child(kids0); check.call(ball.mesh.size.x * ball.scale_amount_min + ball.emission_sphere_radius * 2.0 > 4.3, "an explosion's fireball is bigger than the car it comes from")
	var tcs: Array = A.traffic.cars.filter(func(t): return is_instance_valid(t.node))
	var smooth_ok: bool = ProjectSettings.get_setting("physics/common/physics_interpolation", false) and player.is_physics_interpolated() and not player.cam_pivot.is_physics_interpolated() and a.is_physics_interpolated() and (tcs.is_empty() or tcs[0].node.is_physics_interpolated())
	var was_driving: bool = player.driving; player.driving = true; player.drive_car = a; player.drive_v = 20.0; player.drive_st = 0.0; player.look_t = 2.0; player.cine_t = 0.0
	player.yaw = a.rotation.y + 1.0; for k in 30: player._process(1.0 / 60.0)
	var off: float = absf(angle_difference(player.yaw, a.rotation.y)); player.driving = was_driving; player.drive_car = null
	check.call(smooth_ok and off < 0.6, "driving is smooth: hero, cars and cruisers are drawn between physics ticks, the camera moves per frame and swings in behind the car (%.2f rad off after 0.5 s)" % off)
	# a drive-by: with the gun up the view holds its angle to the car, and a round from the seat hits the car ahead, not your own
	var touch0: bool = Engine.has_meta("touch"); Engine.set_meta("touch", true)  # QA never captures the mouse; touch stands in for it
	player.driving = true; player.drive_car = a; player.look_t = 2.0; player.aim_t = 2.0; player.yaw = a.rotation.y + 1.2
	for k in 60: player._process(1.0 / 60.0)
	var held: float = absf(angle_difference(player.yaw, a.rotation.y)); var up: bool = player.driveby and not player.aiming
	A.car = a; var hp_b: float = D.hp(b); var hp_own: float = D.hp(a); var cam_at: Vector3 = player.cam.position
	player.cam.global_position = a.global_position + Vector3(0, 2.6, 0); A.auto.aim = b.global_position + Vector3(0, 0.8, 0)
	A.ammo = A.mag(); A.cool = 0.0; A.reload_t = 0.0; A.shoot()
	check.call(up and held > 1.1 and D.hp(b) < hp_b and D.hp(a) == hp_own, "a drive-by: the view stays out the side (%.2f rad), and the round hits the other car (hp %.0f -> %.0f)" % [held, hp_b, D.hp(b)])
	# a van on your tail, between the chase camera and your car, doesn't soak up the rounds you fire ahead
	A.auto.erase("aim"); b.set_meta("hp", hp_b)
	var cam_rot: Vector3 = player.cam.rotation; var ahead: Vector3 = b.global_position - a.global_position; ahead.y = 0.0; ahead = ahead.normalized()
	var tail: Node3D = A.add_car(far, Vector2(ahead.x, ahead.z), "van"); tail.global_position = a.global_position - ahead * 6.0
	player.cam.global_position = a.global_position - ahead * 9.5 + Vector3(0, 2.2, 0); player.cam.look_at(b.global_position + Vector3(0, 0.8, 0))
	var blocked_view: bool = A.shot_ray(player.cam.global_position, -player.cam.global_transform.basis.z, 60.0).get("car") == tail
	A.ammo = A.mag(); A.cool = 0.0; A.reload_t = 0.0; A.shoot()
	check.call(blocked_view and D.hp(b) < hp_b and D.hp(tail) == 100.0, "a drive-by with a van on your tail: the round clears it and hits the car ahead (hp %.0f -> %.0f, van %.0f)" % [hp_b, D.hp(b), D.hp(tail)])
	A.cars.erase(tail); tail.free()
	A.car = null; player.cam.rotation = cam_rot; player.cam.position = cam_at; b.set_meta("hp", hp_b)
	if not touch0: Engine.remove_meta("touch")
	player.driving = was_driving; player.drive_car = null; player.aim_t = 0.0; player._process(0.0)
	# 5. keep hurting it: smoke, fire, then it blows up and stays a wreck nobody can drive
	D.hit(b, b.global_position + Vector3(0, 0.8, 0), Vector3.DOWN, 90.0)
	var lit: bool = b in D.burning and b.has_meta("fire")
	for k in 90: D.tick(1.0 / 15.0)
	check.call(lit and D.wrecked(b), "a burning car blows up and leaves a wreck")
	var cloud = b.get_meta("smoke", null)
	var soft: bool = cloud is CPUParticles3D and cloud.color_ramp.get_color(0).a == 0.0 and cloud.scale_amount_curve != null and cloud.color_ramp.sample(0.18).a <= 0.5
	check.call(soft, "wreck smoke fades in and swells as it rises, no solid black ball")
	var sane := true
	for mi in b.find_children("*", "MeshInstance3D", true, false):
		for k in (mi as MeshInstance3D).get_surface_override_material_count():
			var om = (mi as MeshInstance3D).get_surface_override_material(k)
			if om is StandardMaterial3D and (om.metallic < 0.0 or om.metallic > 1.0 or om.roughness < 0.0 or om.roughness > 1.0): sane = false
	check.call(sane, "a charred wreck keeps metallic and roughness in 0..1 (out of range, the light maths went NaN: a black disc on every explosion)")
	player.global_position = b.global_position + Vector3(2.0, 0.2, 0.0); var before = A.car; A.use()
	check.call(A.car != b, "you can't drive off in a wreck")
	if A.car: A.use()
	# 6. ammo: a magazine is 12; empty, it reloads in 1.3 s
	A.ammo = 1; A.cool = 0.0; A.reload_t = 0.0; A.shoot()
	check.call(A.ammo == 0 and A.reload_t > 0.0, "the 12-round magazine runs dry and reloads")
	A.reload_t = 0.0; A.ammo = A.mag()
	for n in [a, b]: A.cars.erase(n); n.queue_free()
	D.clear(); A.wanted = 0; health = 100.0; player.global_position = Vector3(me.x, 0.2, me.y)

## --demo --crash: a 25 s show reel for the damage model. Drive into a parked car, back off, get out and empty the
## magazine into it until it burns and blows up.
## 4.0 reel (--shops): the gun store counter, buying an SMG, armour and a shotgun, holding up a 24/7, then a
## beat-up car with 2 stars driven into the respray. Cops are held off so the beats play out. About 45 s.
func _shops_demo(dt: float, check: Callable) -> void:
	var A: Node3D = action; var S: Node3D = shops; var t := demo_t
	A.cop_t = 999.0; A.block_t = 999.0
	var beat := func(n: int) -> bool:
		if int(get_meta("sb", 0)) >= n: return false
		set_meta("sb", n); return true
	var face := func(at: Vector2, frm: Vector2):
		var d := at - frm; player.yaw = atan2(-d.x, -d.y); player.pitch = -0.2  # the camera behind him, looking at the spot (yaw 0 faces north, -z)
	if beat.call(1):
		cash = 2600; var dir: Vector2 = (S.gun_at - city.open_spot(S.gun_at + Vector2(0, 8))).normalized()
		var from: Vector2 = S.gun_at - Vector2(0, 4); player.global_position = Vector3(from.x, 0.3, from.y); face.call(S.gun_at, from); mark("gun_store")
	if t > 2.0 and beat.call(2): player.global_position = Vector3(S.gun_at.x, 0.3, S.gun_at.y)
	if t > 4.0 and beat.call(3): S.buy(0)
	if t > 6.0 and beat.call(4): S.buy(5)
	if t > 8.0 and beat.call(5):
		S.buy(1); check.call(A.owned.has("smg") and A.owned.has("shotgun") and armour == 100.0 and cash == 1550, "Hollow Point Arms: SMG, shotgun and armour bought ($%d left)" % cash)
	if t > 10.0 and beat.call(6):
		var st: Dictionary = S.stores[0]; var at: Vector2 = st.at; var from: Vector2 = at - Vector2(0, 4)
		player.global_position = Vector3(from.x, 0.3, from.y); face.call(at, from); mark("store")
	if t > 12.0 and beat.call(7):
		var at: Vector2 = S.stores[0].at; player.global_position = Vector3(at.x, 0.3, at.y); set_meta("c_rob", cash); S.go_in(); player.global_position = Vector3(at.x, S.ROOM_Y + 0.05, at.y + 0.6); player.yaw = 0.0; player.demo_aim = true; var tried: bool = S.try_rob(); print("stick-up: started=%s inside=%s stars=%d" % [tried, S.inside, A.wanted])
	if t > 14.5 and get_meta("grabs", 0) < 8 and t > 14.5 + 0.8 * float(get_meta("grabs", 0)) and S.inside != "":
		var behind: Vector2 = S.door + Vector2(1.2, -2.2)
		player.global_position = Vector3(behind.x, S.ROOM_Y + 0.05, behind.y); player.demo_aim = false
		S.grab(); set_meta("grabs", int(get_meta("grabs", 0)) + 1)
	if t > 22.0 and beat.call(8):
		player.demo_aim = false
		if S.inside != "": S.leave()
		check.call(S.robbing.is_empty() and cash > int(get_meta("c_rob")) and A.wanted >= 2, "held up the 24/7: +$%d, %d stars" % [cash - int(get_meta("c_rob")), A.wanted])
		for c in A.cops: c.node.queue_free()
		A.cops.clear(); A.blocks.clear()
		var start: Vector2 = S.spray_at - S.spray_dir * 30.0
		var c: Node3D = A.add_car(start, S.spray_dir); c.global_position = Vector3(start.x, 0, start.y); c.rotation.y = atan2(-S.spray_dir.x, -S.spray_dir.y)
		A.D.own_scale = 1.0; A.D.hit(c, c.global_position + Vector3(0.9, 0.8, -1.0), Vector3(-1, 0, 0), 55.0)
		var side: Vector2 = start + S.spray_dir.orthogonal() * 2.2
		player.global_position = Vector3(side.x, 0.3, side.y); A.use(); set_meta("bay_car", c); set_meta("sp0", S.sprays); mark("respray_drive")
	if has_meta("bay_car") and not has_meta("sprayed") and A.car:
		var cp: Vector3 = A.car.global_position; var d: Vector2 = S.spray_at - Vector2(cp.x, cp.z)
		var off := angle_difference(A.car_h, atan2(-d.x, -d.y))
		A.auto.steer = clampf(off * 2.5, -1.0, 1.0)
		var dl := d.length()  # cruise in, crawl the last 9 m, stop on the pad
		A.auto.throttle = (0.6 if A.car_v < 7.0 else 0.0) if dl > 9.0 else ((0.35 if A.car_v < 2.5 else (-1.0 if A.car_v > 4.0 else 0.0)) if dl > 1.2 else (-1.0 if A.car_v > 0.3 else 0.0))
		if S.sprays > int(get_meta("sp0")):
			set_meta("sprayed", t); A.auto.throttle = 0.0; A.auto.steer = 0.0
			var c: Node3D = get_meta("bay_car")
			check.call(A.wanted == 0 and A.D.hp(c) == 100.0, "drove into the respray: fixed, new paint, stars gone")
	# then on foot at a GASTOWN GAS: shoot a pump, both go up
	var ts: float = float(get_meta("sprayed", 99.0)); var g: Dictionary = S.gas[0] if not S.gas.is_empty() else {}
	if not g.is_empty() and t > ts + 3.0 and beat.call(9):
		if A.car: A.use()
	if not g.is_empty() and t > ts + 5.0 and beat.call(10):
		var pc: Vector3 = g.pumps[0].at; var p2 := Vector2(pc.x, pc.z); var from: Vector2 = g.at - g.out * 7.0 + g.out.orthogonal() * 6.0
		player.global_position = Vector3(from.x, 0.3, from.y); face.call(p2, from); set_meta("pb0", S.pumps_blown); mark("gas_station")
	if not g.is_empty() and t > ts + 7.0 and beat.call(11): A.auto.aim = g.pumps[0].at; A.auto.shoot = true
	if not g.is_empty() and t > ts + 8.5 and beat.call(12):
		A.auto.erase("shoot"); A.auto.erase("aim")
		check.call(S.pumps_blown >= int(get_meta("pb0", 0)) + 2, "shot a gas pump: both pumps went up")
	if not S.threads.is_empty() and t > ts + 10.0 and beat.call(13):  # then a new cap at RAIN CITY THREADS
		var ct: Vector2 = S.threads[0]; var from: Vector2 = ct + (city.open_spot(ct) - ct).normalized() * 3.0
		player.global_position = Vector3(from.x, 0.3, from.y); face.call(ct, from); mark("threads")
	if not S.threads.is_empty() and t > ts + 11.5 and beat.call(14): player.global_position = Vector3(S.threads[0].x, 0.3, S.threads[0].y)
	if not S.threads.is_empty() and t > ts + 13.0 and beat.call(15):
		cash = maxi(cash, 60); S.dress(3)
		check.call(str(outfits.get(who, "")) == "#b3122e" and not player.model.find_children("Hat", "", true, false).is_empty(), "bought a red snapback at THREADS")
	if not S.threads.is_empty() and t > ts + 14.0 and beat.call(16):  # step out and turn round: the new cap, face on
		var ct: Vector2 = S.threads[0]; var out2: Vector2 = ct + (city.open_spot(ct) - ct).normalized() * 3.0
		player.global_position = Vector3(out2.x, 0.3, out2.y); face.call(out2 + (out2 - ct), out2); Input.action_press("look_back"); player.arm_len = 2.2; player.pitch = -0.1
	if t > 70.0 or (has_meta("sprayed") and t > ts + (17.0 if not g.is_empty() else 4.0)):
		check.call(has_meta("sprayed"), "the respray happened")
		print("QA ", "FAILED" if has_meta("failed") else "ALL PASS"); get_tree().quit(1 if has_meta("failed") else 0)

## The --life reel: each street scene from a few metres off (9 s each), then a shot in the air, a witness and a star.
func _life_demo(dt: float, check: Callable) -> void:
	var A: Node3D = action; var L: Node3D = A.folk; var k: int = get_meta("life_demo"); var t: float = float(get_meta("life_t", 99.0)) + dt
	var look: Vector3 = get_meta("life_at", Vector3.ZERO)
	if k < L.SCENES.size() or (k == L.SCENES.size() and t < 9.0):
		if t > 9.0:
			if L.stage(L.SCENES[k]):
				var d: Vector2 = A.street_dir(L.scene.at); var at: Vector2 = L.scene.at; look = Vector3(at.x, 1.3, at.y); var best := at - d * 8.0
				for a in 24:  # stand where nothing is in the way
					var q: Vector2 = at + Vector2.from_angle(a * TAU / 24.0) * 7.0
					if not city.blocked(q) and not A.in_car(q) and A.sees(Vector3(q.x, 0, q.y), look) and city.road_dist(q, 6.0) < 5.0: best = q; break
				player.global_position = Vector3(best.x, 0.3, best.y); player.velocity = Vector3.ZERO; t = 0.0; set_meta("life_at", look); mark("life_" + L.SCENES[k]); set_meta("life_demo", k + 1); set_meta("life_tries", 0)
			else:
				set_meta("life_tries", int(get_meta("life_tries", 0)) + 1)
				if get_meta("life_tries") > 60: check.call(false, "no room to stage " + L.SCENES[k]); set_meta("life_demo", k + 1)
	elif not has_meta("life_call"):
		L._wrap(); set_meta("life_call", true); t = 0.0; A.wanted = 0
		var me: Vector2 = A.here(); var d2: Vector2 = A.street_dir(me); var w: Dictionary = A.add_ped(me + d2 * 9.0); look = w.node.global_position + Vector3(0, 1.3, 0); set_meta("life_at", look)
		L.seen(1, player.global_position); L.post("kill")
	elif t > 10.0:
		check.call(A.wanted >= 1, "the witness got through: %d star" % A.wanted); print("QA ", "FAILED" if has_meta("failed") else "ALL PASS"); get_tree().quit(1 if has_meta("failed") else 0)
	set_meta("life_t", t)
	var to := look - player.global_position; player.yaw = atan2(-to.x, -to.z) + 0.22; player.pitch = -0.12

func _crash_demo(dt: float, check: Callable) -> void:
	var A: Node3D = action; var D: Node3D = A.D; var T: Node3D = A.traffic; var t := demo_t
	if not has_meta("x"):
		var me: Vector2 = A.here(); var bd := INF
		for q in city.road_points_near(A.here(), 40.0):  # stage it in the road, not on the sidewalk
			if q.distance_to(A.here()) < bd: bd = q.distance_to(A.here()); me = q
		var dir: Vector2 = A.street_dir(me)
		if city.blocked(me + dir * 40.0): dir = -dir
		player.global_position = Vector3(me.x, 0.2, me.y); A.banner_t = 0.0
		var mine: Node3D = A.add_car(me, dir); mine.global_position = Vector3(me.x, 0, me.y); mine.rotation.y = atan2(-dir.x, -dir.y)
		var x: Node3D = A.add_car(me + dir * 42.0, dir, "taxi"); x.global_position = Vector3(me.x + dir.x * 42.0, 0, me.y + dir.y * 42.0); x.rotation.y = mine.rotation.y + 0.35
		for c in A.cars.duplicate():  # the old mission car is parked right here too; get it out of the way
			if c != mine and c != x and c.global_position.distance_to(mine.global_position) < 8.0: A.cars.erase(c); c.queue_free()
		for tc in T.cars.duplicate():  # and clear the run up to the taxi: traffic in between took the hit instead (2026-12-10)
			if Vector2(tc.node.global_position.x, tc.node.global_position.z).distance_to(me + dir * 21.0) < 30.0: tc.node.queue_free(); T.cars.erase(tc)
		A.use(); set_meta("x", x); set_meta("mine", mine)
		player.yaw = mine.rotation.y; player.pitch = -0.18
	var x: Node3D = get_meta("x"); var mine: Node3D = get_meta("mine")
	if (D.hp(x) < 100.0 or D.hp(mine) < 100.0) and not has_meta("hit_t"): set_meta("hit_t", t)  # whatever he hit, he gets out and goes for the taxi
	var ht: float = get_meta("hit_t", 99.0)
	if t < ht and t < 6.0: A.auto.throttle = 1.0; A.auto.steer = 0.0
	elif t < ht + 1.4: A.auto.throttle = 0.0
	elif t < ht + 1.5:
		if A.car: A.auto.use = true
	elif not D.wrecked(x) and t < 24.0:
		var c := x.global_position + Vector3(0, 0.9, 0); var d := c - player.global_position; d.y = 0.0
		player.yaw = rotate_toward(player.yaw, atan2(-d.x, -d.z) + (0.3 if has_meta("close") else 0.0), 3.0 * dt); player.pitch = lerpf(player.pitch, -0.2, 2.0 * dt)  # aim over his shoulder: the taxi sits right of him
		if d.length() > 9.0 and not has_meta("close"): Input.action_press("forward")  # walk up to it
		else:
			Input.action_release("forward"); set_meta("close", true)
			A.auto.aim = c; A.auto.shoot = true
	else: A.auto.erase("shoot"); Input.action_release("forward")
	if t > 30.0:
		check.call(D.hp(mine) < 100.0, "your car took the crash (hp %.0f)" % D.hp(mine))
		check.call(D.wrecked(x), "the taxi burned and blew up")
		print("QA ", "FAILED" if has_meta("failed") else "ALL PASS")
		get_tree().quit(1 if has_meta("failed") else 0)

## Police with teeth and a busier street: cruisers scale with stars, roadblocks at 4, cops and targets shoot back,
## stars only fade once you're clear; signals, hydrants and walkers in different clothes.
## An officer gets out of a stopped cruiser, comes to your parked car, pulls you out and books you; at three stars they shoot.
## Auto drive with a car parked dead ahead: it has to back up and go round, not sit there.
func _qa_go_round(check: Callable) -> void:
	var A: Node3D = action; var p0 := player.global_position; var car0: Node3D = A.car; var h0: float = A.car_h; var way0: Vector2 = map.waypoint; var routes := 0; var got := false
	for q: Vector2 in city.road_points_near(A.here(), 400.0):
		var dir: Vector2 = A.street_dir(q); var ok := true
		for i in range(-8, 46, 3): ok = ok and city.road_dist(q + dir * i, 6.0) < 1.5 and not A.in_car(q + dir * i)
		if not ok: continue
		routes += 1; var mine: Node3D = A.add_car(q, dir, "sedan"); var stuck: Node3D = A.add_car(q + dir * 7.0, dir, "sedan")
		A.car = mine; A.car_h = atan2(-dir.x, -dir.y); A.car_v = 0.0; player.global_position = mine.global_position
		var line := PackedVector2Array(); for i in 13: line.append(q + dir * 5.0 * i)
		map.route = line; A.autopilot = true   # the route laid by hand: straight past the other car
		for i in 1200:
			if not A.autopilot: break
			A._autopilot(0.03); A._drive(0.03); player.global_position = mine.global_position
		got = (Vector2(mine.global_position.x, mine.global_position.z) - q).dot(dir) > 14.0
		A.autopilot = false; A.auto.erase("throttle"); A.auto.erase("steer"); for c in [mine, stuck]: A.cars.erase(c); c.queue_free()
		break
	check.call(routes == 0 or got, "auto drive goes round a parked car" + ("" if routes else " (no straight street here)"))
	A.car = car0; A.car_h = h0; A.car_v = 0.0; player.global_position = p0; map.waypoint = way0; map.update_route()

func _qa_officers(check: Callable) -> void:
	var A: Node3D = action; var p0 := player.global_position; var c0 := cash; var car0: Node3D = A.car
	A.car = null; for c in A.cops: c.node.queue_free()
	A.cops.clear(); A.wanted = 2; A.cop_t = 999.0
	for q: Vector2 in city.road_points_near(A.here(), 60.0): player.global_position = Vector3(q.x, 0, q.y); break  # out in the road, whatever ran before
	var me: Vector2 = A.here(); var dir: Vector2 = A.street_dir(me)
	var cr: Dictionary = A._cruiser(me + dir * 9.0); A.cops.append(cr); A._officers(0.05); var o = cr.get("officer")
	check.call(o != null and o.role == "cop", "an officer gets out of a stopped cruiser")
	if o != null:
		o.node.global_position = cr.node.global_position + (cr.node.global_position - player.global_position).normalized() * 1.5  # the worst start: behind their own car
		var far: float = o.node.global_position.distance_to(player.global_position)
		for i in 300:  # hold the heat at two stars: a passer-by phoning it in mid-run made him open fire instead, and this failed one run in four
			if A.wanted == 0 or not A.peds.has(o) or not is_instance_valid(o.node): break
			A.wanted = 2; player.punch_t = 0.0; A._officer(o, o.node, 0.05)
		check.call(A.wanted == 0 and A.cops.is_empty(), "he runs %.0f m to you and books you%s" % [far, "" if A.wanted == 0 else " (still %d stars, %.1f m off)" % [A.wanted, o.node.global_position.distance_to(player.global_position) if is_instance_valid(o.node) else -1.0]])
	player.global_position = Vector3(me.x, 0, me.y); A.wanted = 3; A.cop_t = 999.0  # back in the road: the booking took you to the station
	var cr2: Dictionary = A._cruiser(me + dir * 9.0); A.cops.append(cr2); A._officers(0.05); var o2 = cr2.get("officer"); var s0: int = A.shots_at_hero
	if o2 != null: for i in 80: A._officer(o2, o2.node, 0.05)
	check.call(o2 != null and A.shots_at_hero > s0, "at three stars officers on foot shoot (%d)" % (A.shots_at_hero - s0))
	player.global_position = p0
	for c in A.cops: c.node.queue_free()
	A.cops.clear(); for q in A.peds.duplicate(): if q.role == "cop": A.peds.erase(q); q.node.queue_free()
	A.wanted = 0; A.heat = 0; A.cop_t = 0.0; A.car = car0; player.global_position = p0; health = 100.0; cash = c0

func _qa_police(check: Callable) -> void:
	_qa_officers(check)
	var A: Node3D = action; var D: Node3D = A.D
	check.call(props.signals > 50 and props.hydrants > 50, "street furniture: %d signal poles, %d hydrants" % [props.signals, props.hydrants])
	check.call(city.crosswalks > 300 and city.corners.size() > 300 and city.stops.size() > 50 and props.kit_n > 2000, "streets are finished: %d crosswalks, %d junctions with rounded kerbs, %d stop signs, %d benches, bins, racks and meters" % [city.crosswalks, city.corners.size(), city.stops.size(), props.kit_n])
	check.call(city.paved(Vector2(-83, 190)) and not city.paved(Vector2(-2600, -1600)), "the ground between shops is paved, Stanley Park's is not")
	var hk: Vector2i = city._key(action.here().x, action.here().y, city.CHUNK)
	for i in 9: city._footing(hk)  # one a frame in play
	check.call(city._feet.size() > 0 and city._feet.size() <= 9 and city._feet.keys().all(func(k): return maxi(absi(k.x - hk.x), absi(k.y - hk.y)) <= 1), "walls near you stand on their own shade (%d pieces)" % city._feet.size())
	var dressed := 0
	for p in A.peds:
		var mi = p.node.find_children("*", "MeshInstance3D", true, false)
		if mi.size() > 0 and mi[0].get_surface_override_material(0) is ShaderMaterial: dressed += 1
	check.call(A.peds.size() > 0 and dressed == A.peds.size(), "every walker gets their own top colour (%d of %d)" % [dressed, A.peds.size()])
	var near: Array = A.peds.filter(func(p): return not p.dead and p.role == "")
	if near.size() > 0:  # a scare near walkers: each one runs, films or freezes, and stops moving normally for a few seconds
		var at: Vector3 = near[0].node.global_position
		A.react(at, 30.0, 1.0)
		var reacted: int = near.filter(func(p): return p.node.global_position.distance_to(at) < 30.0 and p.get("react_t", 0.0) > 0.0).size()
		var inside: int = near.filter(func(p): return p.node.global_position.distance_to(at) < 30.0).size()
		check.call(reacted > 0 and reacted <= inside, "walkers react to trouble: %d of %d nearby run, film or freeze" % [reacted, inside])
		for p in near: p.react_t = 0.0; p.speed = 1.3
	A.wanted = 4; A.cop_t = 0.0
	for k in 120: A.book_t = 0.0; A._police(0.1)  # (no booking: the cruisers park right next to you)
	check.call(A.cops.size() == 4, "4 stars: 4 cruisers (%d)" % A.cops.size())
	check.call(A.cops.any(func(c): return int(c.node.get_meta("plate", 0)) == 1), "at 4 stars the cruisers are armoured")
	var harder := true
	for k in range(3, 6): harder = harder and A.HEAT[k].cars > A.HEAT[k - 1].cars and A.HEAT[k].acc > A.HEAT[k - 1].acc and A.HEAT[k].dmg > A.HEAT[k - 1].dmg and (k == 3 or A.HEAT[k].gap < A.HEAT[k - 1].gap)
	check.call(harder, "every star past 2 brings more cruisers that shoot straighter, harder and faster")
	var me: Vector2 = A.here(); var dir: Vector2 = A.street_dir(me)
	var tc: Node3D = A.add_car(me, dir); A.car = tc
	var was: Vector3 = A.hero().global_position; var spots: Array = [me] + city.road_points_near(me, 250.0)
	for i in range(0, spots.size(), maxi(1, spots.size() / 40)):  # where earlier steps leave the hero varies run to run, and at a dead end there's no road ahead to block (a flaky 0): try streets nearby
		A.hero().global_position = Vector3(spots[i].x, was.y, spots[i].y); var along: Vector2 = A.street_dir(spots[i])
		for d2 in [along, -along]:
			A.car_h = atan2(-d2.x, -d2.y); A.block_t = 0.0; A._roadblocks(0.1)
			if not A.blocks.is_empty(): break
		if not A.blocks.is_empty(): break
	A.hero().global_position = was
	check.call(A.blocks.size() == 2, "4 stars: a roadblock of 2 cruisers goes up ahead (%d)" % A.blocks.size())
	A.car = null; var beside: Vector3 = tc.global_position
	check.call(not _cine_clear(beside + Vector3(0, 1.0, 1.0), beside + Vector3(0, 1.0, 9.0)), "the trailer camera never sits inside a car")
	A.cars.erase(tc); tc.queue_free()
	var s0: int = A.shots_at_hero; var c0: Node3D = A.cops[0].node
	c0.global_position = player.global_position + Vector3(12, 0, 0)
	for k in 10: A.fire_at_hero(c0.global_position + Vector3(0, 1.4, 0), 0.3, 6.0)
	check.call(A.shots_at_hero > s0 or not get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(c0.global_position + Vector3(0, 1.4, 0), player.global_position + Vector3(0, 1.1, 0))).is_empty(), "cops shoot at you when they can see you (%d shots)" % (A.shots_at_hero - s0))
	for c in A.cops: c.node.queue_free()
	for b in A.blocks: A.cars.erase(b.node); b.node.queue_free()
	A.cops.clear(); A.blocks.clear()
	var stand: Vector2 = A.here() + dir * 8.0; var from_h: Vector3 = player.global_position + Vector3(0, 1.1, 0)
	for k in 16:  # they don't shoot through walls, and where the hero stands varies run to run: put the target where the two can see each other
		var q: Vector2 = A.here() + dir.rotated(TAU * k / 16.0) * 8.0
		var ray := PhysicsRayQueryParameters3D.create(Vector3(q.x, 1.35, q.y), from_h); ray.exclude = [player.get_rid()]; ray.collision_mask = 1; ray.hit_from_inside = true
		if not city.blocked(q) and get_world_3d().direct_space_state.intersect_ray(ray).is_empty(): stand = q; break
	var th: Dictionary = A.add_ped(stand, "thief"); var s1: int = A.shots_at_hero
	for k in 40: A._walk(0.1)
	check.call(A.shots_at_hero > s1, "mission targets shoot back (%d shots in 4 s)" % (A.shots_at_hero - s1))
	A.peds.erase(th); th.node.queue_free()
	A.wanted = 3; audio._score(10.0, "city"); var sc: Dictionary = audio.score
	check.call(sc.size() == 2 and sc.chase.playing and sc.chase.volume_db > -5.0 and sc.mission.volume_db < -60.0 and audio.radio.volume_db < -60.0, "3 stars: the chase song is up, and nothing plays over it")
	A.wanted = 1; A.wanted_t = 0.0; A.cop_t = 0.0
	for k in 44: A._police(0.5)
	check.call(A.wanted == 0, "with nobody chasing, a star fades in 20 s")
	# line of sight: a cruiser behind a building lets the stars count down, one in plain view holds them. Where the
	# steps above leave the hero varies (open ground some runs), so test from the first nearby road spot that has both.
	var home3: Vector3 = player.global_position; var hid := Vector2.INF; var vis := Vector2.INF; var spot := Vector2.INF
	var road_spots: Array = A.city.road_points_near(Vector2(home3.x, home3.z), 400.0)
	for sp in road_spots.slice(0, 60):
		var at2: Vector2 = sp; hid = Vector2.INF; vis = Vector2.INF
		for rr in [25.0, 35.0, 45.0, 54.0]:
			for k in 24:
				var q: Vector2 = at2 + Vector2.from_angle(k * TAU / 24.0) * rr
				if A.city.blocked(q): continue
				var in_view: bool = A.sees(Vector3(q.x, 0.0, q.y), Vector3(at2.x, 0.0, at2.y))
				if in_view and vis == Vector2.INF: vis = q
				if not in_view and hid == Vector2.INF: hid = q
		if hid != Vector2.INF and vis != Vector2.INF: spot = at2; break
	var los := []
	if spot != Vector2.INF:
		player.global_position = Vector3(spot.x, home3.y, spot.y)
		A.wanted = 2; A.cop_t = 99.0; A.cops.append(A._cruiser(hid))
		for q in [hid, vis]:
			var kc: Dictionary = A.cops[0]; kc.node.global_position = Vector3(q.x, 0.0, q.y); kc.v = 0.0
			A._police(0.05); los.append(A.searching)
		for c in A.cops: c.node.queue_free()
		A.cops.clear(); player.global_position = home3
	check.call(los == [true, false], "a cruiser round a building can't see you: the stars count down; in plain view they hold (%s, %d road spots)" % [str(los), road_spots.size()])
	A.wanted = 0; health = 100.0

## Missions written in plain lines (maker.gd).
func _qa_crowd(check: Callable) -> void:
	var A: Node3D = action
	check.call(A.busy_at(17.5) > A.busy_at(13.0) and A.busy_at(13.0) > A.busy_at(23.0) and A.busy_at(23.0) > A.busy_at(3.5) and is_equal_approx(A.busy_at(24.0), A.busy_at(0.0)), "rush hour is busy, 4 am is dead (%.2f, %.2f, %.2f)" % [A.busy_at(17.5), A.busy_at(13.0), A.busy_at(3.5)])
	var cam := get_viewport().get_camera_3d(); var f := -cam.global_basis.z; var at := Vector2(cam.global_position.x, cam.global_position.z); var d := Vector2(f.x, f.z).normalized()
	check.call(A._seen(at + d * 25.0, 60.0) and not A._seen(at - d * 25.0, 60.0) and not A._seen(at + d * 80.0, 60.0), "nobody turns up out of thin air in front of you")

func _qa_looks(check: Callable) -> void:  # the real mountains, lamps on every street, measured heights, the menu's pictures, HD
	if area == "downtown":
		var gr: float = props.height_at(from_latlon(Vector2(49.3865, -123.0760), area)); var sea: float = props.height_at(from_latlon(Vector2(49.3150, -123.2500), area))
		check.call(gr > 1000.0 and gr < 1400.0 and sea < 5.0, "Grouse Mountain stands where it should (%.0f m) and English Bay is at sea level (%.0f m)" % [gr, sea])
		var lamps := 0; var robson := Vector2(-100, 195)
		for k in props.lamp_at: for l: Vector2 in props.lamp_at[k]: if l.distance_to(robson) < 150.0: lamps += 1
		check.call(lamps >= 6, "Robson Street has its lamps (%d within 150 m)" % lamps)
	var lit := 0
	for q: Dictionary in action.peds: for v: VisualInstance3D in q.node.find_children("*", "MeshInstance3D", true, false): if v.layers & 2: lit += 1
	check.call(action.peds.is_empty() or lit > 0, "street lamps light the people under them (%d meshes)" % lit)
	var seen := {}
	for a: Dictionary in ui.ART: seen[a.tex] = ResourceLoader.exists(a.tex)
	check.call(web != null or (seen.size() == ui.ART.size() and false not in seen.values()), "every menu picture is there, and none is used twice (%d)" % seen.size())
	check.call(Pick.can_run_hd(16.0, true, false) and Pick.can_run_hd(32.0, false, true) and not Pick.can_run_hd(8.0, false, true) and not Pick.can_run_hd(16.0, false, false), "HD lighting starts on for strong computers only")

func _qa_maker(check: Callable) -> void:
	var A: Node3D = action; var M: Node = maker; A.end_mission(); A.wanted = 0
	if A.car: A.use(true)
	var stand: Vector2 = city.open_spot(Vector2(120.0, -60.0)); player.global_position = Vector3(stand.x, 0.2, stand.y); health = 100.0   # wherever the checks before left him
	for t in M.SAMPLES:
		var got: Dictionary = M.parse(M.SAMPLES[t]); var ok := true
		for k in got.def.places: ok = ok and absf(got.def.places[k][0]) < 4000.0 and absf(got.def.places[k][1]) < 4000.0
		check.call(got.errors.is_empty() and ok and got.def.steps.size() >= 4, "the sample mission %s reads (%d steps%s)" % [t, got.def.steps.size(), "" if got.errors.is_empty() else ", " + str(got.errors)])
	var every: Dictionary = M.parse(M.HELP.split("at night")[0]); var kinds: Array = every.def.steps.map(func(s): return s.type)
	check.call(every.errors.is_empty() and ["steal", "drive_to", "walk_to", "kill", "chase", "foot_chase", "pickup", "stars", "lose_stars", "hold"].all(func(k): return k in kinds), "every line the help shows works (%s)" % str(every.errors))
	check.call(M.find("Robson and Granville").distance_to(M.find("Granville station")) < 400.0 and M.find("Canada Place").distance_to(Vector2(552, -612)) < 150.0, "corners, stations and landmarks land where they are (Robson and Granville %s)" % M.find("Robson and Granville").round())
	var bad: Dictionary = M.parse("steal a car\ndrive to Canda Place\nfly to the moon")
	check.call(bad.errors.size() == 2 and "Line 2" in bad.errors[0] and "Canada Place" in bad.errors[0] and "Line 3" in bad.errors[1], "a line it can't read says which and why (%s)" % " ".join(bad.errors))
	check.call(M.slug("../../save") == "save" and M.parse("pays $999999\nsteal a car").def.reward == M.MAX_PAY, "a mission's name can't leave its folder, and pay is capped")
	var had: int = cash; var e: Array = M.play("title: QA\nMom: Hello.\nwait 1 second\nget 1 star\nlose the cops\npays $300\nending: Done.")
	for k in 60:  # to the "lose the cops" step: the star has landed and been counted. Counting ticks was one short when a step fell badly
		if A.step().get("type", "") != "lose_stars": A._mission(0.1)
	var starred: bool = A.wanted == 1
	for k in 40:  # likewise until it pays: the heat drops, the line plays, the money lands
		if not A.mission.get("passed", false): A.wanted = 0; A._mission(0.1)
	if not A.mission.get("passed", false): print("maker stuck on ", A.mission.get("id", "nothing"), " step ", A.step(), " hero ", A.here(), " spot ", A.mission.get("at", {}), " health ", health, " in car ", A.car != null)
	check.call(e.is_empty() and starred and A.mission.get("passed", false) and cash == had + 300 and not "QA" in str(A.done), "a mission you wrote plays start to finish and pays (%s, starred %s, passed %s, paid $%d)" % [str(e), starred, A.mission.get("passed", false), cash - had])
	M.stop(); A.end_mission(); A.wanted = 0; A.banner_t = 0.0; ui.hang_up()
	var was_mode: String = ui.mode; M.page(ui.clear); var eds: Array = ui.find_children("*", "TextEdit", true, false)
	check.call(eds.size() == 1 and ui.mode == "maker", "the mission page opens with an editor"); ui.clear(); ui.mode = was_mode

## Witnesses, street scenes and the feed (life.gd).
func _qa_life(check: Callable) -> void:
	var A: Node3D = action; var L: Node3D = A.folk; var home: Vector3 = player.global_position
	L.reset(); A.wanted = 0; A.heat = 0; A.end_mission()
	for p in A.peds.duplicate(): A.peds.erase(p); p.node.queue_free()
	var at := Vector2.INF; var by := Vector2.INF  # a street spot with room for a witness 12 m off in plain view
	for q: Vector2 in city.road_points_near(A.here(), 250.0):
		var d: Vector2 = A.street_dir(q)
		if not city.blocked(q) and not city.blocked(q + d * 12.0) and A.sees(Vector3(q.x, 0, q.y), Vector3(q.x + d.x * 12.0, 0, q.y + d.y * 12.0)):
			player.global_position = Vector3(q.x, home.y, q.y)
			if L._spot().is_empty(): continue  # and room for a street scene in sight
			at = q; by = q + d * 12.0; break
	player.global_position = Vector3(at.x, home.y, at.y); var here3: Vector3 = player.global_position
	L.seen(1, here3); for k in 80: L._call_tick(0.1)
	check.call(A.wanted == 0 and L.calling.is_empty(), "a crime nobody sees costs no stars")
	var w: Dictionary = A.add_ped(by); L.seen(1, here3)
	var ringing: bool = not L.calling.is_empty() and L.calling.p == w and A.wanted == 0 and w.node.get_node("Phone").visible
	for k in 30: L._call_tick(0.1)
	var held: bool = A.wanted == 0
	for k in 40: L._call_tick(0.1)
	check.call(ringing and held and A.wanted == 1 and L.calling.is_empty(), "a witness phones it in and the star lands when the call ends (%d)" % A.wanted)
	A.wanted = 0; L.seen(2, here3); w["bump_t"] = 0.6; L._call_tick(0.1); for k in 80: L._call_tick(0.1)
	check.call(A.wanted == 0 and w.speed > 4.0, "run into the caller and they drop the phone and run: no stars")
	A.wanted = 0; w.react_t = 0.0; w.bump_t = 0.0; L.seen(1, here3); A.kill(w, here3); L._call_tick(0.1)
	check.call(L.calling.is_empty() and A.wanted == 0, "a caller who goes down never finishes the call")
	A.heat = 0; var cop: Dictionary = A._cruiser(by); A.cops.append(cop); L.seen(1, here3)
	check.call(A.wanted == 1, "a cruiser that sees it needs no phone call")
	A.cops.clear(); cop.node.queue_free(); A.wanted = 0; A.heat = 0
	var ran := []; var spoke := 0
	for kind in L.SCENES:
		if not L.stage(kind): continue
		ran.append(kind); var n0: int = L.scene.cast.size()
		for k in 8: L._scene_tick(0.1)
		if not L.scene.is_empty() and L.scene.cast.any(func(p): return p.node.get_node_or_null("Say") != null): spoke += 1
		if kind == "snatch":
			var c0: int = cash; player.global_position = L.scene.thief.node.global_position; L._scene_tick(0.1)
			check.call(cash == c0 + 120 and not L.scene.has("thief"), "run down a purse snatcher and you get $120")
			player.global_position = here3
		L._wrap(); check.call(n0 >= 2 and A.peds.all(func(p): return p.role != "scene"), "%s: %d people, and they walk on after" % [kind, n0])
	check.call(ran.size() == L.SCENES.size() and spoke == ran.size(), "every street scene plays, with lines (%s)" % ", ".join(ran))
	L.feed.clear(); L._said.clear(); for k in L.POSTS: L.post(k); L.post(k)
	check.call(L.feed.size() == 12 and L.feed.all(func(f): return not "{" in f[1]), "people post about you (%s: %s)" % L.feed[0])
	L.feed.clear(); L.reset(); A.wanted = 0; A.banner_t = 0.0; player.global_position = home

# --- the Lower Mainland: one map per area, handed off at the edges ---------------------------------------

## Every area is its own map (godot/data, from tools/godot_data.py): the towns at real scale and Highway 1's corridor
## at half scale between them, all sharing one compass. Drive off the edge of a town and the corridor loads with you on
## the same spot, heading and speed; drive into a town's box on the corridor and that town loads. The handoff rides a
## small file across a scene reload.
var loot: Node3D
var area := "downtown"
var areas := {}

## GPS to another town: T on the big map cycles the towns, nearest first, then off. The line runs to the edge of this
## map toward it; drive off there and the handoff carries the choice into the next map, all the way in.
var gps_town := ""
var _gps_t := 0.0
func next_town() -> void:
	if areas.is_empty(): action._say("GPS OFF", ""); return  # no list of towns: nowhere to send you
	var me := to_latlon(action.here())
	var ks: Array = areas.keys().filter(func(k): return k != "corridor" and k != area)
	ks.sort_custom(func(a, b): return _km(me, a) < _km(me, b))
	var i := ks.find(gps_town)
	gps_town = ks[i + 1] if i + 1 < ks.size() else ""
	if gps_town == "": map.waypoint = Vector2.INF; action._say("GPS OFF", ""); return
	action._say("GPS: " + String(areas[gps_town].name).to_upper(), "%.0f km. Follow the line off the edge of town." % _km(me, gps_town))
	_town_gps(0.0, true)

func _km(ll: Vector2, town: String) -> float:
	var o: Array = areas[town].origin
	return Vector2((ll.x - float(o[0])) * 111.2, (ll.y - float(o[1])) * 72.6).length()

func _town_gps(dt: float, now := false) -> void:
	_gps_t -= dt
	if gps_town == "" or not areas.has(gps_town) or (_gps_t > 0.0 and not now): return
	_gps_t = 1.0
	if area == gps_town:
		map.waypoint = Vector2.ZERO  # into town: the middle of the map
		if action.here().length() < 150.0: action._say("ARRIVED", String(areas[gps_town].name)); gps_town = ""; map.waypoint = Vector2.INF
	else: map.waypoint = from_latlon(Vector2(areas[gps_town].origin[0], areas[gps_town].origin[1]), area)
	map.update_route()
var handoff := {}
var area_t := 0.0
var HANDOFF := "user://handoff.json"  # QA runs use their own file

var _web_areas := ""  # the browser's copy of data/areas.json (web.gd)

func _file_text(name: String) -> String:
	var path := "res://data/%s.json" % name
	if not FileAccess.file_exists(path): path = ProjectSettings.globalize_path("res://").path_join("../site/data/%s.json" % name)
	return FileAccess.get_file_as_string(path) if FileAccess.file_exists(path) else ""

## A map as the game plays it: its neighbours joined on, and the open strait off the corridor's west edge. `read` gets a
## neighbour's map by name. tools/web_maps.gd does this ahead of time for the browser.
func whole_map(name: String, d: Dictionary, read: Callable) -> void:
	# the export stops at 123.30 W: open strait beyond it, up to 49.31 N (short of Bowen Island) and clear of Galiano
	if name == "corridor": d.water.append([[-31000, -12950], [-23014, -12950], [-23014, 4184], [-31000, 4184]])
	if not name in JOINED: return
	var covered: Array = [JOINED[name].own]
	for j in JOINED[name].maps:
		var e: Dictionary = read.call(j.map)
		if not e.is_empty(): _join(d, e, covered, j.get("sea", [])); covered.append(j.box)

## The town maps the corridor's highway signs point at: [[name, spot in this map]].
func _towns() -> Array:
	var towns := []
	if area != "corridor": return towns
	for a2 in areas:
		if a2 == "corridor": continue
		var b2: Array = areas[a2].bounds; var c2 := Vector2((b2[0] + b2[2]) * 0.5, (b2[1] + b2[3]) * 0.5)
		var k2 := _proj(a2); towns.append([str(areas[a2].get("name", a2)), from_latlon(Vector2(k2[0] - c2.y / k2[3], k2[1] + c2.x / k2[2]), "corridor")])
	return towns

## Maps that load as part of a neighbour, one city with no handoff between them. Downtown's export stops at 123.165 W, halfway
## through Kitsilano; the kits map has the rest, out to 123.175 W. In the host map's metres: `own` is the box the host's
## export covers, `maps` join it in order, on any side. Each one's `box` is the ground it covers, reaching a few hundred
## metres into the maps before it so _inside() has no gap at the seam; `sea` (optional) is open water past every export
## (here English Bay, north of Kitsilano). List a map only once its JSON is in site/data.
const JOINED := {"downtown": {"own": [-3362.1, -3504.1, 3173.3, 3128.3], "maps": [
	{"map": "kits", "box": [-4088.3, 806.9, -2817.0, 2354.0],
		"sea": [[-4088.3, -3504.1], [-3362.1, -3504.1], [-3362.1, 806.9], [-4088.3, 806.9]]}]}}

func _covered(p: Vector2, boxes: Array, inset: float) -> bool:
	for b in boxes: if _in_box(p, b, inset): return true
	return false

## Adds map e to map d, in d's metres: only what lies wholly outside the `covered` boxes (anything that crosses into one
## is in d already).
func _join(d: Dictionary, e: Dictionary, covered: Array, sea: Array) -> void:
	var kx: float = cos(deg_to_rad(d.origin[0])) * 111320.0
	var k: float = kx / (cos(deg_to_rad(e.origin[0])) * 111320.0)
	var off := Vector2((e.origin[1] - d.origin[1]) * kx, (d.origin[0] - e.origin[0]) * 110540.0)
	var ends := {}  # d's road points near the seam, by half-metre cell: the GPS only joins streets whose points match exactly
	for r in d.roads:
		for q in r.p:
			if not _covered(Vector2(q[0], q[1]), covered, 50.0): ends[Vector2i(roundi(q[0] * 2.0), roundi(q[1] * 2.0))] = q
	var had := func(q: Array) -> bool: return _covered(Vector2(off.x + q[0] * k, off.y + q[1]), covered, 0.0)
	var move := func(q: Array) -> Array:
		var p := Vector2(off.x + q[0] * k, off.y + q[1])
		for ox in [-1, 0, 1]:
			for oz in [-1, 0, 1]:
				var s = ends.get(Vector2i(roundi(p.x * 2.0) + ox, roundi(p.y * 2.0) + oz))
				if s != null and p.distance_to(Vector2(s[0], s[1])) < 0.25: return s
		return [p.x, p.y]
	for layer in ["buildings", "roads", "parks", "lots", "woods", "fields"]:
		if not d.has(layer): d[layer] = []  # older exports have no lots, woods or fields
		for it in e.get(layer, []):
			var ring: Array = it.p if it is Dictionary else it
			if ring.any(had): continue
			ring = ring.map(move)
			if it is Dictionary: it.p = ring; d[layer].append(it)
			else: d[layer].append(ring)
	for q in e.get("pois", []):
		if not had.call(q): d.pois.append([off.x + q[0] * k, off.y + q[1], q[2], q[3]])
	# water comes in strips right across the map, so the covered boxes are cut out of it instead
	for src in e.get("water", []):
		var poly := PackedVector2Array()
		for q in src: poly.append(Vector2(off.x + q[0] * k, off.y + q[1]))
		var left := [poly]
		for b in covered:
			var box := PackedVector2Array([Vector2(b[0], b[1]), Vector2(b[2], b[1]), Vector2(b[2], b[3]), Vector2(b[0], b[3])])
			var cut := []
			for part in left: cut.append_array(Geometry2D.clip_polygons(part, box))
			left = cut
		for part in left:
			var ring := []
			for v in part: ring.append([v.x, v.y])
			d.water.append(ring)
	if not sea.is_empty(): d.water.append(sea)

func _pick_area() -> void:
	var af := "res://data/areas.json"
	if not FileAccess.file_exists(af): af = ProjectSettings.globalize_path("res://").path_join("data/areas.json")
	if not FileAccess.file_exists(af): af = ProjectSettings.globalize_path("res://").path_join("../site/data/areas.json")  # a fresh checkout (CI, the Reel): data/ is gitignored, the maps load from site/data too
	areas = read_areas(FileAccess.get_file_as_string(af) if FileAccess.file_exists(af) else _web_areas)
	var args := OS.get_cmdline_user_args(); var ai := args.find("--area")
	if not Engine.has_meta("vv_booted"):  # a fresh launch never resumes a stale handoff (a crash mid-reload)
		Engine.set_meta("vv_booted", true); DirAccess.remove_absolute(HANDOFF)
	if qa == "": use_slot(slot())
	if Engine.has_meta("vv_handoff") or FileAccess.file_exists(HANDOFF):
		handoff = Engine.get_meta("vv_handoff") if Engine.has_meta("vv_handoff") else read_json(HANDOFF)
		if Engine.has_meta("vv_handoff"): Engine.remove_meta("vv_handoff")
		DirAccess.remove_absolute(HANDOFF); area = handoff.get("area", "downtown")
	elif ai >= 0 and ai + 1 < args.size(): area = args[ai + 1]
	elif qa == "" and FileAccess.file_exists(SAVE):
		area = read_save(SAVE).get("area", "downtown")
	if not areas.has(area): area = "downtown"
	area = fit_area(area)  # downtown and the corridor run a phone browser out of WebGL memory

## The browser build is Brookswood only: one small town loads fast and doesn't run a phone out of graphics memory.
static var _phone := -1
## 5.1: the game opens true full screen once for everyone (Settings > Graphics > Full screen turns it off and that sticks).
static func fs_default(s: Dictionary) -> void:
	if not s.has("fs2"): s["fs2"] = true; s["fullscreen"] = true

## 5.1: menus and the HUD were laid out in raw pixels, so on a full-screen 5K iMac the title list and "A JAYBULB GAME" were
## specks. Every canvas item now scales from a 1280x720 base (the 3D view still renders at the screen's own resolution).
static func desktop_scale(w: Window) -> void:
	w.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS; w.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND; w.content_scale_size = Vector2i(1280, 720)

static func phone_web() -> bool:
	if _phone < 0: _phone = 1 if OS.has_feature("web_ios") or OS.has_feature("web_android") or ipad_web() else 0
	return _phone == 1
## iPadOS Safari reports a Mac, so the web_ios tag misses it; a Mac never has a touch screen.
static func ipad_web() -> bool: return OS.has_feature("web") and bool(JavaScriptBridge.eval("navigator.maxTouchPoints > 1 && /Mac/.test(navigator.platform)", true))
static func home_area() -> String: return "brookswood" if OS.has_feature("web") else "downtown"
static func fit_area(a: String) -> String: return "brookswood" if OS.has_feature("web") else a

func town_name() -> String: return String(areas.get(area, {}).get("name", area)).to_upper()

func _proj(name: String) -> Array:  # [origin lat, lon, metres per degree east, per degree south, scale]
	var a: Dictionary = areas[name]; var o: Array = a.origin; var sc: float = a.get("scale", 1.0)
	return [o[0], o[1], cos(deg_to_rad(o[0])) * 111320.0 * sc, 110540.0 * sc]

## Map metres in this area to (lat, lon), and back for any area.
func to_latlon(p: Vector2) -> Vector2:
	var k := _proj(area); return Vector2(k[0] - p.y / k[3], k[1] + p.x / k[2])

func from_latlon(ll: Vector2, name: String) -> Vector2:
	var k := _proj(name); return Vector2((ll.y - k[1]) * k[2], -(ll.x - k[0]) * k[3])

func _inside(p: Vector2, name: String, inset: float) -> bool:
	return _in_box(p, areas[name].bounds, inset) or (name in JOINED and JOINED[name].maps.any(func(j): return _in_box(p, j.box, inset)))

func _in_box(p: Vector2, b: Array, inset: float) -> bool:
	return p.x > b[0] + inset and p.x < b[2] - inset and p.y > b[1] + inset and p.y < b[3] - inset

## A spot in this map where _edge wouldn't hand you on at once: inside a town's box, or on the corridor outside them all.
func _settles(p: Vector2) -> bool:
	if area != "corridor": return _inside(p, area, 80.0)
	var ll := to_latlon(p)
	for a in areas:
		if a != "corridor" and _inside(from_latlon(ll, a), a, 120.0): return false
	return true

## While driving: past a town's edge you're on the corridor; on the corridor, inside a town's box you're in town.
var arrived_t := 0.0  # seconds since this map loaded (for the handoff hysteresis)
func _edge(dt: float) -> void:
	arrived_t += dt; area_t -= dt
	if area_t > 0.0 or areas.is_empty() or not action.car: return
	area_t = 0.25
	var p: Vector2 = action.here(); var ll := to_latlon(p)
	if area == "corridor":
		for a in areas:
			if a == "corridor": continue
			var deep := 400.0 if a == handoff.get("from", "") and arrived_t < 40.0 else 150.0  # just left it: only go back in if you really drive in
			if _inside(from_latlon(ll, a), a, deep):
				_handoff(a, ll); return
	elif areas.has("corridor") and not _inside(p, area, 40.0):
		if OS.has_feature("web"):  # Brookswood only in a browser: the town's edge is the end of the map
			action.car_v = -action.car_v * 0.3; action._say("END OF THE MAP", "Get the app for the whole Lower Mainland."); return
		if not action.step().is_empty():  # a mission keeps you in town
			action.car_v = -action.car_v * 0.3; action._say("STAY IN TOWN", "You're on a job."); return
		_handoff("corridor", ll)

func _handoff(to: String, ll: Vector2) -> void:
	var out := {"area": to, "lat": ll.x, "lon": ll.y, "heading": action.car_h, "speed": action.car_v, "kind": action.car.get_meta("kind", "sedan"),
		"who": who, "cash": cash, "played": played, "health": health, "done": action.done, "wanted": action.wanted,
		"qa_t": float(handoff.get("qa_t", 0.0)) + demo_t, "qa_failed": has_meta("failed") or handoff.get("qa_failed", false), "from": area, "gps_town": gps_town}
	_carry(out); out.areas[who] = to
	for k in get_meta_list(): if String(k).begins_with("x_"): out[k] = get_meta(k)  # QA state rides along
	mark("handoff_" + to); print("area handoff ", area, " -> ", to, " at ", ll)
	_stash_handoff(out)
	set_process(false); get_tree().reload_current_scene.call_deferred()

## Leaves the handoff for the reloaded scene: in its file, or held in memory when the file can't be written.
func _stash_handoff(out: Dictionary) -> void:
	var text := JSON.stringify(out)
	if not write_file(HANDOFF, text): Engine.set_meta("vv_handoff", JSON.parse_string(text))  # parsed, so it reads like the file

## The crew's state rides along on every reload: spots and towns of every hero.
func _carry(out: Dictionary, live := true) -> void:
	if live:  # mid-game: where the hero stands now (not when resuming a save from the title)
		if player: spots[who] = Vector2(player.global_position.x, player.global_position.z)
		hero_areas[who] = area
	out["spots"] = {}; for h in spots: out.spots[h] = [spots[h].x, spots[h].y]
	out["areas"] = hero_areas.duplicate()
	out["clock"] = clock; out["rain"] = rain; out["rain_to"] = rain_to; out["wx_t"] = _wx_t; out["hour_set"] = has_meta("hour_set"); out["garage"] = garage; out["outfits"] = outfits; out["hair"] = hair; out["crew"] = crew
	if out.get("fresh", false): return  # a new game starts with nothing
	if not live: out["guns"] = carry_guns.duplicate(); out["weapon"] = carry_weapon  # resuming a save: its guns (maybe none), never the title screen's
	elif action: out["guns"] = action.owned.duplicate(); out["weapon"] = action.weapon

func _uncarry() -> void:
	spots.clear(); hero_areas.clear(); garage = handoff.get("garage", {}); outfits = handoff.get("outfits", {}); hair = handoff.get("hair", {})
	for h in HEROES:
		hero_areas[h] = handoff.get("areas", {}).get(h, area)
		var s = handoff.get("spots", {}).get(h)
		var at := Vector2(s[0], s[1]) if s != null and hero_areas[h] == area else Vector2.ZERO
		spots[h] = at if web and web.part and h != who else city.open_spot(at)  # (his street may not be up yet in a browser)

func _reload_to(out: Dictionary, live := true) -> void:
	for k in ["who", "cash", "played", "health", "armour"]: if not out.has(k): out[k] = get(k)
	if not out.has("done"): out["done"] = action.done if action else []
	if not out.has("from"): out["from"] = area
	_carry(out, live)
	for k in get_meta_list(): if String(k).begins_with("x_"): out[k] = get_meta(k)  # QA state rides along
	out["qa_failed"] = has_meta("failed")
	_stash_handoff(out)
	set_process(false); get_tree().reload_current_scene.call_deferred()

## Arriving from another map: same hero, money and stars, in the same kind of car, on the nearest road, same heading.
func _from_handoff() -> void:
	clock = float(handoff.get("clock", clock)); rain = float(handoff.get("rain", 0.0)); rain_to = float(handoff.get("rain_to", 0.0)); _wx_t = float(handoff.get("wx_t", 3.0))
	if handoff.get("hour_set", false): set_meta("hour_set", true)
	crew = handoff.get("crew", []); carry_guns = handoff.get("guns", {}); carry_weapon = handoff.get("weapon", "pistol"); gps_town = String(handoff.get("gps_town", ""))
	for k in handoff: if String(k).begins_with("x_"): set_meta(k, handoff[k])
	if handoff.get("qa_failed", false): set_meta("failed", true)
	if handoff.get("fresh", false): new_game(); return
	if handoff.has("switch") or handoff.get("resume", false) or areas.is_empty():  # (no list of towns: nothing to place the car by, so he starts on foot)
		who = handoff.get("switch", handoff.who); cash = int(handoff.cash); played = handoff.played; health = handoff.health; armour = float(handoff.get("armour", 0.0)); action.done = handoff.done
		_uncarry(); hero_areas[who] = area
		if handoff.has("switch") and spots[who].distance_to(HEROES[who].at) < 0.5: spots[who] = preload("res://scripts/player.gd").curb(city, city.open_spot(spots[who]))  # never visited: off their raw address, onto a kerb
		_start(); lessons()  # his own town may not have loaded: he's in this one now
		if handoff.has("switch"):  # the second half of the switch: high over the new town, dropping down behind him
			var p := player.global_position; var behind: Camera3D = player.arm.get_child(0)
			drone.global_transform = Transform3D(Basis.from_euler(Vector3(-PI / 2 + 0.05, player.yaw, 0)), Vector3(p.x, 160.0, p.z)); drone.current = true; _freeze(true); switching = true
			action._say(town_name(), "")
			await get_tree().process_frame
			var tw := create_tween(); tw.tween_property(drone, "global_transform", behind.global_transform, 0.9).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
			await tw.finished
			behind.current = true; _freeze(false); switching = false; mark("switch_" + who)
		demo_t = 0.0; return
	who = handoff.who; cash = int(handoff.cash); played = handoff.played; health = handoff.health; armour = float(handoff.get("armour", 0.0)); action.done = handoff.done
	var at := from_latlon(Vector2(handoff.lat, handoff.lon), area); var q := at; var bd := INF
	for reach in [400.0, 1500.0]:  # the nearest road that won't hand you straight back (no ping-pong at a town's edge)
		for r in city.road_points_near(at, reach):
			if r.distance_to(at) < bd and _settles(r): bd = r.distance_to(at); q = r
		if bd < INF: break
	if bd == INF:
		for r in city.road_points_near(at, 400.0):
			if r.distance_to(at) < bd: bd = r.distance_to(at); q = r
	_uncarry(); spots[who] = city.open_spot(q)
	_start(); action.end_mission(); lessons()
	var hd: float = handoff.heading; var c: Node3D = action.add_car(q, Vector2(-sin(hd), -cos(hd)), handoff.kind)
	c.global_position = Vector3(q.x, 0, q.y); c.rotation.y = hd
	action.drive_now(c, float(handoff.speed)); action.wanted = int(handoff.wanted)
	if area == "downtown" and who == "Joshua" and "side_hustle" in action.done and action.next_for(who) == "genius_bar": action.hero_changed(who)  # he made it out of Brookswood: the city job starts
	player.yaw = hd; player.cam_pivot.global_position = c.global_position + Vector3(0, 1.6, 0)
	action._say(town_name(), "")
	demo_t = 0.0
	if handoff.get("qa_failed", false): set_meta("failed", true)

## Trailer footage (--cine): every 7 s the camera takes another angle, like a trailer's second unit. In a car: the game's
## chase cam, a low tracking shot ahead of the bonnet looking back, a side dolly at wheel height, a high crane. On foot:
## low in front looking up at him, a close-up, over the shoulder. Each change prints MARK cam, so make_trailer.py
## never cuts across one. It moves to another angle when a wall, a car or a passer-by is in the way (_cine_clear).
var _cine_cam: Camera3D
var _cine_k := -1
func _cine(dt: float) -> void:
	if not player or switching: return
	if not _cine_cam:
		_cine_cam = Camera3D.new(); _cine_cam.fov = 52.0; _cine_cam.far = 4000.0; add_child(_cine_cam)
	var A: Node3D = action; var at: Vector3 = A.car.global_position if A.car else player.global_position
	var h: float = A.car_h if A.car else player.yaw; var turn := int(demo_t / 7.0) * 4 + (0 if A.car else 1)
	var fw := Vector3(-sin(h), 0, -cos(h)); var rt := Vector3(-fw.z, 0, fw.x); var views := _cine_views(at, fw, rt, A.car != null)
	var k := _cine_k; var snap := false
	if turn != _cine_turn or k < 0 or (k > 0 and not _cine_clear(views[k][0], views[k][1])):  # time for another angle, or something got in the way of this one
		k = int(demo_t / 7.0) % views.size() if turn != _cine_turn else (k + 1) % views.size()
		for n in views.size():  # the first angle from there on with nothing in front of it
			if k == 0 or _cine_clear(views[k][0], views[k][1]): break
			k = (k + 1) % views.size()
		if k == 0 and not A.car:  # on foot the game's own camera only shows his back: it's the last resort
			for n in range(1, views.size()): if _cine_clear(views[n][0], views[n][1]): k = n; break
		snap = k != _cine_k or turn != _cine_turn; _cine_turn = turn
	if snap: _cine_k = k; mark("cam")
	if k == 0:
		var cam: Camera3D = player.arm.get_child(0)
		if not cam.current and drone and not drone.current: cam.current = true
		return
	_cine_cam.global_position = views[k][0] if snap or not _cine_cam.current else _cine_cam.global_position.lerp(views[k][0], 1.0 - exp(-10.0 * dt))
	_cine_cam.look_at(views[k][1], Vector3.UP); _cine_cam.current = true

## The trailer's crew cards (--portrait --closeup): the hero walks down the middle of the street at the camera, which
## backs away in front, waist up. The sun is on the face where the street allows it, with a soft light by the lens.
func _closeup(ph: CharacterBody3D) -> void:
	var up := Vector3.UP
	if not _cine_cam:
		_cine_cam = Camera3D.new(); _cine_cam.fov = 38.0; _cine_cam.far = 4000.0; add_child(_cine_cam)
		var fill := OmniLight3D.new(); fill.light_color = Color("#ffe9d2"); fill.light_energy = 0.9; fill.name = "Fill"; fill.omni_range = 5.0; fill.shadow_enabled = false; fill.position = Vector3(-0.8, 0.5, 0.0); _cine_cam.add_child(fill)
		var p := Vector2(ph.global_position.x, ph.global_position.z); var to_sun: Vector3 = sun.global_transform.basis.z; var best := -INF
		var lane: Array = city.lane_near(p, Vector2(to_sun.x, to_sun.z), 90.0)
		var a: Vector2 = lane[0] if lane.size() == 2 else p; var b: Vector2 = lane[1] if lane.size() == 2 else p + city.drive_dir(p) * 30.0
		for n in 7:  # along the street, both ways: 18 m to walk and a long view behind, best with the sun in front
			var at2 := a.lerp(b, 0.2 + 0.1 * n)
			for way: float in [1.0, -1.0]:
				var d := (b - a).normalized() * way; var far := 0.0; var room := 0.0
				for m in range(2, 21, 2):
					if city.blocked(at2 + d * m): break
					room = m
				for m in range(5, 125, 5):
					if city.blocked(at2 - d * m): break
					far = m
				var score := minf(room, 18.0) * 6.0 + far + 25.0 * d.dot(Vector2(to_sun.x, to_sun.z).normalized())
				if score > best: best = score; set_meta("card_dir", Vector3(d.x, 0, d.y)); set_meta("card_at", at2)
		var start: Vector2 = get_meta("card_at"); ph.global_position = Vector3(start.x, 0.3, start.y); ph.reset_physics_interpolation()
		if ph.gun: ph.gun.visible = false
		mark("card")
	if int(get_meta("card_n", 0)) % 6 == 0:  # the lens light is only for shade: in the sun it burns the face out
		var chest := ph.global_position + up * 1.4; var q := PhysicsRayQueryParameters3D.create(chest, chest + sun.global_transform.basis.z * 160.0); q.exclude = [ph.get_rid()]; q.collision_mask = 1
		set_meta("card_lit", get_world_3d().direct_space_state.intersect_ray(q).is_empty())
	var fl := _cine_cam.get_node("Fill") as OmniLight3D; fl.light_energy = move_toward(fl.light_energy, 0.0 if get_meta("card_lit", false) else 1.3, 0.05); sun.light_energy = minf(sun.light_energy, 1.35)
	var dir: Vector3 = get_meta("card_dir"); var side := Vector3(-dir.z, 0, dir.x); var at: Vector3 = ph.get_global_transform_interpolated().origin
	ph.yaw = atan2(-dir.x, -dir.z); ph.qa_forward = true  # his own walk, not a pose
	for n: Node3D in action.cars + action.traffic.cars.map(func(c: Dictionary) -> Node3D: return c.node) + action.peds.map(func(w: Dictionary) -> Node3D: return w.node):
		if is_instance_valid(n) and n.global_position.distance_to(at) < (45.0 if get_meta("card_n", 0) < 3 else 7.0): n.visible = false  # the street is his
	set_meta("card_n", int(get_meta("card_n", 0)) + 1)
	_cine_cam.global_position = Vector3(at.x, 0, at.z) + dir * 2.7 + side * 0.35 + up * (at.y + 1.45)
	_cine_cam.look_at(Vector3(at.x, at.y, at.z) + up * 1.36 + side * 0.08, up); _cine_cam.current = true

var _cine_turn := -1
## Where the camera could stand and what it looks at. The first is the game's own camera.
func _cine_views(at: Vector3, fw: Vector3, rt: Vector3, driving: bool) -> Array:
	var up := Vector3.UP
	if driving: return [[Vector3.INF, at], [at + fw * 7.0 + rt * 2.6 + up * 0.7, at + up * 0.9], [at + rt * 5.5 + fw * 1.5 + up, at + fw * 1.5 + up * 0.8], [at - fw * 9.0 + up * 10.0, at + fw * 10.0], [at + fw * 7.0 - rt * 2.6 + up * 1.3, at + up * 0.9]]
	return [[Vector3.INF, at], [at + fw * 3.2 + rt * 1.0 + up * 0.55, at + up * 1.5], [at + fw * 2.1 - rt * 0.9 + up * 1.55, at + up * 1.5], [at + fw * 2.6 + rt * 1.5 + up * 1.2, at + up * 1.35], [at - fw * 1.7 + rt * 0.75 + up * 1.75, at + fw * 12.0 + up * 1.4]]

## Can the camera stand at p and see what it's looking at: no wall, fence, car or passer-by there or in between.
func _cine_clear(p: Vector3, look: Vector3) -> bool:
	if p == Vector3.INF or city.blocked(Vector2(p.x, p.z)): return false
	var A: Node3D = action; var to := p + (look - p).limit_length(9.0)
	var q := PhysicsRayQueryParameters3D.create(to, p); q.exclude = [player.get_rid()]; q.collision_mask = 1; q.hit_from_inside = false
	if not get_world_3d().direct_space_state.intersect_ray(q).is_empty(): return false
	var a := Vector2(p.x, p.z); var b := Vector2(to.x, to.z); var low := p.y < 3.5
	for n: Node3D in A.cars + A.traffic.cars.map(func(c: Dictionary) -> Node3D: return c.node) + A.cops.map(func(c: Dictionary) -> Node3D: return c.node):
		if n == A.car or not is_instance_valid(n) or not low: continue
		var c := Vector2(n.global_position.x, n.global_position.z); var on := Geometry2D.get_closest_point_to_segment(c, a, b)
		if c.distance_to(a) < 3.6 or (c.distance_to(on) < 2.0 and on.distance_to(b) > 1.5): return false
	for w: Dictionary in A.peds:
		if not is_instance_valid(w.node) or w.dead or not low: continue
		var c := Vector2(w.node.global_position.x, w.node.global_position.z); var on := Geometry2D.get_closest_point_to_segment(c, a, b)
		if c.distance_to(a) < 1.5 or (c.distance_to(on) < 0.55 and on.distance_to(b) > 0.8): return false
	return true

## Trailer cut points: with --write-movie, events print the movie frame they happen on (tools/make_trailer.py reads them).
func mark(what: String) -> void:
	if Engine.get_write_movie_path() != "": print("MARK %s %d" % [what, Engine.get_frames_drawn()])
	if qa != "" and what.split("_")[0] in ["crash", "kill", "boom", "eject", "ram"]:
		bench_add(what.split("_")[0])
		if what == "crash" and action and action.car: print("CRASH at %s v %.1f h %.2f dodging %s hold %s" % [action.here().round(), action.car_v, action.car_h, get_meta("dodging", false), get_meta("hold", false)])

## The autopilot benchmark: what the --drive-to bot hit on the way, kept in an x_ meta so it rides through handoffs.
func bench_add(what: String, by := 1.0) -> void:
	var b: Dictionary = get_meta("x_bench", {}); b[what] = float(b.get(what, 0.0)) + by; set_meta("x_bench", b)

## One line for the log, and the grade: A+ is no walkers hit, no cars wrecked, under one hard crash per 10 km, no
## snap-backs, at a real average speed (30 km/h and up, lights and corners included).
func bench_report() -> String:
	var b: Dictionary = get_meta("x_bench", {}); var km: float = b.get("m", 0.0) / 1000.0; var kmh: float = b.get("m", 0.0) / maxf(1.0, b.get("t", 1.0)) * 3.6
	var crash: float = b.get("crash", 0.0); var kills: float = b.get("kill", 0.0); var wrecks: float = b.get("boom", 0.0); var snaps: float = b.get("unstick", 0.0)
	var per10 := crash / maxf(km, 0.1) * 10.0
	var grade := "A+" if kills == 0 and wrecks == 0 and snaps == 0 and per10 < 1.0 and kmh >= 30.0 else ("A" if kills <= 1 and wrecks == 0 and snaps <= 1 and per10 < 3.0 and kmh >= 25.0 else ("B" if kills <= 5 and per10 < 10.0 and snaps <= 3 else "F"))
	return "BENCH %s: %.1f km at %.0f km/h avg, %d hard crashes (%.1f per 10 km), %d walkers hit, %d cars wrecked, %d snap-backs, %d dodges" % [grade, km, kmh, crash, per10, kills, wrecks, snaps, b.get("dodge", 0.0)]

## Autopilot speed: how fast it may go and still stop in time for what's ahead. It plans to brake at AP_DECEL, well
## inside what the car can do (11 m/s²), so a surprise never needs a panic stop.
const AP_DECEL := 5.5
func _stop_from(f: float, margin: float, at_v := 0.0) -> float: return sqrt(at_v * at_v + 2.0 * AP_DECEL * maxf(0.0, f - margin))

## Corners: `line` is the GPS route sampled every 4 m from the car. Compare the heading over each 4 m with the next
## 12 m; the sharper the bend the slower through it (a right-angle turn about 23 km/h), braking from far enough back.
func _corner_cap(line: PackedVector2Array) -> float:
	var cap := INF
	for i in range(1, line.size() - 3):
		var a := line[i] - line[i - 1]; var b := line[i + 3] - line[i]
		if a.length() < 0.5 or b.length() < 0.5: break  # the line ends here
		var turn := absf(a.angle_to(b))
		if turn > 0.3: cap = minf(cap, _stop_from(4.0 * (i - 1), 3.0, clampf(8.0 / turn, 6.0, 26.0)))
	return cap

## Everything the bot must not hit: cars in its lane, cars about to cross its path, walkers in or stepping into the
## lane, parked or knocked cars (squeeze past if there's room, else stop), and walls dead ahead. Returns the speed cap
## and a sideways nudge for the aim point.
func _hazard_cap(me: Vector2, chase: bool) -> Dictionary:
	var A: Node3D = action; var v := absf(A.car_v)
	var fwd := Vector2(-sin(A.car_h), -cos(A.car_h)); var right := Vector2(-fwd.y, fwd.x)
	var look := 14.0 + v * v / (2.0 * AP_DECEL) + v * 0.6
	var cap := INF; var dodge := 0.0; var squeeze := 0.0
	for c in A.traffic.cars:
		if chase and c.get("flee", false): continue
		var rel := Vector2(c.node.global_position.x, c.node.global_position.z) - me
		if rel.length() > look + 25.0: continue
		var f := rel.dot(fwd); var l := rel.dot(right); var cd: Vector2 = A.traffic._dir(c)
		if f > 0.5 and f < 14.0 and l < -0.9 and l > -2.4 and cd.dot(fwd) < -0.7:  # nose to nose with someone in his own lane: ease right and slip by, or you both wait for ever
			cap = minf(cap, 4.0); squeeze = maxf(squeeze, (2.6 + l) * clampf(10.0 / maxf(f - 3.0, 4.0), 1.0, 2.5))
		elif f > 0.5 and f < look and absf(l) < 1.9: cap = minf(cap, _stop_from(f, 7.5, maxf(0.0, float(c.v) * cd.dot(fwd))))  # in my lane: fall in behind
		elif f > 1.0 and (get_meta("go_t", 0.0) <= 0.0 or f < 5.0) and absf(cd.dot(fwd)) < 0.75:  # crossing: closest approach in the next 3 s
			var dv: Vector2 = cd * float(c.v) - fwd * A.car_v; var dd := dv.length_squared()
			if dd > 1.0:
				var tc := clampf(-rel.dot(dv) / dd, 0.0, 3.0)
				if (rel + dv * tc).length() < 3.6: cap = minf(cap, _stop_from(f, 6.0))
	var oncoming := false  # a car in the other lane heading this way: no pulling out round anything
	for c in A.traffic.cars:
		var rel := Vector2(c.node.global_position.x, c.node.global_position.z) - me; var f := rel.dot(fwd); var l := rel.dot(right)
		if f > 0.0 and f < 50.0 and l < -0.8 and l > -5.0 and A.traffic._dir(c).dot(fwd) < -0.5: oncoming = true; break
	for n in A.cars + A.cops.map(func(k): return k.node):
		if n == A.car or not is_instance_valid(n): continue
		var rel := Vector2(n.global_position.x, n.global_position.z) - me; var f := rel.dot(fwd); var l := rel.dot(right)
		if f < 0.5 or f > look: continue
		var e: Vector3 = A.D.half(n); var nf := Vector2(-sin(n.rotation.y), -cos(n.rotation.y))
		var ext := absf(nf.dot(right)) * e.z + absf(nf.orthogonal().dot(right)) * e.x  # its half-width across my path, however it's parked
		var room := 1.05 + ext - absf(l) + 0.45  # overlap with my car (1.05 m half-width), plus some air
		if room <= 0.15: continue  # it's beside the lane, not in it
		var side := -signf(l) if absf(l) > 0.4 else -1.0  # away from it; round the left of anything dead ahead
		if f < 25.0 and not oncoming and (side < 0.0 or room < 1.0) and room < 2.8:  # pass it (never more than 1 m toward the kerb)
			var d := side * room * clampf(10.0 / maxf(f - 3.0, 4.0), 1.0, 2.5)  # the aim point is further off than a close car: swing wider
			if absf(d) > absf(dodge): dodge = d
			cap = minf(cap, maxf(6.0 if room < 0.5 else 3.0, _stop_from(f, 7.0)))
		else: cap = minf(cap, _stop_from(f, 7.0))  # far yet, no room, or traffic coming: wait behind it
	for p in A.peds:
		if p.dead: continue
		var rel := Vector2(p.node.global_position.x, p.node.global_position.z) - me; var f := rel.dot(fwd)
		if f < -1.0 or f > look: continue
		var l := rel.dot(right); var walk: Vector2 = p.dir * float(p.speed)
		if f > 2.0 and f < 4.5 and absf(l) < 1.7: cap = 0.0; continue  # right at the front bumper: stop dead
		var l2 := l + walk.dot(right) * minf(maxf(f, 0.0) / maxf(v, 3.0), 2.5)  # where it'll be when the car gets there
		if f > 0.0 and (absf(l) < 1.7 or (get_meta("go_t", 0.0) <= 0.0 and (absf(l) < 2.0 or absf(l2) < 2.0 or signf(l) != signf(l2)))): cap = minf(cap, _stop_from(f, 5.0))
	var s := 3.0; var reach := minf(look, 5.0 + v * 1.2)
	while s < reach:
		if city.blocked(me + fwd * s): cap = minf(cap, _stop_from(s, 3.2)); break
		if s < 5.0 + v * 0.5 and props.posts_near(me + fwd * s).any(func(q: Vector2) -> bool: return q.distance_to(me + fwd * s) < 1.15): cap = minf(cap, maxf(5.0, _stop_from(s, 3.2)))  # a tree: slow down and steer round
		s += 2.0
	if dodge != 0.0 and not get_meta("dodging", false): bench_add("dodge")
	set_meta("dodging", dodge != 0.0)
	return {"cap": cap, "dodge": right * (dodge if dodge != 0.0 else squeeze)}

## Metres of clear road behind the car (walkers and cars), for backing out.
func _behind_clear() -> float:
	var A: Node3D = action; var me: Vector2 = A.here(); var back := -Vector2(-sin(A.car_h), -cos(A.car_h)); var best := INF
	for q in A.peds.filter(func(p): return not p.dead).map(func(p): return Vector2(p.node.global_position.x, p.node.global_position.z)) + A.cars.filter(func(n): return n != A.car and is_instance_valid(n)).map(func(n): return Vector2(n.global_position.x, n.global_position.z)):
		var rel: Vector2 = q - me; var f := rel.dot(back)
		if f > 1.5 and absf(rel.dot(back.orthogonal())) < 2.0: best = minf(best, f - 2.3)  # measured from the rear bumper
	return best

## Capture the mouse for play, but never during a QA run: QA must not take Joshua's cursor or focus.
func _grab() -> void:
	if qa == "" and touch == null and not (web and web.asleep): Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

## --demo: Dad's whole first mission, played by script for the QA video. Runs, shoots, jacks the car, drives to
## Granville Pawn, takes out the two thieves, drives the drive home. Prints PASS/FAIL like the normal QA.
## The demo bot on foot: is there a building between a and b (sampled every 1.5 m)?
func _sight_blocked(a: Vector2, b: Vector2) -> bool:
	var n := int(a.distance_to(b) / 1.5)
	for i in range(1, n): if city.blocked(a.lerp(b, float(i) / n)): return true
	return false

func car_near_dbg(m: Dictionary) -> Node3D:
	var best = m.get("car") if m.get("car") != null and is_instance_valid(m.get("car")) else null
	if best: return best
	var bd := INF
	for c in action.cars:
		if c.global_position.distance_to(player.global_position) < bd: bd = c.global_position.distance_to(player.global_position); best = c
	return best

func _demo(dt: float) -> void:
	qa_t += minf(dt, 0.1)  # the first frame after loading can be seconds long
	var check := func(ok: bool, what: String):
		print("PASS " if ok else "FAIL ", what)
		if not ok: set_meta("failed", true)
	if "--portrait" in OS.get_cmdline_user_args() and demo_t >= 0.0:  # the landing's crew cards: once the demo has set him up (below), the hero stands on the street, turned three-quarters to the camera, no HUD
		var ph: CharacterBody3D = player; var walks := "--closeup" in OS.get_cmdline_user_args(); ph.arm_len = 2.4
		if not walks: ph.velocity = Vector3.ZERO
		var to_cam: Vector3 = (ph.arm.get_child(0) as Camera3D).global_position - ph.global_position
		if ph.model and not walks: ph.model.rotation.y = atan2(to_cam.x, to_cam.z) + ph.turn + 0.35; ph._play("idle")  # the walk code's facing rule, pointed at the lens, a little off for three-quarters
		ui.hud.visible = false; map.visible = false; settings.minimap = false; action.banner_t = 0.0
		var pcam: Camera3D = ph.arm.get_child(0)
		if not pcam.current: pcam.current = true  # the hero switch leaves the fly-in camera up: the close shot is the player's own
		if switching: switching = false; _freeze(false)  # and a frozen player never pulls the camera in
		ph.arm.spring_length = 2.1
		if walks: _closeup(ph)
		if qa_t > 12.0:
			if walks and ph.arm_fix:
				var sk: Skeleton3D = ph.skel; var ua: int = ph.arm_fix.arms[0][0]; var fa: int = ph.arm_fix.arms[0][1]
				var hang: Vector3 = (sk.global_transform * sk.get_bone_global_pose(fa).origin) - (sk.global_transform * sk.get_bone_global_pose(ua).origin)
				check.call(rad_to_deg(hang.angle_to(Vector3.DOWN)) < 32.0, "%s's arms hang by the sides (%d degrees out)" % [who, rad_to_deg(hang.angle_to(Vector3.DOWN))])
			if walks: check.call(ph.global_position.distance_to(Vector3(get_meta("card_at").x, 0, get_meta("card_at").y)) > 6.0 and _cine_cam.current, "%s walks at the camera (%.1f m so far)" % [who, ph.global_position.distance_to(Vector3(get_meta("card_at").x, 0, get_meta("card_at").y))])
			check.call(ph.visible and not ui.hud.visible and not action.car and ((ph.arm.get_child(0) as Camera3D).current or (_cine_cam and _cine_cam.current)) and (walks or ph.arm.get_hit_length() < 2.6), "portrait of %s, on foot, close (%.1f m), facing the camera" % [who, ph.arm.get_hit_length()])
			print("QA ", "FAILED" if has_meta("failed") else "ALL PASS"); get_tree().quit(1 if has_meta("failed") else 0)
		return
	if "--flyover" in OS.get_cmdline_user_args():  # trailer: the title fly-over with no menu on top, 24 s
		if state == "title" and ui.visible: ui.visible = false; get_viewport().disable_3d = false; mark("title")  # the menu switches 3D off behind its pictures
		if qa_t > 30.0: get_tree().quit(0)
		return
	if qa_t < 4.0: return  # let the loading screen and opening play a little
	if demo_t < 0.0 and not handoff.is_empty(): return  # arriving from another map: _from_handoff sets it up
	if demo_t < 0.0:
		var as_who := "Brian"; var ai := OS.get_cmdline_user_args().find("--as")
		if ai >= 0: as_who = OS.get_cmdline_user_args()[ai + 1]
		new_game(); _become(as_who); demo_t = 0.0; mark("start_" + as_who)
		if "--portrait" in OS.get_cmdline_user_args(): action.end_mission(); print("demo portrait of ", who); return  # no mission: he just stands for the camera
		if "--moves" in OS.get_cmdline_user_args(): action.end_mission(); set_meta("moves", 0); print("demo moves"); return
		if "--drive-to" in OS.get_cmdline_user_args() or "--tour" in OS.get_cmdline_user_args():  # the long drive: straight into a car, no mission
			action.end_mission(); var me0: Vector2 = action.here(); var d0: Vector2 = action.street_dir(me0)
			if "--highway" in OS.get_cmdline_user_args() and area == "corridor" and not city.fwy_lights.is_empty():  # the reel: start on Highway 1 east of Langley, under its lights
				var want := from_latlon(Vector2(49.105, -122.52), "corridor"); var bd := INF
				for l in city.fwy_lights:
					var q: Vector2 = l[0]; var ld: Vector2 = l[1]
					if q.distance_to(want) < bd and ld.x > 0.3: bd = q.distance_to(want); me0 = q - ld.orthogonal() * -2.6; d0 = ld
				me0 += d0.orthogonal() * 4.5  # from the shoulder light into the slow lane
				player.global_position = Vector3(me0.x, 0.3, me0.y)
				check.call(bd < 3000.0, "the highway reel starts on Highway 1 (%.0f m from the mark)" % bd)
			var ii := OS.get_cmdline_user_args().find("--in"); var c0: Node3D = action.add_car(me0, d0, OS.get_cmdline_user_args()[ii + 1] if ii >= 0 else "sedan")  # --in truck: Dad's
			c0.global_position = Vector3(me0.x, 0, me0.y); c0.rotation.y = atan2(-d0.x, -d0.y); action.drive_now(c0, 0.0)
			print("demo drive from ", area); return
		if not "--crash" in OS.get_cmdline_user_args(): action.D.own_scale = 0.0  # mission flow only: the damage model has its own checks
		var mi := OS.get_cmdline_user_args().find("--mission")
		if mi >= 0: action.start_mission(OS.get_cmdline_user_args()[mi + 1])
		if action.mission.is_empty(): action.start_mission()
		if "--crash" in OS.get_cmdline_user_args(): action.end_mission(); set_meta("crash", true)
		if "--shops" in OS.get_cmdline_user_args() and shops: action.end_mission(); set_meta("shops_demo", true)
		if "--life" in OS.get_cmdline_user_args(): action.end_mission(); set_meta("life_demo", 0)
		set_meta("p0", player.global_position)
		check.call(who == as_who and (has_meta("crash") or has_meta("shops_demo") or has_meta("life_demo") or not action.mission.is_empty()), "the mission starts as %s" % as_who)
		if not action.mission.is_empty() and action.mission.def.has("car"):
			set_meta("intro_who", as_who)
		return
	demo_t += dt
	if has_meta("x_town"):  # out of Brookswood with the hero wheel: the other town, and their job
		if switching or area != "downtown" or demo_t < 2.0: return
		var nt: String = get_meta("x_town")
		check.call(who == nt and action.mission.get("id", "") == action.next_for(nt), "switching to %s out of Brookswood loads downtown and starts their job (%s)" % [nt, action.mission.get("id", "none")])
		print("QA ", "FAILED" if has_meta("failed") else "ALL PASS"); get_tree().quit(1 if has_meta("failed") else 0); return
	if "--nohud" in OS.get_cmdline_user_args():  # trailer footage: no HUD, and no in-game score (the trailer has its own)
		ui.hud.visible = false; settings.minimap = false
		if settings.music > 0.0: set_setting("music", 0.0, false)
	if "--cine" in OS.get_cmdline_user_args(): _cine(dt)
	if "--police" in OS.get_cmdline_user_args() and action.car and not has_meta("heat_on"): set_meta("heat_on", true); action.wanted = 4; mark("police")  # trailer: a 4-star chase
	if has_meta("crash"): _crash_demo(dt, check); return
	if has_meta("shops_demo"): _shops_demo(dt, check); return
	if has_meta("life_demo"): _life_demo(dt, check); return
	if "--cross" in OS.get_cmdline_user_args():  # heroes in different towns: Tab loads the other town and back
		if demo_t < 1.0 or switching: return
		match int(get_meta("x_step", 0)):
			0:
				set_meta("x_j0", [player.global_position.x, player.global_position.z]); hero_areas["Brian"] = "brookswood"; spots["Brian"] = Vector2.ZERO
				set_meta("x_step", 1); switch_to("Brian")
			1:
				check.call(area == "brookswood" and who == "Brian", "Tab to Dad in Brookswood loads Brookswood (%s, %s)" % [area, who])
				set_meta("x_step", 2); switch_to("Joshua")
			2:
				var j0: Array = get_meta("x_j0"); var dj := Vector2(player.global_position.x, player.global_position.z).distance_to(Vector2(j0[0], j0[1]))
				check.call(area == "downtown" and who == "Joshua" and dj < 30.0, "Tab back to Joshua: downtown, where he stood (%.0f m off)" % dj)
				check.call(hero_areas.get("Brian") == "brookswood", "Dad stays in Brookswood")
				print("QA ", "FAILED" if has_meta("failed") else "ALL PASS"); get_tree().quit(1 if has_meta("failed") else 0)
		return
	var A: Node3D = action; var m: Dictionary = A.mission; var t := demo_t
	var aim_at := func(p: Dictionary):
		var c: Vector3 = p.node.global_position + Vector3(0, 1.1, 0); var d := c - player.global_position
		player.yaw = rotate_toward(player.yaw, atan2(-d.x, -d.z), 3.0 * dt); A.auto.aim = c; A.auto.shoot = true
	var nearest := func(role: String):
		var best = null; var bd := 45.0
		for p in A.peds:
			if p.dead or p.role != role: continue
			var d: float = p.node.global_position.distance_to(player.global_position)
			if d < bd: bd = d; best = p
		return best
	var steer_to := func(to: Vector2, left: float, cap: float):  # drive at `to`, `left` metres from the end: brake early, slow for turns, back out if the bumper is on a wall
		var c: Vector3 = A.car.global_position; var d := to - Vector2(c.x, c.z); var off := angle_difference(A.car_h, atan2(-d.x, -d.y))
		set_meta("hold_t", get_meta("hold_t", 0.0) + dt if get_meta("hold", false) and absf(A.car_v) < 0.4 else 0.0)  # waiting on someone ahead: fine for a while, not for ever
		set_meta("go_t", 4.0 if get_meta("hold_t") > 1.5 else maxf(0.0, get_meta("go_t", 0.0) - dt))  # nobody lets you in: edge out, and they stop for you
		if get_meta("hold_t") > 0.7:  # people standing at a stopped car's bumper walk on to the nearer side
			var fw := Vector2(-sin(A.car_h), -cos(A.car_h)); var rt := Vector2(-fw.y, fw.x)
			for p in A.peds:
				var rel := Vector2(p.node.global_position.x - c.x, p.node.global_position.z - c.z)
				if not p.dead and rel.dot(fw) > 0.0 and rel.dot(fw) < 7.0 and absf(rel.dot(rt)) < 2.2: p.dir = rt * (1.0 if rel.dot(rt) >= 0.0 else -1.0)
		if absf(A.car_v) < 0.4 and get_meta("stuck", 0.0) <= 0.0 and (not get_meta("hold", false) or get_meta("hold_t", 0.0) > 6.0): set_meta("still", get_meta("still", 0.0) + dt)
		else: set_meta("still", 0.0)
		if get_meta("still", 0.0) > 0.8: set_meta("stuck", 1.6); set_meta("still", 0.0)
		if get_meta("stuck", 0.0) > 0.0:
			set_meta("stuck", get_meta("stuck") - dt); A.auto.steer = -signf(off)
			A.auto.throttle = 0.0 if _behind_clear() < 4.0 or A.car_v < -2.5 else -0.6; return  # back out at walking pace, never into someone
		var want := minf(cap, left * 0.45)
		if absf(off) > 0.5: want = minf(want, 6.0)
		if absf(off) > 1.0 and d.length() < 7.0 and A.car_v < 6.5 and get_meta("stuck", 0.0) <= 0.0: set_meta("stuck", 1.2)  # inside the turning circle: back up and swing in, don't orbit it
		want = minf(want, move_toward(get_meta("want", 0.0), 99.0, 5.0 * dt)); set_meta("want", want)  # brake at once, pick up gently: no lurching when the way ahead opens and shuts
		# pure pursuit: turn the wheel just enough for the arc through the aim point, and hold the speed instead of hunting round it
		var arc: float = 2.0 * sin(off) / clampf(d.length(), 4.0, 9.0 + absf(A.car_v) * 0.6) * maxf(A.car_v, 1.0) / maxf(A.turn_rate(maxf(A.car_v, 1.0)), 0.05)
		var turn: float = clampf(arc, -1.0, 1.0) if absf(off) < 1.4 else signf(off)
		if absf(turn) < 0.04: turn = 0.0
		A.auto.steer = move_toward(float(A.auto.get("steer", 0.0)), turn, (1.6 if absf(off) < 0.5 else 4.0) * dt)   # eases on the straights, still quick in a real corner
		A.auto.throttle = 0.0 if left < 9.0 else (-1.0 if want < 1.0 and A.car_v > 1.5 else clampf(want / A.car_top, 0.0, 1.0))
		if want > 19.0: Input.action_press("run")
		else: Input.action_release("run")
	var follow := func(to: Vector2):  # pure pursuit on the GPS road route: aim 9 m down the line, slow before corners
		var c: Vector3 = A.car.global_position; var me := Vector2(c.x, c.z); var aim := to; var cap: float = get_meta("cap", 22.0)
		set_meta("path_t", get_meta("path_t", 0.0) - dt)
		if get_meta("path_to", Vector2.INF) != to or get_meta("path_t") <= 0.0:
			set_meta("path", map.astar.get_point_path(map.nearest(me), map.nearest(to))); set_meta("path_to", to); set_meta("path_t", 2.0)
		var path: PackedVector2Array = get_meta("path")
		if me.distance_to(to) > 25.0 and path.size() > 1:
			var k := 0; var bd := INF; var pr := path[0]
			for i in path.size() - 1:
				var q := Geometry2D.get_closest_point_to_segment(me, path[i], path[i + 1])
				if q.distance_to(me) < bd: bd = q.distance_to(me); k = i; pr = q
			var along := func(from: Vector2, j: int, need: float) -> Vector2:  # the point `need` metres down the line
				var p := from
				while j < path.size():
					var seg := p.distance_to(path[j])
					if seg >= need: return p + (path[j] - p).normalized() * need
					need -= seg; p = path[j]; j += 1
				return path[path.size() - 1]
			var far: float = maxf(12.0, 6.0 + absf(A.car_v) * 0.85)  # look further ahead the faster it goes
			aim = along.call(pr, k + 1, far)
			var sd: Vector2 = (along.call(pr, k + 1, far + 1.0) - along.call(pr, k + 1, far - 1.0)).normalized()
			aim += Vector2(-sd.y, sd.x) * (A.traffic.LANE - 0.15)  # the traffic lane, a hair inside it: clear of the centre line and with room past the cars parked at 3.2 m
			var line := PackedVector2Array()
			for i in 22: line.append(along.call(pr, k + 1, 4.0 * i))
			cap = minf(cap, _corner_cap(line))
			if bd > 5.0: aim = pr; cap = minf(cap, 8.0)  # off the line: get back on it first
		elif me.distance_to(to) > 12.0 and city.road_dist(me, 12.0) < 10.0:  # the last stretch: down the lane till he's level with the marker, not over the kerb at it
			var fw := Vector2(-sin(A.car_h), -cos(A.car_h)); var ln: Array = city.lane_near(to, fw, 14.0)
			if not ln.is_empty():
				var u: Vector2 = (ln[1] - ln[0]).normalized(); var tp: Vector2 = Geometry2D.get_closest_point_to_segment(to, ln[0], ln[1])
				var mp: Vector2 = ln[0] + u * (me - ln[0]).dot(u); var run := (tp - mp).dot(u)
				if mp.distance_to(me) < 8.0 and absf(run) > 1.0:
					u *= signf(run); aim = mp + u * minf(absf(run) + 6.0, maxf(9.0, 4.0 + absf(A.car_v) * 0.6)) + Vector2(-u.y, u.x) * (A.traffic.LANE - 0.15)
		# no progress for 6 s (wedged on a corner, boxed in by traffic): snap back onto the road line, like a GTA NPC driver
		if not has_meta("prog_at") or me.distance_to(get_meta("prog_at")) > 4.0: set_meta("prog_at", me); set_meta("prog_t", 0.0)
		set_meta("prog_t", get_meta("prog_t", 0.0) + dt * (0.4 if get_meta("hold", false) else 1.0))  # waiting for a walker or a jam is patience, not wedged
		if get_meta("prog_t") > 2.5 and not get_meta("hold", false) and get_meta("backs", 0) < 3 and get_meta("stuck", 0.0) <= 0.0:  # wedged: back up and try again before anything drastic
			set_meta("stuck", 1.8); set_meta("prog_t", 0.0); set_meta("backs", int(get_meta("backs", 0)) + 1)
		if get_meta("prog_at", me) == me: set_meta("backs", 0 if get_meta("back_at", Vector2.INF).distance_to(me) > 15.0 else get_meta("backs", 0))
		if get_meta("stuck", 0.0) > 0.0: set_meta("back_at", me)
		if get_meta("prog_t") > 6.0 and path.size() > 1:
			var k2 := 0; var b2 := INF
			for i in path.size():
				if path[i].distance_to(me) < b2: b2 = path[i].distance_to(me); k2 = i
			var k3 := mini(k2 + 1, path.size() - 1); var sd2 := (path[k3] - path[k2]).normalized() if k3 != k2 else Vector2.UP
			if get_meta("unstick_at", Vector2.INF).distance_to(me) < 20.0: k2 = mini(k2 + 2, path.size() - 2); k3 = k2 + 1; sd2 = (path[k3] - path[k2]).normalized()  # wedged twice in one spot: skip past it
			set_meta("unstick_at", me)
			var to2: Vector2 = path[k2] + Vector2(-sd2.y, sd2.x) * A.traffic.LANE
			var busy := true
			for tries in 6:  # never land on a walker or a car
				busy = false
				for p in A.peds: if not p.dead and Vector2(p.node.global_position.x, p.node.global_position.z).distance_to(to2) < 5.0: busy = true
				for n in A.cars: if n != A.car and is_instance_valid(n) and Vector2(n.global_position.x, n.global_position.z).distance_to(to2) < 5.0: busy = true
				for tc in A.traffic.cars: if Vector2(tc.node.global_position.x, tc.node.global_position.z).distance_to(to2) < 6.0: busy = true
				for k in A.cops: if Vector2(k.node.global_position.x, k.node.global_position.z).distance_to(to2) < 6.0: busy = true
				if not busy or k2 + 2 >= path.size(): break
				k2 += 1; k3 = k2 + 1; sd2 = (path[k3] - path[k2]).normalized(); to2 = path[k2] + Vector2(-sd2.y, sd2.x) * A.traffic.LANE
			set_meta("calm_t", 3.0)
			if busy: set_meta("prog_t", 3.0); return  # nowhere clear to land: wait a few seconds and try again
			A.car.global_position = Vector3(to2.x, 0.0, to2.y); A.car_h = atan2(-sd2.x, -sd2.y); A.car.rotation.y = A.car_h; A.car_v = 0.0
			set_meta("unstick", get_meta("unstick", 0) + 1); bench_add("unstick"); set_meta("prog_t", 0.0); set_meta("stuck", 0.0); print("demo unstick at ", me.round())
		var chase: bool = A.step().get("type", "") == "chase"
		# the scripted driver loses runners in downtown traffic: after 20 s out of touch, put him 35 m back on the road
		set_meta("lost_t", get_meta("lost_t", 0.0) + dt if chase and me.distance_to(to) > 60.0 else 0.0)
		# rocking back and forth moves enough to dodge the unstick above: a minute without getting 10 m closer counts too
		if get_meta("near_to", Vector2.INF).distance_to(to) > 30.0 or me.distance_to(to) < float(get_meta("near", INF)) - 10.0: set_meta("near", me.distance_to(to)); set_meta("near_to", to); set_meta("near_t", 0.0)
		set_meta("near_t", get_meta("near_t", 0.0) + dt if not chase and not get_meta("hold", false) and me.distance_to(to) > 60.0 else 0.0)
		if get_meta("lost_t") > 20.0 or get_meta("near_t") > 60.0:
			var road: PackedVector2Array = map.astar.get_point_path(map.nearest(me), map.nearest(to))
			var i := road.size() - 1
			while i > 1 and road[i].distance_to(to) < 35.0: i -= 1
			if i > 0:
				var u := (road[i] - road[i - 1]).normalized(); var spot: Vector2 = road[i] + Vector2(-u.y, u.x) * float(A.traffic.LANE)
				A.car.global_position = Vector3(spot.x, 0.0, spot.y); A.car_h = atan2(-u.x, -u.y); A.car.rotation.y = A.car_h; A.car_v = 8.0
				set_meta("lost_t", 0.0); set_meta("near_t", 0.0); set_meta("path_t", 0.0); print("demo catch-up at ", spot.round()); return
		if chase: cap = maxf(cap, 12.0)  # keep up with the runner
		if get_meta("calm_t", 0.0) > 0.0: set_meta("calm_t", get_meta("calm_t") - dt); cap = minf(cap, 8.0)  # just snapped back: ease in
		var safe := _hazard_cap(me, chase)  # then stop for anything in the way, the runner excepted
		cap = minf(cap, safe.cap); set_meta("dodge", (get_meta("dodge", Vector2.ZERO) as Vector2).move_toward(safe.dodge, 4.0 * dt)); aim += get_meta("dodge"); set_meta("hold", cap < 1.5)
		steer_to.call(aim, 100.0 if A.step().get("type", "") == "chase" else me.distance_to(to), cap)  # a chase never "arrives"
	var car_near := func() -> Node3D:  # the mission car, or the nearest car if it's far off
		var best = m.get("car")
		if best != null and (not is_instance_valid(best) or A.D.wrecked(best)): best = null
		var bd: float = best.global_position.distance_to(player.global_position) if best else INF
		if bd < 60.0 or best and A.step().get("this", false): return best  # the step wants the mission car, however far
		for c in A.cars:
			if not A.D.wrecked(c) and c.global_position.distance_to(player.global_position) < bd: bd = c.global_position.distance_to(player.global_position); best = c
		return best
	var run_to := func(to: Vector3) -> float:  # on foot: face it and run
		var tgt := to; var me0 := Vector2(player.global_position.x, player.global_position.z); var to0 := Vector2(to.x, to.z)
		if me0.distance_to(to0) > 12.0 and _sight_blocked(me0, to0):  # a building in the way (back to the van after a foot chase): walk the streets
			set_meta("foot_t", get_meta("foot_t", 0.0) - dt)
			if get_meta("foot_t") <= 0.0 or not has_meta("foot_aim"):
				var fp: PackedVector2Array = map.astar.get_point_path(map.nearest(me0), map.nearest(to0)); var aim0: Vector2 = fp[0] if fp.size() > 0 else to0
				for i in range(fp.size() - 1, -1, -1):  # the furthest street point in plain sight
					if not _sight_blocked(me0, fp[i]): aim0 = fp[i]; break
				set_meta("foot_aim", aim0); set_meta("foot_t", 0.5)
			var fa: Vector2 = get_meta("foot_aim"); tgt = Vector3(fa.x, to.y, fa.y)
		elif has_meta("foot_aim"): remove_meta("foot_aim")
		# wedged 3 s on something the map doesn't know (a bench, a tree, a hedge): step out onto the street, a snap-back like the car's
		var near: bool = me0.distance_to(to0) <= 6.0
		if near and str(A.step().get("type", "")) in ["kill", "chase", "hold"]: set_meta("fprog_t", 0.0)  # fighting by the target: standing still is the point
		elif not has_meta("fprog_at") or me0.distance_to(get_meta("fprog_at")) > 1.5: set_meta("fprog_at", me0); set_meta("fprog_t", 0.0)
		set_meta("fprog_t", get_meta("fprog_t", 0.0) + dt)
		if A.entering: set_meta("fprog_t", 0.0)  # walking round to the car door is not being stuck: snapping him away made him walk back, for ever
		if get_meta("fprog_t") > 3.0 and near:  # wedged beside the goal (a wreck between him and the MacBook): round to a free spot next to it
			for k in 8:
				var q2: Vector2 = to0 + Vector2.from_angle(k * TAU / 8.0) * 1.2
				if A.hero_fits(Vector3(q2.x, player.global_position.y, q2.y)): player.global_position = Vector3(q2.x, player.global_position.y, q2.y); break
			set_meta("unstick", get_meta("unstick", 0) + 1); bench_add("unstick"); set_meta("fprog_t", 0.0); print("demo unstick beside the goal at ", me0.round())
		elif get_meta("fprog_t") > 3.0:
			var fp2: PackedVector2Array = map.astar.get_point_path(map.nearest(me0), map.nearest(to0))
			for q in fp2:
				if q.distance_to(me0) > 3.0 and A.hero_fits(Vector3(q.x, player.global_position.y, q.y)):
					player.global_position = Vector3(q.x, player.global_position.y, q.y); break
			set_meta("unstick", get_meta("unstick", 0) + 1); bench_add("unstick"); set_meta("fprog_t", 0.0); remove_meta("foot_aim"); print("demo unstick on foot at ", me0.round())
		var d: Vector3 = A.detour(player.global_position, tgt) - player.global_position; d.y = 0  # round cars, not into them
		player.yaw = rotate_toward(player.yaw, atan2(-d.x, -d.z), 2.5 * dt)
		Input.action_press("forward"); Input.action_press("run")
		return Vector2(to.x - player.global_position.x, to.z - player.global_position.z).length()
	var stop := func(): Input.action_release("forward"); Input.action_release("run")
	var in_reach := func() -> bool:  # any car E would take (a player just jacks the one in front, even if the bot was heading elsewhere)
		if A.step().get("this", false): return false
		for c in A.cars: if is_instance_valid(c) and not A.D.wrecked(c) and c.global_position.distance_to(player.global_position) < 4.0: return true
		return A.traffic.nearest(player.global_position, 4.0) != null
	A.auto.erase("shoot")
	if has_meta("moves"):  # the little things, on camera: get in a car, drive a bit, get out, shoulder a walker, switch hero
		var step: int = get_meta("moves"); var fw := Vector2(-sin(player.yaw), -cos(player.yaw))
		var hp := Vector2(player.global_position.x, player.global_position.z)
		if step == 0:
			var side := Vector2(-fw.y, fw.x); var at := hp + side * 3.2 + fw * 1.0
			var c: Node3D = A.add_car(at, fw); c.global_position = Vector3(at.x, 0, at.y); c.rotation.y = atan2(-fw.x, -fw.y)
			set_meta("moves", 1); set_meta("mt", t + 1.0); return
		if t < float(get_meta("mt")): return
		match step:
			1: A.use(); set_meta("moves", 2); set_meta("mt", t + 2.5)
			2: check.call(A.car != null, "walked round and got in the car"); A.auto.throttle = 1.0; A.auto.steer = 0.0; set_meta("moves", 3); set_meta("mt", t + 2.5)
			3: A.auto.throttle = -1.0; set_meta("moves", 4); set_meta("mt", t + 2.0)
			4: A.auto.throttle = 0.0; A.use(); set_meta("moves", 5); set_meta("mt", t + 1.5)
			5:
				check.call(A.car == null and player.visible, "stepped out of the car")
				var b0: int = A.bumps; set_meta("b0", b0)
				var p: Dictionary = A.add_ped(hp + fw * 4.0); p.speed = 0.0
				Input.action_press("forward"); Input.action_press("run"); set_meta("moves", 6); set_meta("mt", t + 2.0)
			6:
				Input.action_release("forward"); Input.action_release("run")
				check.call(A.bumps > int(get_meta("b0")), "ran into a walker and bumped him (%d)" % (A.bumps - int(get_meta("b0"))))
				switch_to(next_hero()); set_meta("moves", 7); set_meta("mt", t + 4.5)
			7: check.call(not switching and who != "Joshua", "Tab flew the camera over to " + who); switch_to(next_hero()); set_meta("moves", 8); set_meta("mt", t + 4.5)
			8: print("QA ", "FAILED" if has_meta("failed") else "ALL PASS"); get_tree().quit(1 if has_meta("failed") else 0)
		return
	var ti := OS.get_cmdline_user_args().find("--tour")
	if ti >= 0 and A.car:  # --tour "x:z,x:z": a slow drive past places, for video
		var stops: PackedStringArray = OS.get_cmdline_user_args()[ti + 1].split(",")
		var n: int = get_meta("tour_n", 0); A.D.own_scale = 0.0; A.wanted = 0; health = 100.0; set_meta("cap", 9.0)
		if n >= stops.size(): print("QA ", "FAILED" if has_meta("failed") else "ALL PASS"); get_tree().quit(); return
		var xz := stops[n].split(":"); var to := Vector2(float(xz[0]), float(xz[1])); follow.call(to)
		if A.here().distance_to(to) < 30.0: print("tour reached stop %d at %.0f s" % [n, t]); set_meta("tour_n", n + 1); remove_meta("path_to")
		return
	var di := OS.get_cmdline_user_args().find("--drive-to")
	if di >= 0:  # drive across the Lower Mainland: follow the GPS toward the destination, off the map's edge if need be
		var legs: PackedStringArray = OS.get_cmdline_user_args()[di + 1].split(",")  # --drive-to downtown,brookswood: there and back
		var leg: int = int(get_meta("x_leg", 0)); var dest: String = legs[mini(leg, legs.size() - 1)]
		A.D.own_scale = 0.0; A.wanted = 0; health = 100.0  # the route is under test, not the bodywork or the cops (each map's damage model starts fresh)
		if not A.car or not areas.has(dest):
			check.call(false, "lost the car in %s at %s" % [area, A.here().round()]); print("QA FAILED"); get_tree().quit(1); return
		var goal: Vector2 = Vector2.ZERO if area == dest else from_latlon(Vector2(areas[dest].origin[0], areas[dest].origin[1]), area)
		var me: Vector2 = A.here()
		bench_add("m", absf(A.car_v) * dt); bench_add("t", dt)
		var path: PackedVector2Array = get_meta("path", PackedVector2Array())
		if area != dest and path.size() > 0 and me.distance_to(path[path.size() - 1]) < 30.0: steer_to.call(goal, 100.0, 14.0)  # the roads end: drive on, off the edge
		else: follow.call(goal)
		if int(t / 10.0) != int((t - dt) / 10.0): print("drive %s %.0fs at %s %.0f m to go, v %.1f" % [area, t, me.round(), me.distance_to(goal), A.car_v])
		if int(t / 60.0) != int((t - dt) / 60.0): print(bench_report())
		if area == dest and me.distance_to(goal) < 150.0 and leg < legs.size() - 1:
			check.call(true, "leg %d: reached %s (%.0f s of game time so far)" % [leg + 1, areas[dest].name, float(handoff.get("qa_t", 0.0)) + t])
			set_meta("x_leg", leg + 1); mark("arrived_" + dest); remove_meta("path_to"); return
		if area == dest and me.distance_to(goal) < 150.0:
			var total: float = float(handoff.get("qa_t", 0.0)) + t
			check.call(handoff.get("from", "") != "" and handoff.get("from", "") != dest, "arrived in %s from %s by road" % [areas[dest].name, handoff.get("from", "?")])
			check.call(true, "drove to %s in %.0f s of game time" % [areas[dest].name, total])
			print(bench_report())
			print("QA ", "FAILED" if has_meta("failed") else "ALL PASS"); get_tree().quit(1 if has_meta("failed") else 0)
		elif t > 3000.0:
			check.call(false, "still %.0f m from %s after 3000 s in %s" % [me.distance_to(goal), areas[dest].name, area])
			print("QA FAILED"); get_tree().quit(1)
		return
	if has_meta("after"): _after_pass(t - float(get_meta("done")) - 3.0, check, stop); return  # past the pass: the next job is not the bot's
	var st: Dictionary = A.step(); var typ: String = "passed" if m.get("passed", false) else st.get("type", "")
	var seen: Array = get_meta("seen", [])
	if not m.is_empty() and (seen.is_empty() or seen.back() != m.step): seen.append(m.step); set_meta("seen", seen); print("demo step ", m.step, " ", typ)
	var spree: bool = m.get("id", "") == "dads_drive"
	var shaking: bool = typ in ["walk_to", "hold", "pickup"] and A.wanted >= 2 or typ == "lose_stars" and A.wanted >= 1  # cops book you on foot at 2+ stars: lose them first, like a player
	var far: bool = A.here().distance_to(A.goal()) > 30.0 if typ in ["walk_to", "hold", "pickup"] else false
	if int(t / 5.0) != int((t - dt) / 5.0):
		print("demo %.0fs step %d at %s v %.1f h %.2f stars %d peds %d health %.0f" % [t, m.get("step", -1), Vector2(player.global_position.x, player.global_position.z).round(), A.car_v, A.car_h, A.wanted, A.peds.size(), health])
		if typ in ["pickup", "walk_to", "kill", "hold", "steal"] and absf(player.velocity.length()) < 0.3:  # on foot and not moving: why
			print("  on foot: car %s goal %s %.1f m, physics %s, entering %s, visible %s" % [A.car != null, A.goal().round(), A.goal().distance_to(A.here()), player.is_physics_processing(), A.entering, player.visible])
			var cn: Node3D = car_near_dbg(m)
			print("  steal: nearest car %s at %.1f m, cars %d, state %s, tut %d, dying %s, time_scale %.2f, fwd %.2f, ui %s" % [cn != null, cn.global_position.distance_to(player.global_position) if cn else -1.0, A.cars.size(), state, tut, A.dying, Engine.time_scale, Input.get_action_strength("forward"), ui.mode])
		if typ == "steal" and st.get("this", false):
			var mcd = m.get("car"); print("  this-car: valid %s at %s, in car %s (is it %s), auto %s" % [is_instance_valid(mcd), (Vector2(mcd.global_position.x, mcd.global_position.z).round() if is_instance_valid(mcd) else Vector2.ZERO), A.car != null, A.car == mcd, str(A.auto)], " entering %s phys %s state %s fwd %.2f dying %s vel %.2f blocked-at-van %s" % [A.entering, player.is_physics_processing(), state, Input.get_action_strength("forward"), A.dying, player.velocity.length(), city.blocked(Vector2(mcd.global_position.x, mcd.global_position.z)) if is_instance_valid(mcd) else false])
		if typ == "chase" and m.has("target"):
			var tg: Vector3 = m.target.node.global_position
			print("  chase: target at %s %.0f m, its v %.1f, mine %.1f" % [Vector2(tg.x, tg.z).round(), Vector2(tg.x, tg.z).distance_to(A.here()), float(m.target.get("v", -1.0)), A.car_v])
		if A.car and absf(A.car_v) < 0.5 and typ == "drive_to":  # stuck: who's around
			var me2 := Vector2(A.car.global_position.x, A.car.global_position.z)
			print("  ahead ", A.traffic.ahead(me2, Vector2(-sin(A.car_h), -cos(A.car_h)), 22.0), " stuck ", get_meta("stuck", 0.0), " still ", get_meta("still", 0.0))
			for c in A.traffic.cars:
				var q := Vector2(c.node.global_position.x, c.node.global_position.z)
				if q.distance_to(me2) < 15.0: print("   car at ", q.round(), " v %.1f h %.2f wait %.1f blocked %.1f ahead_of_it %s" % [c.v, c.h, c.wait, c.blocked_t, str(A.traffic.ahead(A.traffic.rail(c), A.traffic._dir(c), 16.0, c))])
			for n in A.cars:
				if is_instance_valid(n) and n != A.car and Vector2(n.global_position.x, n.global_position.z).distance_to(me2) < 15.0: print("   parked %s at %s rot %.2f road %.1f m" % [n.get_meta("kind", "?"), Vector2(n.global_position.x, n.global_position.z).round(), n.rotation.y, city.road_dist(Vector2(n.global_position.x, n.global_position.z))])
	if t < 3.5 and spree:
		Input.action_press("forward"); Input.action_press("run")
	elif t < 8.0 and spree:
		stop.call()
		var p = nearest.call("")
		if p != null and A.kills < 1: aim_at.call(p)
	elif shaking:  # drive away from the job until the stars drop, then come back
		if A.car:
			var me5: Vector2 = A.here(); var away: Vector2 = get_meta("escape", Vector2.INF)
			var cop5 := Vector2.INF  # the nearest cruiser: run from it, not just from the job
			for k in A.cops:
				var kp := Vector2(k.node.global_position.x, k.node.global_position.z)
				if kp.distance_to(me5) < cop5.distance_to(me5): cop5 = kp
			set_meta("escape_t", get_meta("escape_t", 0.0) - dt)
			var hot: bool = cop5 != Vector2.INF and cop5.distance_to(me5) < 55.0 and get_meta("escape_t", 0.0) <= 0.0  # one on our tail: turn away from it
			if away == Vector2.INF or me5.distance_to(away) < 40.0 or hot:
				var from5: Vector2 = cop5 if cop5 != Vector2.INF else A.goal()
				var dir5: Vector2 = (me5 - from5).normalized() if me5.distance_to(from5) > 1.0 else Vector2.RIGHT
				away = me5 + dir5.rotated(randf_range(-0.6, 0.6)) * 500.0; set_meta("escape", away); set_meta("escape_t", 8.0)
			follow.call(away)
		else:
			var mc: Node3D = car_near.call()
			if mc and (run_to.call(mc.global_position) < 3.5 or in_reach.call()): stop.call(); A.auto.use = true
	elif far and A.car:  # stars gone: drive back to the job
		if has_meta("escape"): remove_meta("escape")
		follow.call(A.goal())
	elif typ == "steal":
		A.auto.erase("aim"); A.auto.erase("shoot")  # straight after a fight: stop aiming at the last target and go
		if not has_meta("jacked") and spree:
			set_meta("jacked", true); check.call(A.kills >= 1, "%s shoots people (%d down)" % [who, A.kills])
			check.call(A.wanted >= 1 or not A.folk.calling.is_empty(), "the cops notice, or a witness is on the phone to them (%d stars)" % A.wanted)  # life.gd: with no cruiser in sight a call takes CALL seconds
		if A.car and st.get("this", false) and A.car != m.get("car") and absf(A.car_v) < 1.0: A.auto.use = true  # wrong car: get out
		elif not A.car:
			var mc: Node3D = car_near.call()
			if mc and (run_to.call(mc.global_position) < 4.2 or in_reach.call()): stop.call(); A.auto.use = true  # E takes a car within 4.5 m (a boat at the dock edge is never closer than ~3.8)
	elif typ == "ride":  # shotgun: Dad drives, the bot drops the nearest vest in range. Stopped 6 s with a vest still up
		# (a parked car soaks the rounds) or one missed: out, drop him on foot like a player, back in the van.
		A.auto.throttle = 0.0; A.auto.steer = 0.0
		var live: Array = A.mission.get("thieves", []).filter(func(q): return not q.dead)
		var vp = null; var vd := INF
		for q in live:
			var qd: float = q.node.global_position.distance_to(player.global_position)
			if qd < vd: vd = qd; vp = q
		if A.car and A.car != A.mission.get("car"): A.auto.use = true  # E took a parked car next to the van: out again
		elif A.car:
			stop.call()
			if vp != null and vd < 45.0: aim_at.call(vp)
			set_meta("ride_still", get_meta("ride_still", 0.0) + dt if absf(A.car_v) < 0.3 and vp != null else 0.0)
			if get_meta("ride_still") > 6.0 or (absf(A.car_v) < 0.3 and vp != null and vd > 45.0): set_meta("ride_still", 0.0); A.auto.use = true
		elif vp != null:
			if vd > 12.0: run_to.call(vp.node.global_position)
			else: stop.call(); aim_at.call(vp)
		else:
			var vc2: Node3D = A.mission.get("car")
			if vc2 and run_to.call(vc2.global_position) < 4.2: stop.call(); A.auto.use = true
	elif typ == "drive_to" and A.car and A.car.get_meta("kind", "") == "boat":  # on the water: buoy to buoy down the route, no roads
		var vi: int = get_meta("via_i", 0); var via: Array = st.get("via", []); var goal: Vector2 = A.goal()
		var c3: Vector3 = A.car.global_position; var me2 := Vector2(c3.x, c3.z)
		while vi < via.size() and me2.distance_to(m.at[via[vi]]) < 40.0: vi += 1
		set_meta("via_i", vi)
		var aim: Vector2 = m.at[via[vi]] if vi < via.size() else goal
		steer_to.call(aim, me2.distance_to(goal), 16.0)
	elif typ in ["drive_to", "race"] and A.car: follow.call(A.goal())
	elif typ in ["drive_to", "race"]:  # on foot (thrown out, or back from the hospital): get the nearest car
		var mc: Node3D = car_near.call()
		if mc and (run_to.call(mc.global_position) < 3.5 or in_reach.call()): stop.call(); A.auto.use = true
	elif typ == "chase":  # back in the car and ram it: follow the roads while it's far, then floor it straight at it
		# Both cars wedged (it's pinned on a wall, we're nose to it): get out and shoot it to smoke, like a player would.
		# Before 2026-12-10 the bot sat there until it timed out (Dad's film) or the car got loose and away (Genius Bar).
		var tp9: Vector2 = A.goal(); var my9: Vector2 = A.here(); var still9: float = get_meta("chase_still", 0.0)
		if tp9.distance_to(get_meta("chase_tp", tp9)) < dt * 2.0 and my9.distance_to(get_meta("chase_me", my9)) < dt * 2.0: still9 += dt
		else: still9 = 0.0
		set_meta("chase_tp", tp9); set_meta("chase_me", my9); set_meta("chase_still", still9)
		var close9: bool = my9.distance_to(tp9) < 30.0 and A.mission.has("target")
		if A.car and close9 and still9 > 2.0:
			A.auto.throttle = 0.0; A.auto.steer = 0.0
			if absf(A.car_v) < 1.0: A.auto.use = true
		elif not A.car and close9: stop.call(); aim_at.call({"node": A.mission.target.node})
		elif not A.car:
			A.auto.erase("shoot")
			var mc: Node3D = car_near.call()
			if mc and (run_to.call(mc.global_position) < 3.5 or in_reach.call()): stop.call(); A.auto.use = true
		else:
			var tp: Vector2 = A.goal(); var me3: Vector3 = A.car.global_position
			var fw := Vector2(-sin(A.car_h), -cos(A.car_h)); var rel: Vector2 = tp - Vector2(me3.x, me3.z)
			if rel.length() < 16.0 and fw.dot(rel.normalized()) > 0.7: steer_to.call(tp, 100.0, 24.0)  # right behind it: ram
			else: follow.call(tp)
	elif typ == "walk_to" or typ == "gull" or typ == "foot_chase":  # (the gull: on foot, run at it, it hops on; the runner: out and after him)
		if A.car:
			A.auto.throttle = 0.0; A.auto.steer = 0.0
			if absf(A.car_v) < 1.0: A.auto.use = true
		else: var g: Vector2 = A.goal(); run_to.call(Vector3(g.x, 0, g.y))
	elif typ == "kill":
		A.auto.throttle = 0.0; A.auto.steer = 0.0; Input.action_release("run")
		if A.car and absf(A.car_v) < 1.0: A.auto.use = true
		elif not A.car:
			var p = nearest.call("thief")
			var me4 := Vector2(player.global_position.x, player.global_position.z); var still4: float = get_meta("kill_still", 0.0)
			if me4.distance_to(get_meta("kill_at", me4 + Vector2.ONE)) < 0.3: still4 += dt
			else: still4 = 0.0; set_meta("kill_at", me4)
			if still4 > 4.0: still4 = 0.0; set_meta("kill_at", me4 + Vector2.ONE)  # shot from here a while: try closing in again
			set_meta("kill_still", still4)
			if p != null and p.node.global_position.distance_to(player.global_position) > 4.0 and still4 < 1.5: run_to.call(p.node.global_position)  # point blank: parked cars stop rounds, so close in past them
			elif p != null: stop.call(); aim_at.call(p)  # there, or blocked: shoot from where he stands
	elif typ == "hold":  # in the marker on foot (back from shaking the cops: out of the car, walk in)
		var g9: Vector2 = A.goal(); A.auto.throttle = 0.0; A.auto.steer = 0.0
		if A.car:
			if absf(A.car_v) < 1.0: A.auto.use = true
		elif A.here().distance_to(g9) > 2.0: run_to.call(Vector3(g9.x, 0, g9.y))
		else: stop.call()
	elif typ == "pickup":
		if A.car: A.auto.use = true
		else: var g: Vector2 = A.goal(); run_to.call(Vector3(g.x, 0, g.y))
	elif typ == "passed" and not has_meta("done"):
		set_meta("done", t); set_meta("won", m); A.auto.throttle = 0.0; A.auto.steer = 0.0; Input.action_release("run")
	var mdef: Dictionary = m.get("def", {})  # a cross-town job sets its own: "film" and "limit" seconds
	var limit: float = float(mdef.get("film", 420.0)) if Engine.get_write_movie_path() != "" else float(mdef.get("limit", 900.0))  # headless has time for a retry or two, like a player; a film stays short
	if not has_meta("done") and t > limit: set_meta("done", t - 3.0); set_meta("won", m)  # out of time: report what we have
	var film: bool = Engine.get_write_movie_path() != ""
	var epi: int = (get_meta("won") as Dictionary).get("def", {}).get("epilogue", []).size() if has_meta("won") else 0
	if has_meta("done") and t - get_meta("done") > ((6.5 + 4.5 * epi) if film else 3.0) and not has_meta("after"):  # a film holds on MISSION PASSED (and the finale's epilogue), then ends
		var w: Dictionary = get_meta("won"); var steps: Array = w.def.steps; var pay: int = w.def.get("reward", 0); var last: Dictionary = steps[steps.size() - 1]
		var end: Vector2 = w.at.get(last.get("at", ""), A.here()); var off := Vector2(player.global_position.x, player.global_position.z).distance_to(end)
		check.call(w.get("passed", false), "MISSION PASSED: %s (%.0f s, %d fails)" % [w.def.title, t, w.fails])
		if has_meta("intro_who"): check.call(w.get("intro_done", false) and (ui._bars.size() == 2 or touch != null), "the mission opened on a letterboxed shot round %s once the loading card was gone%s" % [get_meta("intro_who"), (", %s phoned it in" % w.def.giver) if w.def.has("giver") else ""])
		var instant := func(i: int) -> bool: return i < steps.size() and steps[i].type == "stars"  # a stars step passes the frame it starts: the bot may never see it
		var seen_all: Array = get_meta("seen", []); var last0: int = seen_all.rfind(0)  # a failed try starts over at step 0: judge the winning try
		var want := range(steps.size() + 1).filter(func(i): return not instant.call(i)); var got: Array = seen_all.slice(maxi(last0, 0)).filter(func(i): return not instant.call(i))
		check.call(got == want, "the runner took every step in order (%s)" % str(get_meta("seen", [])))
		check.call(cash >= pay, "mission pays %s (cash %s)" % [ui.dollars(pay), ui.dollars(cash)])
		check.call(w.id in A.done and FileAccess.file_exists(SAVE), "the pass is saved (%s)" % str(A.done))
		check.call(A.peds.size() >= 4, "pedestrians on the streets (%d)" % A.peds.size())
		var last_t: String = w.def.steps.back().get("type", "") if not w.get("def", {}).is_empty() else ""
		if last_t == "lose_stars": check.call(A.wanted == 0, "%s got away clean (the job ends when the cops are lost, %.0f m out)" % [who, off])
		else: check.call(off < 30.0, "%s ends at the last marker (%.0f m)" % [who, off])
		var snaps_ok: int = 4 + int(t / 45.0)  # a long cross-town job drives further: the allowance grows with it
		check.call(get_meta("unstick", 0) <= snaps_ok, "autopilot needed %d snap-backs onto the road (%d allowed for %.0f s: the bot, not the game, wedges at packed downtown corners)" % [get_meta("unstick", 0), snaps_ok, t])
		if not w.get("passed", false): print("QA FAILED"); get_tree().quit(1); return
		if film: print("QA ", "FAILED" if has_meta("failed") else "ALL PASS"); get_tree().quit(1 if has_meta("failed") else 0); return  # the after-pass checks run headless in Web build, not on camera
		set_meta("after", 0); set_meta("after_f", Engine.get_physics_frames()); set_meta("after_p", player.global_position); set_meta("hero0", who)

## After the pass, the game has to keep going: ~20 s of play with the same hero (drive or walk), a save and a load, Tab
## to the next hero and back, BOOKED and CANUCKED, all with no mission left hanging and frames still ticking.
func _after_pass(ta: float, check: Callable, stop: Callable) -> void:
	var A: Node3D = action; var w: Dictionary = get_meta("won"); var id: String = w.id; var hero0: String = get_meta("hero0")
	var phase: int = get_meta("after")
	var p0: Vector3 = get_meta("after_p"); set_meta("after_d", float(get_meta("after_d", 0.0)) + Vector2(player.global_position.x - p0.x, player.global_position.z - p0.z).length())
	set_meta("after_p", player.global_position)
	var move := func(back: bool):  # keep going: drive on (reverse if it's boxed in), or walk (and turn round at a wall)
		if A.car: A.auto.throttle = -0.5 if back else 0.5; A.auto.steer = 0.0
		else:
			Input.action_press("forward")
			if back != get_meta("after_back", false): player.yaw += PI
		set_meta("after_back", back)
	var moved := func() -> float:  # metres covered since the last call
		var d: float = get_meta("after_d", 0.0); set_meta("after_d", 0.0); return d
	match phase:
		0:
			if not has_meta("after_out"): move.call(ta > 3.0)
			if ta < 6.0: return
			if not has_meta("after_out"):
				stop.call(); A.auto.throttle = 0.0
				var d: float = moved.call(); var f: int = Engine.get_physics_frames() - int(get_meta("after_f"))
				check.call(state == "play" and f > 200, "after the pass the game keeps running (%s, %d physics frames in 6 s)" % [state, f])
				if A.car and d <= 2.0 and A.traffic.cars.any(func(tc): return tc.node.global_position.distance_to(A.car.global_position) < 6.0):
					print("  boxed in by traffic after the pass (%.0f m): out of the car and on foot, like a player" % d)  # a traffic jam both ways, not dead controls: the car takes input and bumps
					set_meta("after_out", ta); A.auto.erase("throttle"); A.auto.erase("steer"); A.auto.use = true; return
				check.call(d > 2.0, "%s can still %s after the pass (%.0f m)" % [who, "drive" if A.car else "walk", d])
			else:
				var out: float = get_meta("after_out")
				if (A.car or A.entering) and ta < out + 4.0: moved.call(); return  # climbing out
				if ta < out + 0.5: moved.call(); return
				if A.car == null: move.call(ta > out + 2.5)
				if ta < out + 3.5 and A.car == null: return
				stop.call(); var d2: float = moved.call()
				check.call(d2 > 2.0 and A.car == null, "%s, boxed in by traffic, gets out and walks after the pass (%.0f m)" % [who, d2])
			check.call(A.step().is_empty() and A.objective() == "MISSION PASSED" and A.mission.get("markers", []).is_empty(), "the passed mission leaves no step or marker behind")
			var nx0: String = A.next_for(who); set_meta("nx0", nx0)
			check.call(nx0 != id, "%s's next job is a new one (%s), not this one again" % [who, nx0 if nx0 != "" else "none yet"])
			save_game(); continue_game()
			check.call(state == "play" and who == hero0 and id in A.done and A.mission.get("id", "") == nx0, "save and load after the pass: %s, done %s, the next job (%s) waits, this one never restarts" % [who, str(A.done), A.mission.get("id", "none")])
			set_meta("after", 1)
		1:
			if ta < 7.0: return
			if area != "downtown":  # a town job: the others live in other towns, and crossing over is --cross's test
				set_meta("x_town", next_hero()); switch_to(get_meta("x_town")); return
			if not has_meta("after_nx"): set_meta("after_nx", next_hero()); switch_to(get_meta("after_nx"))
			if switching: return  # a filmed run flies the camera across: check once it lands
			var nx: String = get_meta("after_nx")
			check.call(who == nx and state == "play" and A.mission.get("id", "") == A.next_for(nx), "Tab to %s after the pass starts his job (%s)" % [nx, A.mission.get("id", "none")])
			set_meta("after", 2)
		2:
			if ta < 9.0 or switching: return
			if who != hero0: switch_to(next_hero()); return  # one Tab at a time, each landing before the next
			var nx1: String = get_meta("nx0", "")
			check.call(A.mission.get("id", "") == nx1 and id in A.done, "Tab back to %s: the other job drops, the pass sticks (next: %s)" % [who, nx1 if nx1 != "" else "none"])
			A.booked()
			check.call(state == "play" and A.mission.get("id", "") != id and A.wanted == 0, "BOOKED after the pass: back on the street, the passed job stays passed")
			set_meta("after", 3); set_meta("after_f", Engine.get_physics_frames()); set_meta("after_p", player.global_position); set_meta("after_d", 0.0); set_meta("after_t3", ta)
		3:
			var t3: float = ta - float(get_meta("after_t3", 9.0))  # from BOOKED, not the pass: a filmed Tab there and back takes seconds
			move.call(t3 > 3.0)
			if t3 < 6.0: return
			stop.call()
			var d: float = moved.call(); var f: int = Engine.get_physics_frames() - int(get_meta("after_f"))
			check.call(state == "play" and f > 200 and d > 2.0, "still playing 15 s after the pass (%d frames, moved %.0f m)" % [f, d])
			A.hurt(1000.0); set_meta("after", 4)
		4:
			if ta - float(get_meta("after_t3", 9.0)) < 12.0: return
			check.call(state == "play" and health > 0.0 and A.mission.get("id", "") != id, "CANUCKED after the pass: patched up, the passed job stays passed (%s, health %.0f)" % [state, health])
			print("QA ", "FAILED" if has_meta("failed") else "ALL PASS")
			get_tree().quit(1 if has_meta("failed") else 0)
