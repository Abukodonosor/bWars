## Abilities, second layer (extends abilities_base.gd): cast and ready
## checks, attack and armor modifiers, spawn setup, commands, toggles and
## derived move / attack flags.
extends "abilities_base.gd"

## Why `e` cannot cast now, or "". `check_ready` = also cooldown, mana, cost
## (skipped when validating a shift-queued cast; checked again at its turn).
func cast_error(e: Entity, ability_id: String, target: Entity, check_ready := true) -> String:
	var a := def(ability_id)
	if a == null or not abilities_of(e).has(ability_id):
		return "unit does not have that ability"
	if a.is_passive() or a.is_aura():
		return "passive abilities are not cast"
	if level_of(e, ability_id) <= 0:
		return "ability not learned"
	if a.needs_unit():
		if target == null or target.hidden or not target.alive \
				or not (target.is_unit() or a.target_filter.has("structure")):
			return "must target a unit"
		if not _passes_filter(e, target, a.target_filter, _main_affects(a)):
			return "invalid target"
		if not world.vision.can_see(e.owner, target):
			return "target is not visible"
	if check_ready:
		return ready_error(e, ability_id)
	return ""


func ready_error(e: Entity, ability_id: String) -> String:
	var a := def(ability_id)
	var lvl := level_of(e, ability_id)
	if cooldown_left(e, ability_id) > 0:
		return "ability is on cooldown"
	if mana(e) < a.mana_at(lvl):
		return "not enough mana"
	if not world._can_afford(e.owner, a.cost):
		return "not enough resources"
	return ""


# --- Combat hooks (world._fight and world._armor call these) ---

func attack_damage(u: Entity, base: int) -> int:
	var dmg: int = base + world.heroes.bonus_damage(u)
	# Time-of-day bias stacks additively with percent buffs (day_night.gd);
	# researched upgrades (research.gd) add theirs the same way.
	var dn: int = world.day_night.stat_pct(u, "damage")
	var up: Vector2i = world.research_sys.unit_mods(u, "damage")
	if u.ability_state == null:
		return maxi(0, dmg * (100 + dn + up.x) / 100 + up.y / 1000)
	var m := _mods(u, "damage") + up
	return maxi(0, dmg * (100 + m.x + dn) / 100 + m.y / 1000)


func attack_cooldown(u: Entity, base: int) -> int:
	var up: int = world.research_sys.unit_mods(u, "attack_speed").x
	if u.ability_state == null and u.evolution == null:
		return base if up == 0 else maxi(1, base * 100 / maxi(MIN_ATTACK_SPEED_PCT, 100 + up))
	if u.ability_state == null:
		return maxi(1, base * 100 / maxi(MIN_ATTACK_SPEED_PCT, 100 + up + world.heroes.stats(u).attack_speed_pct))
	var pct: int = 100 + up + _mods(u, "attack_speed").x + world.heroes.stats(u).attack_speed_pct
	return maxi(1, base * 100 / maxi(MIN_ATTACK_SPEED_PCT, pct))


## Work speed buffs (eco auras): "gather" shortens a harvest, "build" speeds
## a construction crew. Percent deltas; 0 without such a buff.
func work_bonus(u: Entity, stat: String) -> int:
	if u.ability_state == null:
		return 0
	return _mods(u, stat).x


func armor(e: Entity, base: int) -> int:
	var a: int = base + (world.heroes.bonus_armor(e) if e.is_unit() else 0)
	# Time-of-day armor percent, rounded to the nearest whole point.
	var dn: int = world.day_night.stat_pct(e, "armor")
	if dn != 0:
		a = maxi(0, (a * (100 + dn) + 50) / 100)
	if e.is_unit():
		a += world.research_sys.unit_mods(e, "armor").y / 1000
	if e.ability_state == null:
		return a
	return a + _mods(e, "armor").y / 1000


## Sum of percent deltas (x) and flat adds in milli (y) for one stat.
func _mods(e: Entity, stat: String) -> Vector2i:
	var out := Vector2i.ZERO
	for b in e.ability_state.buffs:
		if b.type == "stat_mod" and b.stat == stat:
			out.x += b.mul_delta
			out.y += b.add_milli
	return out


## True when the unit must skip its order logic this tick (stunned, or rooted
## while trying to walk). Called at the top of world._update_unit.
func blocks_update(u: Entity) -> bool:
	if u.ability_state == null:
		return false
	if is_stunned(u):
		return true
	return is_rooted(u) and u.order == Entity.Order.MOVE


# --- Lifecycle ---

## Every new unit: casters and heroes get their state (full mana, unit
## abilities at rank 1, autocast defaults).
func on_spawn(e: Entity) -> void:
	var ud: GameData.UnitDef = world.data.units[e.type_id]
	if not ud.zone.is_empty():
		ignition.register(e)
	var hero: bool = world.heroes.is_hero(e)
	if not hero and ud.abilities.is_empty() and ud.mana <= 0:
		return
	var s := _state(e)
	if hero:
		var r = world.heroes.attach(e)
		for k: String in r.learned:
			s.levels[k] = r.learned[k]
	for ab in ud.abilities:
		s.levels[ab] = 1
		var a := def(ab)
		if a != null and a.autocast:
			s.autocast.append(ab)
	s.mana_milli = max_mana(e) * 1000


## A unit's ability list changed outside on_spawn (evolution traits): its
## aura cache entry is per type, so evolved units are checked per entity.
func on_abilities_changed(e: Entity) -> void:
	_derive(e)


## Lands the effects of `ability_id` on `target` as if `caster` hit it with
## an on-attack passive (element hooks such as Melt use this).
func apply_from(caster: Entity, ability_id: String, target: Entity) -> void:
	var a := def(ability_id)
	if a != null and caster != null and target != null and target.alive:
		_apply_effects(caster, a, 1, target, target.position, false)


func _state(e: Entity) -> AbilityState:
	if e.ability_state == null:
		e.ability_state = AbilityState.new()
		# Kept in id order, like the full entity scans the tick used to do.
		var i := _stateful.bsearch_custom(e, func(a: Entity, b: Entity) -> bool: return a.id < b.id)
		_stateful.insert(i, e)
	return e.ability_state


## Entities with ability state, in id order, dead ones dropped. The per-tick
## loops walk this instead of every entity (most units have no state).
func _live_stateful() -> Array[Entity]:
	for e in _stateful:
		if not e.alive:
			_stateful = _stateful.filter(func(x: Entity) -> bool: return x.alive)
			break
	return _stateful


# --- Commands that are not orders ---

func apply_command(cmd) -> void:
	match cmd.type:
		Command.Type.LEARN:
			for u: Entity in world._commandable_units(cmd):
				var reason: String = world.heroes.learn_error(u, cmd.ability_id)
				if reason.is_empty():
					world.heroes.learn(u, cmd.ability_id)
				else:
					world._reject(cmd, reason)
		Command.Type.AUTOCAST:
			for u: Entity in world._commandable_units(cmd):
				var a := def(cmd.ability_id)
				if a == null or not a.autocast or not abilities_of(u).has(cmd.ability_id):
					world._reject(cmd, "ability has no autocast")
					continue
				var s := _state(u)
				s.autocast.erase(cmd.ability_id)
				if cmd.target_id == 1:
					s.autocast.append(cmd.ability_id)
				world._event("autocast_changed", {"id": u.id, "ability": cmd.ability_id, "on": cmd.target_id == 1})


## Toggles flip immediately and leave the current order alone. Returns true
## when the CAST command was a toggle (handled here, not as an order).
func try_toggle(cmd) -> bool:
	var a := def(cmd.ability_id)
	if a == null or not a.toggle:
		return false
	for u: Entity in world._commandable_units(cmd):
		var on := not toggled_on(u, a.id)
		var reason := cast_error(u, a.id, null, on)
		if not reason.is_empty():
			world._reject(cmd, reason)
			continue
		var s := _state(u)
		var lvl := level_of(u, a.id)
		if on:
			s.mana_milli -= a.mana_at(lvl) * 1000
			s.toggled.append(a.id)
			_apply_effects(u, a, lvl, u, u.position, false)
		else:
			s.toggled.erase(a.id)
			for b in s.buffs.duplicate():
				if b.ability_id == a.id and b.ticks_left < 0:
					s.buffs.erase(b)
			for f in a.effects:
				if f.type == "burrow":
					_burrow(u, false)
		s.cooldowns[a.id] = a.cooldown_at(lvl)
		world._event("ability_toggled", {"id": u.id, "ability": a.id, "on": on})
	return true


# --- Cast orders ---

# --- Effects ---

# --- Healing ---

# --- Per-tick ---

## Speed and layer follow buffs and hero level; recomputed every tick so an
## expired slow restores the data speed exactly.
func _derive(e: Entity) -> void:
	# One WeakRef lookup instead of one per `world.` (hot path).
	var w = world
	var ud: GameData.UnitDef = w.data.units[e.type_id]
	if e.ability_state.buffs.is_empty() and not w.data.heroes.has(e.type_id) and e.evolution == null:
		# No buffs, no hero level, no evolution: the data values, plus the time-of-day bias.
		e.speed = ud.speed * (100 + w.day_night.stat_pct(e, "speed") + w.research_sys.unit_mods(e, "speed").x) / 100
		e.air = ud.air
		return
	var base: int = ud.speed + w.heroes.bonus_speed(e)
	if is_rooted(e) or is_stunned(e):
		e.speed = 0
	else:
		e.speed = base * maxi(MIN_SPEED_PCT, 100 + _mods(e, "speed").x + world.day_night.stat_pct(e, "speed")
			+ w.research_sys.unit_mods(e, "speed").x) / 100
	e.air = ud.air and not e.ability_state.has_buff_type("ground_flyer")
