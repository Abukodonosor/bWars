## Mutation orders and the own_units / nearest_building helpers for orders.gd.
extends RefCounted

const World = preload("res://sim/world.gd")
const Entity = preload("res://sim/entity.gd")
const Command = preload("res://sim/command.gd")
const GameData = preload("res://sim/game_data.gd")
const Fixed = preload("res://sim/fixed.gd")
const EvolutionLogic = preload("res://scripts/ui/evolution_logic.gd")
const CarryOrders = preload("res://scripts/carry_orders.gd")


## Command-card mutation: every selected unit that can take the step walks to
## the nearest own building of the right type (the sim spreads a group over
## free slots).
static func mutate(world: World, player: int, ids: Array[int], mutation_id: String, shift := false) -> Array[Command]:
	return EvolutionLogic.commands(world, player, ids, mutation_id, null, shift)


## Mutate in a clicked building: every selected unit that can take the step
## (its source type, or any fighter for infusions and ascensions) enters
## `building` as one group. [] unless it is the player's finished building
## of the mutation's type.
static func mutate_at(world: World, player: int, ids: Array[int], mutation_id: String, building: Entity,
		shift := false, aspect := "") -> Array[Command]:
	var m: GameData.MutationDef = world.data.any_mutation(mutation_id)
	if m == null or building == null or building.kind != Entity.Kind.BUILDING or building.owner != player \
			or building.constructing or building.type_id != m.building:
		return []
	return EvolutionLogic.commands(world, player, ids, mutation_id, building, shift, aspect)


## Mutations the selection could start, for the command card:
## [{"mutation": MutationDef, "available": bool (player owns the building),
##   "affordable": bool}], sorted by mutation id.
static func mutation_options(world: World, player: int, ids: Array[int], species := "") -> Array[Dictionary]:
	var types := {}
	for id in own_units(world, player, ids):
		types[world.get_entity(id).type_id] = true
	var keys := world.data.mutations.keys()
	keys.sort()
	var out: Array[Dictionary] = []
	for mid: String in keys:
		var m: GameData.MutationDef = world.data.mutations[mid]
		if not types.has(m.from_unit) or not world.data.available_to_species(mid, species):
			continue
		var affordable := true
		for r: String in m.cost:
			if world.players[player].get(r, 0) < m.cost[r]:
				affordable = false
		out.append({"mutation": m,
			"available": nearest_building(world, player, m.building, Vector2i.ZERO) != null,
			"affordable": affordable})
	return out


static func nearest_building(world: World, player: int, type_id: String, from: Vector2i) -> Entity:
	var best: Entity = null
	var best_d := 0
	for e in world.entities():
		if e.alive and e.kind == Entity.Kind.BUILDING and e.owner == player and e.type_id == type_id \
				and not e.constructing:
			var d := Fixed.dist(from, e.position)
			if best == null or d < best_d:
				best = e
				best_d = d
	return best


## Ids the player can order right now (own, alive, not inside a building or
## tunnel, and not burrowed unless `allow_burrowed`).
static func own_units(world: World, player: int, ids: Array[int], allow_burrowed := false) -> Array[int]:
	var out: Array[int] = []
	for id in ids:
		var e := world.get_entity(id)
		if e != null and e.is_unit() and e.owner == player and not e.mutating and not e.in_tunnel \
				and (allow_burrowed or not e.burrowed):
			out.append(id)
	return out
