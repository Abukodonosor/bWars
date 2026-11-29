## Deterministic ability system: casting (approach -> windup -> effect ->
## optional channel), mana and cooldowns, buffs with duration and stacking
## rules, auras, on-attack passives, eggs, summons, toggles and autocast.
##
## Ability kinds in data map onto the classic cast types:
##   kind target + target unit   -> target_unit
##   kind target + target point  -> target_ground (radius > 0 = area)
##   kind target + target self   -> no_target (radius > 0 = around the caster)
##   toggle: true                -> toggle (flips at once, keeps the current order)
##   kind aura                   -> passive aura for allies in radius
##   kind passive, on_attack     -> applied to whatever the unit hits
## A cast is an order (Entity.Order.CAST), so any new order during the windup
## cancels it for free (no mana, no cooldown) and shift queues casts like any
## other order. Every step emits events for the client (see API in docs/ABILITIES.md).
##
## Stacking: a buff's key is "<ability>#<effect index>". The same key refreshes
## the duration (a higher rank replaces a lower one) unless the effect says
## "stacks", then up to max_stacks copies run side by side. Different keys
## always combine: percent deltas add up (+40% and +20% = +60%), flat adds sum.
extends RefCounted

const Fixed = preload("fixed.gd")
const GameData = preload("game_data.gd")
const Entity = preload("entity.gd")
const AbilityState = preload("ability_state.gd")
const Command = preload("command.gd")
const Buff = AbilityState.Buff
const DayNight = preload("day_night.gd")
const Taunt = preload("effects/taunt.gd")
const Attach = preload("attach.gd")
const Plague = preload("effects/plague.gd")
const OnKill = preload("effects/on_kill.gd")
const Ignition = preload("ignition.gd")
const Carry = preload("carry.gd")

## Aura buffs outlive leaving the radius by this much (WC3 lingers too), and
## are refreshed every tick while inside it.
const AURA_LINGER_TICKS := 10
## Filter tags matched against the target's unit tags (day/night bias).
const CIRCADIAN_TAGS: Array[String] = ["diurnal", "nocturnal"]
## Floors so stacked slows / attack-speed debuffs never freeze a unit.
const MIN_SPEED_PCT := 10
const MIN_ATTACK_SPEED_PCT := 20
## Summons and eggs spread on a ring this far apart (fixed-point).
const SPAWN_SPACING := Fixed.SCALE
## world.units_near: no owner filter.
const World_ANY_OWNER := -999

## Untyped: world.gd preloads this file.
## Weak so World <-> module is not a reference cycle (RefCounted would leak).
var _world_ref: WeakRef
var world:
	get:
		return _world_ref.get_ref()
## Eggs waiting to hatch: {"owner", "pos": Vector2i, "unit", "ticks", "life", "ability"}.
var eggs: Array[Dictionary] = []
## Heal zones (regen cocoons, healing mist): {"owner", "source", "pos", "radius",
## "per_pulse" (hp), "ticks" left, "ability"}. They pulse once a second.
var zones: Array[Dictionary] = []
## Orders autocast never interrupts (economy and transit keep running).
const BUSY_ORDERS: Array[int] = [Entity.Order.GATHER, Entity.Order.BUILD, Entity.Order.MUTATE,
	Entity.Order.ENTER_TUNNEL]
const HEAL_PULSE_TICKS := Fixed.TICK_RATE
## Healing fatigue per unit id (milli-percent) and the tick each unit last
## took damage. Kept here, not in AbilityState, so being hit or healed never
## turns a plain unit into an ability-managed one.
var _fatigue: Dictionary = {}
## Forced aggro from "taunt" effects (sim/effects/taunt.gd).
var taunt: Taunt
## Parasite riders and plague (sim/attach.gd, sim/effects/plague.gd).
var attach: Attach
var plague: Plague
## Burning zones (sim/ignition.gd) and flyers carrying bugs (sim/carry.gd).
var ignition: Ignition
var carry: Carry
var _last_hit: Dictionary = {}
## Unit type -> whether its data abilities include an aura (heroes are
## looked up live: their abilities change with level). Lookup cache only.
var _aura_types := {}
var _near: Array = []
var _stateful: Array[Entity] = []
## "<ability>#<effect index>" buff keys, built once per ability.
var _keys := {}


func _init(sim_world) -> void:
	_world_ref = weakref(sim_world)
	taunt = Taunt.new(sim_world)
	attach = Attach.new(sim_world)
	plague = Plague.new(sim_world)
	ignition = Ignition.new(sim_world)
	carry = Carry.new(sim_world)


# --- Queries (client and tests read these; none of them change state) ---

func def(ability_id: String) -> GameData.AbilityDef:
	return world.data.abilities.get(ability_id)


## Abilities shown for a unit, in bar order: a hero's 3 + ultimate (learned or
## not), then the aura; a unit's own list from data.
func abilities_of(e: Entity) -> Array[String]:
	# One WeakRef lookup instead of one per `world.` (hot path).
	var w = world
	var out: Array[String] = []
	if e == null or not e.is_unit():
		return out
	var h: GameData.HeroDef = w.data.heroes.get(e.type_id)
	if h != null:
		out.assign(h.abilities)
		out.append_array(w.heroes.granted_abilities(e))
		if not h.aura.is_empty():
			out.append(h.aura)
	else:
		out.assign((w.data.units[e.type_id] as GameData.UnitDef).abilities)
	# Evolution abilities (traits, aspects, combos, set bonuses) come last.
	if e.evolution != null:
		for ab: String in w.evolution.bonus_of(e).abilities:
			if not out.has(ab):
				out.append(ab)
	return out


func level_of(e: Entity, ability_id: String) -> int:
	# One WeakRef lookup instead of one per `world.` (hot path).
	var w = world
	var h: GameData.HeroDef = w.data.heroes.get(e.type_id)
	if h != null and h.aura == ability_id:
		return w.heroes.aura_level(e)
	return e.ability_state.level_of(ability_id) if e.ability_state != null else 0


func mana(e: Entity) -> int:
	return e.ability_state.mana_milli / 1000 if e.ability_state != null else 0


func max_mana(e: Entity) -> int:
	return world.heroes.max_mana(e) if e.is_unit() else 0


func max_hp(e: Entity) -> int:
	# One WeakRef lookup instead of one per `world.` (hot path).
	var w = world
	if e.kind == Entity.Kind.BUILDING:
		return w.data.buildings[e.type_id].hp
	return w.heroes.max_hp(e)


func cooldown_left(e: Entity, ability_id: String) -> int:
	return e.ability_state.cooldown_left(ability_id) if e.ability_state != null else 0


func cooldown_total(e: Entity, ability_id: String) -> int:
	var a := def(ability_id)
	return a.cooldown_at(maxi(1, level_of(e, ability_id))) if a != null else 0


func autocast_on(e: Entity, ability_id: String) -> bool:
	return e.ability_state != null and e.ability_state.autocast.has(ability_id)


func toggled_on(e: Entity, ability_id: String) -> bool:
	return e.ability_state != null and e.ability_state.toggled.has(ability_id)


func buffs_of(e: Entity) -> Array[Buff]:
	return e.ability_state.buffs if e.ability_state != null else ([] as Array[Buff])


func is_stunned(e: Entity) -> bool:
	return e.ability_state != null and e.ability_state.has_buff_type("stun")


func is_rooted(e: Entity) -> bool:
	return e.ability_state != null and e.ability_state.has_buff_type("root")


## The cast in progress: {"ability", "phase": "approach"|"windup"|"channel",
## "left": ticks, "total": ticks} or {} when not casting.
func cast_progress(e: Entity) -> Dictionary:
	if e.order != Entity.Order.CAST or e.ability_state == null:
		return {}
	var s := e.ability_state
	var a := def(e.ability_id)
	match s.cast_phase:
		AbilityState.CastPhase.WINDUP:
			return {"ability": e.ability_id, "phase": "windup", "left": s.cast_timer, "total": a.cast_ticks}
		AbilityState.CastPhase.CHANNEL:
			return {"ability": e.ability_id, "phase": "channel", "left": s.cast_timer, "total": a.channel_ticks}
	return {"ability": e.ability_id, "phase": "approach", "left": 0, "total": 0}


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
	# Time-of-day bias stacks additively with percent buffs (day_night.gd).
	var dn: int = world.day_night.stat_pct(u, "damage")
	if u.ability_state == null:
		return maxi(0, dmg * (100 + dn) / 100)
	var m := _mods(u, "damage")
	return maxi(0, dmg * (100 + m.x + dn) / 100 + m.y / 1000)


func attack_cooldown(u: Entity, base: int) -> int:
	if u.ability_state == null and u.evolution == null:
		return base
	if u.ability_state == null:
		return maxi(1, base * 100 / maxi(MIN_ATTACK_SPEED_PCT, 100 + world.heroes.stats(u).attack_speed_pct))
	var pct: int = 100 + _mods(u, "attack_speed").x + world.heroes.stats(u).attack_speed_pct
	return maxi(1, base * 100 / maxi(MIN_ATTACK_SPEED_PCT, pct))


func armor(e: Entity, base: int) -> int:
	var a: int = base + (world.heroes.bonus_armor(e) if e.is_unit() else 0)
	# Time-of-day armor percent, rounded to the nearest whole point.
	var dn: int = world.day_night.stat_pct(e, "armor")
	if dn != 0:
		a = maxi(0, (a * (100 + dn) + 50) / 100)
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

## Validation for a CAST order record (world._order_from).
func order_error(cmd, u: Entity) -> String:
	return cast_error(u, cmd.ability_id, world.get_entity(cmd.target_id), not cmd.queued)


## Starts a CAST order; false when it can no longer happen (target gone).
func start_cast(u: Entity, q: Entity.QueuedOrder) -> bool:
	var a := def(q.ability_id)
	if a == null:
		return false
	if a.needs_unit() and world.get_entity(q.target_id) == null:
		return false
	u.order = Entity.Order.CAST
	u.ability_id = q.ability_id
	u.target_id = q.target_id
	u.target_pos = q.target_pos
	var s := _state(u)
	s.cast_phase = AbilityState.CastPhase.APPROACH
	s.cast_timer = 0
	s.channel_elapsed = 0
	return true


## world._clear_order calls this while the order is still CAST: a new order
## (or Stop, or a stun) during windup or channel interrupts the cast.
func on_cast_cleared(u: Entity) -> void:
	var s := u.ability_state
	if s == null:
		return
	match s.cast_phase:
		AbilityState.CastPhase.WINDUP:
			world._event("cast_cancelled", {"id": u.id, "ability": u.ability_id})
		AbilityState.CastPhase.CHANNEL:
			world._event("channel_interrupted", {"id": u.id, "ability": u.ability_id})
	s.cast_phase = AbilityState.CastPhase.NONE
	s.cast_timer = 0
	u.ability_id = ""


func update_cast(u: Entity) -> void:
	var a := def(u.ability_id)
	var s := u.ability_state
	var target: Entity = world.get_entity(u.target_id) if a.needs_unit() else null
	if a.needs_unit() and (target == null or target.hidden or not world.vision.can_see(u.owner, target)):
		world._clear_order(u)
		return
	var aim: Vector2i = target.position if target != null else u.target_pos
	match s.cast_phase:
		AbilityState.CastPhase.APPROACH:
			if a.kind == "target" and a.target != "self":
				var reach := a.range + u.radius + (target.radius if target != null else 0)
				if Fixed.dist(u.position, aim) > reach:
					world._step_unit(u, aim, u.target_id)
					return
			var reason := ready_error(u, a.id)
			if not reason.is_empty():
				world._reject_unit(u, reason)
				world._clear_order(u)
				return
			s.cast_phase = AbilityState.CastPhase.WINDUP
			s.cast_timer = a.cast_ticks
			world._event("cast_started", {"id": u.id, "ability": a.id, "target": u.target_id,
				"pos": aim, "ticks": a.cast_ticks})
			if a.cast_ticks > 0:
				return
			_finish_windup(u, a, target, aim)
		AbilityState.CastPhase.WINDUP:
			s.cast_timer -= 1
			if s.cast_timer <= 0:
				_finish_windup(u, a, target, aim)
		AbilityState.CastPhase.CHANNEL:
			s.cast_timer -= 1
			s.channel_elapsed += 1
			if s.channel_elapsed % a.channel_interval_ticks == 0:
				_apply_effects(u, a, level_of(u, a.id), target, aim, true)
				world._event("channel_tick", {"id": u.id, "ability": a.id, "pos": aim})
			if s.cast_timer <= 0:
				s.cast_phase = AbilityState.CastPhase.NONE
				world._event("channel_finished", {"id": u.id, "ability": a.id})
				world._clear_order(u)


## The effect point: pay, start the cooldown, apply, then channel or finish.
func _finish_windup(u: Entity, a: GameData.AbilityDef, target: Entity, aim: Vector2i) -> void:
	var s := u.ability_state
	var reason := ready_error(u, a.id)
	if not reason.is_empty():
		world._reject_unit(u, reason)
		s.cast_phase = AbilityState.CastPhase.NONE
		world._clear_order(u)
		return
	_fire(u, a, target, aim)
	if a.channel_ticks > 0:
		s.cast_phase = AbilityState.CastPhase.CHANNEL
		s.cast_timer = a.channel_ticks
		s.channel_elapsed = 0
		return
	s.cast_phase = AbilityState.CastPhase.NONE
	world._clear_order(u)


func _fire(u: Entity, a: GameData.AbilityDef, target: Entity, aim: Vector2i) -> void:
	var s := _state(u)
	var lvl := level_of(u, a.id)
	s.mana_milli -= a.mana_at(lvl) * 1000
	world._pay(u.owner, a.cost)
	s.cooldowns[a.id] = a.cooldown_at(lvl)
	world._event("ability_cast", {"id": u.id, "player": u.owner, "ability": a.id, "level": lvl,
		"target": target.id if target != null else -1, "pos": aim, "radius": a.radius})
	_heal_vfx_event(u, a, lvl, target, aim)
	_apply_effects(u, a, lvl, target, aim, false)


# --- Effects ---

## Applies every effect of `a` that fires now (`channel` picks the channel
## ones). Targets come from the effect's "affects" and the ability's radius.
func _apply_effects(caster: Entity, a: GameData.AbilityDef, lvl: int, target: Entity, aim: Vector2i,
		channel: bool) -> void:
	for i in a.effects.size():
		var f: GameData.EffectDef = a.effects[i]
		if f.channel != channel or lvl < f.min_level:
			continue
		match f.type:
			"summon":
				_summon(caster, f, lvl, aim if a.needs_point() else caster.position)
				continue
			"spawn_eggs":
				_lay_eggs(caster, a, f, lvl, aim if a.needs_point() else caster.position)
				continue
			"dash":
				if target != null:
					_dash(caster, target)
				continue
			"burrow":
				_burrow(caster, not caster.burrowed)
				continue
			"load":
				if target != null:
					carry.load_unit(caster, target)
				continue
			"unload":
				carry.start_unload(caster, aim if a.needs_point() else caster.position, f.delay_ticks,
					f.at(f.duration_ticks, f.duration_per_level_ticks, lvl))
				continue
			"carry":
				continue
			"barrage":
				# Volley: a cluster of ballistic shells over the ability's radius.
				world.combat.launch_barrage(caster, aim if a.needs_point() else caster.position,
					f.at(f.count, f.count_per_level, lvl), f.at(f.amount, f.amount_per_level, lvl), a.radius,
					f.splash, f.speed)
				continue
			"heal_zone":
				var at: Vector2i = aim if a.needs_point() else caster.position
				var per_sec: int = f.at(f.dps_milli_per_tick, f.dps_per_level_milli_per_tick, lvl) * Fixed.TICK_RATE / 1000
				zones.append({"owner": caster.owner, "source": caster.id, "pos": at, "radius": a.radius,
					"per_pulse": per_sec, "ticks": f.at(f.duration_ticks, f.duration_per_level_ticks, lvl),
					"ability": a.id, "filter": a.target_filter})
				world._event("heal_zone_started", {"source": caster.id, "pos": at, "radius": a.radius,
					"ability": a.id, "ticks": f.at(f.duration_ticks, f.duration_per_level_ticks, lvl)})
				continue
		for t in _targets(caster, a, f, target, aim):
			_apply_one(caster, a, i, f, lvl, t, aim)


func _targets(caster: Entity, a: GameData.AbilityDef, f: GameData.EffectDef, target: Entity,
		aim: Vector2i) -> Array[Entity]:
	var out: Array[Entity] = []
	if f.affects == "self":
		out.append(caster)
		return out
	if a.radius <= 0:
		if target != null and _passes_filter(caster, target, a.target_filter, f.affects):
			out.append(target)
		elif target == null and a.target == "self" and f.affects != "enemy":
			out.append(caster)
		return out
	var center: Vector2i = aim if a.needs_point() else (target.position if target != null else caster.position)
	for e: Entity in world.entities():
		if e.alive and e.is_unit() and Fixed.dist(e.position, center) <= a.radius + e.radius \
				and _passes_filter(caster, e, a.target_filter, f.affects) \
				and _area_reaches(caster, e, a.target_filter):
			out.append(e)
	return out


## Whether `t` is a valid target for `caster` given affects and data filter
## tags ("ground" / "air" limit layers; "ally" / "enemy" also via affects).
func _passes_filter(caster: Entity, t: Entity, filter: Array[String], affects: String) -> bool:
	if t == null or not t.alive or t.hidden or t.burrowed:
		return false
	if not t.is_unit():
		# Repair: own finished buildings, only for abilities that list "structure".
		return t.kind == Entity.Kind.BUILDING and filter.has("structure") and not t.constructing \
			and t.owner == caster.owner and affects != "enemy"
	var ally: bool = world.allied(t.owner, caster.owner)
	if not ally and world.data.is_invulnerable_unit(t.type_id):
		return false
	match affects:
		"enemy":
			if ally:
				return false
		"ally":
			if not ally:
				return false
	if filter.has("ground") and not filter.has("air") and t.air:
		return false
	if filter.has("air") and not filter.has("ground") and not t.air:
		return false
	# "diurnal" / "nocturnal" in a filter limit the effect to bugs with that tag.
	for tag: String in CIRCADIAN_TAGS:
		if filter.has(tag) and not (world.data.units[t.type_id] as GameData.UnitDef).has_tag(tag):
			return false
	return true


## Area effects (radius, auras, bursts, ground effects) reach enemy flyers
## only when the ability's filter names "air": a pool, a stomp or a burst on
## the ground does not touch a bee overhead. Allies (heals, buffs) are always
## reached, and single-target spells follow the filter alone.
func _area_reaches(caster: Entity, t: Entity, filter: Array[String]) -> bool:
	return not t.air or world.allied(caster.owner, t.owner) or filter.has("air")


## The side an ability's unit target must be on, from its first effect.
func _main_affects(a: GameData.AbilityDef) -> String:
	if a.target_filter.has("ally"):
		return "ally"
	if a.target_filter.has("enemy"):
		return "enemy"
	for f in a.effects:
		if f.affects != "self":
			return f.affects
	return "any"


func _apply_one(caster: Entity, a: GameData.AbilityDef, index: int, f: GameData.EffectDef, lvl: int,
		t: Entity, center: Vector2i) -> void:
	match f.type:
		"damage":
			deal_damage(caster, t, f.at(f.amount, f.amount_per_level, lvl), a.id)
		"heal":
			heal(caster, t, f.at(f.amount, f.amount_per_level, lvl), a.id)
		"mana":
			var s := _state(t)
			s.mana_milli = mini(max_mana(t) * 1000, s.mana_milli + f.at(f.amount, f.amount_per_level, lvl) * 1000)
		"knockback":
			_knockback(t, center if a.radius > 0 else caster.position, f.distance)
		"taunt":
			taunt.cast(caster, a.id, f, maxi(1, f.at(f.duration_ticks, f.duration_per_level_ticks, lvl)), t)
		"attach":
			attach.cast(caster, a.id, f, t)
		"plague":
			plague.add(caster, t, f.params, a.id)
		"cleanse":
			plague.cleanse(t)
			attach.cleanse(t)
		"aggro_pull":
			# Taunt-lite: enemies that cannot hit the flyer still chase it.
			taunt.cast(caster, a.id, f, maxi(1, f.at(f.duration_ticks, f.duration_per_level_ticks, lvl)), t, true)
		"stat_mod", "dot", "hot", "stun", "root", "ground_flyer", "reveal", "stealth":
			var ticks := f.at(f.duration_ticks, f.duration_per_level_ticks, lvl)
			if a.is_aura():
				ticks = AURA_LINGER_TICKS
			elif a.toggle and ticks <= 0:
				ticks = -1
			elif ticks <= 0:
				return
			var key := _buff_key(a.id, index)
			if a.is_aura() and not f.stacks and t.ability_state != null \
					and _refresh_aura(t.ability_state, key, caster, f, lvl, ticks):
				return
			var b := Buff.new()
			b.key = key
			b.ability_id = a.id
			b.type = f.type
			b.stat = f.stat
			b.mul_delta = f.at(f.mul_pct, f.mul_per_level_pct, lvl) - 100
			b.add_milli = f.at(f.add_milli, f.add_per_level_milli, lvl)
			b.dot_milli = f.at(f.dps_milli_per_tick, f.dps_per_level_milli_per_tick, lvl)
			b.ticks_left = ticks
			b.source_id = caster.id
			b.level = lvl
			_add_buff(t, b, f)
			if f.type == "stun":
				# A stun interrupts both a spell windup and an attack windup.
				world.combat.cancel_windup(t)
				if t.order == Entity.Order.CAST:
					world._clear_order(t)


func _buff_key(ability_id: String, index: int) -> String:
	var ks: Variant = _keys.get(ability_id)
	if ks == null:
		ks = []
		_keys[ability_id] = ks
	while (ks as Array).size() <= index:
		ks.append("%s#%d" % [ability_id, (ks as Array).size()])
	return ks[index]


## Aura refresh, every tick for every unit in range: the same result as
## _add_buff replacing the old buff with a fresh one (non-stacking, level
## not lower), but updating the existing buff in place without allocating.
## Returns false when there is no such buff (first application).
func _refresh_aura(s: AbilityState, key: String, caster: Entity, f: GameData.EffectDef, lvl: int, ticks: int) -> bool:
	for old in s.buffs:
		if old.key != key:
			continue
		if lvl < old.level:
			return false
		old.type = f.type
		old.stat = f.stat
		old.mul_delta = f.at(f.mul_pct, f.mul_per_level_pct, lvl) - 100
		old.add_milli = f.at(f.add_milli, f.add_per_level_milli, lvl)
		old.dot_milli = f.at(f.dps_milli_per_tick, f.dps_per_level_milli_per_tick, lvl)
		old.ticks_left = ticks
		old.source_id = caster.id
		old.level = lvl
		return true
	return false


func _add_buff(t: Entity, b: Buff, f: GameData.EffectDef) -> void:
	var s := _state(t)
	var same: Array[Buff] = []
	for old in s.buffs:
		if old.key == b.key:
			same.append(old)
	if not f.stacks and not same.is_empty():
		var old: Buff = same[0]
		if b.level >= old.level:
			s.buffs[s.buffs.find(old)] = b
		elif old.ticks_left >= 0:
			old.ticks_left = maxi(old.ticks_left, b.ticks_left)
		return
	if f.stacks and same.size() >= f.max_stacks:
		s.buffs.erase(same[0])
	s.buffs.append(b)
	# Aura buffs refresh every tick; only real applications are news.
	if not def(b.ability_id).is_aura():
		world._event("buff_applied", {"id": t.id, "ability": b.ability_id, "type": b.type, "stat": b.stat,
			"ticks": b.ticks_left})


## Spell damage: ignores armor (WC3 magic damage), credits `source` with the kill.
func deal_damage(source: Entity, t: Entity, amount: int, ability_id: String) -> void:
	if amount <= 0 or not t.alive:
		return
	amount = amount * ignition.taken_pct(t) / 100
	t.hp -= amount
	world._event("ability_damage", {"id": t.id, "amount": amount, "ability": ability_id,
		"source": source.id if source != null else -1})
	world._wake_on_hit(t)
	world.defense.on_hit(t, source.id if source != null else -1)
	if t.hp <= 0:
		world._kill(t, source.id if source != null else -1)


func _summon(caster: Entity, f: GameData.EffectDef, lvl: int, at: Vector2i) -> void:
	var n := f.at(f.count, f.count_per_level, lvl)
	for k in n:
		# Nearest free spot around the ring position: summons never stack.
		var e: Entity = world.spawn_unit(f.unit, caster.owner, world.free_spot_for(f.unit, at + _ring_offset(k, n)))
		if f.life_ticks > 0:
			_state(e).life_left = f.life_ticks
		world._event("summoned", {"id": e.id, "unit": f.unit, "source": caster.id})


func _lay_eggs(caster: Entity, a: GameData.AbilityDef, f: GameData.EffectDef, lvl: int, at: Vector2i) -> void:
	var n := f.at(f.count, f.count_per_level, lvl)
	for k in n:
		var pos := at + _ring_offset(k + eggs.size(), maxi(n, 4))
		eggs.append({"owner": caster.owner, "pos": pos, "unit": f.unit, "ticks": maxi(1, f.delay_ticks),
			"total": maxi(1, f.delay_ticks), "life": f.life_ticks, "ability": a.id})
		world._event("egg_laid", {"player": caster.owner, "pos": pos, "unit": f.unit, "ticks": f.delay_ticks})


## Deterministic spread: point k of n on a small ring (integer math via a
## fixed 8-direction table so no trig enters the sim).
static func _ring_offset(k: int, n: int) -> Vector2i:
	if n <= 1 and k == 0:
		return Vector2i.ZERO
	const DIRS: Array[Vector2i] = [Vector2i(1000, 0), Vector2i(707, 707), Vector2i(0, 1000), Vector2i(-707, 707),
		Vector2i(-1000, 0), Vector2i(-707, -707), Vector2i(0, -1000), Vector2i(707, -707)]
	var ring := 1 + k / 8
	var d: Vector2i = DIRS[k % 8]
	return d * SPAWN_SPACING * ring / 1000


func _dash(u: Entity, target: Entity) -> void:
	var d := Fixed.dist(u.position, target.position)
	var gap := u.radius + target.radius
	if d <= gap:
		return
	var to := target.position + (u.position - target.position) * gap / d
	# Fliers skip terrain, so only the map edge stops them.
	u.position = world.clamp_to_map(to) if u.air else world._terrain_step(u.position, to)
	world._event("dashed", {"id": u.id, "to": u.position})


func _knockback(t: Entity, from: Vector2i, distance: int) -> void:
	var dir := t.position - from
	var d := Fixed.dist(t.position, from)
	if d == 0 or distance == 0:
		return
	# A pull (negative distance) stops at the source instead of passing it.
	distance = maxi(distance, -d)
	var to := t.position + dir * distance / d
	t.position = world.clamp_to_map(to) if t.air else world._terrain_step(t.position, to)
	world._event("knocked_back", {"id": t.id, "to": t.position})


func _burrow(u: Entity, down: bool) -> void:
	if u.burrowed == down or u.air:
		return
	u.queue.clear()
	world._clear_order(u)
	u.burrowed = down
	world._event("burrowed" if down else "unburrowed", {"id": u.id})


# --- Healing ---

## The one way HP is restored by abilities. Applies the anti-sustain rules
## (data/healing): fatigue from recent healing on this target, and a cut
## while it was damaged moments ago; never above max HP. Returns HP restored.
func heal(source: Entity, t: Entity, amount: int, ability_id: String) -> int:
	if amount <= 0 or t == null or not t.alive:
		return 0
	var rules: GameData.HealingRules = world.data.healing
	var fatigue: int = _fatigue.get(t.id, 0)
	var eff := 100000 - mini(fatigue, rules.fatigue_max_pct * 1000)
	if _last_hit.has(t.id) and world.tick - int(_last_hit[t.id]) <= rules.recent_damage_ticks:
		eff = eff * rules.recent_damage_pct / 100
	var applied := mini(amount * eff / 100000, max_hp(t) - t.hp)
	if applied <= 0:
		return 0
	t.hp += applied
	_fatigue[t.id] = mini(fatigue + applied * rules.fatigue_per_100hp_milli / 100, rules.fatigue_max_pct * 1000)
	world._event("healed", {"id": t.id, "amount": applied, "ability": ability_id,
		"source": source.id if source != null else -1})
	return applied


## Client VFX hooks: "heal_spit" for a single-target heal (a projectile of
## fluid / silk from source to target), "heal_pulse" for an area heal burst.
## amount is the planned healing (before the anti-sustain rules).
func _heal_vfx_event(u: Entity, a: GameData.AbilityDef, lvl: int, target: Entity, aim: Vector2i) -> void:
	var planned := 0
	var heals := false
	for f in a.effects:
		match f.type:
			"heal":
				heals = true
				planned += f.at(f.amount, f.amount_per_level, lvl)
			"hot":
				heals = true
				planned += f.at(f.dps_milli_per_tick, f.dps_per_level_milli_per_tick, lvl) \
					* f.at(f.duration_ticks, f.duration_per_level_ticks, lvl) / 1000
			"heal_zone":
				heals = true
	if not heals:
		return
	if a.needs_unit() and target != null:
		world._event("heal_spit", {"source": u.id, "target": target.id, "amount": planned, "ability": a.id})
	else:
		world._event("heal_pulse", {"source": u.id, "pos": aim if a.needs_point() else u.position,
			"radius": a.radius, "amount": planned, "ability": a.id})


## Zones pulse once a second on every ally inside (heal_pulse per pulse).
func _pulse_zones() -> void:
	var kept: Array[Dictionary] = []
	for z in zones:
		z["ticks"] -= 1
		if z["ticks"] % HEAL_PULSE_TICKS == 0:
			var src: Entity = world.get_entity(z["source"])
			var healed := 0
			for t: Entity in world.entities():
				if t.alive and t.is_unit() and world.allied(t.owner, z["owner"]) and not t.hidden \
						and Fixed.dist(t.position, z["pos"]) <= z["radius"] + t.radius:
					healed += heal(src, t, z["per_pulse"], z["ability"])
			world._event("heal_pulse", {"source": z["source"], "pos": z["pos"], "radius": z["radius"],
				"amount": healed, "ability": z["ability"]})
		if z["ticks"] > 0:
			kept.append(z)
	zones = kept


## Marks units hit this tick (combat "damaged", spell damage) for the
## recently-damaged heal cut.
func _mark_damaged(limit: int) -> void:
	for i in limit:
		var ev: Dictionary = world.events[i]
		if ev["type"] == "damaged" or ev["type"] == "ability_damage":
			if int(ev.get("amount", 0)) > 0:
				_last_hit[ev["id"]] = world.tick


## Fatigue recovers over time; stale hit marks are dropped. Id order (keys
## are inserted in tick order, so sort for a stable walk).
func _decay_heal_state() -> void:
	var rules: GameData.HealingRules = world.data.healing
	for id: int in _fatigue.keys():
		var v: int = _fatigue[id] - rules.fatigue_decay_milli_per_tick
		if v <= 0 or world.get_entity(id) == null:
			_fatigue.erase(id)
		else:
			_fatigue[id] = v
	for id: int in _last_hit.keys():
		if world.tick - int(_last_hit[id]) > rules.recent_damage_ticks:
			_last_hit.erase(id)


# --- Per-tick ---

## Runs once per step after every unit has acted (world.step): buffs and
## damage over time, regen, summon life, on-attack passives, auras, eggs,
## autocast, then XP and hero death from this tick's deaths, then revives.
func tick() -> void:
	# One WeakRef lookup instead of one per `world.` (hot path).
	var w = world
	var events_before: int = w.events.size()
	_mark_damaged(events_before)
	_decay_heal_state()
	var heroes_d: Dictionary = w.data.heroes
	for e: Entity in _live_stateful().duplicate():
		if e.alive and e.ability_state != null and not _quiet(e, heroes_d):
			_tick_state(e)
	taunt.tick()
	attach.tick()
	plague.tick()
	_on_attack_passives(events_before)
	_auras()
	_hatch_eggs()
	_pulse_zones()
	_autocast()
	_on_death_passives(0)
	OnKill.fire(self, w, 0)
	carry.tick()
	ignition.tick(0)
	for ev: Dictionary in w.events:
		if ev["type"] == "died":
			var victim: Entity = w._by_id.get(ev["id"])
			var killer: Entity = w._by_id.get(ev["killer"])
			if victim != null:
				w.heroes.on_death(victim, killer.owner if killer != null else -1)
	w.heroes.tick()
	for e: Entity in _live_stateful():
		if e.alive and e.ability_state != null and e.is_unit():
			# Inlined _derive fast path (no buffs, not a hero, not evolved: the
			# data values, plus the time-of-day bias, which is 0 for most units).
			if e.ability_state.buffs.is_empty() and not heroes_d.has(e.type_id) and e.evolution == null:
				var ud: GameData.UnitDef = _def_of(e)
				e.speed = ud.speed * (100 + w.day_night.stat_pct(e, "speed")) / 100
				e.air = ud.air
			else:
				_derive(e)


## The entity's UnitDef without a dictionary lookup when its cached def is
## current (hero forms change type_id, so check the id).
func _def_of(e: Entity) -> GameData.UnitDef:
	var d = e.def
	if d != null and d.id == e.type_id:
		return d
	return world.data.units[e.type_id]


## True when _tick_state would change nothing: a non-hero unit with no
## cooldowns, buffs, regen or limited life, and mana already in range.
func _quiet(e: Entity, heroes_d: Dictionary) -> bool:
	var s := e.ability_state
	if not s.cooldowns.is_empty() or not s.buffs.is_empty() or s.life_left != 0 or not e.is_unit():
		return false
	if heroes_d.has(e.type_id) or e.evolution != null:
		return false
	var ud := _def_of(e)
	return ud.mana_regen_milli == 0 and ud.hp_regen_milli == 0 \
		and s.mana_milli >= 0 and s.mana_milli <= ud.mana * 1000


func _tick_state(e: Entity) -> void:
	# One WeakRef lookup instead of one per `world.` (hot path).
	var w = world
	var s := e.ability_state
	if not s.cooldowns.is_empty():
		for k: String in s.cooldowns.keys():
			if s.cooldowns[k] > 0:
				s.cooldowns[k] -= 1
	var dot := 0
	var source := -1
	var hot := 0
	var healer := -1
	for b in (s.buffs.duplicate() if not s.buffs.is_empty() else s.buffs):
		if b.type == "dot":
			dot += b.dot_milli
			source = b.source_id
		elif b.type == "hot":
			hot += b.dot_milli
			healer = b.source_id
		if b.ticks_left > 0:
			b.ticks_left -= 1
			if b.ticks_left == 0:
				s.buffs.erase(b)
				if not def(b.ability_id).is_aura():
					w._event("buff_expired", {"id": e.id, "ability": b.ability_id, "type": b.type})
	if dot > 0:
		if e.evolution != null:
			dot = dot * w.evolution.dot_percent(e) / 100
		s.dot_acc += dot
		var whole := s.dot_acc / 1000
		s.dot_acc -= whole * 1000
		if whole > 0:
			e.hp -= whole
			_last_hit[e.id] = world.tick
			if e.hp <= 0:
				w._kill(e, source)
				return
	if hot > 0:
		s.hot_acc += hot
		var whole_heal := s.hot_acc / 1000
		s.hot_acc -= whole_heal * 1000
		if whole_heal > 0:
			heal(world.get_entity(healer), e, whole_heal, "")
	if not e.is_unit():
		return
	var ud: GameData.UnitDef = w.data.units[e.type_id]
	# Non-heroes: hero stats are just the data (heroes.stats would build the
	# same numbers, allocating every tick), and buff mods are zero without buffs.
	# Evolved units take the same path: traits add regen and HP.
	var hero: bool = w.data.heroes.has(e.type_id) or e.evolution != null
	var hs = w.heroes.stats(e) if hero else null
	var buffed := not s.buffs.is_empty()
	# Time-of-day regen bias (day_night.gd), on top of data, hero and buffs.
	var regen_pct: int = 100 + w.day_night.stat_pct(e, "regen")
	var regen: int = (ud.mana_regen_milli + (hs.mana_regen_milli if hero else 0) \
		+ (_mods(e, "mana_regen").y / Fixed.TICK_RATE if buffed else 0)) * regen_pct / 100
	# Energy (workers) refills only while resting: idle or holding position.
	if ud.energy and e.order != Entity.Order.IDLE and e.order != Entity.Order.HOLD:
		regen = 0
	s.mana_milli = clampi(s.mana_milli + regen, 0, (hs.max_mana if hero else ud.mana) * 1000)
	var hp_regen: int = (ud.hp_regen_milli + (hs.hp_regen_milli if hero else 0) \
		+ (_mods(e, "hp_regen").y / Fixed.TICK_RATE if buffed else 0)) * regen_pct / 100
	var top: int = hs.max_hp if hero else ud.hp
	if hp_regen > 0 and e.hp < top:
		s.hp_acc += hp_regen
		var gain := s.hp_acc / 1000
		s.hp_acc -= gain * 1000
		e.hp = mini(top, e.hp + gain)
	if s.life_left > 0:
		s.life_left -= 1
		if s.life_left == 0:
			w._event("expired", {"id": e.id})
			w._kill(e, -1)


## Speed and layer follow buffs and hero level; recomputed every tick so an
## expired slow restores the data speed exactly.
func _derive(e: Entity) -> void:
	# One WeakRef lookup instead of one per `world.` (hot path).
	var w = world
	var ud: GameData.UnitDef = w.data.units[e.type_id]
	if e.ability_state.buffs.is_empty() and not w.data.heroes.has(e.type_id) and e.evolution == null:
		# No buffs, no hero level, no evolution: the data values, plus the time-of-day bias.
		e.speed = ud.speed * (100 + w.day_night.stat_pct(e, "speed")) / 100
		e.air = ud.air
		return
	var base: int = ud.speed + w.heroes.bonus_speed(e)
	if is_rooted(e) or is_stunned(e):
		e.speed = 0
	else:
		e.speed = base * maxi(MIN_SPEED_PCT, 100 + _mods(e, "speed").x + world.day_night.stat_pct(e, "speed")) / 100
	e.air = ud.air and not e.ability_state.has_buff_type("ground_flyer")


## On-attack passives from data (e.g. burning venom) ride on this tick's hits:
## the primary target of a landed melee strike or projectile (not splash).
func _on_attack_passives(limit: int) -> void:
	# One WeakRef lookup instead of one per `world.` (hot path).
	var w = world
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
		for ab in abilities_of(u):
			var a := def(ab)
			if a != null and a.is_passive() and a.trigger == "on_attack" and level_of(u, ab) > 0:
				_apply_effects(u, a, level_of(u, ab), t if t.alive else null, t.position, false)


## On-death passives (kamikaze bursts): every unit that died this tick, also
## one killed by its own blast, fires them around where it fell. Deaths the
## bursts cause are handled in the same pass (bounded: each unit dies once).
func _on_death_passives(from: int) -> void:
	var i := from
	while i < world.events.size():
		var ev: Dictionary = world.events[i]
		i += 1
		if ev["type"] != "died" or ev["kind"] != Entity.Kind.UNIT:
			continue
		var u: Entity = world._by_id.get(ev["id"])
		if u == null or u.ability_state == null:
			continue
		for ab in abilities_of(u):
			var a := def(ab)
			if a != null and a.is_passive() and a.trigger == "on_death" and level_of(u, ab) > 0:
				_apply_effects(u, a, level_of(u, ab), null, ev["pos"], false)


func _auras() -> void:
	# One WeakRef lookup instead of one per `world.` (hot path).
	var w = world
	# Aura sources are heroes and units with aura abilities: both always have
	# ability state (on_spawn), so only stateful entities need looking at.
	for e: Entity in _live_stateful():
		if not e.alive or e.hidden or not e.is_unit():
			continue
		if not w.data.heroes.has(e.type_id) and not _has_aura(e.type_id) and e.evolution == null:
			continue
		# A burning zone's fire replaces its own effect (the slow).
		if ignition.is_burning(e.id):
			continue
		for ab in abilities_of(e):
			var a := def(ab)
			if a == null or not a.is_aura():
				continue
			var lvl := level_of(e, ab)
			if lvl <= 0:
				continue
			var hero_aura: bool = w.heroes.is_hero(e) and (w.data.heroes[e.type_id] as GameData.HeroDef).aura == ab
			var radius: int = a.radius + (w.heroes.aura_radius_bonus(e) if hero_aura else 0)
			for i in a.effects.size():
				var f: GameData.EffectDef = a.effects[i]
				if f.affects == "self":
					# Self-only passives (e.g. a carapace) are auras on the owner alone;
					# below_hp_pct limits one to a wounded owner (a last stand).
					if f.below_hp_pct <= 0 or e.hp * 100 < max_hp(e) * f.below_hp_pct:
						_apply_one(e, a, i, f, lvl, e, e.position)
					continue
				# Candidates from the world's spatial index (only the caster's
				# own units for ally auras). Order does not matter: an aura
				# refresh touches each target on its own and emits no events.
				_near.clear()
				# Any owner: _passes_filter keeps lobby allies in and enemies out.
				w.units_near(e.position, radius, _near, World_ANY_OWNER)
				for t: Entity in _near:
					if t.alive and t.is_unit() and Fixed.dist(t.position, e.position) <= radius \
							and _passes_filter(e, t, a.target_filter, f.affects) \
							and _area_reaches(e, t, a.target_filter):
						_apply_one(e, a, i, f, lvl, t, e.position)


func _has_aura(type_id: String) -> bool:
	var v: Variant = _aura_types.get(type_id)
	if v == null:
		v = false
		for ab in (world.data.units[type_id] as GameData.UnitDef).abilities:
			var a := def(ab)
			if a != null and a.is_aura():
				v = true
		_aura_types[type_id] = v
	return v


func _hatch_eggs() -> void:
	var kept: Array[Dictionary] = []
	for egg in eggs:
		egg["ticks"] -= 1
		if egg["ticks"] > 0:
			kept.append(egg)
			continue
		var e: Entity = world.spawn_unit(egg["unit"], egg["owner"], world.free_spot_for(egg["unit"], egg["pos"]))
		if egg["life"] > 0:
			_state(e).life_left = egg["life"]
		world._event("egg_hatched", {"id": e.id, "player": egg["owner"], "unit": egg["unit"], "pos": egg["pos"]})
	eggs = kept


## Autocast (abilities flagged autocast in data, switched on per unit): cast
## without a windup while the unit is idle or fighting, on the obvious target.
## Data keeps autocast abilities at cast_time 0 so this is the same cast.
func _autocast() -> void:
	for u: Entity in _live_stateful():
		if not u.alive or u.ability_state == null or u.ability_state.autocast.is_empty() or u.hidden:
			continue
		if u.order == Entity.Order.CAST or is_stunned(u) or BUSY_ORDERS.has(u.order):
			continue
		for ab in u.ability_state.autocast:
			var a := def(ab)
			if level_of(u, ab) <= 0 or not ready_error(u, ab).is_empty():
				continue
			var target := _autocast_target(u, a)
			if target == null:
				continue
			_fire(u, a, target if a.needs_unit() else null, target.position)
			break


func _autocast_target(u: Entity, a: GameData.AbilityDef) -> Entity:
	# One WeakRef lookup instead of one per `world.` (hot path).
	var w = world
	var affects := _main_affects(a)
	if affects == "ally":
		# Not wasteful: only allies below the ability's HP threshold, heroes
		# first, then the lowest HP fraction (lowest id on ties). Unit and
		# point heals look within cast range, self-centred ones within radius.
		var reach := a.range if a.needs_unit() or a.needs_point() else a.radius
		var best: Entity = null
		var best_key := 0
		for t: Entity in w.entities():
			if not _passes_filter(u, t, a.target_filter, "ally"):
				continue
			var m := max_hp(t)
			if t.hp * 100 >= m * a.autocast_threshold_pct:
				continue
			if Fixed.dist(u.position, t.position) > reach + u.radius + t.radius:
				continue
			# Lower key wins: heroes get a head start below everyone else.
			var key := t.hp * 1000 / maxi(m, 1) - (2000 if world.heroes.is_hero(t) else 0)
			if best == null or key < best_key:
				best = t
				best_key = key
		return best
	var t: Entity = w.get_entity(u.attack_target)
	if t == null or not _passes_filter(u, t, a.target_filter, "enemy"):
		return null
	var reach := (a.range if a.kind == "target" and a.target != "self" else a.radius) + u.radius + t.radius
	return t if Fixed.dist(u.position, t.position) <= reach else null


func hash_into(h) -> void:
	taunt.hash_into(h)
	attach.hash_into(h)
	plague.hash_into(h)
	for dict: Dictionary in [_fatigue, _last_hit]:
		var keys := dict.keys()
		keys.sort()
		h.add_int(keys.size())
		for k: int in keys:
			h.add_int(k)
			h.add_int(dict[k])
	ignition.hash_into(h)
	carry.hash_into(h)
	h.add_int(zones.size())
	for z in zones:
		h.add_int(z["owner"])
		h.add_int(z["source"])
		h.add_vec(z["pos"])
		h.add_int(z["radius"])
		h.add_int(z["per_pulse"])
		h.add_int(z["ticks"])
		h.add_str(z["ability"])
	h.add_int(eggs.size())
	for egg in eggs:
		h.add_int(egg["owner"])
		h.add_vec(egg["pos"])
		h.add_str(egg["unit"])
		h.add_int(egg["ticks"])
		h.add_int(egg["life"])
