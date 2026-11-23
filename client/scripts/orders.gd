## Turns player intent (right-click target, command card button) into sim
## Commands. Pure functions over a read-only World so they are unit-testable;
## the sim still validates everything again on its side.
extends RefCounted

const World = preload("res://sim/world.gd")
const Entity = preload("res://sim/entity.gd")
const Command = preload("res://sim/command.gd")
const GameData = preload("res://sim/game_data.gd")
const Fixed = preload("res://sim/fixed.gd")


## Right-click: per unit, gather if the target is a resource it can gather,
## mutate if it is an own building with a mutation for it, else move to the
## clicked ground point. A mixed selection splits accordingly.
static func smart(world: World, player: int, ids: Array[int], target: Entity, ground: Vector2i) -> Array[Command]:
	var out: Array[Command] = []
	var movers: Array[int] = []
	var gatherers: Array[int] = []
	for id in _own_units(world, player, ids):
		var u := world.get_entity(id)
		var def: GameData.UnitDef = world.data.units[u.type_id]
		if target != null and target.kind == Entity.Kind.RESOURCE and def.can_gather(target.resource_kind):
			gatherers.append(id)
		elif target != null and target.kind == Entity.Kind.BUILDING and target.owner == player \
				and world.data.find_mutation(u.type_id, target.type_id) != null:
			out.append(Command.mutate(world.tick, player, id, target.id))
		else:
			movers.append(id)
	if not gatherers.is_empty():
		out.append(Command.gather(world.tick, player, gatherers, target.id))
	if not movers.is_empty():
		out.append(Command.move(world.tick, player, movers, ground))
	return out


static func move(world: World, player: int, ids: Array[int], ground: Vector2i) -> Array[Command]:
	var units := _own_units(world, player, ids)
	if units.is_empty():
		return []
	return [Command.move(world.tick, player, units, ground)]


static func stop(world: World, player: int, ids: Array[int]) -> Array[Command]:
	var units := _own_units(world, player, ids)
	if units.is_empty():
		return []
	return [Command.stop(world.tick, player, units)]


## Gather on an explicit node; units that cannot gather it are left out.
static func gather(world: World, player: int, ids: Array[int], node: Entity) -> Array[Command]:
	if node == null or node.kind != Entity.Kind.RESOURCE:
		return []
	var gatherers: Array[int] = []
	for id in _own_units(world, player, ids):
		if world.data.units[world.get_entity(id).type_id].can_gather(node.resource_kind):
			gatherers.append(id)
	if gatherers.is_empty():
		return []
	return [Command.gather(world.tick, player, gatherers, node.id)]


## Command-card mutation: every selected unit that is the mutation's source
## walks to the nearest own building of the right type.
static func mutate(world: World, player: int, ids: Array[int], mutation_id: String) -> Array[Command]:
	var m: GameData.MutationDef = world.data.mutations.get(mutation_id)
	var out: Array[Command] = []
	if m == null:
		return out
	for id in _own_units(world, player, ids):
		var u := world.get_entity(id)
		if u.type_id != m.from_unit:
			continue
		var b := nearest_building(world, player, m.building, u.position)
		if b != null:
			out.append(Command.mutate(world.tick, player, id, b.id, m.id))
	return out


## Mutations the selection could start, for the command card:
## [{"mutation": MutationDef, "available": bool (player owns the building),
##   "affordable": bool}], sorted by mutation id.
static func mutation_options(world: World, player: int, ids: Array[int]) -> Array[Dictionary]:
	var types := {}
	for id in _own_units(world, player, ids):
		types[world.get_entity(id).type_id] = true
	var keys := world.data.mutations.keys()
	keys.sort()
	var out: Array[Dictionary] = []
	for mid: String in keys:
		var m: GameData.MutationDef = world.data.mutations[mid]
		if not types.has(m.from_unit):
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
		if e.alive and e.kind == Entity.Kind.BUILDING and e.owner == player and e.type_id == type_id:
			var d := Fixed.dist(from, e.position)
			if best == null or d < best_d:
				best = e
				best_d = d
	return best


static func _own_units(world: World, player: int, ids: Array[int]) -> Array[int]:
	var out: Array[int] = []
	for id in ids:
		var e := world.get_entity(id)
		if e != null and e.is_unit() and e.owner == player and not e.mutating:
			out.append(id)
	return out
