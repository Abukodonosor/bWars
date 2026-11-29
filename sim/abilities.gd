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

# Casts, effects, effect actions, healing and passive triggers live in
# sim/abilities/; per-tick state and auras stay here (they run every tick).
const AbilityCast = preload("abilities/ability_cast.gd")
const AbilityEffects = preload("abilities/ability_effects.gd")
const AbilityActions = preload("abilities/ability_actions.gd")
const AbilityHeal = preload("abilities/ability_heal.gd")
const AbilityPassives = preload("abilities/ability_passives.gd")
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


## The parts in sim/abilities/ (each holds these Abilities as ax).
var ability_cast := AbilityCast.new(self)
var ability_effects := AbilityEffects.new(self)
var ability_actions := AbilityActions.new(self)
var ability_heal := AbilityHeal.new(self)
var ability_passives := AbilityPassives.new(self)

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
	var up: Vector2i = w.research_sys.unit_mods(e, "max_hp")
	if up == Vector2i.ZERO:
		return w.heroes.max_hp(e)
	return w.heroes.max_hp(e) * (100 + up.x) / 100 + up.y / 1000


func cooldown_left(e: Entity, ability_id: String) -> int:
	return e.ability_state.cooldown_left(ability_id) if e.ability_state != null else 0


## The ability's cooldown at its rank; hero Mastery research (stat "cooldown")
## shortens hero cooldowns.
func cooldown_total(e: Entity, ability_id: String) -> int:
	var a := def(ability_id)
	if a == null:
		return 0
	var cd := a.cooldown_at(maxi(1, level_of(e, ability_id)))
	if world.data.heroes.has(e.type_id) or world.heroes.record_of(e) != null:
		cd = cd * maxi(10, 100 + world.research_sys.player_mods(e.owner, "cooldown").x) / 100
	return cd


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
		+ w.research_sys.unit_mods(e, "mana_regen").y / Fixed.TICK_RATE \
		+ (_mods(e, "mana_regen").y / Fixed.TICK_RATE if buffed else 0)) * regen_pct / 100
	# Energy (workers) refills only while resting: idle or holding position.
	if ud.energy and e.order != Entity.Order.IDLE and e.order != Entity.Order.HOLD:
		regen = 0
	s.mana_milli = clampi(s.mana_milli + regen, 0, (hs.max_mana if hero else ud.mana) * 1000)
	var up_regen: Vector2i = w.research_sys.unit_mods(e, "hp_regen")
	var hp_regen: int = (ud.hp_regen_milli + (hs.hp_regen_milli if hero else 0) + up_regen.y / Fixed.TICK_RATE \
		+ (_mods(e, "hp_regen").y / Fixed.TICK_RATE if buffed else 0)) * regen_pct / 100
	var top: int = hs.max_hp if hero else ud.hp
	var up_hp: Vector2i = w.research_sys.unit_mods(e, "max_hp")
	if up_hp != Vector2i.ZERO:
		top = top * (100 + up_hp.x) / 100 + up_hp.y / 1000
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


# --- Moved to sim/abilities/ (entry points other code calls) ---

func _add_buff(t: Entity, b: Buff, f: GameData.EffectDef) -> void: ability_actions._add_buff(t, b, f)

func _apply_effects(caster: Entity, a: GameData.AbilityDef, lvl: int, target: Entity, aim: Vector2i, channel: bool) -> void: ability_effects._apply_effects(caster, a, lvl, target, aim, channel)

func _apply_one(caster: Entity, a: GameData.AbilityDef, index: int, f: GameData.EffectDef, lvl: int, t: Entity, center: Vector2i) -> void: ability_effects._apply_one(caster, a, index, f, lvl, t, center)

func _area_reaches(caster: Entity, t: Entity, filter: Array[String]) -> bool: return ability_effects._area_reaches(caster, t, filter)

func _autocast() -> void: ability_passives._autocast()

func _burrow(u: Entity, down: bool) -> void: ability_actions._burrow(u, down)

func _decay_heal_state() -> void: ability_heal._decay_heal_state()

func _hatch_eggs() -> void: ability_passives._hatch_eggs()

func _main_affects(a: GameData.AbilityDef) -> String: return ability_effects._main_affects(a)

func _mark_damaged(limit: int) -> void: ability_heal._mark_damaged(limit)

func _on_attack_passives(limit: int) -> void: ability_passives._on_attack_passives(limit)

func _on_death_passives(from: int) -> void: ability_passives._on_death_passives(from)

func _passes_filter(caster: Entity, t: Entity, filter: Array[String], affects: String) -> bool: return ability_effects._passes_filter(caster, t, filter, affects)

func _pulse_zones() -> void: ability_heal._pulse_zones()

func deal_damage(source: Entity, t: Entity, amount: int, ability_id: String) -> void: ability_actions.deal_damage(source, t, amount, ability_id)

func heal(source: Entity, t: Entity, amount: int, ability_id: String) -> int: return ability_heal.heal(source, t, amount, ability_id)

func on_cast_cleared(u: Entity) -> void: ability_cast.on_cast_cleared(u)

func order_error(cmd, u: Entity) -> String: return ability_cast.order_error(cmd, u)

func start_cast(u: Entity, q: Entity.QueuedOrder) -> bool: return ability_cast.start_cast(u, q)

func update_cast(u: Entity) -> void: ability_cast.update_cast(u)
