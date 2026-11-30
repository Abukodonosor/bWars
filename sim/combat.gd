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
extends "combat/combat_projectiles.gd"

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
