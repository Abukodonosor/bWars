## Combat rules: target acquisition, attack windups, melee strikes,
## projectiles, damage types and splash. Owned by the World; split out so the
## combat rules can change without touching movement or the economy.
##
## Attack cycle (all in ticks, all integer math):
##   1. In range (edge to edge, beyond min_range) and off cooldown: the attack
##      starts. Cooldown restarts now, so attacks start exactly `cooldown`
##      apart. Event "attack_windup".
##   2. `windup` ticks later the unit strikes (melee) or launches a projectile
##      (ranged). A unit winding up does nothing else; any new order, or the
##      target becoming invalid, cancels it ("attack_cancelled") and refunds
##      the cooldown.
##   3. Melee lands if the target is still within range + MELEE_LEEWAY,
##      else whiffs ("attack_hit" with hit false). Projectiles resolve on
##      arrival (see _update_projectile).
## Units never back off by themselves (no automatic kiting): a ranged unit with
## its target inside min_range just holds fire.
extends RefCounted

const Fixed = preload("fixed.gd")
const GameData = preload("game_data.gd")
const Entity = preload("entity.gd")
const Projectile = preload("projectile.gd")

## How far a target may step out of melee reach during the windup and still
## be hit (fixed-point): a swing should not whiff on a target that is barely
## moving.
const MELEE_LEEWAY := Fixed.SCALE / 2
## A homing shot chasing something faster than itself gives up after this.
const PROJECTILE_MAX_TICKS := 10 * Fixed.TICK_RATE
## Units busy with a low-priority target look for a threat this often
## (staggered by id), so a big army is not an every-tick O(n^2) scan.
const RETARGET_TICKS := 10

## The World (untyped: world.gd preloads this file). Held weakly: the World
## owns this object, and a strong back-reference would be a RefCounted cycle
## that leaks every World.
var world:
	get:
		return _world_ref.get_ref()
var _world_ref: WeakRef
var _projectiles: Array[Projectile] = []
var _next_projectile_id := 1


func _init(owner_world) -> void:
	_world_ref = weakref(owner_world)


func projectiles() -> Array[Projectile]:
	return _projectiles


func hash_into(h) -> void:
	h.add_int(_next_projectile_id)
	h.add_int(_projectiles.size())
	for p in _projectiles:
		p.hash_into(h)


# --- Rules ---

## Whether an attack of type `ad` owned by `owner` may damage `target`: the
## layer and hostility rules of World.can_attack, minus the attacker checks,
## so a projectile still lands after its shooter died.
func can_damage(owner: int, ad: GameData.UnitDef, target: Entity, ignore_hostility := false) -> bool:
	if target == null or not target.alive or target.kind == Entity.Kind.RESOURCE:
		return false
	# Same owner never fights; neutral creeps (-1) and players fight each other.
	# ignore_hostility: a forced attack (force_attack.gd), checked by the caller.
	if not ignore_hostility and not world.is_hostile(owner, target.owner):
		return false
	if target.kind == Entity.Kind.BUILDING and (world.data.buildings[target.type_id] as GameData.BuildingDef).has_tag(GameData.TAG_INVULNERABLE):
		return false
	if target.hidden or target.burrowed:
		return false
	# Ground effects (pools, webs, traps) are summoned units nobody can hit.
	if target.kind == Entity.Kind.UNIT and world.data.is_invulnerable_unit(target.type_id):
		return false
	if target.air:
		# A ground body cannot reach up to strike a flyer, whatever the data
		# says (towers and traps included); flyers fight flyers in melee.
		return ad.can_target_air() and (ad.air or ad.is_ranged())
	return ad.can_target_ground()


## Damage one attack of `ad` does to `target` after the damage table, bonus_vs
## tags and armor points. Multipliers are combined before one division so the
## result does not depend on tag order. `attacker`, when still alive, adds hero
## level and damage buffs (abilities.gd).
func damage_for(ad: GameData.UnitDef, target: Entity, attacker: Entity = null, base_override := -1) -> int:
	var raw_base: int = ad.attack_damage if base_override < 0 else base_override
	var base: int = raw_base if attacker == null else world.abilities.attack_damage(attacker, raw_base)
	var armor_type := armor_type_of(target)
	var num: int = base * world.data.damage_percent(ad.damage_type, armor_type)
	var den := 100
	var tags := _tags_of(target)
	# bonus_vs keys match target tags or the target's armor type ("structure").
	for tag: String in ad.bonus_vs:
		if tags.has(tag) or tag == armor_type:
			num *= int(ad.bonus_vs[tag])
			den *= 100
	var raw := num / den
	# Elements and evolved resistances (sim/evolution.gd): only when a side evolved.
	if (attacker != null and attacker.evolution != null) or target.evolution != null:
		raw = raw * world.evolution.damage_percent(attacker, target, ad.damage_type) / 100
	if raw <= 0:
		return 0
	return world.damage_against(raw, world._armor(target))


func armor_type_of(e: Entity) -> String:
	if e.kind == Entity.Kind.BUILDING:
		return (world.data.buildings[e.type_id] as GameData.BuildingDef).armor_type
	return (world.data.units[e.type_id] as GameData.UnitDef).armor_type


func _tags_of(e: Entity) -> Array[String]:
	if e.kind == Entity.Kind.BUILDING:
		return (world.data.buildings[e.type_id] as GameData.BuildingDef).tags
	return (world.data.units[e.type_id] as GameData.UnitDef).tags


## Edge-to-edge distance (negative when overlapping). Buildings are their
## rectangular footprint, the same shape movement and collision use, so a
## unit that walked up to a wall is in reach of it.
static func gap(a: Entity, b: Entity) -> int:
	if b.half_extents != Vector2i.ZERO:
		return _rect_gap(b, a.position) - a.radius
	if a.half_extents != Vector2i.ZERO:
		return _rect_gap(a, b.position) - b.radius
	return Fixed.dist(a.position, b.position) - a.radius - b.radius


static func _rect_gap(r: Entity, p: Vector2i) -> int:
	var dx := maxi(absi(p.x - r.position.x) - r.half_extents.x, 0)
	var dy := maxi(absi(p.y - r.position.y) - r.half_extents.y, 0)
	return Fixed.isqrt(dx * dx + dy * dy)


## Inside the attack's dead zone. Only attacks with a min_range have one:
## bodies overlap all the time (no unit collision), so a plain `gap < 0`
## must still allow the strike.
static func _too_close(ud: GameData.UnitDef, g: int) -> bool:
	return ud.attack_min_range > 0 and g < ud.attack_min_range


# --- Acquisition ---

var _candidates: Array = []

## Auto-acquire for idle and attack-moving units. Keeps the current target
## while it stays valid, in sight and firable, unless a better-ranked enemy
## (see _rank) appears. Returns false when there is nothing to fight.
func engage(u: Entity) -> bool:
	# One WeakRef lookup instead of one per `world.` (hot path).
	var w = world
	if u.hidden or u.burrowed or u.sleeping:
		return false
	var ud: GameData.UnitDef = w.data.attack_def(u.type_id)
	if ud == null or ud.attack_damage <= 0:
		return false
	# Idle workers and healers only answer whoever hit them.
	if u.order == Entity.Order.IDLE and u.is_unit() and w.defense.is_passive(w.data.units[u.type_id]):
		u.attack_target = w.defense.idle_target(u, ud)
		var foe: Entity = w.get_entity(u.attack_target)
		if foe == null:
			return false
		fight(u, foe)
		return true
	var t: Entity = w.get_entity(u.attack_target)
	if t != null and not _acquirable(u, ud, t):
		t = null
	var recheck: bool = t != null and _rank(u, t) > 0 and (w.tick + u.id) % RETARGET_TICKS == 0
	if t == null or recheck:
		var best := acquire(u, ud)
		if best != null and (t == null or _rank(u, best) < _rank(u, t)):
			t = best
	u.attack_target = t.id if t != null else -1
	if t == null:
		return false
	fight(u, t)
	return true


## Best enemy in sight: lowest _rank, then nearest edge, then lowest id.
func acquire(u: Entity, ud: GameData.UnitDef) -> Entity:
	var best: Entity = null
	var best_rank := 0
	var best_d := 0
	# Only enemies in sight can qualify, so scan the spatial index instead of
	# every entity; ties go to the lowest id, as the old id-order scan did.
	_candidates.clear()
	# Scan as far as the unit sees now: night sight can exceed base sight
	# (spiders), and _acquirable checks the same radius.
	world.target_candidates(u, world.vision_range(u), _candidates)
	for e: Entity in _candidates:
		if not _acquirable(u, ud, e):
			continue
		var r := _rank(u, e)
		var d := Fixed.dist(u.position, e.position) - e.radius
		if best == null or r < best_rank or (r == best_rank and (d < best_d or d == best_d and e.id < best.id)):
			best = e
			best_rank = r
			best_d = d
	return best


func _acquirable(u: Entity, ud: GameData.UnitDef, e: Entity) -> bool:
	# Cheap box reject first: on a big map most entities are far away, and
	# the rule checks below cost far more than two subtractions.
	var reach: int = ud.acquire_range + e.radius
	if absi(u.position.x - e.position.x) > reach or absi(u.position.y - e.position.y) > reach:
		return false
	if not world.can_attack(u, e):
		return false
	# Sight shrinks or grows with the time of day (day_night.gd). Cheaper than
	# the fog lookup, so it runs first.
	if Fixed.dist(u.position, e.position) - e.radius > world.vision_range(u):
		return false
	# Fog of war: only what the owner (or a vision-sharing ally) sees.
	if not world.vision.can_see(u.owner, e):
		return false
	# Sleeping creeps, obstacles and caches are only fought on an explicit order (WC3).
	if e.owner < 0 and (world.neutral.is_asleep(e) or world.neutral.only_on_order(e)):
		return false
	return not _too_close(ud, gap(u, e))


## Target preference: 0 = anything that can hurt `u` back (units, towers),
## 1 = any other unit, 2 = any other building. Units shoot whatever is
## shooting them before workers and walls.
func _rank(u: Entity, e: Entity) -> int:
	if world.can_attack(e, u):
		return 0
	return 2 if e.kind == Entity.Kind.BUILDING else 1


# --- Attacking ---

## Close in until in range, then start an attack when off cooldown.
## Buildings never move: out of range they just wait.
func fight(u: Entity, t: Entity) -> void:
	# One WeakRef lookup instead of one per `world.` (hot path).
	var w = world
	var ud: GameData.UnitDef = w.data.attack_def(u.type_id)
	var g := gap(u, t)
	if g > ud.attack_range:
		if u.is_unit():
			# Stops exactly at range (world steering), no overshoot into the target.
			w._chase(u, t, ud.attack_range)
		return
	if _too_close(ud, g) or u.attack_cooldown > 0:
		return
	# Attack-speed buffs and auras (abilities.gd) shorten the cooldown.
	u.attack_cooldown = w.abilities.attack_cooldown(u, ud.attack_cooldown_ticks)
	u.windup_target = t.id
	u.windup_timer = ud.attack_windup_ticks
	w._event("attack_windup", {"attacker": u.id, "target": t.id,
		"kind": "ranged" if ud.is_ranged() else "melee", "windup_ticks": ud.attack_windup_ticks,
		"damage_type": ud.damage_type})
	if u.windup_timer == 0:
		_release(u)


## One tick of a finished building's weapon (towers, traps): same cycle as
## units, without moving.
func update_building(b: Entity) -> void:
	if world.data.attack_def(b.type_id) == null:
		return
	if b.attack_cooldown > 0:
		b.attack_cooldown -= 1
	if update_windup(b):
		return
	engage(b)


## Ticks a running windup. Returns true while the unit is busy winding up
## (it must not move or pick another action this tick).
func update_windup(u: Entity) -> bool:
	if u.windup_timer <= 0:
		return false
	u.windup_timer -= 1
	if u.windup_timer == 0:
		_release(u)
	return true


## Drops a windup that has not released yet. Called when the unit's order
## changes; the cooldown is refunded since nothing was thrown.
func cancel_windup(u: Entity) -> void:
	if u.windup_timer <= 0 and u.windup_target < 0:
		return
	if u.windup_timer > 0:
		u.attack_cooldown = 0
		world._event("attack_cancelled", {"attacker": u.id, "target": u.windup_target})
	u.windup_timer = 0
	u.windup_target = -1


## The windup finished: strike or launch.
func _release(u: Entity) -> void:
	# One WeakRef lookup instead of one per `world.` (hot path).
	var w = world
	var ud: GameData.UnitDef = w.data.attack_def(u.type_id)
	var t: Entity = w.get_entity(u.windup_target)
	u.windup_target = -1
	if t == null or not w.can_attack(u, t):
		u.attack_cooldown = 0
		w._event("attack_cancelled", {"attacker": u.id, "target": t.id if t != null else -1})
		return
	if ud.is_ranged():
		_launch(u, ud, t)
		return
	var hit := gap(u, t) <= ud.attack_range + MELEE_LEEWAY
	w._event("attack_hit", {"attacker": u.id, "target": t.id, "hit": hit, "pos": t.position})
	# Deprecated alias kept for client code written before windups existed.
	w._event("attacked", {"attacker": u.id, "target": t.id, "damage": damage_for(ud, t, u) if hit else 0, "ranged": false})
	if not hit:
		return
	_damage(u.id, ud, t, false)
	_splash(u.id, u.owner, ud, t.position, t)
	_after_kill_check(u, t)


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


## An ATTACK order ends with its target; auto-acquired targets are dropped so
## the next tick picks a new one. A shot can land after its shooter moved on
## to another target: that newer order is left alone.
func _after_kill_check(u: Entity, t: Entity) -> void:
	if t.alive or u.attack_target != t.id:
		return
	if u.order == Entity.Order.ATTACK:
		world._clear_order(u)
	else:
		u.attack_target = -1


# --- Projectiles ---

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

## Full damage to every other valid enemy whose body overlaps the splash
## circle around `center`. `primary` (already damaged) is skipped.
## Splash falls off with distance when the attack sets splash_falloff: full
## damage while the body is within half the radius, then linearly down to
## splash_edge_pct at the edge. Ground shells (`ground_only`) skip flyers.
func _splash(attacker_id: int, owner: int, ad: GameData.UnitDef, center: Vector2i, primary: Entity,
		base_override := -1, radius_override := -1, ground_only := false) -> void:
	var radius := ad.splash_radius if radius_override < 0 else radius_override
	if radius <= 0:
		return
	# Snapshot first: deaths during the loop must not change who was in range.
	var victims: Array[Entity] = []
	var pcts: Array[int] = []
	for e: Entity in world.entities():
		if e == primary or not can_damage(owner, ad, e) or (ground_only and e.air):
			continue
		var d := Fixed.dist(center, e.position) - e.radius
		if d > radius:
			continue
		victims.append(e)
		pcts.append(falloff_pct(ad.splash_edge_pct, d, radius))
	for i in victims.size():
		_damage(attacker_id, ad, victims[i], true, base_override, pcts[i])


## Percent of splash damage at edge distance `d` (fixed-point) in `radius`.
static func falloff_pct(edge_pct: int, d: int, radius: int) -> int:
	var core := radius / 2
	if edge_pct >= 100 or d <= core:
		return 100
	return 100 - (100 - edge_pct) * (d - core) / maxi(1, radius - core)


func _damage(attacker_id: int, ad: GameData.UnitDef, t: Entity, splash: bool, base_override := -1,
		pct := 100) -> void:
	if not t.alive:
		return
	var dmg := damage_for(ad, t, world.get_entity(attacker_id), base_override)
	if pct < 100:
		dmg = maxi(1, dmg * pct / 100)
	# Standing in a burning zone (sim/ignition.gd) makes every hit hurt more.
	dmg = dmg * world.abilities.ignition.taken_pct(t) / 100
	# Ringed in and cut off from friends (sim/encircle.gd): a small payoff.
	if t.encircled:
		dmg = dmg * world.encircle.taken_pct(t) / 100
	world._wake_on_hit(t)
	world.defense.on_hit(t, attacker_id)
	t.hp -= dmg
	world._event("damaged", {"id": t.id, "attacker": attacker_id, "amount": dmg,
		"damage_type": ad.damage_type, "splash": splash, "hp": maxi(t.hp, 0)})
	if t.hp <= 0:
		world._kill(t, attacker_id)
	elif not splash and t.evolution != null:
		world.evolution.on_hit(world.get_entity(attacker_id), t)
