## Evolve page entries, commands and shared helpers for evolution_logic.gd.
extends RefCounted

const World = preload("res://sim/world.gd")
const Entity = preload("res://sim/entity.gd")
const Command = preload("res://sim/command.gd")
const GameData = preload("res://sim/game_data.gd")
const Fixed = preload("res://sim/fixed.gd")
const EvolutionTree = preload("res://sim/evolution_tree.gd")
const FusionLogic = preload("res://scripts/ui/fusion_logic.gd")
const Inputs = preload("res://sim/mutation_inputs.gd")

## Chip colour for units and buildings without an element.
const NEUTRAL_COLOR := Color("8a8f98")
const ROMAN: Array[String] = ["", "I", "II", "III", "IV", "V"]


# --- Command card: Evolve page ---

## One entry per (unit type in the selection, step): type mutations from data
## (even when their building is missing: locked with the reason), then the
## infusions and ascensions of the player's own mutation buildings. Each:
## {"id", "kind", "mutation", "from_type", "count", "title", "short", "to_type",
##  "building", "building_name", "cost", "ticks", "why", "ready", "rows",
##  "aspects", "traits", "rank"}. why = "" when it can start now.
static func options(world: World, player: int, ids: Array[int], species := "") -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for rep in _representatives(world, player, ids):
		var u: Entity = rep["unit"]
		var seen := {}
		var keys := world.data.mutations.keys()
		keys.sort()
		for mid: String in keys:
			var m: GameData.MutationDef = world.data.mutations[mid]
			if m.from_unit != u.type_id or not world.data.available_to_species(mid, species):
				continue
			seen[mid] = true
			out.append(_option(world, player, u, rep["count"], m, _own_building(world, player, m.building, u.position)))
		var btypes := {}
		for b: Entity in world.entities():
			if b.kind == Entity.Kind.BUILDING and b.owner == player and not b.constructing:
				btypes[b.type_id] = b
		var bkeys := btypes.keys()
		bkeys.sort()
		for bt: String in bkeys:
			for m in world.mutation_rules.steps_at(u, btypes[bt]):
				if seen.has(m.id):
					continue
				seen[m.id] = true
				out.append(_option(world, player, u, rep["count"], m, _own_building(world, player, bt, u.position)))
	return out


static func _option(world: World, player: int, u: Entity, count: int, m: GameData.MutationDef, b: Entity) -> Dictionary:
	var rules = world.mutation_rules
	var to_type: String = rules.result_type(u, m)
	var why := ""
	if b == null:
		why = "Requires a finished %s" % _bname(world, m.building)
	else:
		why = rules.order_error(u, b, m)
	var cost: Dictionary = rules.cost_for(u, m)
	if why.is_empty():
		why = _shortfall(world, player, cost)
	if why.is_empty():
		var extra: int = world.data.units[to_type].supply - world.data.units[u.type_id].supply
		if not world.has_supply_for(player, extra):
			why = "Supply is full: build more houses"
	var gain: Dictionary = world.evolution.gain_preview(u, m.building, m.traits)
	var traits: Array[String] = []
	traits.assign(gain["gained"])
	traits.append_array(gain["ranked"])
	return {"id": m.id, "kind": m.kind, "mutation": m, "from_type": u.type_id, "count": count,
		"title": step_title(world, u, m), "short": step_short(world, u, m), "to_type": to_type,
		"building": m.building, "building_name": _bname(world, m.building), "building_id": b.id if b != null else -1,
		"cost": cost, "ticks": m.ticks, "why": _capital(why), "ready": why.is_empty(),
		"rows": world.evolution.experience_progress(u, m), "aspects": world.data.aspects_of_building(m.building),
		"traits": traits, "rank": m.rank, "needs": Inputs.needs_text(world.data, m)}


## "Evolve into Major Ant", "Infuse at the Chitin Forge", "Ascend: Super Beetle".
static func step_title(world: World, u: Entity, m: GameData.MutationDef) -> String:
	match m.kind:
		GameData.MUTATION_INFUSE:
			return "Infuse at the %s" % _bname(world, m.building)
		GameData.MUTATION_ASCEND:
			return "Ascend: %s" % world.data.units[world.mutation_rules.result_type(u, m)].name
	var to_name: String = world.data.units[m.to_unit].name
	return "Evolve into %s%s" % [to_name, (" (rank %s)" % ROMAN[clampi(m.rank, 0, 5)]) if m.rank > 0 else ""]


## Short card label: the target's name, or the building for an infusion.
static func step_short(world: World, u: Entity, m: GameData.MutationDef) -> String:
	if m.kind == GameData.MUTATION_INFUSE:
		return _bname(world, m.building)
	return world.data.units[world.mutation_rules.result_type(u, m)].name


## Commands for a picked step: every selected unit that can take it (type
## mutations: units of its from_unit; infusions/ascensions: any eligible
## fighter) walks into `building` (or the nearest one), as one group.
static func commands(world: World, player: int, ids: Array[int], mutation_id: String, building: Entity,
		shift := false, aspect := "") -> Array[Command]:
	var m: GameData.MutationDef = world.data.any_mutation(mutation_id)
	if m == null:
		return []
	var units: Array[int] = []
	for id in _own(world, player, ids):
		var u := world.get_entity(id)
		var b := building if building != null else _own_building(world, player, m.building, u.position)
		if b != null and b.type_id == m.building and world.mutation_rules.resolve(u, b, m.id) != null:
			units.append(id)
	if units.is_empty():
		return []
	var target := building if building != null else _own_building(world, player, m.building, world.get_entity(units[0]).position)
	if target == null:
		return []
	return [Command.mutate(world.tick, player, units, target.id, m.id, shift, aspect)]


## Right-click on an own mutation building: every selected unit with a step
## there (its type mutation, else the ascension or the infusion) goes in; a
## mixed selection evolves per type (the sim picks each unit's step).
## Returns [] when nobody has a step there (the caller moves them instead).
static func smart_commands(world: World, player: int, ids: Array[int], building: Entity, shift := false) -> Array[Command]:
	if building == null or building.kind != Entity.Kind.BUILDING or building.owner != player or building.constructing:
		return []
	# Fusions first: whole input sets from the selection go in together.
	var fused := FusionLogic.smart(world, player, ids, building, shift)
	var out: Array[Command] = []
	out.assign(fused["commands"])
	var units: Array[int] = []
	for id in _own(world, player, ids):
		if not (fused["used"] as Array).has(id) and world.mutation_rules.default_for(world.get_entity(id), building) != null:
			units.append(id)
	if not units.is_empty():
		out.append(Command.mutate(world.tick, player, units, building.id, "", shift))
	return out


## Own finished buildings offering `mutation_id` to at least one of `ids`
## (MUTATE_PICK highlights these).
static func pick_targets(world: World, player: int, _ids: Array[int], mutation_id: String) -> Array[int]:
	var out: Array[int] = []
	var m: GameData.MutationDef = world.data.any_mutation(mutation_id)
	if m == null:
		return out
	for b: Entity in world.entities():
		if b.kind == Entity.Kind.BUILDING and b.owner == player and b.type_id == m.building and not b.constructing:
			out.append(b.id)
	return out



# --- Helpers ---

static func _representatives(world: World, player: int, ids: Array[int]) -> Array[Dictionary]:
	var by_type := {}
	var order: Array[String] = []
	for id in _own(world, player, ids):
		var u := world.get_entity(id)
		if not by_type.has(u.type_id):
			by_type[u.type_id] = {"unit": u, "count": 0}
			order.append(u.type_id)
		by_type[u.type_id]["count"] += 1
	var out: Array[Dictionary] = []
	for t in order:
		out.append(by_type[t])
	return out


static func _own(world: World, player: int, ids: Array[int]) -> Array[int]:
	var out: Array[int] = []
	for id in ids:
		var e := world.get_entity(id)
		if e != null and e.is_unit() and e.owner == player and not e.mutating and not e.in_tunnel and not e.burrowed:
			out.append(id)
	return out


static func _own_building(world: World, player: int, type_id: String, near: Vector2i) -> Entity:
	var best: Entity = null
	var best_d := 0
	for e: Entity in world.entities():
		if e.kind == Entity.Kind.BUILDING and e.owner == player and e.type_id == type_id and not e.constructing:
			var d := Fixed.dist(near, e.position)
			if best == null or d < best_d:
				best = e
				best_d = d
	return best


static func _faction_of_player(world: World, player: int) -> String:
	for e: Entity in world.entities():
		if e.owner == player and e.is_unit():
			return (world.data.units[e.type_id] as GameData.UnitDef).faction
		if e.owner == player and e.kind == Entity.Kind.BUILDING:
			return (world.data.buildings[e.type_id] as GameData.BuildingDef).faction
	return ""


static func _bname(world: World, building_id: String) -> String:
	var b: GameData.BuildingDef = world.data.buildings.get(building_id)
	return b.name if b != null else building_id


static func _shortfall(world: World, player: int, cost: Dictionary) -> String:
	var short: Array[String] = []
	var keys := cost.keys()
	keys.sort()
	for r: String in keys:
		if world.players[player].get(r, 0) < cost[r]:
			short.append(r)
	return "Not enough %s" % " and ".join(short) if not short.is_empty() else ""


static func _cost_text(cost: Dictionary) -> String:
	return "%d/%d" % [int(cost.get("food", 0)), int(cost.get("minerals", 0))]


static func _stats_text(ud: GameData.UnitDef) -> String:
	return "HP %d  Armor %d  Damage %d  Supply %d" % [ud.hp, ud.armor, ud.attack_damage, ud.supply]


static func _capital(s: String) -> String:
	return s if s.is_empty() else s[0].to_upper() + s.substr(1)
