## The deterministic simulation: entities, players, and a fixed-tick step.
##
## Contract: same GameData + same seed + same commands (by tick) => same state
## hash after N ticks. Everything that feeds state is integer math, iteration is
## in entity-id order, and randomness comes only from the seeded `rng`.
## The client reads state and pushes Commands; it never writes to entities.
extends RefCounted

const Fixed = preload("fixed.gd")
const Rng = preload("rng.gd")
const StateHash = preload("state_hash.gd")
const GameData = preload("game_data.gd")
const Entity = preload("entity.gd")
const Command = preload("command.gd")
const CommandQueue = preload("command_queue.gd")

const TICK_RATE := Fixed.TICK_RATE
const RESOURCES: Array[String] = ["food", "minerals"]

var data: GameData
## Match setting, not data: the hard ceiling on supply cap (WC3: 100).
var max_supply: int = 100
var tick: int = 0
var rng: Rng
var queue := CommandQueue.new()
## Per player: resource id -> amount.
var players: Array[Dictionary] = []
## Things that happened during the last step(), for the client and tests:
## {"type": "rejected"|"mutated"|"deposited"|..., ...}. Cleared every step.
var events: Array[Dictionary] = []

## Ascending by id; ids are never reused, so append keeps it sorted.
var _entities: Array[Entity] = []
var _by_id: Dictionary = {}
var _next_id := 1


func _init(game_data: GameData, seed_value: int, player_count: int = 2) -> void:
	data = game_data
	rng = Rng.new(seed_value)
	for i in player_count:
		var res := {}
		for r in RESOURCES:
			res[r] = 0
		players.append(res)


# --- Setup ---

func spawn_unit(type_id: String, owner: int, pos: Vector2i) -> Entity:
	var def: GameData.UnitDef = data.units.get(type_id)
	assert(def != null, "unknown unit '%s'" % type_id)
	var e := _new_entity(Entity.Kind.UNIT, type_id, owner, pos)
	e.hp = def.hp
	e.speed = def.speed
	e.radius = def.radius
	return e


func spawn_building(type_id: String, owner: int, pos: Vector2i) -> Entity:
	var def: GameData.BuildingDef = data.buildings.get(type_id)
	assert(def != null, "unknown building '%s'" % type_id)
	var e := _new_entity(Entity.Kind.BUILDING, type_id, owner, pos)
	e.hp = def.hp
	e.radius = def.radius
	return e


func spawn_resource(resource_kind: String, amount: int, pos: Vector2i, radius: int = Fixed.SCALE) -> Entity:
	var e := _new_entity(Entity.Kind.RESOURCE, resource_kind + "_node", -1, pos)
	e.resource_kind = resource_kind
	e.resource_amount = amount
	e.radius = radius
	return e


func add_resources(player: int, amounts: Dictionary) -> void:
	for k: String in amounts:
		players[player][k] = players[player].get(k, 0) + int(amounts[k])


## Spawns a faction's start block around `origin`: buildings in a row east of
## it, units in a line south of it, and the starting resources.
func spawn_faction_start(player: int, faction_id: String, origin: Vector2i) -> void:
	var f: GameData.FactionDef = data.factions.get(faction_id)
	assert(f != null, "unknown faction '%s'" % faction_id)
	add_resources(player, f.start_resources)
	var x := origin.x
	for b_id in f.start_buildings:
		var b := spawn_building(b_id, player, Vector2i(x, origin.y))
		x += b.radius * 2 + Fixed.SCALE * 2
	var n := 0
	for entry in f.start_units:
		for i in int(entry["count"]):
			n += 1
	var i := 0
	var spacing := Fixed.SCALE * 3 / 2
	var row_y := origin.y + Fixed.SCALE * 4
	for entry in f.start_units:
		for k in int(entry["count"]):
			spawn_unit(entry["id"], player, Vector2i(origin.x + (i - n / 2) * spacing, row_y))
			i += 1


func _new_entity(kind: Entity.Kind, type_id: String, owner: int, pos: Vector2i) -> Entity:
	var e := Entity.new()
	e.id = _next_id
	_next_id += 1
	e.kind = kind
	e.type_id = type_id
	e.owner = owner
	e.position = pos
	_entities.append(e)
	_by_id[e.id] = e
	return e


# --- Queries ---

func get_entity(id: int) -> Entity:
	var e: Entity = _by_id.get(id)
	return e if e != null and e.alive else null


## Live entities in id order. Treat as read-only.
func entities() -> Array[Entity]:
	return _entities


func count_units(owner: int, type_id: String) -> int:
	var n := 0
	for e in _entities:
		if e.alive and e.kind == Entity.Kind.UNIT and e.owner == owner and e.type_id == type_id:
			n += 1
	return n


## Supply used by a player's units, including workers mutating inside buildings.
func supply_used(player: int) -> int:
	var total := 0
	for e in _entities:
		if e.alive and e.kind == Entity.Kind.UNIT and e.owner == player:
			total += data.units[e.type_id].supply
	return total


## Supply cap from a player's buildings, clamped to the match's max_supply.
func supply_cap(player: int) -> int:
	var total := 0
	for e in _entities:
		if e.alive and e.kind == Entity.Kind.BUILDING and e.owner == player:
			total += data.buildings[e.type_id].supply
	return mini(total, max_supply)


## Mutations running inside a building, oldest first:
## [{"unit_id", "mutation_id", "to_unit", "elapsed", "total"}] in ticks.
func mutations_in(building_id: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for e in _entities:
		if e.alive and e.mutating and e.target_id == building_id:
			var m: GameData.MutationDef = data.mutations[e.mutation_id]
			out.append({"unit_id": e.id, "mutation_id": m.id, "to_unit": m.to_unit,
				"elapsed": m.ticks - e.timer, "total": m.ticks})
	return out


# --- Stepping ---

func issue(cmd: Command) -> void:
	queue.push(cmd)


func step() -> void:
	events.clear()
	for cmd in queue.pop_due(tick):
		_apply(cmd)
	# Snapshot: units spawned this tick start acting next tick.
	for e in _entities.duplicate():
		if e.alive and e.kind == Entity.Kind.UNIT:
			_update_unit(e)
	_remove_dead()
	tick += 1


func run(ticks: int) -> void:
	for i in ticks:
		step()


## Hash of everything that affects future ticks.
func state_hash() -> int:
	var h := StateHash.new()
	h.add_int(tick)
	h.add_int(rng.get_state())
	h.add_int(_next_id)
	for p in players:
		var keys := p.keys()
		keys.sort()
		for k: String in keys:
			h.add_str(k)
			h.add_int(p[k])
	for e in _entities:
		e.hash_into(h)
	return h.value


func _remove_dead() -> void:
	var kept: Array[Entity] = []
	for e in _entities:
		if e.alive:
			kept.append(e)
		else:
			_by_id.erase(e.id)
	_entities = kept


func _event(type: String, fields: Dictionary = {}) -> void:
	var ev := {"type": type, "tick": tick}
	ev.merge(fields)
	events.append(ev)


func _reject(cmd: Command, reason: String) -> void:
	_event("rejected", {"command": cmd.describe(), "reason": reason})


# --- Commands ---

func _apply(cmd: Command) -> void:
	match cmd.type:
		Command.Type.MOVE:
			for u in _commandable_units(cmd):
				_clear_order(u)
				u.order = Entity.Order.MOVE
				u.target_pos = cmd.target_pos
		Command.Type.GATHER:
			_apply_gather(cmd)
		Command.Type.MUTATE:
			_apply_mutate(cmd)
		Command.Type.STOP:
			for u in _commandable_units(cmd):
				_clear_order(u)


## Units in the command that the issuing player may control right now.
func _commandable_units(cmd: Command) -> Array[Entity]:
	var out: Array[Entity] = []
	for id in cmd.unit_ids:
		var u := get_entity(id)
		if u == null or not u.is_unit() or u.owner != cmd.player:
			_reject(cmd, "unit %d not controllable" % id)
		elif u.mutating:
			_reject(cmd, "unit %d is mutating" % id)
		else:
			out.append(u)
	return out


func _apply_gather(cmd: Command) -> void:
	var node := get_entity(cmd.target_id)
	if node == null or node.kind != Entity.Kind.RESOURCE:
		_reject(cmd, "target %d is not a resource node" % cmd.target_id)
		return
	for u in _commandable_units(cmd):
		var def: GameData.UnitDef = data.units[u.type_id]
		if not def.can_gather(node.resource_kind):
			_reject(cmd, "unit %d cannot gather %s" % [u.id, node.resource_kind])
			continue
		_clear_order(u)
		u.order = Entity.Order.GATHER
		u.target_id = node.id
		u.gather_phase = Entity.GatherPhase.TO_NODE
		# Carrying something already: bank it first, as players expect.
		if u.carry_amount > 0:
			u.gather_phase = Entity.GatherPhase.TO_DROPOFF


func _apply_mutate(cmd: Command) -> void:
	var units := _commandable_units(cmd)
	if units.is_empty():
		return
	var worker: Entity = units[0]
	var building := get_entity(cmd.target_id)
	if building == null or building.kind != Entity.Kind.BUILDING or building.owner != cmd.player:
		_reject(cmd, "target %d is not an own building" % cmd.target_id)
		return
	var m: GameData.MutationDef
	if cmd.mutation_id.is_empty():
		m = data.find_mutation(worker.type_id, building.type_id)
	else:
		m = data.mutations.get(cmd.mutation_id)
	if m == null or m.from_unit != worker.type_id or m.building != building.type_id:
		_reject(cmd, "no mutation for %s in %s" % [worker.type_id, building.type_id])
		return
	_clear_order(worker)
	worker.order = Entity.Order.MUTATE
	worker.target_id = building.id
	worker.mutation_id = m.id


func _clear_order(u: Entity) -> void:
	u.order = Entity.Order.IDLE
	u.target_id = -1
	u.timer = 0
	u.mutation_id = ""


# --- Unit behaviour ---

func _update_unit(u: Entity) -> void:
	match u.order:
		Entity.Order.MOVE:
			u.position = Fixed.step_toward(u.position, u.target_pos, u.speed)
			if u.position == u.target_pos:
				u.order = Entity.Order.IDLE
		Entity.Order.GATHER:
			_update_gather(u)
		Entity.Order.MUTATE:
			_update_mutate(u)


## Moves toward `target` until touching it. Returns true once touching.
func _approach(u: Entity, target: Entity) -> bool:
	var reach := u.radius + target.radius
	if Fixed.dist(u.position, target.position) <= reach:
		return true
	u.position = Fixed.step_toward(u.position, target.position, u.speed)
	return Fixed.dist(u.position, target.position) <= reach


func _update_gather(u: Entity) -> void:
	var def: GameData.UnitDef = data.units[u.type_id]
	match u.gather_phase:
		Entity.GatherPhase.TO_NODE:
			var node := get_entity(u.target_id)
			if node == null:
				_clear_order(u)
			elif _approach(u, node):
				u.gather_phase = Entity.GatherPhase.HARVEST
				u.timer = def.gather_ticks
		Entity.GatherPhase.HARVEST:
			var node := get_entity(u.target_id)
			if node == null:
				_clear_order(u)
				return
			u.timer -= 1
			if u.timer > 0:
				return
			var amount := mini(def.gather_amount, node.resource_amount)
			node.resource_amount -= amount
			if node.resource_amount <= 0:
				node.alive = false
				_event("depleted", {"id": node.id})
			u.carry_resource = node.resource_kind
			u.carry_amount = amount
			u.gather_phase = Entity.GatherPhase.TO_DROPOFF
		Entity.GatherPhase.TO_DROPOFF:
			var drop := _nearest_dropoff(u)
			if drop == null:
				_clear_order(u)
			elif _approach(u, drop):
				add_resources(u.owner, {u.carry_resource: u.carry_amount})
				_event("deposited", {"id": u.id, "player": u.owner,
					"resource": u.carry_resource, "amount": u.carry_amount})
				u.carry_amount = 0
				u.carry_resource = ""
				if get_entity(u.target_id) != null:
					u.gather_phase = Entity.GatherPhase.TO_NODE
				else:
					_clear_order(u)


## Nearest own drop-off building; ties go to the lower id (iteration order).
func _nearest_dropoff(u: Entity) -> Entity:
	var best: Entity = null
	var best_d := 0
	for e in _entities:
		if not e.alive or e.kind != Entity.Kind.BUILDING or e.owner != u.owner:
			continue
		if not data.buildings[e.type_id].is_dropoff():
			continue
		var d := Fixed.dist(u.position, e.position)
		if best == null or d < best_d:
			best = e
			best_d = d
	return best


## Worker walks to the building, pays on entry, waits `ticks` inside, then is
## replaced by the target unit. Paying on entry (not on order) means the
## player can still cancel the walk for free. Each worker mutates on its own
## timer; building queues/slots come later.
func _update_mutate(u: Entity) -> void:
	var building := get_entity(u.target_id)
	var m: GameData.MutationDef = data.mutations[u.mutation_id]
	if building == null:
		# Building gone: a worker inside dies with it, one outside just stops.
		if u.mutating:
			u.alive = false
			_event("mutation_lost", {"id": u.id, "mutation": m.id})
		else:
			_clear_order(u)
		return

	if not u.mutating:
		if not _approach(u, building):
			return
		if not _can_afford(u.owner, m.cost):
			_event("rejected", {"command": "mutate %d" % u.id, "reason": "not enough resources"})
			_clear_order(u)
			return
		_pay(u.owner, m.cost)
		u.mutating = true
		u.hidden = true
		u.position = building.position
		u.timer = m.ticks
		_event("mutation_started", {"id": u.id, "mutation": m.id})
		return

	u.timer -= 1
	if u.timer > 0:
		return
	var out := spawn_unit(m.to_unit, u.owner, _exit_point(building))
	u.alive = false
	_event("mutated", {"from_id": u.id, "to_id": out.id, "mutation": m.id})


## Where a finished unit appears: the building's front edge, spread sideways
## by the seeded RNG so a batch does not stack on one spot.
func _exit_point(building: Entity) -> Vector2i:
	var spread := building.radius
	var dx := rng.range_int(-spread, spread)
	return building.position + Vector2i(dx, building.radius + Fixed.SCALE / 2)


func _can_afford(player: int, cost: Dictionary) -> bool:
	for k: String in cost:
		if players[player].get(k, 0) < cost[k]:
			return false
	return true


func _pay(player: int, cost: Dictionary) -> void:
	for k: String in cost:
		players[player][k] = players[player].get(k, 0) - cost[k]
