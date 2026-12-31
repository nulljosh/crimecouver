extends Node
## Fists. V or Square swings, B or Circle dodges. Three swings in a row make a combo; the third is a haymaker.
## Whoever you hit staggers and loses health. About half of them put their hands up and come back at you, and their
## friends might too. At zero they are out cold, not dead: they get up a while later and leave.
const REACH := 1.15       # metres between chests when a punch lands
const STEP_IN := 2.8      # he steps in to anyone this close in front of him
const LAND := 0.16        # seconds from the button to the fist
const DAMAGE := [20.0, 20.0, 38.0]
const BLOW := 7.0         # what theirs cost you
const WINDUP := 0.45      # how long you see one of theirs coming
const DODGE := 0.40
const OUT := 14.0         # seconds on the ground
var A: Node3D             # action.gd
var combo := 0
var last := -9.0
var dodge_t := 0.0
var counter_t := 0.0      # after a dodge at the right moment your next one hits twice as hard
var landed := 0
var taken := 0

const Arms := preload("res://scripts/arms.gd")
const OPEN := ["jab", "cross", "body", "lhook", "hook"]   # the first two of a combo
const FINISH := ["uppercut", "overhand", "kick"]
var thrown := ""          # the last one, so you never see the same twice running

func hp(p: Dictionary) -> float: return p.get("hp", 100.0)

func _jab(ap: AnimationPlayer, speed: float) -> void:
	if ap == null or not ap.has_animation("Right_Jab_from_Guard"): return
	ap.get_animation("Right_Jab_from_Guard").loop_mode = Animation.LOOP_NONE; ap.stop(true); ap.play("Right_Jab_from_Guard", 0.08, speed)

## Throw one: any but the last one thrown. The jab is a clip, the rest are arms.gd. Returns how long it takes.
func _throw(person: Node3D, model: Node3D, turned: float, ap: AnimationPlayer, from: Array, speed := 2.9) -> float:
	var kinds := from.filter(func(k): return k != thrown); thrown = kinds[randi() % kinds.size()]
	var arms: SkeletonModifier3D = Arms.on(person, model, turned) if thrown != "jab" else null
	if arms == null: _jab(ap, speed); return 0.38
	return arms.swing(thrown)

## Who a swing is meant for: the nearest one on their feet, somebody already fighting first, and never one behind your back.
func target() -> Dictionary:
	var h: Node3D = A.hero(); var best := {}; var bs := INF; var look := Vector3.ZERO
	if h.model: look = Vector3(sin(h.model.rotation.y - h.turn), 0, cos(h.model.rotation.y - h.turn))
	for p in A.peds:
		if p.dead or p.get("out_t", 0.0) > 0.0: continue
		var d: Vector3 = p.node.global_position - h.global_position
		if absf(d.y) > 3.0: continue
		d.y = 0.0; var l := d.length()
		if l > STEP_IN or (l > 1.3 and look != Vector3.ZERO and look.dot(d / l) < 0.1): continue
		var s := l - (1.5 if p.has("fight") else 0.0)
		if s < bs: bs = s; best = p
	return best

func swing() -> void:
	var h: Node3D = A.hero()
	if h == null or A.car or h.punch_t > 0.0 or dodge_t > 0.0: return
	combo = (combo + 1) % 3 if A.clock - last < 1.3 else 0
	last = A.clock; var big := combo == 2
	h.punch_t = _throw(h, h.model, h.turn, h.anim, FINISH if big else OPEN) if h.model else 0.38
	var p := target()
	if p.is_empty(): return
	var d: Vector3 = p.node.global_position - h.global_position; d.y = 0.0; var l := maxf(d.length(), 0.01)
	if h.model: h.model.rotation.y = atan2(d.x, d.z) + h.turn
	if l > REACH: _slide(h, h.global_position + d / l * (l - REACH), LAND)
	var k := combo
	if A.main.qa != "" and DisplayServer.get_name() == "headless": connect_blow(p, k); return
	get_tree().create_timer(LAND * (1.5 if big else 1.0)).timeout.connect(func(): connect_blow(p, k))

func _slide(n: Node3D, to: Vector3, secs: float) -> void:
	if A.city.blocked(Vector2(to.x, to.z)): return
	create_tween().tween_property(n, "global_position", Vector3(to.x, n.global_position.y, to.z), secs)

func connect_blow(p: Dictionary, k: int) -> void:
	var h: Node3D = A.hero()
	if h == null or A.car or p.dead or not is_instance_valid(p.node): return
	var d: Vector3 = p.node.global_position - h.global_position; d.y = 0.0
	if d.length() > REACH + 0.9: return   # they got out of the way
	var dirv := d.normalized(); var big := k == 2 or counter_t > 0.0
	p["hp"] = hp(p) - DAMAGE[k] * (2.0 if counter_t > 0.0 else 1.0); counter_t = 0.0; landed += 1
	_feel(p.node.global_position + Vector3(0, 1.5, 0) - dirv * 0.2, big); A.phone_out(p.node, false)
	p.dir = Vector2(dirv.x, dirv.z); p.node.rotation.y = atan2(-dirv.x, -dirv.z); p.erase("wind"); p.speed = 0.0
	_slide(p.node, p.node.global_position + dirv * (0.9 if big else 0.35), 0.18)
	p["stun"] = 0.9 if big else 0.5; p["react_t"] = 0.0
	if p.hp <= 0.0: _out(p, dirv); return
	_reel(p.node, 0.5 if big else 0.28)
	if p.anim and p.anim.has_animation("Idle"): p.anim.play("Idle", 0.1)
	if not p.has("fight") and not p.has("scared"):
		if p.role != "" or randf() < 0.5:
			p["fight"] = 15.0; p["swing_t"] = randf_range(0.5, 1.0)
			for o in A.peds:   # a friend might step in
				if o != p and not o.dead and o.role == "" and not o.has("fight") and not o.has("scared") and o.node.global_position.distance_to(p.node.global_position) < 6.0 and randf() < 0.25: o["fight"] = 15.0; o["swing_t"] = 1.2; o.react_t = 0.0; break
		else: p["scared"] = true
	A.folk.seen(1, p.node.global_position)

## A blow you can feel: a beat of stillness, a shake, a thump in the hands, a puff off the coat.
func _feel(at: Vector3, big: bool) -> void:
	A._gun_sound("punch"); A.D.burst(at, Color(0.85, 0.82, 0.78), 10 if big else 5, 2.0, 0.3, 0.03)
	var h: Node3D = A.hero(); h.shake = maxf(h.shake, 0.35 if big else 0.15)
	if A.main.pad: A.main.pad.buzz(0.3, 0.9 if big else 0.5, 0.12)
	if A.main.qa == "" and Engine.time_scale == 1.0:
		Engine.time_scale = 0.08
		get_tree().create_timer(0.09 if big else 0.045, true, false, true).timeout.connect(func(): Engine.time_scale = 1.0)

func _reel(n: Node3D, lean: float) -> void:
	var t := create_tween(); t.tween_property(n, "rotation:x", -lean, 0.07); t.tween_property(n, "rotation:x", 0.0, 0.30)

func _out(p: Dictionary, dirv: Vector3) -> void:
	p["out_t"] = OUT; p.erase("fight"); p.speed = 0.0; p.node.rotation.x = 0.0; A.main.mark("knockout")
	if A.main.shops: A.main.shops.drop(Vector2(p.node.global_position.x, p.node.global_position.z) + Vector2(dirv.x, dirv.z).orthogonal() * 0.6, randi_range(10, 60))
	if p.role != "": A.kill(p, A.hero().global_position); return   # a job's target counts as dealt with
	p["doll"] = A.Ragdoll.drop(p.node, Vector3(dirv.x, 0, dirv.z).normalized() * 2.4, 1.55, A.city)
	if not p.doll and p.anim and p.anim.has_animation("Shot_and_Fall_Backward"): p.anim.get_animation("Shot_and_Fall_Backward").loop_mode = Animation.LOOP_NONE; p.anim.play("Shot_and_Fall_Backward", 0.08, 1.3)
	A.react(p.node.global_position, 18.0, 0.7); A.folk.seen(1, p.node.global_position)

func dodge() -> void:
	var h: Node3D = A.hero()
	if h == null or A.car or dodge_t > 0.0: return
	dodge_t = DODGE; var p := target(); var away := Vector3(0, 0, 1).rotated(Vector3.UP, h.yaw)
	if not p.is_empty():
		away = h.global_position - p.node.global_position; away.y = 0.0; away = away.normalized().rotated(Vector3.UP, 0.9)
		if p.get("wind", 0.0) > 0.0: counter_t = 1.4; p.erase("wind"); p["swing_t"] = 1.4; p["stun"] = 0.6   # he swung at air
	_slide(h, h.global_position + away * 1.3, 0.2)

## Is somebody squaring up to you? Then Circle dodges instead of reloading.
func on() -> bool:
	for p in A.peds: if p.has("fight") and not p.dead and p.node.global_position.distance_to(A.hero().global_position) < 6.0: return true
	return false

func _physics_process(dt: float) -> void:
	dodge_t = maxf(0.0, dodge_t - dt); counter_t = maxf(0.0, counter_t - dt)

## Back on their feet without their car: that's a phone call. True when they (or a witness) made it.
func _report(p: Dictionary) -> bool:
	if not p.has("robbed"): return false
	p.erase("robbed")
	if A.wanted == 0: A.folk.seen(1, p.node.global_position)
	return p.get("calling", false)

## One person's side of it. True while the fight has hold of them.
func tick(p: Dictionary, n: Node3D, dt: float) -> bool:
	if p.get("out_t", 0.0) > 0.0:
		p.out_t -= dt
		if p.out_t > 0.0: return true
		p["hp"] = 60.0; p["stun"] = 1.6
		if p.get("hurled", false): p["fight"] = 15.0; p["swing_t"] = 0.6   # that was their car
		else: p["scared"] = true
		p.erase("hurled")
		var doll = p.get("doll"); p.erase("doll")
		if is_instance_valid(doll): doll.get_up(n, p.anim, "Stand_Up1", 1.4)
		elif p.anim and p.anim.has_animation("Stand_Up1"): p.anim.get_animation("Stand_Up1").loop_mode = Animation.LOOP_NONE; p.anim.play("Stand_Up1", 0.2, 1.4)
		return true
	if p.get("stun", 0.0) > 0.0: p.stun -= dt; return true
	if p.has("scared"):
		if p.scared:   # legs it, once
			p.scared = false
			if _report(p): return false
			p.speed = 4.6; p["react_t"] = 7.0
			if p.anim and p.anim.has_animation("Run_02"): p.anim.get_animation("Run_02").loop_mode = Animation.LOOP_LINEAR; p.anim.play("Run_02", 0.15)
		return false
	if not p.has("fight"): return false
	p.fight -= dt; var h: Node3D = A.hero(); var d: Vector3 = h.global_position - n.global_position; d.y = 0.0; var l := d.length()
	var theirs: bool = A.car != null and p.get("robbed", 0) == A.car.get_instance_id() and absf(A.car_v) < 7.0   # their own car, still in reach: they go for you through the window
	var reach := REACH + (0.7 if theirs else 0.0)
	if p.fight <= 0.0 or l > 16.0 or (A.car and not theirs) or A.dying:   # had enough
		p.erase("fight"); p.erase("wind"); p.speed = 1.3
		if _report(p): return false
		if p.anim and p.anim.has_animation("Casual_Walk"): p.anim.play("Casual_Walk", 0.2)
		return false
	n.rotation.y = lerp_angle(n.rotation.y, atan2(d.x, d.z), minf(1.0, 10.0 * dt))
	if p.get("wind", 0.0) > 0.0:
		p.wind -= dt
		if p.wind <= 0.0: p.erase("wind"); _theirs(p, d, l)
		return true
	if l > reach + 0.25:
		var to := n.global_position + d / l * minf(3.2 * dt, l - reach)
		if not A.city.blocked(Vector2(to.x, to.z)): n.global_position = to
		if p.anim and p.anim.has_animation("Run_02") and p.anim.current_animation != "Run_02": p.anim.play("Run_02", 0.15)
		return true
	if p.anim and p.anim.has_animation("Idle") and p.anim.current_animation == "Run_02": p.anim.play("Idle", 0.15)
	p["swing_t"] = float(p.get("swing_t", 1.0)) - dt
	if p.swing_t <= 0.0: p.swing_t = randf_range(1.1, 2.0); p["wind"] = WINDUP; _wind(p)
	return true

## Theirs, slower than yours so you can see it coming: it lands as WINDUP runs out.
func _wind(p: Dictionary) -> void:
	_throw(p.node, p.node, 0.0, p.anim, OPEN + ["uppercut", "overhand"], 1.3)
	var arms: SkeletonModifier3D = Arms.on(p.node, p.node) if thrown != "jab" else null
	if arms: arms.t = -0.35

func _theirs(p: Dictionary, d: Vector3, l: float) -> void:
	if dodge_t > 0.0 or l > REACH + (1.3 if A.car else 0.6): return
	taken += 1; _feel(A.hero().global_position + Vector3(0, 1.5, 0), false); A.hurt(BLOW)
	if not A.car: _slide(A.hero(), A.hero().global_position + d / maxf(l, 0.01) * 0.3, 0.12)
