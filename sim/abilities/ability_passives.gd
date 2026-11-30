## Passive triggers: on attack, on death, hatching eggs and autocast with
## its target pick (sim/abilities.gd).
extends RefCounted

const Abilities = preload("res://sim/abilities.gd")
const Fixed = preload("res://sim/fixed.gd")
const GameData = preload("res://sim/game_data.gd")
const Entity = preload("res://sim/entity.gd")

var ax: Abilities


func _init(owner_: Abilities) -> void:
	ax = owner_


## On-attack passives from data (e.g. burning venom) ride on this tick's hits:
## the primary target of a landed melee strike or projectile (not splash).
func _on_attack_passives(limit: int) -> void:
	# One WeakRef lookup instead of one per `world.` (hot path).
	var w = ax.world
	for i in limit:
		var ev: Dictionary = w.events[i]
		if ev["type"] != "damaged" or ev["splash"]:
			continue
		var u: Entity = w.get_entity(ev["attacker"])
		# The target may have died from this hit; its position still counts.
		var t: Entity = w._by_id.get(ev["id"])
		# Hits on buildings count too (a kamikaze blows up on a wall); effects
		# aimed at enemies still only land on units (_passes_filter).
		if u == null or t == null or not (t.is_unit() or t.kind == Entity.Kind.BUILDING):
			continue
		if not u.is_unit():
			continue
		for ab in ax.abilities_of(u):
			var a := ax.def(ab)
			if a != null and a.is_passive() and a.trigger == "on_attack" and ax.level_of(u, ab) > 0:
				ax.ability_effects._apply_effects(u, a, ax.level_of(u, ab), t if t.alive else null, t.position, false)


## On-death passives (kamikaze bursts): every unit that died this tick, also
## one killed by its own blast, fires them around where it fell. Deaths the
## bursts cause are handled in the same pass (bounded: each unit dies once).
func _on_death_passives(from: int) -> void:
	var i := from
	while i < ax.world.events.size():
		var ev: Dictionary = ax.world.events[i]
		i += 1
		if ev["type"] != "died" or ev["kind"] != Entity.Kind.UNIT:
			continue
		var u: Entity = ax.world._by_id.get(ev["id"])
		if u == null or u.ability_state == null:
			continue
		for ab in ax.abilities_of(u):
			var a := ax.def(ab)
			if a != null and a.is_passive() and a.trigger == "on_death" and ax.level_of(u, ab) > 0:
				ax.ability_effects._apply_effects(u, a, ax.level_of(u, ab), null, ev["pos"], false)


func _hatch_eggs() -> void:
	var kept: Array[Dictionary] = []
	for egg in ax.eggs:
		egg["ticks"] -= 1
		if egg["ticks"] > 0:
			kept.append(egg)
			continue
		var e: Entity = ax.world.spawn_unit(egg["unit"], egg["owner"], ax.world.free_spot_for(egg["unit"], egg["pos"]))
		if egg["life"] > 0:
			ax._state(e).life_left = egg["life"]
		ax.world._event("egg_hatched", {"id": e.id, "player": egg["owner"], "unit": egg["unit"], "pos": egg["pos"]})
	ax.eggs = kept


## Autocast (abilities flagged autocast in data, switched on per unit): cast
## without a windup while the unit is idle or fighting, on the obvious target.
## Data keeps autocast abilities at cast_time 0 so this is the same cast.
func _autocast() -> void:
	for u: Entity in ax._live_stateful():
		if not u.alive or u.ability_state == null or u.ability_state.autocast.is_empty() or u.hidden:
			continue
		if u.order == Entity.Order.CAST or ax.is_stunned(u) or Abilities.BUSY_ORDERS.has(u.order):
			continue
		for ab in u.ability_state.autocast:
			var a := ax.def(ab)
			if ax.level_of(u, ab) <= 0 or not ax.ready_error(u, ab).is_empty():
				continue
			var target := _autocast_target(u, a)
			if target == null:
				continue
			ax.ability_cast._fire(u, a, target if a.needs_unit() else null, target.position)
			break


func _autocast_target(u: Entity, a: GameData.AbilityDef) -> Entity:
	# One WeakRef lookup instead of one per `world.` (hot path).
	var w = ax.world
	var affects := ax.ability_effects._main_affects(a)
	if affects == "ally":
		# Not wasteful: only allies below the ability's HP threshold, heroes
		# first, then the lowest HP fraction (lowest id on ties). Unit and
		# point heals look within cast range, self-centred ones within radius.
		var reach := a.range if a.needs_unit() or a.needs_point() else a.radius
		var best: Entity = null
		var best_key := 0
		var up := u.position
		var lim: int = reach + u.radius
		for t: Entity in w.entities():
			# Exact early reject before the costly filter: dist >= |dx| and
			# |dy| (Fixed.isqrt floors), so outside the box is outside reach.
			# Most entities fail here; candidates and their order are unchanged.
			var r: int = lim + t.radius
			var dx: int = t.position.x - up.x
			var dy: int = t.position.y - up.y
			if dx > r or dx < -r or dy > r or dy < -r:
				continue
			if not ax.ability_effects._passes_filter(u, t, a.target_filter, "ally"):
				continue
			var m := ax.max_hp(t)
			if t.hp * 100 >= m * a.autocast_threshold_pct:
				continue
			if Fixed.dist(u.position, t.position) > reach + u.radius + t.radius:
				continue
			# Lower key wins: heroes get a head start below everyone else.
			var key := t.hp * 1000 / maxi(m, 1) - (2000 if ax.world.heroes.is_hero(t) else 0)
			if best == null or key < best_key:
				best = t
				best_key = key
		return best
	var t: Entity = w.get_entity(u.attack_target)
	if t == null or not ax.ability_effects._passes_filter(u, t, a.target_filter, "enemy"):
		return null
	var reach := (a.range if a.kind == "target" and a.target != "self" else a.radius) + u.radius + t.radius
	return t if Fixed.dist(u.position, t.position) <= reach else null
