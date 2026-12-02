## The deterministic simulation: entities, players, and a fixed-tick step.
##
## Contract: same GameData + same seed + same commands (by tick) => same state
## hash after N ticks. Everything that feeds state is integer math, iteration is
## in entity-id order, and randomness comes only from the seeded `rng`.
## The client reads state and pushes Commands; it never writes to entities.
extends "world/world_collide.gd"

# Cold tick work split by concern (sim/world/): commands, orders, unit
# behaviour, spots, tunnels. Movement, indices and collisions stay in
# World's own chain: they run for every unit every tick and calls through a
# part cost ~50%.
#
# World is an inheritance chain in sim/world/ (300-line rule), base first:
# world_base (preloads, consts) <- world_state (vars) <- world_core <-
# world_queries <- world_rules <- world_shapes <- world_steer <- world_push
# <- world_collide <- this script (setup and the tick). GDScript resolves a
# self call from this script up, so the hot movement layers sit nearest it.


func _init(game_data: GameData, seed_value: int, player_count: int = 2, sandbox_mode := false) -> void:
	data = game_data
	sandbox = sandbox_mode
	if sandbox:
		debug = Sandbox.new(self)
	rng = Rng.new(seed_value)
	for ud: GameData.UnitDef in data.units.values():
		_max_unit_radius = maxi(_max_unit_radius, ud.radius)
		if ud.gather_amount > 0:
			_max_gatherer_radius = maxi(_max_gatherer_radius, ud.radius)
	if _max_gatherer_radius == 0:
		_max_gatherer_radius = maxi(_max_unit_radius, Fixed.SCALE / 2)
	abilities = Abilities.new(self)
	heroes = Heroes.new(self)
	combat = Combat.new(self)
	defense = Defender.new(self)
	construction = Construction.new(self)
	evolution = Evolution.new(self)
	mutation_rules = MutationRules.new(self)
	metamorphosis = Metamorphosis.new(self)
	day_night = DayNight.new(self)
	day_night.configure(data.day_night)
	loot = Loot.new(self)
	rules = Rules.new()
	victory = WinConditions.new(self)
	neutral = Neutral.new(self)
	encircle = Encircle.new(self, data.encircle)
	surround = Surround.new(self)
	for i in player_count:
		species.append("")
		research.append([])
		var res := {}
		for r in RESOURCES:
			res[r] = 0
		players.append(res)
	vision = Vision.new(self)
	research_sys = Research.new(self, player_count)


# --- Setup ---

func spawn_unit(type_id: String, owner: int, pos: Vector2i) -> Entity:
	var def: GameData.UnitDef = data.units.get(type_id)
	assert(def != null, "unknown unit '%s'" % type_id)
	var e := _new_entity(Entity.Kind.UNIT, type_id, owner, pos)
	e.def = def
	e.hp = handicapped(owner, def.hp)
	# Time-of-day speed bias from birth (day_night.gd).
	e.speed = DayNight.scaled(def.speed, day_night.stat_pct(e, "speed"))
	e.accel = def.acceleration
	e.turn_rate = def.turn_rate
	e.radius = def.radius
	e.air = def.air
	e.mass = def.mass
	e.layer = def.layer
	e.pushable = def.can_be_pushed
	e.blocks_pathing = def.blocks_pathing
	e.sleeping = day_night.should_sleep(e)
	if owner >= 0:
		e.evo_xp = Entity.EvoExperience.new()
		e.evo_xp.alive_since = tick
	abilities.on_spawn(e)
	return e


## `constructing` creates an unfinished site (used by the BUILD order);
## match setup spawns finished buildings.
func spawn_building(type_id: String, owner: int, pos: Vector2i, constructing: bool = false) -> Entity:
	var def: GameData.BuildingDef = data.buildings.get(type_id)
	assert(def != null, "unknown building '%s'" % type_id)
	var e := _new_entity(Entity.Kind.BUILDING, type_id, owner, pos)
	_had_building[owner] = true
	_building_count[owner] = _building_count.get(owner, 0) + 1
	e.def = def
	e.radius = def.radius
	e.half_extents = def.half_extents
	e.pushable = false
	e.blocks_pathing = def.blocks_pathing
	_add_obstacle(e)
	e.hp = handicapped(owner, def.hp)
	if constructing:
		e.constructing = true
		construction.init_site(e, def)
		e.hp = maxi(1, handicapped(owner, def.hp) * BUILD_START_HP_PERCENT / 100)
	neutral.on_building_spawned(e)
	return e


func spawn_resource(resource_kind: String, amount: int, pos: Vector2i, radius: int = Fixed.SCALE) -> Entity:
	var e := _new_entity(Entity.Kind.RESOURCE, resource_kind + "_node", -1, pos)
	e.resource_kind = resource_kind
	amount = TuningApply.resource_amount(self, amount)
	e.resource_amount = amount
	e.resource_max = amount
	e.radius = radius
	e.pushable = false
	e.blocks_pathing = true
	_add_obstacle(e)
	return e

## Installs the match options (sim/rules.gd, docs/OPTIONS.md). Call once,
## right after creation and before spawning anything: the start block, the
## clock, fog, raids, loot, heroes and the win condition read them.
func set_rules(r: Rules) -> void:
	rules = r
	TuningApply.install(self, r)
	configure_day_night(r.day_night_settings(data.day_night))
	configure_fog({"mode": r.fog})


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
	vision.set_grid(width, height, cell_size, PackedInt32Array())
	for e in _entities:
		if e.alive and (e.kind != Entity.Kind.UNIT and e.blocks_pathing or e.nav_blocked):
			nav.block_shape(e.position, e.radius, e.half_extents, 1)


# --- Stepping ---

func issue(cmd: Command) -> void:
	if cmd == null:
		return
	if sandbox:
		debug.record(cmd, tick)
	queue.push(cmd)


func _begin_tick_events() -> void:
	var carried := events.slice(_events_seen)
	events.clear()
	events.append_array(carried)


func step() -> void:
	_begin_tick_events()
	# The clock moves first so a new phase's events and modifiers apply to
	# this whole tick.
	if day_night.advance():
		_on_phase_changed()
	nav.begin_tick()
	for cmd in queue.pop_due(tick):
		_apply(cmd)
	if sandbox:
		debug.tick()
	combat.update_projectiles()
	_rebuild_indices()
	# Sight from the positions every unit acts on this tick.
	vision.update()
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
			combat.update_building(e)
		elif e.kind == Entity.Kind.BUILDING:
			construction.update_site(e)
	abilities.tick()
	research_sys.tick()
	cancellation.tick()
	follow.tick()
	if tick % TICK_RATE == 0:
		force_attack.prune()
	metamorphosis.tick()
	if rules.loot:
		loot.tick()
	evolution.count(events)
	_resolve_collisions()
	encircle.tick()
	_update_unit_nav_blocks()
	neutral.tick()
	_remove_dead()
	# A sandbox arena never ends: clearing the enemy is a tool, not a win.
	if not sandbox:
		_check_victory()
	tick += 1
	_events_seen = events.size()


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
	for v in handicap:
		h.add_int(v)
	for i in species.size():
		h.add_str(species[i])
		h.add_int(research[i].size())
		for r: String in research[i]:
			h.add_str(r)
	abilities.hash_into(h)
	metamorphosis.hash_into(h)
	heroes.hash_into(h)
	combat.hash_into(h)
	defense.hash_into(h)
	day_night.hash_into(h)
	loot.hash_into(h)
	vision.hash_into(h)
	rules.hash_into(h)
	victory.hash_into(h)
	neutral.hash_into(h)
	encircle.hash_into(h)
	research_sys.hash_into(h)
	cancellation.hash_into(h)
	force_attack.hash_into(h)
	follow.hash_into(h)
	if sandbox:
		debug.hash_into(h)
	return h.value
