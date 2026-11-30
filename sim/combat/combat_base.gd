## Combat, first layer (sim/combat.gd extends the chain): constants, state,
## damage rules and geometry, splash and applying damage.
extends RefCounted

const Fixed = preload("../fixed.gd")
const GameData = preload("../game_data.gd")
const Entity = preload("../entity.gd")
const Projectile = preload("../projectile.gd")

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
