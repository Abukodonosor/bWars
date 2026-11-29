## Taunt: enemies in range must attack the taunter for a few seconds (aggro
## override, ranged units too). Ability effect "taunt" (a roar with a 15-20 s
## cooldown, docs/WASPS.md "Engine"); ported from the feat/damage-effects
## prototype.
## - Player orders cannot override it: the forced attack is reapplied.
## - A stun on the taunter, or its death, breaks every taunt it holds.
## - Resistance: unit data "taunt_resist" (percent of the duration ignored);
##   heroes and "boss" units default to 50.
## - After a taunt the unit cannot be taunted again for IMMUNE_TICKS, so a
##   pulsing roar does not chain-lock a target.
## - Flee: when the taunt's duration is over the taunter runs faster for a
##   few seconds (effect "flee" seconds at "mul" speed): it holds the enemy,
##   then breaks off.
## - aggro_pull (follow = true): taunt-lite for flyers. A unit that cannot
##   hit the taunter walks after it instead, straight through hazards
##   (pathing never avoids ground zones), until the taunt ends.
## Events: taunt_applied {id, source, ticks}, taunt_ended {id, source}.
extends RefCounted

const Fixed = preload("../fixed.gd")
const GameData = preload("../game_data.gd")
const Entity = preload("../entity.gd")
const AbilityState = preload("../ability_state.gd")

const IMMUNE_TICKS := 4 * Fixed.TICK_RATE
const DEFAULT_HERO_RESIST := 50
const KEY := "taunt"

var _world_ref: WeakRef
var world:
	get:
		return _world_ref.get_ref()
## Unit id -> tick until which it cannot be taunted again.
var _immune := {}
## Unit id -> taunter id, for taunts in progress.
var _taunted := {}
## Taunter id -> [tick the flee starts, flee ticks, speed mul pct, ability id].
var _flee := {}
## Unit ids taunted in follow mode (aggro_pull).
var _follow := {}
## Re-aim a follower when its taunter moved this far from its goal.
const FOLLOW_SLACK := Fixed.SCALE
var _rule := GameData.EffectDef.new()


func _init(sim_world) -> void:
	_world_ref = weakref(sim_world)


func resist_of(t: Entity) -> int:
	var ud: GameData.UnitDef = world.data.units[t.type_id]
	if ud.taunt_resist >= 0:
		return ud.taunt_resist
	return DEFAULT_HERO_RESIST if ud.has_tag(GameData.TAG_HERO) or ud.has_tag("boss") else 0


## From abilities._apply_one: taunts `t` toward `src` and arms the flee.
func cast(src: Entity, ability_id: String, f: GameData.EffectDef, ticks: int, t: Entity, follow := false) -> void:
	if f.flee_ticks > 0 and src != null:
		_flee[src.id] = [world.tick + ticks, f.flee_ticks, f.mul_pct, ability_id]
	apply(src, ability_id, t, ticks, follow)


## Taunts `t` toward `src` for `ticks` (less its resistance). False when it
## cannot be taunted now (immune, already taunted, cannot attack the taunter).
func apply(src: Entity, ability_id: String, t: Entity, ticks: int, follow := false) -> bool:
	if src == null or t == null or not t.alive or not t.is_unit() or t.owner == src.owner:
		return false
	if int(_immune.get(t.id, -1)) > world.tick or _taunted.has(t.id):
		return false
	if not follow and not world.can_attack(t, src):
		return false
	ticks = ticks * (100 - resist_of(t)) / 100
	if ticks <= 0:
		return false
	var b := AbilityState.Buff.new()
	b.key = KEY
	b.ability_id = ability_id
	b.type = "taunt"
	b.ticks_left = ticks
	b.source_id = src.id
	world.abilities._add_buff(t, b, _rule)
	_taunted[t.id] = src.id
	if follow:
		_follow[t.id] = true
	_force(t, src)
	world._event("taunt_applied", {"id": t.id, "source": src.id, "ticks": ticks})
	return true


func _force(t: Entity, src: Entity) -> void:
	world.combat.cancel_windup(t)
	t.queue.clear()
	world._clear_order(t)
	if _follow.has(t.id) and not world.can_attack(t, src):
		t.order = Entity.Order.MOVE
		t.target_pos = src.position
		return
	t.order = Entity.Order.ATTACK
	t.attack_target = src.id


func _held_ok(t: Entity, src: Entity) -> bool:
	if t.order == Entity.Order.ATTACK and t.attack_target == src.id:
		return true
	return _follow.has(t.id) and t.order == Entity.Order.MOVE and not world.can_attack(t, src) \
		and Fixed.dist(t.target_pos, src.position) <= FOLLOW_SLACK


## Keeps taunted units on their taunter; ends taunts whose buff ran out or
## whose taunter is stunned or gone; starts due flee boosts.
func tick() -> void:
	if not _taunted.is_empty():
		_hold()
	if not _flee.is_empty():
		_start_flees()
	for id: int in _immune.keys():
		if int(_immune[id]) <= world.tick:
			_immune.erase(id)


func _hold() -> void:
	var ids := _taunted.keys()
	ids.sort()
	for id: int in ids:
		var t: Entity = world.get_entity(id)
		var src: Entity = world.get_entity(_taunted[id])
		var buff = _buff_of(t)
		var broken: bool = src == null or not src.alive or world.abilities.is_stunned(src)
		if t == null or not t.alive or buff == null or broken:
			if t != null and buff != null:
				t.ability_state.buffs.erase(buff)
			_taunted.erase(id)
			_follow.erase(id)
			_immune[id] = world.tick + IMMUNE_TICKS
			world._event("taunt_ended", {"id": id, "source": src.id if src != null else -1})
			continue
		if not _held_ok(t, src):
			_force(t, src)


func _start_flees() -> void:
	var ids := _flee.keys()
	ids.sort()
	for id: int in ids:
		var row: Array = _flee[id]
		if int(row[0]) > world.tick:
			continue
		_flee.erase(id)
		var src: Entity = world.get_entity(id)
		if src == null or not src.alive:
			continue
		var b := AbilityState.Buff.new()
		b.key = "%s#flee" % row[3]
		b.ability_id = row[3]
		b.type = "stat_mod"
		b.stat = "speed"
		b.mul_delta = int(row[2]) - 100
		b.ticks_left = int(row[1])
		b.source_id = id
		b.level = 1
		world.abilities._add_buff(src, b, _rule)


func _buff_of(t: Entity):
	if t == null or t.ability_state == null:
		return null
	for b in t.ability_state.buffs:
		if b.key == KEY:
			return b
	return null


func hash_into(h) -> void:
	for dict: Dictionary in [_immune, _taunted]:
		var keys := dict.keys()
		keys.sort()
		h.add_int(keys.size())
		for k: int in keys:
			h.add_int(k)
			h.add_int(dict[k])
	var fo := _follow.keys()
	fo.sort()
	h.add_int(fo.size())
	for k: int in fo:
		h.add_int(k)
	var fk := _flee.keys()
	fk.sort()
	h.add_int(fk.size())
	for k: int in fk:
		h.add_int(k)
		h.add_int(int(_flee[k][0]))
