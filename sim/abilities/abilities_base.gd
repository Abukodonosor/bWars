## Abilities, first layer (sim/abilities.gd extends the chain): constants,
## state, the sim/abilities/ helper wiring and its forwarding entry points,
## and the per-unit queries.
extends RefCounted

# Casts, effects, effect actions, healing and passive triggers live in
# sim/abilities/; per-tick state and auras stay in sim/abilities.gd (they run
# every tick).
const AbilityCast = preload("ability_cast.gd")
const AbilityEffects = preload("ability_effects.gd")
const AbilityActions = preload("ability_actions.gd")
const AbilityHeal = preload("ability_heal.gd")
const AbilityPassives = preload("ability_passives.gd")
const Fixed = preload("../fixed.gd")
const GameData = preload("../game_data.gd")
const Entity = preload("../entity.gd")
const AbilityState = preload("../ability_state.gd")
const Command = preload("../command.gd")
const Buff = AbilityState.Buff
const Taunt = preload("../effects/taunt.gd")
const Attach = preload("../attach.gd")
const Plague = preload("../effects/plague.gd")
const OnKill = preload("../effects/on_kill.gd")
const Ignition = preload("../ignition.gd")
const Carry = preload("../carry.gd")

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
