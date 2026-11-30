## Cosmetic combat from sim state and events: attack wind-ups and strikes on
## the models, projectiles with trails, impact splashes, hit sparks and ichor
## puffs, hit reactions and deaths. Purely visual; never touches the sim.
##
## Two event dialects are understood:
##  * combat with windups/projectiles (attack_windup, attack_hit,
##    attack_cancelled, projectile_spawned, projectile_impact, damaged, died)
##  * the older instant combat ("attacked" with a ranged flag, "died"); the
##    wind-up is then inferred from the attacker's cooldown and the projectile
##    is flown client-side.
## Every effect is also callable by entity id (play_*), so new sim events can
## be wired to them without touching the animation code.
extends Node3D

const World = preload("res://sim/world.gd")
const Entity = preload("res://sim/entity.gd")
const Fixed = preload("res://sim/fixed.gd")
const EntityViews = preload("res://scripts/entity_views.gd")
const Burst = preload("res://scripts/fx_burst.gd")
const Projectile = preload("res://scripts/fx_projectile.gd")
const PerfStats = preload("res://scripts/perf_stats.gd")
const Ballistics = preload("res://scripts/ballistics.gd")

## Client-side projectile speed (world units/s) when the sim does not fly one.
const FALLBACK_PROJECTILE_SPEED := 16.0
## Inferred wind-up length before an "attacked" event (old dialect).
const INFERRED_WINDUP_S := 0.3

var world: World
var views: Node3D

## Set once the sim sends attack_windup / projectile_spawned events.
var _sim_windups := false
var _sim_projectiles := false
## attacker id -> {"t": seconds elapsed, "dur": seconds, "kind": String}
var _windups: Dictionary = {}
## sim projectile id -> Projectile node
var _projectiles: Dictionary = {}
## Landed projectiles waiting for reuse (no per-shot node creation).
var _pool: Array = []
const POOL_MAX := 64


# --- events ---

## Call with world.events after each sim step.
func on_events(events: Array[Dictionary]) -> void:
	PerfStats.sim_end()   # game.gd calls this right after world.step()
	for ev in events:
		match str(ev["type"]):
			"attack_windup":
				_sim_windups = true
				var ticks := int(ev.get("windup_ticks", 0))
				play_windup(int(ev["attacker"]), str(ev.get("kind", "")), float(ticks) / Fixed.TICK_RATE)
			"attack_cancelled":
				cancel_windup(int(ev["attacker"]))
			"attack_hit":
				play_strike(int(ev["attacker"]), int(ev["target"]), "melee")
				if bool(ev.get("hit", true)):
					play_hit(int(ev["target"]), int(ev["attacker"]), 1.0, "melee")
			"projectile_spawned":
				_sim_projectiles = true
				var a := int(ev["attacker"])
				play_strike(a, int(ev.get("target", -1)), "ranged")
				var aim: Variant = EntityViews.to_3d(ev["aim"]) if ev.has("aim") else null
				var spd := Fixed.to_float(int(ev.get("speed", 0))) * Fixed.TICK_RATE
				var node := spawn_projectile(a, int(ev.get("target", -1)), _style_of(str(ev.get("attacker_type", "")),
						str(ev.get("damage_type", ""))), aim, spd if spd > 0.0 else FALLBACK_PROJECTILE_SPEED,
						bool(ev.get("homing", false)))
				if node != null:
					_projectiles[int(ev["projectile"])] = node
			"projectile_impact":
				var node: Node = _projectiles.get(int(ev["projectile"]))
				_projectiles.erase(int(ev["projectile"]))
				var at := EntityViews.to_3d(ev["pos"]) if ev.has("pos") else Vector3.ZERO
				if node != null and is_instance_valid(node):
					(node as Projectile).land(at + Vector3(0, 0.5, 0), not bool(ev.get("expired", false)))
				if bool(ev.get("hit", false)):
					play_hit(int(ev.get("target", -1)), int(ev.get("attacker", -1)), 0.8, "ranged")
			"damaged":
				# Splash victims (and anything not already reacting to a hit).
				if bool(ev.get("splash", false)):
					play_hit(int(ev["id"]), int(ev.get("attacker", -1)), 0.6, "splash")
			"attacked":
				if _sim_windups:
					continue   # covered by attack_hit / projectile_spawned
				var a := int(ev["attacker"])
				var t := int(ev["target"])
				var ranged := bool(ev.get("ranged", false))
				play_strike(a, t, "ranged" if ranged else "melee")
				if ranged:
					var node := spawn_projectile(a, t, _style_of(_type_of(a), ""))
					if node != null:
						node.landed.connect(func(_at: Vector3, _st: String) -> void: play_hit(t, a, 0.8, "ranged"),
								CONNECT_ONE_SHOT)
				else:
					play_hit(t, a, 1.0, "melee")
			"cast_started":
				var caster := _rig(int(ev.get("id", -1)))
				if caster != null and caster.has_method("play_cast"):
					caster.call("play_cast", str(ev.get("ability", "")), "start")
			"ability_cast":
				if str(ev.get("ability", "")).contains("volley"):
					var tp: Variant = ev.get("target_pos")
					if tp is Vector2i:
						spawn_volley(int(ev.get("id", -1)), EntityViews.to_3d(tp), 10, 1.8)
				var caster := _rig(int(ev.get("id", -1)))
				if caster != null and caster.has_method("play_cast"):
					caster.call("play_cast", str(ev.get("ability", "")), "cast")
			"deposited":
				play_deposit(int(ev["id"]), int(ev.get("amount", 0)), str(ev.get("resource", "")))
			"construction_progress":
				play_build_dust(int(ev["id"]))
			"mutated":
				views.mark_mutation(int(ev["from_id"]), int(ev["to_id"]))
				play_mutation_exit(int(ev["to_id"]))
			"died":
				var id := int(ev["id"])
				cancel_windup(id)
				views.mark_dying(id)
				if int(ev.get("kind", Entity.Kind.UNIT)) == Entity.Kind.UNIT:
					play_death_splash(id)


func _process(delta: float) -> void:
	if world == null or views == null:
		return
	_shake_tick(delta)
	for id: int in _windups.keys():
		var w: Dictionary = _windups[id]
		w.t += delta
		var rig := _rig(id)
		if rig == null:
			_windups.erase(id)
			continue
		rig.call("set_windup", clampf(w.t / maxf(w.dur, 0.05), 0.0, 1.0), w.kind, w.dur)
	if not _sim_windups:
		_infer_windups()


## Old dialect: a unit in range with its cooldown nearly done is winding up.
func _infer_windups() -> void:
	var windup_ticks := INFERRED_WINDUP_S * Fixed.TICK_RATE
	for e in world.entities():
		if not e.is_unit() or e.attack_target < 0:
			continue
		var rig := _rig(e.id)
		if rig == null:
			continue
		var amount := 0.0
		var t := world.get_entity(e.attack_target)
		var ud = world.data.units.get(e.type_id)
		if t != null and ud != null and ud.attack_damage > 0 and e.attack_cooldown > 0:
			var span := minf(windup_ticks, ud.attack_cooldown_ticks * 0.6)
			var in_range: bool = Fixed.dist(e.position, t.position) <= ud.attack_range + e.radius + t.radius + 200
			if in_range and e.attack_cooldown <= span:
				amount = 1.0 - e.attack_cooldown / maxf(span, 1.0)
		rig.call("set_windup", amount, _kind_of(e.type_id))


# --- helpers callable by id ---

## Starts (or restarts) an attack wind-up on `id` lasting `seconds`.
func play_windup(id: int, kind := "", seconds := INFERRED_WINDUP_S) -> void:
	if kind == "":
		kind = _kind_of(_type_of(id))
	if seconds <= 0.0:
		return
	_windups[id] = {"t": 0.0, "dur": seconds, "kind": kind}


func cancel_windup(id: int) -> void:
	_windups.erase(id)
	var rig := _rig(id)
	if rig != null:
		rig.call("set_windup", 0.0)


## The attack itself: lunge and bite, or the spit/sting release.
func play_strike(attacker_id: int, target_id := -1, kind := "") -> void:
	_windups.erase(attacker_id)
	var rig := _rig(attacker_id)
	if rig != null:
		rig.call("strike", kind)


## Hit reaction on `target_id`: flinch away from the attacker, flash, and
## a burst at the wound (sparks for melee on chitin, ichor for everyone).
func play_hit(target_id: int, attacker_id := -1, strength := 1.0, kind := "melee") -> void:
	var at: Variant = views.interpolated_position(target_id)
	if at == null:
		return
	var from := Vector3.ZERO
	var a: Variant = views.interpolated_position(attacker_id) if attacker_id >= 0 else null
	if a != null:
		from = (a as Vector3) - (at as Vector3)
	# Heavy attackers (major, tarantula, capitals) knock harder.
	var attacker := _rig(attacker_id) if attacker_id >= 0 else null
	if attacker != null and attacker.has_method("attack_impact"):
		strength *= float(attacker.call("attack_impact"))
	var rig := _rig(target_id)
	if rig != null and rig.has_method("hit"):
		rig.call("hit", from, strength)
	var h := _height_of(target_id)
	var p := (at as Vector3) + Vector3(0, h * 0.55, 0)
	# Screen-space punch: a white star at the wound; heavy hitters shake the
	# ground a little (scaled by distance to what the camera looks at).
	add_child(Burst.star(p, 0.35 + 0.25 * clampf(strength, 0.0, 2.0)))
	if strength >= 1.2:
		add_shake(0.25 * (strength - 1.0), at)
	if from != Vector3.ZERO:
		p += Vector3(from.x, 0, from.z).normalized() * _radius_of(target_id) * 0.6
	var e := world.get_entity(target_id)
	if e != null and e.kind == Entity.Kind.BUILDING:
		add_child(Burst.dirt(p, strength))
		return
	if kind == "melee":
		add_child(Burst.sparks(p, from.normalized() if from != Vector3.ZERO else Vector3.UP, strength))
	add_child(Burst.ichor(p, _ichor_color(_type_of(target_id)), strength))


## A projectile from `attacker_id` toward `target_id` (or `aim`). `style`:
## "acid" | "fire" | "stinger" | "venom". Returns the node; it emits
## `landed` on arrival and splashes there.
func spawn_projectile(attacker_id: int, target_id := -1, style := "", aim: Variant = null,
		speed := FALLBACK_PROJECTILE_SPEED, homing := true) -> Projectile:
	var a: Variant = views.interpolated_position(attacker_id)
	if a == null:
		return null
	var type_id := _type_of(attacker_id)
	if style == "":
		style = _style_of(type_id, "")
	var start := (a as Vector3) + Vector3(0, _height_of(attacker_id) * 0.6, 0)
	var rig := _rig(attacker_id)
	if rig != null and rig.has_method("muzzle_world") and (rig as Node3D).is_inside_tree():
		start = rig.call("muzzle_world")   # mouth, sting tip, spine launcher or catapult cup
	if aim == null:
		var tp: Variant = views.interpolated_position(target_id)
		if tp == null:
			return null
		aim = tp
	var aim_v: Vector3 = (aim as Vector3) + Vector3(0, 0.4 if not style in Projectile.SIEGE else 0.0, 0)
	var ad := _attack_def(type_id)
	var dist := Vector2(aim_v.x - start.x, aim_v.z - start.z).length()
	var h := Ballistics.arc_height(str(ad.trajectory), float(ad.arc_height), dist, style)
	var p: Projectile = _pool.pop_back() if not _pool.is_empty() else null
	if p == null:
		p = Projectile.new()
		add_child(p)
		p.landed.connect(_on_landed.bind(p))
	var follow := func() -> Variant:
		var tp: Variant = views.interpolated_position(target_id) if target_id >= 0 else null
		return (tp as Vector3) + Vector3(0, _height_of(target_id) * 0.5, 0) if tp != null else null
	p.launch(start, aim_v, style, speed, homing and not style in Projectile.SIEGE, follow, h, float(ad.splash))
	p.set_meta("attacker", attacker_id)
	return p


## A shell or glob arrived: siege shells get the full impact, then the node
## goes back to the pool.
func _on_landed(at: Vector3, style: String, p: Projectile) -> void:
	if style in Projectile.SIEGE:
		play_siege_impact(at, style, p.splash, int(p.get_meta("attacker", -1)))
	if _pool.size() < POOL_MAX:
		_pool.append(p)
	else:
		p.queue_free()


## Devastating catapult impact: a big splash, an expanding shockwave ring,
## flying debris, a scorch mark that fades, and a camera shake that falls
## off with distance. Units caught in it flinch (the sim's per-victim
## "damaged" splash events play their hit reactions).
func play_siege_impact(at: Vector3, style: String, radius: float, attacker_id := -1) -> void:
	var color: Color = Projectile.STYLES.get(style, Projectile.STYLES.acid_shell).color
	add_child(Burst.splash(at + Vector3(0, 0.2, 0), color, 2.2))
	add_child(Burst.shockwave(at, radius, color))
	add_child(Burst.dirt(at + Vector3(0, 0.3, 0), 1.8))
	add_child(Burst.scorch(at, radius, style))
	add_child(Burst.star(at + Vector3(0, 0.5, 0), 0.9))
	add_shake(0.55, at)
	# Without per-victim splash events (older sims), flinch everyone nearby.
	if not _sim_windups:
		for e in world.entities():
			if e.is_unit() and EntityViews.to_3d(e.position).distance_to(at) <= radius:
				play_hit(e.id, attacker_id, 1.1, "splash")


## A volley: `count` barbs rising from the shooter and raining down around
## `center` within `radius`, staggered. For volley abilities.
func spawn_volley(attacker_id: int, center: Vector3, count := 8, radius := 1.6) -> void:
	for i in count:
		var ang := randf() * TAU
		var d := sqrt(randf()) * radius
		var aim := center + Vector3(cos(ang) * d, 0, sin(ang) * d)
		get_tree().create_timer(i * 0.05).timeout.connect(func() -> void:
			var p := spawn_projectile(attacker_id, -1, "barb", aim, 12.0, false)
			if p != null:
				p._h = maxf(p._h, 2.5))


## The shooter's attack data as the client needs it (tolerant of sims that
## do not parse these fields yet): trajectory, arc_height, splash.
func _attack_def(type_id: String) -> Dictionary:
	var out := {"trajectory": "", "arc_height": 0.0, "splash": 1.5}
	var ud = world.data.units.get(type_id) if world != null else null
	if ud == null:
		return out
	var tr: Variant = ud.get("trajectory")
	if tr is String:
		out.trajectory = tr
	for k in [["arc_height", "arc_height"], ["splash_radius", "splash"]]:
		var v: Variant = ud.get(k[0])
		if v is float:
			out[k[1]] = v
		elif v is int and int(v) > 0:
			out[k[1]] = Fixed.to_float(v)
	return out


## Drop-off: the worker hops as it sets the load down and a small "+N"
## rises over the building it delivered to.
func play_deposit(worker_id: int, amount: int, resource: String) -> void:
	var rig := _rig(worker_id)
	if rig != null and rig.has_method("play_work"):
		rig.call("play_work", "drop")
	var e := world.get_entity(worker_id)
	var at_id: int = int(e.get("dropoff_id")) if e != null and e.get("dropoff_id") != null else -1
	var at: Variant = views.interpolated_position(at_id) if at_id >= 0 else views.interpolated_position(worker_id)
	if at == null or amount <= 0:
		return
	var label := Label3D.new()
	label.text = "+%d" % amount
	label.modulate = Color("8fe06a") if resource == "food" else Color("7cc8ff")
	label.outline_modulate = Color(0, 0, 0, 0.8)
	label.font_size = 40
	label.outline_size = 10
	label.pixel_size = 0.01
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	add_child(label)
	label.global_position = (at as Vector3) + Vector3(randf_range(-0.4, 0.4), _height_of(at_id) + 0.4, 0)
	var tw := label.create_tween().set_parallel(true)
	tw.tween_property(label, "global_position:y", label.global_position.y + 1.2, 0.9)
	tw.tween_property(label, "modulate:a", 0.0, 0.9).set_delay(0.3)
	tw.chain().tween_callback(label.queue_free)


## The mutated unit bursts out: dust and sparks where it emerges.
func play_mutation_exit(unit_id: int) -> void:
	var e := world.get_entity(unit_id)
	if e == null:
		return
	var at := EntityViews.to_3d(e.position) + Vector3(0, 0.4, 0)
	add_child(Burst.dirt(at, 1.2))
	add_child(Burst.sparks(at, Vector3.UP, 1.0))


## Dust off a construction site while its crew works (throttled).
var _dust_at: Dictionary = {}


func play_build_dust(site_id: int) -> void:
	var now := Time.get_ticks_msec()
	if now - int(_dust_at.get(site_id, 0)) < 600:
		return
	_dust_at[site_id] = now
	var at: Variant = views.interpolated_position(site_id)
	if at == null:
		return
	var p := (at as Vector3) + Vector3(randf_range(-1.2, 1.2), 0.3, randf_range(-1.2, 1.2))
	var fx: Node3D = Burst.work("dust", p)
	if fx != null:
		add_child(fx)


## Camera shake: amplitude decays with distance from the camera's focus and
## over time. Uses the camera's h/v offsets, so the RTS camera rig is
## untouched.
var _shake := 0.0


func add_shake(amount: float, at: Variant = null) -> void:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam == null:
		return
	var k := 1.0
	if at != null and cam.get_parent() is Node3D:
		var focus := (cam.get_parent() as Node3D).global_position
		k = clampf(1.0 - focus.distance_to(at) / 30.0, 0.0, 1.0)
	_shake = minf(_shake + amount * k, 1.0)


func _shake_tick(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	if _shake <= 0.0:
		if cam.h_offset != 0.0 or cam.v_offset != 0.0:
			cam.h_offset = 0.0
			cam.v_offset = 0.0
		return
	_shake = maxf(_shake - delta * 2.5, 0.0)
	cam.h_offset = randf_range(-1.0, 1.0) * _shake * 0.25
	cam.v_offset = randf_range(-1.0, 1.0) * _shake * 0.25


## Splatter where a unit died: a heavier ichor burst.
func play_death_splash(id: int) -> void:
	var at: Variant = views.interpolated_position(id)
	if at == null:
		return
	add_child(Burst.ichor((at as Vector3) + Vector3(0, 0.3, 0), _ichor_color(_type_of(id)), 1.6))


# --- lookups ---

func _rig(id: int) -> Node:
	var m: Node = views.model_of(id)
	var r := EntityViews.animated_model(m)
	return r if r != null and r.has_method("set_windup") else null


func _type_of(id: int) -> String:
	var e := world.get_entity(id)
	return e.type_id if e != null else ""


func _height_of(id: int) -> float:
	var v: Variant = views.bar_anchor(id)
	var p: Variant = views.interpolated_position(id)
	if v == null or p == null:
		return 0.6
	return maxf((v as Vector3).y - (p as Vector3).y - 0.35, 0.3)


func _radius_of(id: int) -> float:
	var e := world.get_entity(id)
	return Fixed.to_float(e.radius) if e != null else 0.5


func _kind_of(type_id: String) -> String:
	var ud = world.data.units.get(type_id) if world != null else null
	if ud == null:
		return "melee"
	if ud.has_method("is_ranged"):
		return "ranged" if ud.is_ranged() else "melee"
	return "ranged" if ud.attack_range > World.MELEE_MAX_RANGE else "melee"


static func _style_of(type_id: String, damage_type: String) -> String:
	if type_id.contains("bombardier"):
		return "acid_shell"
	if type_id.contains("slinger"):
		return "silk_ball"
	if type_id.contains("catapult") or type_id.contains("mortar"):
		return "boulder"
	if type_id.begins_with("bee"):
		return "stinger"
	if damage_type == "pierce" or type_id.contains("sniper") or type_id.contains("alate"):
		return "barb"
	if type_id.begins_with("spider") or damage_type == "venom" or damage_type == "poison":
		return "venom"
	if type_id.begins_with("red_") or damage_type == "fire":
		return "fire"
	return "acid"


## Haemolymph colour: insects run yellow-green, spiders pale blue (haemocyanin).
static func _ichor_color(type_id: String) -> Color:
	if type_id.begins_with("spider") or type_id.contains("tarantula"):
		return Color(0.45, 0.7, 0.95)
	if type_id.begins_with("bee"):
		return Color(0.95, 0.8, 0.3)
	return Color(0.7, 0.85, 0.25)
