## Combat, second layer (extends combat_base.gd): launching projectiles and
## barrages, and moving them to impact each tick.
extends "combat_base.gd"

func _launch(u: Entity, ud: GameData.UnitDef, t: Entity) -> void:
	var p := Projectile.new()
	p.id = _next_projectile_id
	_next_projectile_id += 1
	p.owner = u.owner
	p.attacker_id = u.id
	p.attacker_type = u.type_id
	p.target_id = t.id
	p.position = u.position
	p.aim = t.position
	p.speed = ud.projectile_speed
	p.homing = ud.projectile_homing
	p.target_air = t.air
	p.ticks_left = PROJECTILE_MAX_TICKS
	_prepare_flight(p, ud)
	_projectiles.append(p)
	_spawned_event(p, ud)
	world._event("attacked", {"attacker": u.id, "target": t.id, "damage": 0, "ranged": true})


## Flight data the client needs to draw the shot (launch point, flight time,
## arc). A ballistic shell flies at its speed, so the flight time follows the
## distance; it never chases.
func _prepare_flight(p: Projectile, ud: GameData.UnitDef) -> void:
	p.trajectory = ud.trajectory
	p.arc_height = ud.arc_height
	p.launch_pos = p.position
	p.flight_ticks = maxi(1, ceili(float(Fixed.dist(p.position, p.aim)) / maxi(1, p.speed)))
	p.elapsed = 0


func _spawned_event(p: Projectile, ud: GameData.UnitDef) -> void:
	world._event("projectile_spawned", {"projectile": p.id, "attacker": p.attacker_id, "target": p.target_id,
		"pos": p.position, "aim": p.aim, "speed": p.speed, "homing": p.homing,
		"target_air": p.target_air, "damage_type": ud.damage_type, "attacker_type": p.attacker_type,
		"trajectory": p.trajectory, "arc_height": p.arc_height, "flight_ticks": p.flight_ticks})


## A barrage (volley ability): `count` ballistic shells from `caster` onto
## points spread around `aim` (deterministic ring offsets), each dealing
## `amount` (before the damage table and armor) in `splash` radius, with the
## caster's damage type and splash falloff. Returns the shell count.
func launch_barrage(caster: Entity, aim: Vector2i, count: int, amount: int, spread: int, splash: int, speed: int) -> int:
	var ud: GameData.UnitDef = world.data.attack_def(caster.type_id)
	if ud == null:
		return 0
	for k in count:
		var p := Projectile.new()
		p.id = _next_projectile_id
		_next_projectile_id += 1
		p.owner = caster.owner
		p.attacker_id = caster.id
		p.attacker_type = caster.type_id
		p.target_id = -1
		p.position = caster.position
		p.aim = aim + _spread_offset(k, count, spread)
		p.speed = speed
		p.homing = false
		p.ticks_left = PROJECTILE_MAX_TICKS
		p.damage_override = amount
		p.splash_override = splash
		_prepare_flight(p, ud)
		p.trajectory = "ballistic"
		p.arc_height = maxi(ud.arc_height, Fixed.from_float(3.0))
		_projectiles.append(p)
		_spawned_event(p, ud)
	return count


## Point k of n spread inside a circle of `spread` (centre first, then rings
## of 6), fixed-point integer math only.
static func _spread_offset(k: int, n: int, spread: int) -> Vector2i:
	if k == 0 or n <= 1:
		return Vector2i.ZERO
	const DIRS: Array[Vector2i] = [Vector2i(1000, 0), Vector2i(500, 866), Vector2i(-500, 866),
		Vector2i(-1000, 0), Vector2i(-500, -866), Vector2i(500, -866)]
	var ring := 1 + (k - 1) / 6
	var rings := 1 + (n - 2) / 6
	var r := spread * ring / rings
	return DIRS[(k - 1 + ring) % 6] * r / 1000


## Moves every projectile one tick, in id order, and resolves arrivals.
## Runs before units act, so a shot launched this tick first moves next tick.
func update_projectiles() -> void:
	if _projectiles.is_empty():
		return
	var flying: Array[Projectile] = []
	for p in _projectiles:
		if not _update_projectile(p):
			flying.append(p)
	_projectiles = flying


## Returns true once the projectile is done (impact or fizzle).
## Homing: re-aims at the target each tick, so it hits unless the target dies,
## vanishes (burrow, tunnel, mutation) or outruns it. Ballistic: flies to the
## launch-time position and hits only if the target is still within its own
## radius of that point. Splash lands on the impact point either way.
func _update_projectile(p: Projectile) -> bool:
	var ad: GameData.UnitDef = world.data.attack_def(p.attacker_type)
	var t: Entity = world.get_entity(p.target_id)
	var valid: bool = t != null and (can_damage(p.owner, ad, t)
		or world.force_attack.allows_projectile(p.attacker_id, t) and can_damage(p.owner, ad, t, true))
	if p.homing and valid:
		p.aim = t.position
	var next := Fixed.step_toward(p.position, p.aim, p.speed)
	p.velocity = next - p.position
	p.position = next
	p.ticks_left -= 1
	p.elapsed += 1
	if p.position != p.aim:
		if p.ticks_left > 0:
			return false
		world._event("projectile_impact", {"projectile": p.id, "attacker": p.attacker_id,
			"target": p.target_id, "pos": p.position, "hit": false, "expired": true})
		return true
	# A ballistic shell lands on the ground: it cannot hit a flyer.
	var hit := valid and Fixed.dist(p.position, t.position) <= t.radius \
		and not (p.trajectory == "ballistic" and t.air)
	world._event("projectile_impact", {"projectile": p.id, "attacker": p.attacker_id,
		"target": p.target_id, "pos": p.position, "hit": hit, "expired": false,
		"trajectory": p.trajectory})
	if hit:
		_damage(p.attacker_id, ad, t, false, p.damage_override)
	_splash(p.attacker_id, p.owner, ad, p.position, t if hit else null, p.damage_override, p.splash_override,
		p.trajectory == "ballistic")
	var shooter: Entity = world.get_entity(p.attacker_id)
	if hit and shooter != null:
		_after_kill_check(shooter, t)
	return true


# --- Damage ---
