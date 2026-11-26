## Player intent -> ability Commands (cast, learn, autocast, revive). Pure
## functions over a read-only World, like orders.gd; the sim validates again.
extends RefCounted

const World = preload("res://sim/world.gd")
const Entity = preload("res://sim/entity.gd")
const Command = preload("res://sim/command.gd")
const GameData = preload("res://sim/game_data.gd")
const Fixed = preload("res://sim/fixed.gd")
const Orders = preload("res://scripts/orders.gd")

## Bar hotkeys by slot: three regular abilities + ultimate, then abilities
## granted by hero forms and unlocks. D is free here: W/A/S/D only pan the
## camera while nothing is selected.
const HOTKEYS: Array[String] = ["Q", "W", "E", "R", "T", "D", "F", "Z", "C", "Y"]


## The unit whose abilities the bar shows for the active subgroup: the first
## own unit that has any (heroes and casters share a type per subgroup).
static func bar_unit(world: World, player: int, active: Array[int]) -> Entity:
	for id in Orders.own_units(world, player, active, true):
		var e := world.get_entity(id)
		if not bar_abilities(world, e).is_empty():
			return e
	return null


## Abilities shown on the bar, in slot order. Burrow stays on the command
## card's own button, so abilities that only burrow are left out.
static func bar_abilities(world: World, e: Entity) -> Array[String]:
	var out: Array[String] = []
	if e == null:
		return out
	# Heroes: the full path (locked unlocks included, greyed by the bar) so
	# slots and hotkeys never move as the hero levels.
	var source: Array[String] = world.abilities.abilities_of(e)
	var h: GameData.HeroDef = world.data.heroes.get(e.type_id)
	if h != null:
		source = world.heroes.bar_order(e)
		if not h.aura.is_empty():
			source.append(h.aura)
	for ab in source:
		var a: GameData.AbilityDef = world.data.abilities.get(ab)
		if a == null or a.effects.any(func(f: GameData.EffectDef) -> bool: return f.type == "burrow"):
			continue
		out.append(ab)
	return out


## Hotkey for an ability on `e`'s bar ("" for passives and auras).
static func hotkey_for(world: World, e: Entity, ability_id: String) -> String:
	var a: GameData.AbilityDef = world.data.abilities.get(ability_id)
	if a == null or a.is_aura() or a.is_passive():
		return ""
	# Unit abilities may fix their key in data (Healing Spit on E for workers,
	# area heals on R); hero bars always use the Q W E R order.
	if not a.hotkey.is_empty() and not world.data.heroes.has(e.type_id):
		return a.hotkey
	# Keys go to castable slots in order, so Q W E R are the hero's own four.
	var i := 0
	for ab in bar_abilities(world, e):
		var d: GameData.AbilityDef = world.data.abilities[ab]
		if d.is_aura() or d.is_passive():
			continue
		if ab == ability_id:
			return HOTKEYS[i] if i < HOTKEYS.size() else ""
		i += 1
	return ""


## Own selected units that know the ability (rank > 0).
static func casters(world: World, player: int, ids: Array[int], ability_id: String) -> Array[Entity]:
	var out: Array[Entity] = []
	for id in Orders.own_units(world, player, ids, true):
		var e := world.get_entity(id)
		if world.abilities.level_of(e, ability_id) > 0:
			out.append(e)
	return out


## One cast for a group (WC3 smart casting): the ready caster closest to the
## target does it, so five Spitters fire one Acid Arc, not five. Toggles
## flip on everyone. Shift-queued casts may pick a caster still cooling down.
static func cast(world: World, player: int, ids: Array[int], ability_id: String, target: Entity,
		ground: Vector2i, shift := false) -> Array[Command]:
	var a: GameData.AbilityDef = world.data.abilities.get(ability_id)
	var group := casters(world, player, ids, ability_id)
	if a == null or group.is_empty():
		return []
	if a.toggle:
		var all: Array[int] = []
		for e in group:
			all.append(e.id)
		return [Command.cast(world.tick, player, all, ability_id, -1, Vector2i.ZERO, false)]
	var aim := target.position if target != null else ground
	var best: Entity = null
	var best_d := 0
	for e in group:
		if not shift and not world.abilities.ready_error(e, ability_id).is_empty():
			continue
		var d := Fixed.dist(e.position, aim)
		if best == null or d < best_d:
			best = e
			best_d = d
	if best == null:
		best = group[0]  # Let the sim reject it with the real reason (cooldown, mana).
	var target_id := target.id if target != null and a.needs_unit() else -1
	return [Command.cast(world.tick, player, [best.id] as Array[int], ability_id, target_id,
		ground if a.needs_point() else Vector2i.ZERO, shift)]


static func learn(world: World, player: int, hero: Entity, ability_id: String) -> Array[Command]:
	if hero == null or hero.owner != player:
		return []
	return [Command.learn(world.tick, player, hero.id, ability_id)]


## Right-click on a bar slot: flips autocast for every selected unit that has it.
static func toggle_autocast(world: World, player: int, ids: Array[int], ability_id: String) -> Array[Command]:
	var group := casters(world, player, ids, ability_id)
	if group.is_empty():
		return []
	var on := not world.abilities.autocast_on(group[0], ability_id)
	var all: Array[int] = []
	for e in group:
		all.append(e.id)
	return [Command.autocast(world.tick, player, all, ability_id, on)]


## Revive at the nearest own finished altar that produces the hero.
static func revive(world: World, player: int, hero_type: String) -> Array[Command]:
	var best: Entity = null
	for e in world.entities():
		if e.alive and e.kind == Entity.Kind.BUILDING and e.owner == player and not e.constructing \
				and world.data.buildings[e.type_id].has_tag(GameData.TAG_ALTAR) \
				and world.data.buildings[e.type_id].produces.has(hero_type):
			best = e
			break
	if best == null:
		return []
	return [Command.revive(world.tick, player, best.id, hero_type)]
