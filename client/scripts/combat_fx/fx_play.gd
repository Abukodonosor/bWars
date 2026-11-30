## Effects callable by entity id (play_*) for combat_fx.gd.
extends "res://scripts/combat_fx/fx_base.gd"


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
func play_strike(attacker_id: int, _target_id := -1, kind := "") -> void:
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
		if tp == null:
			return null
		return (tp as Vector3) + Vector3(0, _height_of(target_id) * 0.5, 0)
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
	var traj: Variant = ud.get("trajectory")
	if traj is String:
		out.trajectory = traj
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
