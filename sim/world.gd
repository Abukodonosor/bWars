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
const Abilities = preload("abilities.gd")
const Heroes = preload("heroes.gd")
const MicroOrders = preload("micro_orders.gd")
const Combat = preload("combat.gd")
const Projectile = preload("projectile.gd")
const Construction = preload("construction.gd")
const DayNight = preload("day_night.gd")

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
## Hitting a sleeping creep wakes its camp-mates within this distance.
const CAMP_WAKE_RADIUS := Fixed.SCALE * 6
## Legacy rule for data without attack.kind: longer attacks are ranged.
## Prefer GameData.UnitDef.is_ranged().
const MELEE_MAX_RANGE := Fixed.SCALE * 3 / 2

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
## Combat events (attack_windup, attack_hit, projectile_spawned, ...) are
## listed in docs/COMBAT.md.
var events: Array[Dictionary] = []
## Combat rules and projectiles in flight (combat.gd).
var combat: Combat
## Cooperative construction rules (construction.gd).
var construction: Construction
## World clock and day/night stat bias (day_night.gd).
var day_night: DayNight
## Match result: game_over turns true once at most one player still has
## buildings; winner is that player, or -1 for a draw.
var game_over := false
var winner: int = -1
## Players knocked out (had buildings, now have none).
var defeated: Array[int] = []
## Ability and hero systems (sim/abilities.gd, sim/heroes.gd).
var abilities: Abilities
var heroes: Heroes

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


func _init(game_data: GameData, seed_value: int, player_count: int = 2) -> void:
	data = game_data
	rng = Rng.new(seed_value)
	abilities = Abilities.new(self)
	heroes = Heroes.new(self)
	combat = Combat.new(self)
	construction = Construction.new(self)
	day_night = DayNight.new(self)
	day_night.configure(data.day_night)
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
	e.speed = DayNight.scaled(def.speed, day_night.stat_pct(e, "speed"))
	e.radius = def.radius
	e.air = def.air
	e.sleeping = day_night.should_sleep(e)
	abilities.on_spawn(e)
	return e


## `constructing` creates an unfinished site (used by the BUILD order);
## match setup spawns finished buildings.
func spawn_building(type_id: String, owner: int, pos: Vector2i, constructing: bool = false) -> Entity:
	var def: GameData.BuildingDef = data.buildings.get(type_id)
	assert(def != null, "unknown building '%s'" % type_id)
	var e := _new_entity(Entity.Kind.BUILDING, type_id, owner, pos)
	_had_building[owner] = true
	e.radius = def.radius
	e.hp = def.hp
	if constructing:
		e.constructing = true
		construction.init_site(e, def)
		e.hp = maxi(1, def.hp * BUILD_START_HP_PERCENT / 100)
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


## Projectiles in flight, in id order (their own id sequence). Treat as
## read-only. Not part of entities(): they cannot be selected or targeted.
func projectiles() -> Array[Projectile]:
	return combat.projectiles()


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
	# The clock moves first so a new phase's events and modifiers apply to
	# this whole tick.
	if day_night.advance():
		_on_phase_changed()
	for cmd in queue.pop_due(tick):
		_apply(cmd)
	combat.update_projectiles()
	# Snapshot: entities spawned this tick start acting next tick.
	for e in _entities.duplicate():
		if not e.alive:
			continue
		if e.kind == Entity.Kind.UNIT:
			if e.order == Entity.Order.IDLE and not e.queue.is_empty():
				_start_next_queued(e)
			_update_unit(e)
		elif e.kind == Entity.Kind.BUILDING and not e.constructing:
			_update_production(e)
			_update_income(e)
			combat.update_building(e)
		elif e.kind == Entity.Kind.BUILDING:
			construction.update_site(e)
	abilities.tick()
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
	abilities.hash_into(h)
	heroes.hash_into(h)
	combat.hash_into(h)
	day_night.hash_into(h)
	return h.value


# --- Day and night ---

## "day", "dusk", "night" or "dawn" ("day" when the clock is off).
func day_phase() -> String:
	return day_night.phase_name()


## 0..1 through the day/night cycle, 0 = sunrise (display only).
func day_progress() -> float:
	return day_night.progress()


## Sight radius (fixed-point) of `e` right now; shorter at night for day
## creatures. What fog of war and the client should use for vision.
func vision_range(e: Entity) -> int:
	return day_night.vision(e)


## Applies clock settings (seconds, as in data/rules) and re-derives every
## phase-dependent stat. For match setup and the editor.
func configure_day_night(settings: Dictionary) -> void:
	day_night.configure(settings)
	_on_phase_changed()


## Re-applies phase-dependent state after the clock changed phase or was
## reconfigured (match setup, map override, load). Units with ability state
## re-derive speed every tick (abilities.gd); the rest are set here, in one
## step per phase. Creeps fall asleep or wake by their sleeps_at; a creep
## that is fighting stays awake until the next phase.
func _on_phase_changed() -> void:
	for e in _entities:
		if not e.alive or not e.is_unit():
			continue
		var ud: GameData.UnitDef = data.units[e.type_id]
		if e.ability_state == null:
			e.speed = DayNight.scaled(ud.speed, day_night.stat_pct(e, "speed"))
		var sleep := day_night.should_sleep(e)
		if sleep and get_entity(e.attack_target) != null:
			sleep = false
		if sleep != e.sleeping:
			e.sleeping = sleep
			_event("creep_asleep" if sleep else "creep_awake", {"id": e.id})


## Something hit `t`: a sleeping creep wakes, and so does its camp (sleeping
## neutral units within CAMP_WAKE_RADIUS), in id order.
func _wake_on_hit(t: Entity) -> void:
	if not t.sleeping:
		return
	for e in _entities:
		if e.alive and e.sleeping and e.owner == t.owner \
				and Fixed.dist(e.position, t.position) <= CAMP_WAKE_RADIUS:
			e.sleeping = false
			_event("creep_awake", {"id": e.id, "woken_by": t.id})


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
		Command.Type.CANCEL_BUILD:
			var reason := construction.cancel(cmd.player, get_entity(cmd.target_id))
			if not reason.is_empty():
				_reject(cmd, reason)
		Command.Type.COLLAPSE_TUNNEL:
			var e := get_entity(cmd.target_id)
			if e == null or e.owner != cmd.player or not _is_entrance(e):
				_reject(cmd, "not your tunnel entrance")
			else:
				_collapse(e)
		Command.Type.LEARN, Command.Type.AUTOCAST:
			abilities.apply_command(cmd)
		Command.Type.REVIVE:
			heroes.apply_revive(cmd)
		_:
			if cmd.type == Command.Type.CAST and abilities.try_toggle(cmd):
				return
			for u in _commandable_units(cmd):
				var q := _order_from(cmd, u)
				if q == null:
					continue
				if cmd.queued and q.order == Entity.Order.PATROL and MicroOrders.extend_patrol(u, q.target_pos):
					continue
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
		Command.Type.PATROL:
			q.order = Entity.Order.PATROL
		Command.Type.CAST:
			q.order = Entity.Order.CAST
			q.ability_id = cmd.ability_id
			reason = abilities.order_error(cmd, u)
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
		Command.Type.HOLD:
			q.order = Entity.Order.HOLD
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
		Entity.Order.HOLD:
			u.order = Entity.Order.HOLD
		Entity.Order.MOVE, Entity.Order.ATTACK_MOVE:
			u.order = q.order
			u.target_pos = q.target_pos
		Entity.Order.PATROL:
			MicroOrders.start_patrol(u, q.target_pos)
		Entity.Order.CAST:
			return abilities.start_cast(u, q)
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
	elif not heroes.train_error(cmd.player, ud.id).is_empty():
		_reject(cmd, heroes.train_error(cmd.player, ud.id))
	else:
		_pay(cmd.player, ud.cost)
		b.production.append(ud.id)


func _clear_order(u: Entity) -> void:
	if u.order == Entity.Order.ENTER_TUNNEL and not u.in_tunnel:
		_leave_line(u)
	if u.order == Entity.Order.BUILD:
		construction.release(u, "reassigned")
	if u.order == Entity.Order.CAST:
		abilities.on_cast_cleared(u)
	u.patrol.clear()
	combat.cancel_windup(u)
	u.order = Entity.Order.IDLE
	u.target_id = -1
	u.timer = 0
	u.mutation_id = ""
	u.build_type = ""
	u.attack_target = -1


# --- Unit behaviour ---

func _update_unit(u: Entity) -> void:
	if u.attack_cooldown > 0:
		u.attack_cooldown -= 1
	# Stunned units (or rooted ones trying to walk) do nothing this tick.
	if abilities.blocks_update(u):
		return
	# Mid-swing units finish (or lose) the attack before doing anything else.
	if combat.update_windup(u):
		return
	match u.order:
		Entity.Order.IDLE:
			_engage(u)
		Entity.Order.HOLD:
			_hold(u)
		Entity.Order.ATTACK:
			var t := get_entity(u.attack_target)
			if t == null or not can_attack(u, t):
				_clear_order(u)
			else:
				_fight(u, t)
		Entity.Order.ATTACK_MOVE:
			if _engage(u):
				return
			var before_am := u.position
			_step_unit(u, u.target_pos, -1)
			if u.position == u.target_pos or u.position == before_am or _goal_blocked(u):
				_clear_order(u)
		Entity.Order.MOVE:
			var before_mv := u.position
			_step_unit(u, u.target_pos, -1)
			# Stuck (water or cliffs in the way, no slide possible): stop.
			if u.position == before_mv and u.position != u.target_pos:
				_clear_order(u)
				return
			if u.position == u.target_pos or _goal_blocked(u):
				_clear_order(u)
		Entity.Order.GATHER:
			_update_gather(u)
		Entity.Order.MUTATE:
			_update_mutate(u)
		Entity.Order.BUILD:
			_update_build(u)
		Entity.Order.ENTER_TUNNEL:
			_update_tunnel(u)
		Entity.Order.CAST:
			abilities.update_cast(u)
		Entity.Order.PATROL:
			MicroOrders.update_patrol(self, u)


## Moves toward `target` until touching it. Returns true once touching.
func _approach(u: Entity, target: Entity) -> bool:
	var reach := u.radius + target.radius
	if Fixed.dist(u.position, target.position) <= reach:
		return true
	_step_unit(u, target.position, target.id)
	return Fixed.dist(u.position, target.position) <= reach


## True when a ground unit's move goal lies inside a building footprint and
## the unit is already at that footprint's edge: as close as it can get.
func _goal_blocked(u: Entity) -> bool:
	if u.air:
		return false
	for b in _entities:
		if b.alive and b.kind == Entity.Kind.BUILDING:
			var clear := b.radius + u.radius
			if Fixed.dist(u.target_pos, b.position) < clear and Fixed.dist(u.position, b.position) <= clear + u.speed:
				return true
	return false


## One tick of movement. Air units fly straight. Ground units steer around
## building footprints (except `ignore_id`, the building they are walking to):
## if the straight step would enter a footprint they slide along its edge,
## turning to the side the goal is on. Integer-only, iteration in id order.
## This is local avoidance, not full pathfinding (that is a later milestone).
func _step_unit(u: Entity, goal: Vector2i, ignore_id: int) -> void:
	var next := Fixed.step_toward(u.position, goal, u.speed)
	if u.air:
		u.position = next
		return
	for b in _entities:
		if not b.alive or b.kind != Entity.Kind.BUILDING or b.id == ignore_id:
			continue
		var clear := b.radius + u.radius
		if Fixed.dist(next, b.position) >= clear:
			continue
		var away := u.position - b.position
		if away == Vector2i.ZERO:
			away = Vector2i(0, 1)
		var to_goal := goal - u.position
		# Tangent on the goal's side; cross-product sign picks it, ties go left.
		var cross := away.x * to_goal.y - away.y * to_goal.x
		var tangent := Vector2i(-away.y, away.x) if cross >= 0 else Vector2i(away.y, -away.x)
		next = Fixed.step_toward(u.position, u.position + tangent, u.speed)
		var d := Fixed.dist(next, b.position)
		if d < clear and d > 0:
			# Still clipping the footprint: push out to its edge.
			var off := next - b.position
			next = b.position + Vector2i(off.x * clear / d, off.y * clear / d)
		break
	u.position = _terrain_step(u.position, next)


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


## Walk to the site, lay the foundation or join it, then build in a slot.
## Rules in construction.gd.
func _update_build(u: Entity) -> void:
	construction.update_worker(u)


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
	if attacker.hidden or attacker.burrowed or attacker.constructing:
		return false
	# Units, and finished buildings with a weapon (towers, traps).
	var ad := data.attack_def(attacker.type_id)
	if ad == null:
		return false
	# Same owner never fights; neutral (-1) creeps fight players and players
	# fight creeps, like WC3 creep camps. Resources are never targets.
	return combat.can_damage(attacker.owner, ad, target)


# --- Combat ---

## Rules live in combat.gd; these keep the unit-update call sites short.
func _engage(u: Entity) -> bool:
	return combat.engage(u)


## Hold position: fight only targets already within attack range, never step
## toward one (WC3/SC2 hold). Stays on hold until given another order.
func _hold(u: Entity) -> void:
	if u.hidden or u.burrowed:
		return
	var ud: GameData.UnitDef = data.units[u.type_id]
	if ud.attack_damage <= 0:
		return
	var t := get_entity(u.attack_target)
	if t == null or not can_attack(u, t) or not _in_attack_range(u, ud, t):
		t = null
		var best_d := 0
		for e in _entities:
			if can_attack(u, e) and _in_attack_range(u, ud, e):
				var d := Fixed.dist(u.position, e.position)
				if t == null or d < best_d:
					t = e
					best_d = d
		u.attack_target = t.id if t != null else -1
	if t != null:
		_fight(u, t)


func _in_attack_range(u: Entity, ud: GameData.UnitDef, t: Entity) -> bool:
	return Fixed.dist(u.position, t.position) <= ud.attack_range + u.radius + t.radius


func _fight(u: Entity, t: Entity) -> void:
	combat.fight(u, t)


## Armor reduces damage by a diminishing percentage (6% per point, as in WC3)
## in integer math; every hit does at least 1.
static func damage_against(damage: int, armor: int) -> int:
	return maxi(1, damage * 100 / (100 + 6 * maxi(armor, 0)))


func _armor(e: Entity) -> int:
	if e.kind == Entity.Kind.BUILDING:
		return data.buildings[e.type_id].armor
	return abilities.armor(e, data.units[e.type_id].armor)


## Current max HP (heroes grow per level; the client's bars use this).
func max_hp(e: Entity) -> int:
	return abilities.max_hp(e)


func _kill(t: Entity, killer_id: int) -> void:
	t.alive = false
	t.hp = 0
	if t.kind == Entity.Kind.BUILDING and _is_entrance(t):
		var partner := get_entity(t.linked_to)
		if partner != null:
			partner.linked_to = -1
			partner.tunnel_id = -1
	_event("died", {"id": t.id, "type_id": t.type_id, "kind": t.kind, "owner": t.owner,
		"killer": killer_id, "pos": t.position})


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
