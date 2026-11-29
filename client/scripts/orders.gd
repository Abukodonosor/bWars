## Turns player intent (right-click target, command card button) into sim
## Commands. Pure functions over a read-only World so they are unit-testable;
## the sim still validates everything again on its side.
extends RefCounted

const World = preload("res://sim/world.gd")
const Entity = preload("res://sim/entity.gd")
const Command = preload("res://sim/command.gd")
const GameData = preload("res://sim/game_data.gd")
const Fixed = preload("res://sim/fixed.gd")
const EvolutionLogic = preload("res://scripts/ui/evolution_logic.gd")
const CarryOrders = preload("carry_orders.gd")


## Right-click, decided per unit: attack an enemy it can hit; gather from a
## resource it can gather;
## resume an own unfinished building (builders); enter an own linked tunnel
## (ground units); mutate in an own building that offers it; else move.
## `shift` appends to each unit's order queue (SC2 waypoints).
static func smart(world: World, player: int, ids: Array[int], target: Entity, ground: Vector2i,
		shift := false) -> Array[Command]:
	var out: Array[Command] = []
	if CarryOrders.is_carrier(world, player, target):
		var board := CarryOrders.board(world, player, target, own_units(world, player, ids), shift)
		if not board.is_empty():
			return board
	var movers: Array[int] = []
	var gatherers: Array[int] = []
	var tunnellers: Array[int] = []
	var own_building := target != null and target.kind == Entity.Kind.BUILDING and target.owner == player
	var attackers: Array[int] = []
	# Units with an evolution step in this own building (workers and fighters
	# alike) walk in as one group (evolution_logic.gd); the rest decide below.
	var evo_cmds: Array[Command] = EvolutionLogic.smart_commands(world, player, ids, target, shift) if own_building \
		else ([] as Array[Command])
	var evolvers: Array[int] = []
	for c in evo_cmds:
		evolvers.append_array(c.unit_ids)
	for id in own_units(world, player, ids):
		var u := world.get_entity(id)
		var def: GameData.UnitDef = world.data.units[u.type_id]
		if target != null and target.kind == Entity.Kind.RESOURCE and def.can_gather(target.resource_kind):
			gatherers.append(id)
		elif target != null and world.can_attack(u, target):
			attackers.append(id)
		elif own_building and target.constructing and def.has_tag(GameData.TAG_BUILDER):
			out.append(Command.build_resume(world.tick, player, id, target.id, shift))
		elif own_building and _is_linked_entrance(world, target) and not u.air:
			tunnellers.append(id)
		elif evolvers.has(id):
			pass
		else:
			movers.append(id)
	out.append_array(evo_cmds)
	if not gatherers.is_empty():
		out.append(Command.gather(world.tick, player, gatherers, target.id, shift))
	if not attackers.is_empty() and Input.is_key_pressed(KEY_CTRL) and target.is_unit():
		# Ctrl+right-click an enemy: Surround it (surround_orders.gd).
		out.append_array(preload("surround_orders.gd").surround(world, player, attackers, target, shift))
	elif not attackers.is_empty():
		out.append(Command.attack(world.tick, player, attackers, target.id, shift))
	if not tunnellers.is_empty():
		out.append(Command.enter_tunnel(world.tick, player, tunnellers, target.id, shift))
	if not movers.is_empty():
		out.append(Command.move(world.tick, player, movers, ground, shift))
	return out


static func move(world: World, player: int, ids: Array[int], ground: Vector2i, shift := false) -> Array[Command]:
	var units := own_units(world, player, ids)
	if units.is_empty():
		return []
	return [Command.move(world.tick, player, units, ground, shift)]


## Explicit attack on one target (A + click an enemy). Units that cannot
## hit it are left out; [] when none can.
static func attack(world: World, player: int, ids: Array[int], target: Entity, shift := false) -> Array[Command]:
	if target == null:
		return []
	var attackers: Array[int] = []
	for id in own_units(world, player, ids):
		if world.can_attack(world.get_entity(id), target):
			attackers.append(id)
	if attackers.is_empty():
		return []
	return [Command.attack(world.tick, player, attackers, target.id, shift)]


static func hold(world: World, player: int, ids: Array[int]) -> Array[Command]:
	var units := own_units(world, player, ids)
	if units.is_empty():
		return []
	return [Command.hold(world.tick, player, units)]


static func attack_move(world: World, player: int, ids: Array[int], ground: Vector2i, shift := false) -> Array[Command]:
	var units := own_units(world, player, ids)
	if units.is_empty():
		return []
	return [Command.attack_move(world.tick, player, units, ground, shift)]


## Build menu placement: the selected builder closest to the site goes (SC2).
## Returns [] when nobody selected can build it.
## Cooperative buildings need a crew: every selected builder goes, up to
## the building's workers_max (nearest first; the sim would turn the rest
## away), as one BUILD group (the first to arrive lays the foundation, the
## others join it). Fewer than workers_required is allowed: the site waits
## and the caller tells the player how many more it needs (crew_of()).
static func build(world: World, player: int, ids: Array[int], building_type: String, site: Vector2i,
		shift := false) -> Array[Command]:
	var builders: Array[Entity] = []
	for id in own_units(world, player, ids):
		var u := world.get_entity(id)
		if world._can_build(u, building_type):
			builders.append(u)
	builders.sort_custom(func(a: Entity, b: Entity) -> bool:
		var da := Fixed.dist(a.position, site)
		var db := Fixed.dist(b.position, site)
		return da < db or (da == db and a.id < b.id))
	if builders.is_empty():
		return []
	var def: GameData.BuildingDef = world.data.buildings[building_type]
	var crew: Array[int] = []
	for u in builders.slice(0, maxi(1, maxi(def.workers_max, def.workers_required))):
		crew.append(u.id)
	return [Command.build_group(world.tick, player, crew, building_type, site, shift)]


## How many workers a list of commands sends (for "needs N workers").
static func crew_of(cmds: Array[Command]) -> int:
	var n := 0
	for c in cmds:
		n += c.unit_ids.size()
	return n


## Own buildings among `ids`.
static func own_buildings(world: World, player: int, ids: Array[int]) -> Array[int]:
	var out: Array[int] = []
	for id in ids:
		var e := world.get_entity(id)
		if e != null and e.kind == Entity.Kind.BUILDING and e.owner == player:
			out.append(id)
	return out


## Rally waypoint for the selected own buildings: on a resource -> gather,
## on an own unit -> follow, `kind` "attack" -> attack-move, else move.
## `append` (Shift) adds it to the route instead of replacing the route.
static func rally(world: World, player: int, ids: Array[int], target: Entity, at: Vector2i, append := false,
		kind := "") -> Array[Command]:
	var buildings := own_buildings(world, player, ids)
	if buildings.is_empty():
		return []
	var k := kind
	var tid := -1
	if k.is_empty():
		k = "move"
		if target != null and target.kind == Entity.Kind.RESOURCE:
			k = "gather"
			tid = target.id
		elif target != null and target.is_unit() and target.owner == player:
			k = "follow"
			tid = target.id
	var point: Array[Dictionary] = [{"pos": target.position if tid >= 0 else at, "kind": k, "target_id": tid}]
	return [Command.set_rally(world.tick, player, buildings, point, append)]


## Train from the selected own building with the shortest queue that can
## produce the unit (SC2 spreads production across selected buildings).
static func train(world: World, player: int, ids: Array[int], unit_type: String) -> Array[Command]:
	var best: Entity = null
	for id in ids:
		var b := world.get_entity(id)
		if b == null or b.kind != Entity.Kind.BUILDING or b.owner != player or b.constructing:
			continue
		if not world.data.buildings[b.type_id].produces.has(unit_type):
			continue
		if best == null or b.production.size() < best.production.size():
			best = b
	if best == null:
		return []
	return [Command.train(world.tick, player, best.id, unit_type)]


## Unit types the selected own finished buildings can train, in data order.
static func trainable(world: World, player: int, ids: Array[int]) -> Array[String]:
	var out: Array[String] = []
	for id in ids:
		var b := world.get_entity(id)
		if b == null or b.kind != Entity.Kind.BUILDING or b.owner != player or b.constructing:
			continue
		for u in world.data.buildings[b.type_id].produces:
			if world.data.units.has(u) and not out.has(u):
				out.append(u)
	return out


static func burrow(world: World, player: int, ids: Array[int], down: bool) -> Array[Command]:
	var units: Array[int] = []
	for id in own_units(world, player, ids, true):
		if world.data.units[world.get_entity(id).type_id].has_tag(GameData.TAG_BURROW):
			units.append(id)
	if units.is_empty():
		return []
	return [Command.burrow(world.tick, player, units, down)]


## Own pupae (termite cocoons, sim/metamorphosis.gd) among `ids`: a cancel
## turns them back into larvae.
static func own_pupae(world: World, player: int, ids: Array[int]) -> Array[int]:
	var out: Array[int] = []
	for id in own_units(world, player, ids, true):
		if not (world.data.units[world.get_entity(id).type_id] as GameData.UnitDef).pupa_into.is_empty():
			out.append(id)
	return out


static func cancel_cocoon(world: World, player: int, ids: Array[int]) -> Array[Command]:
	var pupae := own_pupae(world, player, ids)
	if pupae.is_empty():
		return []
	return [Command.cancel_mutation(world.tick, player, pupae)]


static func _is_linked_entrance(world: World, e: Entity) -> bool:
	return world.data.buildings[e.type_id].is_tunnel() and not e.constructing and world.get_entity(e.linked_to) != null


## Patrol (P): loop between here and the point; shift adds waypoints.
static func patrol(world: World, player: int, ids: Array[int], ground: Vector2i, shift := false) -> Array[Command]:
	var units := own_units(world, player, ids)
	if units.is_empty():
		return []
	return [Command.patrol(world.tick, player, units, ground, shift)]


static func stop(world: World, player: int, ids: Array[int]) -> Array[Command]:
	var units := own_units(world, player, ids)
	if units.is_empty():
		return []
	return [Command.stop(world.tick, player, units)]


## Gather on an explicit node; units that cannot gather it are left out.
static func gather(world: World, player: int, ids: Array[int], node: Entity, shift := false) -> Array[Command]:
	if node == null or node.kind != Entity.Kind.RESOURCE:
		return []
	var gatherers: Array[int] = []
	for id in own_units(world, player, ids):
		if world.data.units[world.get_entity(id).type_id].can_gather(node.resource_kind):
			gatherers.append(id)
	if gatherers.is_empty():
		return []
	return [Command.gather(world.tick, player, gatherers, node.id, shift)]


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
