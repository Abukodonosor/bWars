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
const Pathfinder = preload("pathfinder.gd")
const SpatialIndex = preload("spatial_index.gd")

const TICK_RATE := Fixed.TICK_RATE
const RESOURCES: Array[String] = ["food", "minerals"]
## Income in data is per minute.
const TICKS_PER_MINUTE := 60 * TICK_RATE
## Max units waiting in one building's production queue (WC3/SC2: 5).
const MAX_PRODUCTION := 5
## A new building's HP at placement, as a fraction of max (WC3 starts ~10%).
const BUILD_START_HP_PERCENT := 10
## Gap kept between buildings and resource nodes so workers can mine.
const RESOURCE_CLEARANCE := Fixed.SCALE
## Attacks longer than this are "ranged" (client draws a projectile).
const MELEE_MAX_RANGE := Fixed.SCALE * 3 / 2

# Movement tuning (fixed-point / ticks).
## Bucket sizes of the per-tick unit index, the static obstacle index and
## the target-acquisition index.
const UNIT_CELL := 2 * Fixed.SCALE
const STATIC_CELL := 4 * Fixed.SCALE
const TARGET_CELL := 8 * Fixed.SCALE
## Slack for index queries: units move after the index is built.
const INDEX_PAD := Fixed.SCALE / 2
## Moving units start steering apart this far before they touch.
const SEP_MARGIN := Fixed.SCALE / 4
## Advance to the next waypoint once this close to the current one.
const WAYPOINT_REACH := Fixed.SCALE * 3 / 4
## A chased goal may drift this far before the path is re-planned.
const REPLAN_DRIFT := 2 * Fixed.SCALE
## Ticks without progress before: arriving next to an arrived groupmate,
## re-planning the path, and giving up a move order.
const STALL_ARRIVE := 4
const STALL_REPLAN := 15
const STALL_GIVE_UP := 3 * TICK_RATE
## Air units only resolve this fraction of an overlap per tick (they drift
## apart softly instead of colliding).
const AIR_PUSH_DIV := 4
## Magic box: a move target inside the group's bounding box (grown by this)
## makes everyone converge on the point instead of keeping formation.
const FORMATION_BOX_PAD := Fixed.SCALE
## Gap kept between formation slots on top of unit diameters.
const FORMATION_GAP := Fixed.SCALE / 5
## Result of _move_toward.
const MOVING := 0
const ARRIVED := 1
const BLOCKED := 2
## Push priorities for overlap resolution: the lower one gives way.
const PRIO_IDLE := 0
const PRIO_MOVING := 1
const PRIO_BUSY := 2

var data: GameData
## Match setting, not data: the hard ceiling on supply cap (WC3: 100).
var max_supply: int = 100
## Match setting: buildings must be placed inside this rect (fixed-point).
var map_bounds := Rect2i(-1_000_000_000, -1_000_000_000, 2_000_000_000, 2_000_000_000)
var tick: int = 0
var rng: Rng
var queue := CommandQueue.new()
## Per player: resource id -> amount.
var players: Array[Dictionary] = []
## Things that happened during the last step(), for the client and tests:
## {"type": "rejected"|"mutated"|"deposited"|..., ...}. Cleared every step.
var events: Array[Dictionary] = []
## Match result: game_over turns true once at most one player still has
## buildings; winner is that player, or -1 for a draw.
var game_over := false
var winner: int = -1
## Players knocked out (had buildings, now have none).
var defeated: Array[int] = []

## Ascending by id; ids are never reused, so append keeps it sorted.
var _entities: Array[Entity] = []
var _by_id: Dictionary = {}
var _next_id := 1
## Players that ever owned a building: only they can be "defeated".
var _had_building: Dictionary = {}

# Terrain grid (static map data, set once). Empty = open ground everywhere,
# which is what tests and the demo base use.
var _grid_w := 0
var _grid_h := 0
var _cell: int = 0
var _passable := PackedByteArray()
var _diggable := PackedByteArray()

## Ground pathing over terrain + footprints (see pathfinder.gd).
var nav := Pathfinder.new()
# Rebuilt every tick (units) or when structures change (static).
var _unit_idx := SpatialIndex.new(UNIT_CELL)
var _static_idx := SpatialIndex.new(STATIC_CELL)
var _target_idx := SpatialIndex.new(TARGET_CELL)
var _static_dirty := true
## Scratch candidate lists (reused to avoid per-query allocations).
var _near: Array = []
var _near2: Array = []
# _waypoint() outputs: steer at the goal itself (braking applies), and the
# path ended short of an unreachable goal.
var _wp_final := false
var _wp_short := false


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
	e.accel = def.acceleration
	e.turn_rate = def.turn_rate
	e.radius = def.radius
	e.air = def.air
	return e


## `constructing` creates an unfinished site (used by the BUILD order);
## match setup spawns finished buildings.
func spawn_building(type_id: String, owner: int, pos: Vector2i, constructing: bool = false) -> Entity:
	var def: GameData.BuildingDef = data.buildings.get(type_id)
	assert(def != null, "unknown building '%s'" % type_id)
	var e := _new_entity(Entity.Kind.BUILDING, type_id, owner, pos)
	_had_building[owner] = true
	e.radius = def.radius
	_add_obstacle(e)
	e.hp = def.hp
	if constructing:
		e.constructing = true
		e.build_total = def.build_ticks
		e.hp = maxi(1, def.hp * BUILD_START_HP_PERCENT / 100)
	return e


func spawn_resource(resource_kind: String, amount: int, pos: Vector2i, radius: int = Fixed.SCALE) -> Entity:
	var e := _new_entity(Entity.Kind.RESOURCE, resource_kind + "_node", -1, pos)
	e.resource_kind = resource_kind
	e.resource_amount = amount
	e.radius = radius
	_add_obstacle(e)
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
		n += int(entry["count"])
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


## Installs the map's terrain grid: per cell (row-major) 1 = ground units may
## walk there / tunnels may be dug there. See terrain_grid.gd.
func set_terrain(width: int, height: int, cell_size: int, passable: PackedByteArray, diggable: PackedByteArray) -> void:
	assert(passable.size() == width * height and diggable.size() == width * height)
	_grid_w = width
	_grid_h = height
	_cell = cell_size
	_passable = passable
	_diggable = diggable
	# Footprints placed before the grid existed are re-applied on top of it.
	nav.setup_terrain(width, height, cell_size, passable)
	for e in _entities:
		if e.alive and e.kind != Entity.Kind.UNIT:
			nav.block_circle(e.position, e.radius, 1)


func ground_passable(p: Vector2i) -> bool:
	return _cell_flag(_passable, p)


func diggable(p: Vector2i) -> bool:
	return _cell_flag(_diggable, p)


func _cell_flag(grid: PackedByteArray, p: Vector2i) -> bool:
	if grid.is_empty():
		return true
	if p.x < 0 or p.y < 0:
		return false
	var cx := p.x / _cell
	var cy := p.y / _cell
	if cx >= _grid_w or cy >= _grid_h:
		return false
	return grid[cy * _grid_w + cx] == 1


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


## Supply in use: units (a mutating worker already counts as its target),
## plus units queued in production (reserved when queued, as in SC2).
func supply_used(player: int) -> int:
	var total := 0
	for e in _entities:
		if not e.alive or e.owner != player:
			continue
		if e.kind == Entity.Kind.UNIT:
			if e.mutating:
				total += data.units[data.mutations[e.mutation_id].to_unit].supply
			else:
				total += data.units[e.type_id].supply
		elif e.kind == Entity.Kind.BUILDING:
			for u in e.production:
				total += data.units[u].supply
	return total


## Supply cap from a player's finished buildings, clamped to max_supply.
func supply_cap(player: int) -> int:
	var total := 0
	for e in _entities:
		if e.alive and e.kind == Entity.Kind.BUILDING and e.owner == player and not e.constructing:
			total += data.buildings[e.type_id].supply
	return mini(total, max_supply)


func has_supply_for(player: int, extra: int) -> bool:
	return extra <= 0 or supply_used(player) + extra <= supply_cap(player)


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


## Why `type_id` cannot be placed at `pos`, or "" if it can. Units do not
## block placement (they get out of the way, as in SC2).
func placement_error(type_id: String, pos: Vector2i) -> String:
	var def: GameData.BuildingDef = data.buildings.get(type_id)
	if def == null:
		return "unknown building"
	var r := def.radius
	if pos.x - r < map_bounds.position.x or pos.y - r < map_bounds.position.y \
			or pos.x + r > map_bounds.end.x or pos.y + r > map_bounds.end.y:
		return "outside the map"
	# Centre and the four footprint edges must be walkable ground.
	for off: Vector2i in [Vector2i.ZERO, Vector2i(r, 0), Vector2i(-r, 0), Vector2i(0, r), Vector2i(0, -r)]:
		if not ground_passable(pos + off):
			return "can't build on water or cliffs"
	if def.is_tunnel() and not diggable(pos):
		return "ground here can't be dug"
	for e in _entities:
		if not e.alive:
			continue
		if e.kind == Entity.Kind.BUILDING and Fixed.dist(pos, e.position) < r + e.radius:
			return "overlaps a building"
		if e.kind == Entity.Kind.RESOURCE and Fixed.dist(pos, e.position) < r + e.radius + RESOURCE_CLEARANCE:
			return "too close to resources"
	return ""


## Building ids from `requires` the player does not own finished, in data order.
func missing_requirements(player: int, building_type: String) -> Array[String]:
	var missing: Array[String] = []
	var def: GameData.BuildingDef = data.buildings[building_type]
	for req in def.requires:
		if not _has_finished_building(player, req):
			missing.append(req)
	return missing


func _has_finished_building(player: int, type_id: String) -> bool:
	for e in _entities:
		if e.alive and e.kind == Entity.Kind.BUILDING and e.owner == player and e.type_id == type_id \
				and not e.constructing:
			return true
	return false


# --- Stepping ---

func issue(cmd: Command) -> void:
	queue.push(cmd)


func step() -> void:
	events.clear()
	nav.begin_tick()
	for cmd in queue.pop_due(tick):
		_apply(cmd)
	_rebuild_indices()
	# Snapshot: entities spawned this tick start acting next tick.
	for e in _entities.duplicate():
		if not e.alive:
			continue
		if e.kind == Entity.Kind.UNIT:
			if e.order == Entity.Order.IDLE and not e.queue.is_empty():
				_start_next_queued(e)
			_update_unit(e)
			if e.moved_tick != tick:
				e.velocity = Vector2i.ZERO
		elif e.kind == Entity.Kind.BUILDING and not e.constructing:
			_update_production(e)
			_update_income(e)
	_resolve_collisions()
	_remove_dead()
	_check_victory()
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
			if e.kind != Entity.Kind.UNIT:
				nav.block_circle(e.position, e.radius, -1)
				_static_dirty = true
	_entities = kept


func _event(type: String, fields: Dictionary = {}) -> void:
	var ev := {"type": type, "tick": tick}
	ev.merge(fields)
	events.append(ev)


func _reject(cmd: Command, reason: String) -> void:
	_event("rejected", {"command": cmd.describe(), "reason": reason, "player": cmd.player})


func _reject_unit(u: Entity, reason: String) -> void:
	_event("rejected", {"command": "unit %d" % u.id, "reason": reason, "player": u.owner})


# --- Commands ---

func _apply(cmd: Command) -> void:
	match cmd.type:
		Command.Type.STOP:
			for u in _commandable_units(cmd):
				u.queue.clear()
				_clear_order(u)
		Command.Type.TRAIN:
			_apply_train(cmd)
		Command.Type.BURROW:
			_apply_burrow(cmd)
		Command.Type.LINK_TUNNEL:
			_apply_link(cmd)
		Command.Type.COLLAPSE_TUNNEL:
			var e := get_entity(cmd.target_id)
			if e == null or e.owner != cmd.player or not _is_entrance(e):
				_reject(cmd, "not your tunnel entrance")
			else:
				_collapse(e)
		_:
			var orders: Array = []
			for u in _commandable_units(cmd):
				var q := _order_from(cmd, u)
				if q != null:
					orders.append([u, q])
			if cmd.type == Command.Type.MOVE or cmd.type == Command.Type.ATTACK_MOVE:
				_plan_formation(cmd, orders)
			for pair: Array in orders:
				var u: Entity = pair[0]
				var q: Entity.QueuedOrder = pair[1]
				var busy := u.order != Entity.Order.IDLE or not u.queue.is_empty()
				if cmd.queued and busy:
					if u.queue.size() >= Entity.MAX_QUEUE:
						_reject(cmd, "order queue full")
					else:
						u.queue.append(q)
				else:
					u.queue.clear()
					_start_order(u, q)


## Units in the command that the issuing player may control right now.
func _commandable_units(cmd: Command) -> Array[Entity]:
	var out: Array[Entity] = []
	for id in cmd.unit_ids:
		var u := get_entity(id)
		if u == null or not u.is_unit() or u.owner != cmd.player:
			_reject(cmd, "unit %d not controllable" % id)
		elif u.mutating:
			_reject(cmd, "unit is mutating")
		elif u.in_tunnel:
			_reject(cmd, "unit is in a tunnel")
		elif u.burrowed and cmd.type != Command.Type.BURROW and cmd.type != Command.Type.STOP:
			_reject(cmd, "unit is burrowed")
		else:
			out.append(u)
	return out


## Validates a command for one unit and turns it into an order record, or
## returns null (and emits a rejection).
func _order_from(cmd: Command, u: Entity) -> Entity.QueuedOrder:
	var q := Entity.QueuedOrder.new()
	q.target_pos = cmd.target_pos
	q.target_id = cmd.target_id
	var reason := ""
	match cmd.type:
		Command.Type.MOVE:
			q.order = Entity.Order.MOVE
		Command.Type.ATTACK_MOVE:
			q.order = Entity.Order.ATTACK_MOVE
		Command.Type.GATHER:
			q.order = Entity.Order.GATHER
			reason = _gather_error(u, get_entity(cmd.target_id))
		Command.Type.MUTATE:
			q.order = Entity.Order.MUTATE
			var building := get_entity(cmd.target_id)
			var m := _resolve_mutation(u, building, cmd.mutation_id)
			if building == null or building.kind != Entity.Kind.BUILDING or building.owner != cmd.player:
				reason = "target is not your building"
			elif building.constructing:
				reason = "building is not finished"
			elif m == null:
				reason = "no mutation for %s in %s" % [u.type_id, building.type_id]
			else:
				q.mutation_id = m.id
		Command.Type.ATTACK:
			q.order = Entity.Order.ATTACK
			if not can_attack(u, get_entity(cmd.target_id)):
				reason = "cannot attack that"
		Command.Type.ENTER_TUNNEL:
			q.order = Entity.Order.ENTER_TUNNEL
			reason = _tunnel_error(u, get_entity(cmd.target_id))
		Command.Type.BUILD:
			q.order = Entity.Order.BUILD
			if cmd.target_id >= 0:
				var site := get_entity(cmd.target_id)
				if site == null or site.kind != Entity.Kind.BUILDING or site.owner != cmd.player or not site.constructing:
					reason = "nothing to build there"
				elif not _can_build(u, site.type_id):
					reason = "this unit cannot build that"
			else:
				q.build_type = cmd.type_id
				reason = _build_order_error(u, cmd.type_id, cmd.target_pos)
		_:
			reason = "unsupported command"
	if not reason.is_empty():
		_reject(cmd, reason)
		return null
	return q


func _start_next_queued(u: Entity) -> void:
	while not u.queue.is_empty():
		var q: Entity.QueuedOrder = u.queue.pop_front()
		if _start_order(u, q):
			return


## Starts an order now. Returns false (unit stays idle) when a queued order's
## target has gone away since it was queued.
func _start_order(u: Entity, q: Entity.QueuedOrder) -> bool:
	_clear_order(u)
	match q.order:
		Entity.Order.MOVE, Entity.Order.ATTACK_MOVE:
			u.order = q.order
			u.target_pos = q.target_pos
			u.speed_cap = q.speed_cap
			u.move_group = q.group
			u.group_size = q.group_size
			u.arrived_group = -1
		Entity.Order.GATHER:
			var node := get_entity(q.target_id)
			if not _gather_error(u, node).is_empty():
				return false
			u.order = Entity.Order.GATHER
			u.target_id = node.id
			# Carrying something already: bank it first, as players expect.
			u.gather_phase = Entity.GatherPhase.TO_DROPOFF if u.carry_amount > 0 else Entity.GatherPhase.TO_NODE
		Entity.Order.MUTATE:
			var b := get_entity(q.target_id)
			if b == null or b.constructing:
				return false
			u.order = Entity.Order.MUTATE
			u.target_id = b.id
			u.mutation_id = q.mutation_id
		Entity.Order.ATTACK:
			if not can_attack(u, get_entity(q.target_id)):
				return false
			u.order = Entity.Order.ATTACK
			u.attack_target = q.target_id
		Entity.Order.ENTER_TUNNEL:
			if not _tunnel_error(u, get_entity(q.target_id)).is_empty():
				return false
			u.order = Entity.Order.ENTER_TUNNEL
			u.target_id = q.target_id
		Entity.Order.BUILD:
			if q.target_id >= 0:
				var site := get_entity(q.target_id)
				if site == null or not site.constructing:
					return false
				u.target_id = site.id
			u.order = Entity.Order.BUILD
			u.target_pos = q.target_pos
			u.build_type = q.build_type
	return true


func _gather_error(u: Entity, node: Entity) -> String:
	if node == null or node.kind != Entity.Kind.RESOURCE:
		return "target is not a resource node"
	if not (data.units[u.type_id] as GameData.UnitDef).can_gather(node.resource_kind):
		return "this unit cannot gather %s" % node.resource_kind
	return ""


func _resolve_mutation(u: Entity, building: Entity, mutation_id: String) -> GameData.MutationDef:
	if building == null:
		return null
	var m: GameData.MutationDef
	if mutation_id.is_empty():
		m = data.find_mutation(u.type_id, building.type_id)
	else:
		m = data.mutations.get(mutation_id)
	if m == null or m.from_unit != u.type_id or m.building != building.type_id:
		return null
	return m


func _can_build(u: Entity, building_type: String) -> bool:
	var ud: GameData.UnitDef = data.units[u.type_id]
	var bd: GameData.BuildingDef = data.buildings.get(building_type)
	if bd == null or bd.faction != ud.faction or bd.build_ticks <= 0:
		return false
	return ud.has_tag(GameData.TAG_DIGGER) if bd.is_tunnel() else ud.has_tag(GameData.TAG_BUILDER)


## Checked when the order is given and again when the worker arrives, since
## the site or the bank can change in between.
func _build_order_error(u: Entity, building_type: String, pos: Vector2i) -> String:
	if not _can_build(u, building_type):
		return "this unit cannot build that"
	var missing := missing_requirements(u.owner, building_type)
	if not missing.is_empty():
		return "requires %s" % data.buildings[missing[0]].name
	return placement_error(building_type, pos)


func _apply_train(cmd: Command) -> void:
	var b := get_entity(cmd.target_id)
	if b == null or b.kind != Entity.Kind.BUILDING or b.owner != cmd.player:
		_reject(cmd, "target is not your building")
		return
	var bd: GameData.BuildingDef = data.buildings[b.type_id]
	var ud: GameData.UnitDef = data.units.get(cmd.type_id)
	if b.constructing:
		_reject(cmd, "building is not finished")
	elif ud == null or not bd.produces.has(cmd.type_id):
		_reject(cmd, "%s cannot train %s" % [bd.name, cmd.type_id])
	elif b.production.size() >= MAX_PRODUCTION:
		_reject(cmd, "production queue is full")
	elif not _can_afford(cmd.player, ud.cost):
		_reject(cmd, "not enough resources")
	elif not has_supply_for(cmd.player, ud.supply):
		_reject(cmd, "not enough supply")
	else:
		_pay(cmd.player, ud.cost)
		b.production.append(ud.id)


func _clear_order(u: Entity) -> void:
	if u.order == Entity.Order.ENTER_TUNNEL and not u.in_tunnel:
		_leave_line(u)
	u.order = Entity.Order.IDLE
	u.target_id = -1
	u.timer = 0
	u.mutation_id = ""
	u.build_type = ""
	u.attack_target = -1
	u.path.clear()
	u.path_version = -1
	u.stall_ticks = 0
	u.best_dist = 0
	u.speed_cap = 0
	u.move_group = -1
	u.group_size = 1


# --- Unit behaviour ---

func _update_unit(u: Entity) -> void:
	if u.attack_cooldown > 0:
		u.attack_cooldown -= 1
	match u.order:
		Entity.Order.IDLE:
			_engage(u)
		Entity.Order.ATTACK:
			var t := get_entity(u.attack_target)
			if t == null or not can_attack(u, t):
				_clear_order(u)
			else:
				_fight(u, t)
		Entity.Order.ATTACK_MOVE:
			if _engage(u):
				return
			if _move_toward(u, u.target_pos) != MOVING:
				_finish_move(u)
		Entity.Order.MOVE:
			if _move_toward(u, u.target_pos) != MOVING:
				_finish_move(u)
		Entity.Order.GATHER:
			_update_gather(u)
		Entity.Order.MUTATE:
			_update_mutate(u)
		Entity.Order.BUILD:
			_update_build(u)
		Entity.Order.ENTER_TUNNEL:
			_update_tunnel(u)


## Moves toward `target` until touching it. Returns true once touching.
func _approach(u: Entity, target: Entity) -> bool:
	var reach := u.radius + target.radius
	if _dist(u.position, target.position) <= reach:
		_face(u, target.position)
		return true
	_move_toward(u, target.position, reach, target.radius if target.kind != Entity.Kind.UNIT else 0)
	return _dist(u.position, target.position) <= reach


func _finish_move(u: Entity) -> void:
	var group := u.move_group
	_clear_order(u)
	u.arrived_group = group


# --- Movement ---
#
# Per tick, in entity-id order, every unit that wants to move calls
# _move_toward: it follows its ground path (pathfinder.gd), brakes into the
# goal, turns at its turn rate (slowing while facing away), accelerates
# toward the desired velocity, steers softly away from other moving units,
# and slides along footprints and shores. After all units acted,
# _resolve_collisions pushes overlapping units apart: lower push priority
# gives way (idle < moving < busy), so movers shove idle friendlies aside
# while attacking or building units hold their ground. Harvesting workers
# ignore unit collisions entirely (SC2 mineral walk).


func _rebuild_indices() -> void:
	_unit_idx.clear()
	_target_idx.clear()
	if _static_dirty:
		_static_idx.clear()
	for e in _entities:
		if not e.alive:
			continue
		if e.kind == Entity.Kind.UNIT:
			if not e.hidden:
				_target_idx.insert(e, e.owner + 2)
				if _collides(e):
					_unit_idx.insert(e, 1 if e.air else 0)
		else:
			if e.kind == Entity.Kind.BUILDING:
				_target_idx.insert(e, e.owner + 2)
			if _static_dirty:
				_static_idx.insert(e, 0)
	_static_dirty = false


func _add_obstacle(e: Entity) -> void:
	nav.block_circle(e.position, e.radius, 1)
	_static_dirty = true


## Takes part in unit-unit collision: visible, above ground, not harvesting.
func _collides(u: Entity) -> bool:
	return not u.hidden and not u.burrowed and u.order != Entity.Order.GATHER


static func _dist(a: Vector2i, b: Vector2i) -> int:
	return Fixed.dist(a, b)


static func _len(v: Vector2i) -> int:
	return Fixed.isqrt(v.x * v.x + v.y * v.y)


func _face(u: Entity, at: Vector2i) -> void:
	var to := at - u.position
	if to != Vector2i.ZERO:
		_turn_toward(u, Fixed.atan2i(to.y, to.x))


## Turns at most turn_rate toward `heading`; returns the error left.
func _turn_toward(u: Entity, heading: int) -> int:
	var diff := Fixed.angle_diff(u.facing, heading)
	if absi(diff) <= u.turn_rate:
		u.facing = heading
		return 0
	u.facing = Fixed.wrap_angle(u.facing + (u.turn_rate if diff > 0 else -u.turn_rate))
	return absi(diff) - u.turn_rate


## One tick of steering toward `goal`, stopping `stop_dist` short of it.
## `goal_radius` > 0 means the goal is a footprint (building, resource): the
## path leads to its near edge. Returns MOVING, ARRIVED, or BLOCKED (no
## progress for STALL_GIVE_UP ticks, or a dead-end short of an unreachable
## goal).
func _move_toward(u: Entity, goal: Vector2i, stop_dist: int = 0, goal_radius: int = 0) -> int:
	u.moved_tick = tick
	var pos := u.position
	var max_s := u.speed
	if u.speed_cap > 0 and u.speed_cap < max_s:
		max_s = u.speed_cap
	if max_s <= 0:
		u.velocity = Vector2i.ZERO
		return BLOCKED
	# A new goal (not a chased target drifting) restarts progress tracking.
	if _d2(goal, u.path_goal) > REPLAN_DRIFT * REPLAN_DRIFT:
		u.stall_ticks = 0
		u.best_dist = 0
	var aim := goal
	_wp_final = true
	_wp_short = false
	if u.air:
		u.path_goal = goal
	else:
		aim = _waypoint(u, goal, goal_radius)
		if _wp_short:
			u.velocity = Vector2i.ZERO
			return BLOCKED
	var to := aim - pos
	var d := _len(to)
	var goal_d := d if _wp_final else _dist(pos, goal)
	if goal_d <= stop_dist:
		u.velocity = Vector2i.ZERO
		return ARRIVED
	# Progress bookkeeping: stalls trigger re-planning, crowd arrival, give
	# up. Progress is measured along the path, so detours count.
	var left := goal_d if _wp_final else d + _path_length_from(u, u.path_index, goal)
	if u.stall_ticks == 0 and u.best_dist == 0 or left < u.best_dist - maxi(1, max_s / 8):
		u.best_dist = left
		u.stall_ticks = 0
	else:
		u.stall_ticks += 1
		if u.stall_ticks == STALL_REPLAN:
			u.path_version = -1
		if u.stall_ticks >= STALL_GIVE_UP:
			return BLOCKED
	if u.move_group >= 0 and (u.stall_ticks >= STALL_ARRIVE or goal_d <= _crowd_radius(u)) \
			and _touches_arrived_groupmate(u):
		u.velocity = Vector2i.ZERO
		return ARRIVED
	# Desired speed: brake on the final leg unless a queued move follows.
	var want := max_s
	if _wp_final and not _continues_moving(u):
		want = mini(want, Fixed.isqrt(2 * u.accel * (goal_d - stop_dist)))
	var err := _turn_toward(u, Fixed.atan2i(to.y, to.x)) if d > 0 else 0
	want = want * Fixed.cos_of(err) / Fixed.TRIG_ONE if err < Fixed.ANGLE_QUARTER else 0
	var vd := Vector2i.ZERO
	if d > 0:
		vd = Vector2i(to.x * want / d, to.y * want / d)
	vd += _separation(u, to, max_s)
	var dv := vd - u.velocity
	var dvl := _len(dv)
	if dvl > u.accel:
		dv = Vector2i(dv.x * u.accel / dvl, dv.y * u.accel / dvl)
	var v := u.velocity + dv
	var vl := _len(v)
	if vl > max_s:
		v = Vector2i(v.x * max_s / vl, v.y * max_s / vl)
		vl = max_s
	u.velocity = v
	var next := pos + v
	var status := MOVING
	if _wp_final and vl > 0 and goal_d - stop_dist <= vl:
		# Land exactly: on the point, or just inside stop_dist (attack range).
		if stop_dist == 0:
			next = aim
		else:
			var m := mini(d, goal_d - stop_dist + 2)
			next = pos + Vector2i(to.x * m / d, to.y * m / d)
		status = ARRIVED
	if not u.air:
		next = _collide_static(u, pos, next, goal if goal_radius > 0 else Vector2i(1 << 40, 0))
		next = _terrain_step(pos, next)
	u.position = next
	if status == ARRIVED and stop_dist == 0 and next != aim:
		status = MOVING
	if status == ARRIVED and not _continues_moving(u):
		u.velocity = Vector2i.ZERO
	return status


## Next point to steer at, maintaining u.path. Sets _wp_final when steering
## at the goal itself, _wp_short when the path dead-ends before an
## unreachable goal (MOVE gives up there; approaches keep pushing at it).
func _waypoint(u: Entity, goal: Vector2i, goal_radius: int) -> Vector2i:
	var need_plan := u.path_version < 0
	if not need_plan and u.path_goal != goal:
		var drift := _dist(u.path_goal, goal)
		if goal_radius == 0 and u.path_complete and drift <= REPLAN_DRIFT and not u.path.is_empty():
			u.path[u.path.size() - 1] = goal
			u.path_goal = goal
		else:
			need_plan = true
	if not need_plan and u.path_version != nav.version:
		if nav.path_still_clear(u.path_version, u.position, u.path, u.path_index):
			u.path_version = nav.version
		else:
			need_plan = true
	if need_plan:
		var plan_goal := goal
		if goal_radius > 0:
			# Plan to the footprint's near edge, not into it.
			var away := u.position - goal
			var al := _len(away)
			if al > 0:
				var r := goal_radius + u.radius + nav.cell
				plan_goal = goal + Vector2i(away.x * r / al, away.y * r / al)
		var res: Variant = nav.plan(u.position, plan_goal)
		if res == null:
			# Over this tick's planning budget: head straight for now.
			_wp_final = true
			return goal
		u.path = res["points"]
		u.path_index = 0
		u.path_goal = goal
		u.path_version = nav.version
		u.path_complete = res["complete"] and goal_radius == 0
	var n := u.path.size()
	if n == 0 or u.path_index >= n:
		# No reachable point at all, or past the end: the last stretch to a
		# footprint goes straight at it (path_index == n marks that leg).
		_wp_final = true
		_wp_short = goal_radius == 0 and n == 0
		return goal
	while u.path_index < n - 1 and _d2(u.position, u.path[u.path_index]) <= WAYPOINT_REACH * WAYPOINT_REACH:
		u.path_index += 1
	# Cheap periodic shortcut when pushed off the line or the path bends.
	if u.path_index < n - 1 and (tick + u.id) % 8 == 0 and nav.has_budget() \
			and nav.los(u.position, u.path[u.path_index + 1]):
		u.path_index += 1
	if u.path_index < n - 1:
		_wp_final = false
		return u.path[u.path_index]
	if u.path_complete:
		_wp_final = true
		return goal
	# Last point of a path that ends short of the goal.
	var last := u.path[n - 1]
	if goal_radius > 0 and _d2(u.position, last) <= WAYPOINT_REACH * WAYPOINT_REACH:
		u.path_index = n
		_wp_final = true
		return goal
	if goal_radius == 0 and _d2(u.position, last) <= WAYPOINT_REACH * WAYPOINT_REACH / 4:
		_wp_short = true
		return last
	_wp_final = goal_radius == 0
	return last


## Length of u.path from waypoint `i` on, plus the hop to `goal`.
func _path_length_from(u: Entity, i: int, goal: Vector2i) -> int:
	var total := 0
	var n := u.path.size()
	for k in range(i, n - 1):
		total += _dist(u.path[k], u.path[k + 1])
	if n > 0 and i < n and u.path[n - 1] != goal and not u.path_complete:
		total += _dist(u.path[n - 1], goal)
	return total


static func _d2(a: Vector2i, b: Vector2i) -> int:
	var dx := a.x - b.x
	var dy := a.y - b.y
	return dx * dx + dy * dy


## Whether a shift-queued move follows, so the unit runs through the
## waypoint instead of braking into it.
func _continues_moving(u: Entity) -> bool:
	if u.queue.is_empty():
		return false
	var nx: int = u.queue[0].order
	return nx == Entity.Order.MOVE or nx == Entity.Order.ATTACK_MOVE


## How far from its goal a unit of a group may stop when it bumps into an
## arrived groupmate: about the radius of the packed group.
func _crowd_radius(u: Entity) -> int:
	return (u.radius * 2 + FORMATION_GAP) * (Fixed.isqrt(u.group_size) + 1)


func _touches_arrived_groupmate(u: Entity) -> bool:
	_near2.clear()
	_unit_idx.query(u.position, u.radius + _unit_idx.max_radius + INDEX_PAD, 1 if u.air else 0, _near2)
	for n: Entity in _near2:
		if n == u or not n.alive or n.arrived_group != u.move_group or n.order != Entity.Order.IDLE:
			continue
		var reach := u.radius + n.radius + SEP_MARGIN
		if _d2(u.position, n.position) <= reach * reach:
			return true
	return false


## Soft avoidance against other moving or busy units (idle friendlies are
## shoved aside by _resolve_collisions instead): push away in proportion to
## how deep the margin is entered, and sidestep units standing in the way.
func _separation(u: Entity, to: Vector2i, max_s: int) -> Vector2i:
	if not _collides(u):
		return Vector2i.ZERO
	_near.clear()
	_unit_idx.query(u.position, u.radius + _unit_idx.max_radius + SEP_MARGIN + INDEX_PAD, 1 if u.air else 0, _near)
	var push := Vector2i.ZERO
	for n: Entity in _near:
		if n == u or not n.alive or not _collides(n):
			continue
		var idle_friend := n.owner == u.owner and n.order == Entity.Order.IDLE
		var off := u.position - n.position
		var reach := u.radius + n.radius + SEP_MARGIN
		var dd := off.x * off.x + off.y * off.y
		if dd >= reach * reach:
			continue
		var d := Fixed.isqrt(dd)
		if d == 0:
			off = _tiebreak_dir(u.id, n.id)
			d = Fixed.TRIG_ONE
		if not idle_friend:
			var depth := reach - Fixed.isqrt(dd)
			var mag := max_s * depth / reach
			push += Vector2i(off.x * mag / d, off.y * mag / d)
		# Something standing in the way ahead: slide past on the goal's side.
		var standing := n.moved_tick != tick or n.velocity == Vector2i.ZERO
		if standing and to.x * -off.x + to.y * -off.y > 0:
			var cross := off.x * to.y - off.y * to.x
			var side := Vector2i(-off.y, off.x) if cross < 0 else Vector2i(off.y, -off.x)
			push += Vector2i(side.x * (max_s / 2) / d, side.y * (max_s / 2) / d)
	return push


## A fixed, id-derived direction for exactly stacked units (scale TRIG_ONE).
static func _tiebreak_dir(a: int, b: int) -> Vector2i:
	var ang := (a * 1237 + b * 2903) & (Fixed.ANGLE_FULL - 1)
	return Vector2i(Fixed.cos_of(ang), Fixed.sin_of(ang))


## Keeps a ground step out of building/resource footprints (except the one
## at `ignore_at`, which the unit is walking up to): slide along the edge on
## the goal's side, else stop at the edge.
func _collide_static(u: Entity, from: Vector2i, to: Vector2i, ignore_at: Vector2i) -> Vector2i:
	_near2.clear()
	_static_idx.query(to, u.radius + _static_idx.max_radius, 0, _near2)
	for b: Entity in _near2:
		if not b.alive or b.position == ignore_at:
			continue
		var clear := b.radius + u.radius
		if _d2(to, b.position) >= clear * clear:
			continue
		var away := from - b.position
		if away == Vector2i.ZERO:
			away = Vector2i(0, 1)
		var dl := _len(away)
		if dl < clear:
			# Already inside (a footprint appeared on top of us):
			# _resolve_collisions walks the unit out; do not go deeper.
			return to if _d2(to, b.position) >= _d2(from, b.position) else from
		var to_goal := to - from
		var cross := away.x * to_goal.y - away.y * to_goal.x
		var tangent := Vector2i(-away.y, away.x) if cross >= 0 else Vector2i(away.y, -away.x)
		var step := _len(to_goal)
		var next := from + Vector2i(tangent.x * step / dl, tangent.y * step / dl)
		var nd := _dist(next, b.position)
		if nd < clear and nd > 0:
			var off := next - b.position
			next = b.position + Vector2i(off.x * clear / nd, off.y * clear / nd)
		return next
	return to


## Ground units do not enter impassable cells: try the full step, then each
## axis alone (sliding along a shore), else stay put. Air never calls this.
func _terrain_step(from: Vector2i, to: Vector2i) -> Vector2i:
	if _passable.is_empty() or ground_passable(to):
		return to
	var slide_x := Vector2i(to.x, from.y)
	if slide_x != from and ground_passable(slide_x):
		return slide_x
	var slide_y := Vector2i(from.x, to.y)
	if slide_y != from and ground_passable(slide_y):
		return slide_y
	return from


func _push_priority(u: Entity) -> int:
	if u.moved_tick == tick and u.velocity != Vector2i.ZERO:
		return PRIO_MOVING
	if u.order == Entity.Order.IDLE:
		return PRIO_IDLE
	return PRIO_BUSY


## Separates overlapping units (one Gauss-Seidel pass in id order) and walks
## ground units out of footprints, e.g. a building placed on top of them.
func _resolve_collisions() -> void:
	for u in _entities:
		if not u.alive or u.kind != Entity.Kind.UNIT or not _collides(u):
			continue
		_near.clear()
		var layer := 1 if u.air else 0
		_unit_idx.query(u.position, u.radius + _unit_idx.max_radius + INDEX_PAD, layer, _near)
		for n: Entity in _near:
			if n.id <= u.id or not n.alive or not _collides(n):
				continue
			var off := u.position - n.position
			var reach := u.radius + n.radius
			var dd := off.x * off.x + off.y * off.y
			if dd >= reach * reach:
				continue
			var d := Fixed.isqrt(dd)
			if d == 0:
				off = _tiebreak_dir(u.id, n.id)
				d = Fixed.TRIG_ONE
			var overlap := reach - Fixed.isqrt(dd)
			if u.air:
				overlap = maxi(1, overlap / AIR_PUSH_DIV)
			var pu := _push_priority(u)
			var pn := _push_priority(n)
			# Enemies never shove each other aside, and arrived groupmates
			# are bumped, not bulldozed, by the rest of their group.
			if u.owner != n.owner or u.arrived_group >= 0 and u.arrived_group == n.move_group \
					or n.arrived_group >= 0 and n.arrived_group == u.move_group:
				pu = PRIO_MOVING
				pn = PRIO_MOVING
			var share_u := 2 if pu < pn else (0 if pu > pn else 1)
			var mu := overlap * share_u / 2
			var mn := overlap - mu
			if mu > 0:
				_shove(u, Vector2i(off.x * mu / d, off.y * mu / d) + _aside(u, n, mu))
			if mn > 0:
				_shove(n, Vector2i(-off.x * mn / d, -off.y * mn / d) + _aside(n, u, mn))
		if not u.air:
			_walk_out(u)


## Extra sideways nudge for an idle unit shoved by a moving one, so it steps
## out of the mover's lane instead of being bulldozed ahead of it.
func _aside(idle: Entity, mover: Entity, amount: int) -> Vector2i:
	if _push_priority(idle) != PRIO_IDLE or _push_priority(mover) != PRIO_MOVING:
		return Vector2i.ZERO
	var v := mover.velocity
	var vl := _len(v)
	if vl == 0:
		return Vector2i.ZERO
	var perp := Vector2i(-v.y, v.x)
	var rel := idle.position - mover.position
	var side := rel.x * perp.x + rel.y * perp.y
	if side < 0 or side == 0 and (idle.id & 1) == 1:
		perp = -perp
	return Vector2i(perp.x * amount / vl, perp.y * amount / vl)


func _shove(u: Entity, by: Vector2i) -> void:
	var to := u.position + by
	u.position = to if u.air else _terrain_step(u.position, to)


## Pushes a ground unit out of any footprint it overlaps: small overlaps at
## once, deep ones (a building placed on top) at twice its walking speed.
func _walk_out(u: Entity) -> void:
	_near2.clear()
	_static_idx.query(u.position, u.radius + _static_idx.max_radius, 0, _near2)
	for b: Entity in _near2:
		if not b.alive:
			continue
		var clear := b.radius + u.radius
		var off := u.position - b.position
		var dd := off.x * off.x + off.y * off.y
		if dd >= clear * clear:
			continue
		var d := Fixed.isqrt(dd)
		if d == 0:
			off = _tiebreak_dir(u.id, b.id)
			d = Fixed.TRIG_ONE
		var pen := clear - Fixed.isqrt(dd)
		var step := pen if pen <= u.radius else maxi(u.speed * 2, Fixed.SCALE / 10)
		step = mini(step, pen)
		_shove(u, Vector2i(off.x * step / d, off.y * step / d))


# --- Group moves ---

## Turns one MOVE / ATTACK_MOVE command into per-unit goals, SC2 style: if
## the target is outside the group's bounding box the group keeps its shape,
## squeezed to a compact blob; if it is inside, everyone converges on the
## point. Shift-queued commands use each unit's previous waypoint as its
## place in the shape, so queued formations stay intact.
func _plan_formation(cmd: Command, orders: Array) -> void:
	var n := orders.size()
	var slowest := 0
	var max_r := 0
	for pair: Array in orders:
		var u: Entity = pair[0]
		var q: Entity.QueuedOrder = pair[1]
		q.group = cmd.seq
		q.group_size = n
		if slowest == 0 or u.speed < slowest:
			slowest = u.speed
		max_r = maxi(max_r, u.radius)
	if n < 2:
		return
	if cmd.keep_pace and slowest > 0:
		for pair: Array in orders:
			(pair[1] as Entity.QueuedOrder).speed_cap = slowest
	var anchors: Array[Vector2i] = []
	var sum := Vector2i.ZERO
	var lo := Vector2i(1 << 60, 1 << 60)
	var hi := Vector2i(-(1 << 60), -(1 << 60))
	for pair: Array in orders:
		var a := _plan_anchor(pair[0], cmd.queued)
		anchors.append(a)
		sum += a
		lo = Vector2i(mini(lo.x, a.x), mini(lo.y, a.y))
		hi = Vector2i(maxi(hi.x, a.x), maxi(hi.y, a.y))
	var t := cmd.target_pos
	if t.x >= lo.x - FORMATION_BOX_PAD and t.x <= hi.x + FORMATION_BOX_PAD \
			and t.y >= lo.y - FORMATION_BOX_PAD and t.y <= hi.y + FORMATION_BOX_PAD:
		return
	var c := Vector2i(sum.x / n, sum.y / n)
	var far := 0
	for a in anchors:
		far = maxi(far, _dist(a, c))
	# Radius of n discs packed with a small gap (~ spacing * sqrt(n) / 2).
	var spacing := max_r * 2 + FORMATION_GAP
	var allowed := spacing * (Fixed.isqrt(n * 4 / 3) + 1) / 2
	for i in n:
		var off := anchors[i] - c
		if far > allowed:
			off = Vector2i(off.x * allowed / far, off.y * allowed / far)
		(orders[i][1] as Entity.QueuedOrder).target_pos = t + off


## Where a unit will be when a new order for it starts.
func _plan_anchor(u: Entity, queued: bool) -> Vector2i:
	if not queued:
		return u.position
	for i in range(u.queue.size() - 1, -1, -1):
		var q := u.queue[i]
		if q.order == Entity.Order.MOVE or q.order == Entity.Order.ATTACK_MOVE:
			return q.target_pos
		if q.target_id >= 0:
			var t := get_entity(q.target_id)
			return t.position if t != null else u.position
	if u.order == Entity.Order.MOVE or u.order == Entity.Order.ATTACK_MOVE:
		return u.target_pos
	return u.position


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


## Nearest own finished drop-off building; ties go to the lower id.
func _nearest_dropoff(u: Entity) -> Entity:
	var best: Entity = null
	var best_d := 0
	for e in _entities:
		if not e.alive or e.kind != Entity.Kind.BUILDING or e.owner != u.owner or e.constructing:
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
## player can still cancel the walk for free. Supply is checked on entry for
## the difference between the two units.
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
			_reject_unit(u, "not enough resources")
			_clear_order(u)
			return
		var extra: int = data.units[m.to_unit].supply - data.units[m.from_unit].supply
		if not has_supply_for(u.owner, extra):
			_reject_unit(u, "not enough supply")
			_clear_order(u)
			return
		_pay(u.owner, m.cost)
		u.queue.clear()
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


## Worker walks to the site, pays and lays the foundation on arrival, then
## stays to construct it; HP grows with progress (WC3 style). If the worker
## is pulled away the site waits unfinished until a worker resumes it.
func _update_build(u: Entity) -> void:
	if u.target_id < 0:
		var def: GameData.BuildingDef = data.buildings[u.build_type]
		if Fixed.dist(u.position, u.target_pos) > u.radius + def.radius:
			_move_toward(u, u.target_pos, u.radius + def.radius)
			if Fixed.dist(u.position, u.target_pos) > u.radius + def.radius:
				return
		var reason := _build_order_error(u, u.build_type, u.target_pos)
		if reason.is_empty() and not _can_afford(u.owner, def.cost):
			reason = "not enough resources"
		if not reason.is_empty():
			_reject_unit(u, reason)
			_clear_order(u)
			return
		_pay(u.owner, def.cost)
		var site := spawn_building(u.build_type, u.owner, u.target_pos, true)
		u.target_id = site.id
		_event("construction_started", {"id": site.id, "builder": u.id, "building": site.type_id})
		return

	var b := get_entity(u.target_id)
	if b == null or not b.constructing:
		_clear_order(u)
		return
	if not _approach(u, b):
		return
	var max_hp: int = data.buildings[b.type_id].hp
	var start_hp := maxi(1, max_hp * BUILD_START_HP_PERCENT / 100)
	b.build_progress += 1
	# Recomputed from progress rather than incremented, so rounding never drifts.
	b.hp = start_hp + (max_hp - start_hp) * b.build_progress / b.build_total
	if b.build_progress >= b.build_total:
		b.constructing = false
		b.hp = max_hp
		_event("construction_finished", {"id": b.id, "building": b.type_id, "player": b.owner})
		if _is_entrance(b):
			_auto_link(b)
		_clear_order(u)


func _update_production(b: Entity) -> void:
	if b.production.is_empty():
		return
	b.production_timer += 1
	var ud: GameData.UnitDef = data.units[b.production[0]]
	if b.production_timer < ud.build_ticks:
		return
	b.production.pop_front()
	b.production_timer = 0
	var out := spawn_unit(ud.id, b.owner, _exit_point(b))
	out.facing = Fixed.ANGLE_QUARTER
	_event("trained", {"id": out.id, "unit": ud.id, "building": b.id, "player": b.owner})


## Per-minute income, accumulated per tick so it is exact over time and
## independent of when the building finished.
func _update_income(b: Entity) -> void:
	var income: Dictionary = data.buildings[b.type_id].income
	for r: String in income:
		var acc: int = b.income_acc.get(r, 0) + income[r]
		var whole := acc / TICKS_PER_MINUTE
		if whole > 0:
			add_resources(b.owner, {r: whole})
			acc -= whole * TICKS_PER_MINUTE
		b.income_acc[r] = acc


# --- Targeting rules (combat lands in M3 and calls these) ---

## Whether `attacker` may target `target` at all, ignoring range. Neutral
## creeps and players are hostile to each other; invulnerable buildings (map
## structures) are never targets. Air units
## can be hit only by attacks with "air" in attack.targets; ground (and
## buildings) only by "ground". Burrowed, mutating and tunnelling units can
## neither attack nor be attacked. Tunnel entrances are ordinary targets.
func can_attack(attacker: Entity, target: Entity) -> bool:
	if attacker == null or target == null or not attacker.alive or not target.alive:
		return false
	if not attacker.is_unit() or attacker.hidden or attacker.burrowed:
		return false
	# Same owner never fights; neutral (-1) creeps fight players and players
	# fight creeps, like WC3 creep camps. Resources are never targets.
	if target.kind == Entity.Kind.RESOURCE or target.owner == attacker.owner:
		return false
	if target.kind == Entity.Kind.BUILDING and (data.buildings[target.type_id] as GameData.BuildingDef).has_tag(GameData.TAG_INVULNERABLE):
		return false
	if target.hidden or target.burrowed:
		return false
	var ad: GameData.UnitDef = data.units[attacker.type_id]
	return ad.can_target_air() if target.air else ad.can_target_ground()


# --- Combat ---

## Auto-acquire for idle and attack-moving units: keep fighting the current
## target while it stays valid and in sight, else pick the nearest valid
## enemy in sight (lowest id wins ties). Returns false when there is none.
func _engage(u: Entity) -> bool:
	if u.hidden or u.burrowed:
		return false
	var ud: GameData.UnitDef = data.units[u.type_id]
	if ud.attack_damage <= 0:
		return false
	var t := get_entity(u.attack_target)
	if t == null or not can_attack(u, t) or Fixed.dist(u.position, t.position) > ud.acquire_range + t.radius:
		t = _acquire(u, ud)
		u.attack_target = t.id if t != null else -1
	if t == null:
		return false
	_fight(u, t)
	return true


## Nearest attackable enemy in sight; ties go to the lower id. Candidates
## come from the per-owner target index, so idle armies do not scan every
## entity every tick.
func _acquire(u: Entity, ud: GameData.UnitDef) -> Entity:
	var best: Entity = null
	var best_d := 0
	_near2.clear()
	var r := ud.acquire_range + _target_idx.max_radius + INDEX_PAD
	for o in range(-1, players.size()):
		if o != u.owner:
			_target_idx.query(u.position, r, o + 2, _near2)
	for e: Entity in _near2:
		if not can_attack(u, e):
			continue
		var d := Fixed.dist(u.position, e.position) - e.radius
		if d <= ud.acquire_range and (best == null or d < best_d or d == best_d and e.id < best.id):
			best = e
			best_d = d
	return best


## Strike when in range and off cooldown, otherwise close the distance.
func _fight(u: Entity, t: Entity) -> void:
	var ud: GameData.UnitDef = data.units[u.type_id]
	var reach := ud.attack_range + u.radius + t.radius
	if Fixed.dist(u.position, t.position) > reach:
		# Walk until exactly in range, then stand and shoot (no overshoot).
		_move_toward(u, t.position, reach, t.radius if t.kind != Entity.Kind.UNIT else 0)
		if Fixed.dist(u.position, t.position) > reach:
			return
	_face(u, t.position)
	if u.attack_cooldown > 0:
		return
	u.attack_cooldown = ud.attack_cooldown_ticks
	var dmg := damage_against(ud.attack_damage, _armor(t))
	t.hp -= dmg
	_event("attacked", {"attacker": u.id, "target": t.id, "damage": dmg,
		"ranged": ud.attack_range > MELEE_MAX_RANGE})
	if t.hp <= 0:
		_kill(t, u)
		if u.order == Entity.Order.ATTACK:
			_clear_order(u)
		else:
			u.attack_target = -1


## Armor reduces damage by a diminishing percentage (6% per point, as in WC3)
## in integer math; every hit does at least 1.
static func damage_against(damage: int, armor: int) -> int:
	return maxi(1, damage * 100 / (100 + 6 * maxi(armor, 0)))


func _armor(e: Entity) -> int:
	if e.kind == Entity.Kind.BUILDING:
		return data.buildings[e.type_id].armor
	return data.units[e.type_id].armor


func _kill(t: Entity, killer: Entity) -> void:
	t.alive = false
	t.hp = 0
	if t.kind == Entity.Kind.BUILDING and _is_entrance(t):
		var partner := get_entity(t.linked_to)
		if partner != null:
			partner.linked_to = -1
			partner.tunnel_id = -1
	_event("died", {"id": t.id, "type_id": t.type_id, "kind": t.kind, "owner": t.owner,
		"killer": killer.id if killer != null else -1})


func _check_victory() -> void:
	if game_over:
		return
	var alive_players: Array[int] = []
	for p in players.size():
		if defeated.has(p):
			continue
		var has_building := false
		for e in _entities:
			if e.alive and e.kind == Entity.Kind.BUILDING and e.owner == p:
				has_building = true
				break
		if has_building:
			alive_players.append(p)
		elif _ever_had_building(p):
			defeated.append(p)
			_event("player_defeated", {"player": p})
	# A match only ends once someone has actually been knocked out, so worlds
	# set up without buildings (tests, sandboxes) never end by themselves.
	if not defeated.is_empty() and alive_players.size() <= 1:
		game_over = true
		winner = alive_players[0] if alive_players.size() == 1 else -1
		_event("game_over", {"winner": winner})


func _ever_had_building(p: int) -> bool:
	return _had_building.has(p)


# --- Burrow ---

func _apply_burrow(cmd: Command) -> void:
	var down := cmd.target_id == 1
	for u in _commandable_units(cmd):
		if u.air or not (data.units[u.type_id] as GameData.UnitDef).has_tag(GameData.TAG_BURROW):
			_reject(cmd, "this unit cannot burrow")
			continue
		if u.burrowed == down:
			continue
		u.queue.clear()
		_clear_order(u)
		u.burrowed = down
		_event("burrowed" if down else "unburrowed", {"id": u.id})


# --- Tunnels ---

func _is_entrance(e: Entity) -> bool:
	return e.kind == Entity.Kind.BUILDING and (data.buildings[e.type_id] as GameData.BuildingDef).is_tunnel()


## Links two finished own entrances. Each entrance has at most one partner;
## linking drops any previous partner's link. tunnel_id is the lower id.
func link_tunnels(a: Entity, b: Entity) -> void:
	for e: Entity in [a, b]:
		var old := get_entity(e.linked_to)
		if old != null:
			old.linked_to = -1
			old.tunnel_id = -1
	a.linked_to = b.id
	b.linked_to = a.id
	a.tunnel_id = mini(a.id, b.id)
	b.tunnel_id = a.tunnel_id
	_event("tunnel_linked", {"a": a.id, "b": b.id})


func _apply_link(cmd: Command) -> void:
	var a := get_entity(cmd.target_id)
	var b := get_entity(cmd.unit_ids[0]) if not cmd.unit_ids.is_empty() else null
	if a == null or b == null or a == b or a.owner != cmd.player or b.owner != cmd.player 			or not _is_entrance(a) or not _is_entrance(b):
		_reject(cmd, "pick two of your tunnel entrances")
	elif a.constructing or b.constructing:
		_reject(cmd, "entrance is not finished")
	else:
		link_tunnels(a, b)


## A newly dug entrance links itself to the player's oldest unlinked finished
## entrance, so digging two holes makes a working tunnel without extra clicks.
func _auto_link(e: Entity) -> void:
	for other in _entities:
		if other != e and other.alive and other.owner == e.owner and _is_entrance(other) 				and not other.constructing and other.linked_to < 0:
			link_tunnels(other, e)
			return


func _collapse(e: Entity) -> void:
	e.alive = false
	var partner := get_entity(e.linked_to)
	if partner != null:
		partner.linked_to = -1
		partner.tunnel_id = -1
	_event("tunnel_collapsed", {"id": e.id})


func _tunnel_error(u: Entity, e: Entity) -> String:
	if u.air:
		return "flying units cannot use tunnels"
	# Neutral (map) entrances are open to every player's ground units.
	if e == null or (e.owner != u.owner and e.owner >= 0) or not _is_entrance(e):
		return "not your tunnel entrance"
	if e.constructing:
		return "entrance is not finished"
	if get_entity(e.linked_to) == null:
		return "entrance is not linked"
	return ""


## Units currently underground on the link that `entrance` belongs to.
func tunnel_in_transit(entrance: Entity) -> int:
	var n := 0
	for e in _entities:
		if e.alive and e.in_tunnel and (e.tunnel_from == entrance.id or e.tunnel_from == entrance.linked_to):
			n += 1
	return n


## Walk to the entrance, wait in its FIFO line if the link is at capacity,
## travel hidden for travel_time, and come out at the linked exit. If the
## exit collapsed meanwhile the unit comes back out where it went in.
func _update_tunnel(u: Entity) -> void:
	if u.in_tunnel:
		u.timer -= 1
		if u.timer > 0:
			return
		var exit := get_entity(u.target_id)
		var back := get_entity(u.tunnel_from)
		var out: Entity = exit if exit != null else back
		u.in_tunnel = false
		u.hidden = false
		if out != null:
			u.position = _exit_point(out)
		_event("tunnel_exited", {"id": u.id, "at": out.id if out != null else -1})
		u.tunnel_from = -1
		_clear_order(u)
		return
	var entrance := get_entity(u.target_id)
	var reason := _tunnel_error(u, entrance)
	if not reason.is_empty():
		_reject_unit(u, reason)
		_leave_line(u)
		_clear_order(u)
		return
	if not _approach(u, entrance):
		return
	if not entrance.tunnel_waiting.has(u.id):
		entrance.tunnel_waiting.append(u.id)
	var bd: GameData.BuildingDef = data.buildings[entrance.type_id]
	var full := bd.tunnel_capacity > 0 and tunnel_in_transit(entrance) >= bd.tunnel_capacity
	if full or entrance.tunnel_waiting[0] != u.id:
		return
	entrance.tunnel_waiting.pop_front()
	u.queue.clear()
	u.in_tunnel = true
	u.hidden = true
	u.tunnel_from = entrance.id
	u.target_id = entrance.linked_to
	u.timer = bd.tunnel_travel_ticks
	u.position = entrance.position
	_event("tunnel_entered", {"id": u.id, "entrance": entrance.id})


func _leave_line(u: Entity) -> void:
	for e in _entities:
		if e.alive and e.kind == Entity.Kind.BUILDING:
			e.tunnel_waiting.erase(u.id)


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
