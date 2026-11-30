## The deterministic simulation: entities, players, and a fixed-tick step.
##
## Contract: same GameData + same seed + same commands (by tick) => same state
## hash after N ticks. Everything that feeds state is integer math, iteration is
## in entity-id order, and randomness comes only from the seeded `rng`.
## The client reads state and pushes Commands; it never writes to entities.
extends RefCounted

# Cold tick work split by concern (sim/world/): commands, orders, unit
# behaviour, spots, tunnels. Movement, indices and collisions stay
# here: they run for every unit every tick and calls through a part cost ~50%.
const Research = preload("research.gd")
const WorldCommands = preload("world/world_commands.gd")
const WorldOrders = preload("world/world_orders.gd")
const WorldUnits = preload("world/world_units.gd")
const WorldSpots = preload("world/world_spots.gd")
const WorldTunnels = preload("world/world_tunnels.gd")
const Fixed = preload("fixed.gd")
const Rng = preload("rng.gd")
const StateHash = preload("state_hash.gd")
const GameData = preload("game_data.gd")
const Entity = preload("entity.gd")
const Command = preload("command.gd")
const CommandQueue = preload("command_queue.gd")
const Pathfinder = preload("pathfinder.gd")
const ExpansionSites = preload("expansion_sites.gd")
const SpatialIndex = preload("spatial_index.gd")
const CollisionDef = preload("collision_def.gd")
const Abilities = preload("abilities.gd")
const Heroes = preload("heroes.gd")
const MicroOrders = preload("micro_orders.gd")
const Combat = preload("combat.gd")
const Defender = preload("defender.gd")
const Projectile = preload("projectile.gd")
const Construction = preload("construction.gd")
const PlacementRules = preload("placement_rules.gd")
const Evolution = preload("evolution.gd")
const MutationRules = preload("mutation_rules.gd")
const Metamorphosis = preload("metamorphosis.gd")
const DayNight = preload("day_night.gd")
const Loot = preload("loot.gd")
const Vision = preload("vision.gd")
const Rules = preload("rules.gd")
const WinConditions = preload("win_conditions.gd")
const Sandbox = preload("sandbox.gd")
const Neutral = preload("neutral.gd")
const Encircle = preload("encircle.gd")
const Surround = preload("surround.gd")
const RingContact = preload("ring_contact.gd")
const MoveStep = preload("move_step.gd")
const TuningApply = preload("tuning_apply.gd")
const Cancellation = preload("cancellation.gd")
const ForceAttack = preload("force_attack.gd")
const Follow = preload("follow.gd")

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

# Movement tuning (fixed-point / ticks).
## Bucket sizes of the per-tick unit index, the static obstacle index and
## the target-acquisition index.
const STATIC_CELL := 4 * Fixed.SCALE
## Units are bucketed finely so target scans can stop at the first ring
## that cannot hold anything closer; buildings (few, large) coarsely.
const TARGET_CELL := 2 * Fixed.SCALE
const BUILDING_TARGET_CELL := 8 * Fixed.SCALE
## Slack for index queries: units move after the index is built.
const INDEX_PAD := Fixed.SCALE * 2 / 5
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
## Magic box: a move target inside the group's bounding box (grown by this)
## makes everyone converge on the point instead of keeping formation.
const FORMATION_BOX_PAD := Fixed.SCALE
## Gap kept between formation slots on top of unit diameters.
const FORMATION_GAP := Fixed.SCALE / 5
## Result of _move_toward.
const MOVING := 0
const ARRIVED := 1
const BLOCKED := 2
## Push weight multipliers on top of data mass: idle units give way to
## moving ones, which give way to units busy standing their ground
## (attacking, harvesting, building). Unpushable units weigh UNPUSHABLE.
const WEIGHT_IDLE := 1
const WEIGHT_MOVING := 8
const WEIGHT_BUSY := 16
const UNPUSHABLE := 1 << 40
## Harvest slots around a resource node are this far apart (plus diameters).
const SLOT_GAP := Fixed.SCALE / 10
const SLOT_NONE := -1
const SLOT_WAITING := -2
## Free-spot search around buildings: rings tried and gap between units.
const EXIT_RINGS := 8
const EXIT_GAP := Fixed.SCALE / 10
## Most unit ids one command may carry. Far above any real selection; it
## bounds the work (and the rejection events) a bad or hostile peer can cause.
const MAX_COMMAND_UNITS := 512

var data: GameData
## Match setting, not data: the hard ceiling on supply cap (WC3: 100).
var max_supply: int = 100
## Tuning multipliers in milli (sim/tuning.gd), fixed by set_rules; data is
## then a tuned copy of the loaded definitions.
var tuning: Dictionary = {}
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
## Events of the last step; anything appended after it (a test or a debug
## tool calling _kill / _damage between ticks) is kept for the next step,
## so deaths, experience and hero records still see it.
var _events_seen := 0
## Combat rules and projectiles in flight (combat.gd).
var combat: Combat
## Self-defence of idle workers and healers (defender.gd).
var defense: Defender
## Cooperative construction rules (construction.gd).
var construction: Construction
## World clock and day/night stat bias (day_night.gd).
var day_night: DayNight
## Match options (sim/rules.gd), fixed at creation by set_rules; a bare
## World keeps the engine defaults (every system on).
var rules: Rules
## The rules' win condition (win_conditions.gd).
var victory: WinConditions
## Match result: game_over turns true once the win condition is met
## (default: at most one player still has buildings); winner is that player,
## or -1 for a draw. victory.winners lists every winner (survive).
var game_over := false
var winner: int = -1
## Players knocked out (had buildings, now have none).
var defeated: Array[int] = []
## Ability and hero systems (sim/abilities.gd, sim/heroes.gd).
var abilities: Abilities
var heroes: Heroes
## Drops and pickups on the ground (sim/loot.gd).
var loot: Loot
## Fog of war and vision (vision.gd). Off in a bare World; match setup turns
## it on with configure_fog().
## Research lines in progress and done (sim/research.gd, data/upgrades).
var research_sys: Research
var vision: Vision
## Team per player (player -> team id) for shared vision. Empty = every
## player on their own team.
var teams: Array = []
## Lobby handicap per player: max HP percent (100 = none). Empty = none.
var handicap: Array[int] = []

## Shroud on/off (match setting). Setting it re-applies the fog settings.
var fog_enabled: bool:
	get:
		return vision.enabled
	set(v):
		configure_fog({"mode": "normal" if v else "off"})
## Everything visible (sandbox and vs-bot reveal). Stealth still needs detection.
var reveal_map: bool:
	get:
		return vision.reveal_map
	set(v):
		vision.reveal_map = v
## Evolution records, traits, aspects, elements (sim/evolution.gd).
var evolution: Evolution
## Mutation orders, slots, queues, cancel (sim/mutation_rules.gd).
var mutation_rules: MutationRules
## Pupa stage of two-step mutations (termite cocoons).
var metamorphosis: Metamorphosis
## Species per player ("" = base faction): picks species-only content for
## evolution (set bonuses, the super form, the buildings a unit must visit).
var species: Array[String] = []
## Research ids each player has completed (mutation requires_research).
var research: Array[Array] = []
## Demo / Sandbox mode (sim/sandbox.gd): set once at creation. Only then are
## Command.debug_* applied (otherwise rejected), the cheats run, commands are
## logged for snapshots, and the match never ends. Off for every normal match.
var sandbox := false
var debug: Sandbox = null
## Creep camps, bounties, drops and mercenary camps (sim/neutral.gd).
var neutral: Neutral
## Ring status and Surround orders (docs/SURROUND.md).
var encircle: Encircle
var surround: Surround

## Ascending by id; ids are never reused, so append keeps it sorted.
var _entities: Array[Entity] = []
var _by_id: Dictionary = {}
var _next_id := 1
## Players that ever owned a building: only they can be "defeated".
var _had_building: Dictionary = {}
## Owner -> buildings in _entities (alive or dying this tick), kept up by
## spawn_building and _remove_dead so victory checks need no scan.
var _building_count: Dictionary = {}

# Terrain grid (static map data, set once). Empty = open ground everywhere,
# which is what tests and the demo base use.
var _grid_w := 0
var _grid_h := 0
var _cell: int = 0
var _passable := PackedByteArray()
var _diggable := PackedByteArray()

## Ground pathing over terrain + footprints (see pathfinder.gd).
var nav := Pathfinder.new()
## Map base locations; colony drop-offs must stand in one (expansion_sites.gd).
var expansion := ExpansionSites.new()
# Rebuilt every tick (units) or when structures change (static).
var _static_idx := SpatialIndex.new(STATIC_CELL)
var _target_idx := SpatialIndex.new(TARGET_CELL)
var _btarget_idx := SpatialIndex.new(BUILDING_TARGET_CELL)
var _max_building_radius := 0
## Enemy target layers a scan looks at (scratch).
var _acq_layers := PackedInt32Array()
var _static_dirty := true
var _target_idx_tick := -1
## Per owner (index owner + 1): whether it has targets this tick, and their
## bounding box, so scans skip owners that cannot be in range.
var _owner_has: Array[bool] = []
var _owner_lo: Array[Vector2i] = []
var _owner_hi: Array[Vector2i] = []
var _max_target_radius := 0
## Per owner index: bounding box of everything hostile to it (all other
## owners), so an idle unit with no enemy anywhere near skips its scan.
var _enemy_has: Array[bool] = []
var _enemy_lo: Array[Vector2i] = []
var _enemy_hi: Array[Vector2i] = []
## A footprint appeared or vanished: every unit re-checks collisions once.
var _wake_all := true
## node id * 256 + slot -> unit id that claimed it. A lookup table only:
## a claim counts while that unit still gathers the node from that slot.
var _slot_owner := {}
## Move groups in which some unit has arrived. Only units of these groups
## can stop on an arrived groupmate, so the others skip that check (exact).
var _arrived_groups := {}
## Largest unit radius in the data: static obstacles are indexed this much
## wider so one lookup finds every footprint a unit could touch.
var _max_unit_radius := 0
## Largest gatherer radius: sets the spacing of harvest slots.
var _max_gatherer_radius := 0
# Collision pass state (see _resolve_collisions), kept until the next pass
# so steering can ask "who is next to me" between passes. Per solid unit:
# entity, position (updated during the pass), radius, layer, asleep flag.
var _cu: Array[Entity] = []
var _cx := PackedInt64Array()
var _cy := PackedInt64Array()
var _cx0 := PackedInt64Array()
var _cy0 := PackedInt64Array()
var _cr := PackedInt64Array()
var _cl := PackedInt32Array()
var _csleep := PackedByteArray()
## Owner, max speed, velocity and state bits (1 moving, 2 idle) for soft
## avoidance, and the avoidance push gathered for each unit (bit 4 = set).
var _cown := PackedInt32Array()
var _cspd := PackedInt64Array()
var _cvx := PackedInt64Array()
var _cvy := PackedInt64Array()
var _cflag := PackedByteArray()
var _csx := PackedInt64Array()
var _csy := PackedInt64Array()
## Push weight (mass x state), raw mass (UNPUSHABLE when it cannot be
## pushed), arrived group and move group: the overlap rules' inputs.
var _cw := PackedInt64Array()
var _cmass := PackedInt64Array()
var _cag := PackedInt64Array()
var _cmg := PackedInt64Array()
## Candidate key ranges for one unit: the three rows of its 3x3 block.
var _crange := PackedInt64Array()
## Awake at the start of the pass (only awake units look for neighbours).
var _cawake := PackedByteArray()
## Sorted (cell << 20 | index) keys: units grouped by layer and grid cell.
var _ckeys := PackedInt64Array()
var _gx0 := 0
var _gy0 := 0
var _gw := 1
var _gh := 1
var _gc := Fixed.SCALE
## Scratch candidate lists (reused to avoid per-query allocations).
var _near: Array = []
var _near2: Array = []
# _waypoint() outputs: steer at the goal itself (braking applies), and the
# path ended short of an unreachable goal.
var _wp_final := false
var _wp_short := false


## Path diagnostics (path overlay, not hashed): give-ups so far and the
## last reason per unit id.
var path_failed_count := 0
var last_path_fail: Dictionary = {}

## The parts in sim/world/ (each holds this World as wo).
var world_commands := WorldCommands.new(self)
var world_orders := WorldOrders.new(self)
var world_units := WorldUnits.new(self)
var world_spots := WorldSpots.new(self)
var world_tunnels := WorldTunnels.new(self)
var move_step := MoveStep.new(self)
## Cancel and demolish with race costs (sim/cancellation.gd).
var cancellation := Cancellation.new(self)
## Forced attacks on friendlies (sim/force_attack.gd).
var force_attack := ForceAttack.new(self)
## Follow orders (sim/follow.gd).
var follow := Follow.new(self)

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


## Same player or same team (World.teams, set by vision.set_teams). Allies
## never fight, shove each other like their own units and share victory.
## Neutral creeps (-1) have no allies.
func allied(a: int, b: int) -> bool:
	return vision.allied(a, b)


## The one hostility rule (sim validator, combat, client picker, bot): another
## team's player, or a neutral creep vs a player. Own and allied (lobby
## team) units and buildings are never hostile.
func is_hostile(a: int, b: int) -> bool:
	return not allied(a, b)


## Player -> team id for alliances and shared vision (lobby teams).
func set_teams(team_of: Array) -> void:
	vision.set_teams(team_of)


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


## Puts one pickup (data/loot id) on the ground at `pos` (map items,
## triggers). Returns its id in loot.pickups(), or -1 for an unknown id.
## Nothing spawns when the match rules turn loot off (Classic, docs/OPTIONS.md).
func spawn_pickup(pickup_id: String, pos: Vector2i, source: String = "map") -> int:
	return loot.spawn(pickup_id, pos, source) if rules.loot else -1


## Rolls a loot table at `pos`: a table id or a matcher such as "camp:hard"
## (cleared creep camps) or "cache:small" (map caches). Returns pickup ids.
func drop_loot(table_or_matcher: String, pos: Vector2i, source: String = "") -> Array[int]:
	return loot.drop(table_or_matcher, pos, source) if rules.loot else ([] as Array[int])


func add_resources(player: int, amounts: Dictionary) -> void:
	for k: String in amounts:
		players[player][k] = players[player].get(k, 0) + int(amounts[k])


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


func ground_passable(p: Vector2i) -> bool:
	return _cell_flag(_passable, p)


func diggable(p: Vector2i) -> bool:
	return _cell_flag(_diggable, p)


## `p` moved inside map_bounds (inclusive start, exclusive end).
func clamp_to_map(p: Vector2i) -> Vector2i:
	return Vector2i(clampi(p.x, map_bounds.position.x, map_bounds.end.x - 1),
		clampi(p.y, map_bounds.position.y, map_bounds.end.y - 1))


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
				total += mutation_rules.supply_of(e)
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
			var m: GameData.MutationDef = data.any_mutation(e.mutation_id)
			out.append({"unit_id": e.id, "mutation_id": m.id, "to_unit": e.mutation_to,
				"elapsed": m.ticks - e.timer, "total": m.ticks})
	return out


## Units queued at a building's door for a free mutation slot, first first.
func mutation_queue(building_id: int) -> Array[int]:
	var b := get_entity(building_id)
	return b.mutation_waiting.duplicate() if b != null else ([] as Array[int])


## A mutating unit's progress 0..1 (for its bar), or -1 when not inside.
func mutation_progress(unit_id: int) -> float:
	var u := get_entity(unit_id)
	if u == null or not u.mutating:
		return -1.0
	var m: GameData.MutationDef = data.any_mutation(u.mutation_id)
	return float(m.ticks - u.timer) / float(maxi(1, m.ticks))


func species_of(player: int) -> String:
	return species[player] if player >= 0 and player < species.size() else ""


func set_species(player: int, species_id: String) -> void:
	if player >= 0 and player < species.size():
		species[player] = species_id


func research_of(player: int) -> Array:
	return research[player] if player >= 0 and player < research.size() else []


## Marks a research done (a research system calls this; tests too).
func complete_research(player: int, research_id: String) -> void:
	if player >= 0 and player < research.size() and not research[player].has(research_id):
		research[player].append(research_id)
		research[player].sort()


## "night" in the clock's full-dark phase, else "day" (dusk and dawn count
## as day): what a mutation's time_of_day compares against.
func time_of_day() -> String:
	return "night" if day_night.is_night() else "day"


## Data tags plus tags granted by evolution traits (Tunnel Network: burrow).
func unit_has_tag(e: Entity, tag: String) -> bool:
	if (data.units[e.type_id] as GameData.UnitDef).has_tag(tag):
		return true
	return e.evolution != null and evolution.bonus_of(e).tags.has(tag)


## Why `type_id` cannot be placed at `pos`, or "" if it can. Units do not
## block placement (they get out of the way, as in SC2).
## `player` >= 0 also applies the race rules (sim/placement_rules.gd).
func placement_error(type_id: String, pos: Vector2i, player: int = -1) -> String:
	var def: GameData.BuildingDef = data.buildings.get(type_id)
	if def == null:
		return "unknown building"
	# Higher mound levels only regrow on the level before; a tier 1 level
	# (the Mound Cathedral) may also be built fresh.
	if not def.upgrades_from.is_empty() and (def.tier > 1 or PlacementRules.upgrade_base(self, player, def, pos) != null):
		return PlacementRules.upgrade_error(self, player, def, pos)
	var h := def.half_extents
	if pos.x - h.x < map_bounds.position.x or pos.y - h.y < map_bounds.position.y \
			or pos.x + h.x > map_bounds.end.x or pos.y + h.y > map_bounds.end.y:
		return "outside the map"
	# Centre, edge midpoints and (just inside) corners must be walkable ground.
	for off: Vector2i in [Vector2i.ZERO, Vector2i(h.x, 0), Vector2i(-h.x, 0), Vector2i(0, h.y), Vector2i(0, -h.y),
			Vector2i(h.x - 1, h.y - 1), Vector2i(1 - h.x, h.y - 1), Vector2i(h.x - 1, 1 - h.y), Vector2i(1 - h.x, 1 - h.y)]:
		if not ground_passable(pos + off):
			return "can't build on water or cliffs"
	if def.is_tunnel() and not diggable(pos):
		return "ground here can't be dug"
	var site_err := expansion.placement_error(def, pos)
	if not site_err.is_empty():
		return site_err
	for e in _entities:
		if not e.alive:
			continue
		if e.kind == Entity.Kind.BUILDING and absi(pos.x - e.position.x) < h.x + e.half_extents.x \
				and absi(pos.y - e.position.y) < h.y + e.half_extents.y:
			return "overlaps a building"
		if e.kind == Entity.Kind.RESOURCE and _rect_dist(pos, h, e.position) < e.radius + RESOURCE_CLEARANCE:
			return "too close to resources"
	return PlacementRules.error(self, player, def, pos) if player >= 0 else ""


## Building ids from `requires` the player does not own finished, in data order.
func missing_requirements(player: int, building_type: String) -> Array[String]:
	var missing: Array[String] = []
	var def: GameData.BuildingDef = data.buildings[building_type]
	for req in def.requires:
		if not _has_finished_building(player, req):
			missing.append(req)
	_need_base_tier(player, def.requires_base_tier, missing)
	return missing


## Main base tier of `player`: the highest base_tier among their finished
## bases (1 when none says more).
func base_tier(player: int) -> int:
	var best := 1
	for e in _entities:
		if e.alive and e.owner == player and e.kind == Entity.Kind.BUILDING and not e.constructing:
			best = maxi(best, (data.buildings[e.type_id] as GameData.BuildingDef).base_tier)
	return best


## The building that raises `player`'s base to `tier`: the upgrade of their
## own base, else their faction's base of that tier; "" when there is none.
func base_upgrade_type(player: int, tier: int) -> String:
	for e in _entities:
		if e.alive and e.owner == player and e.kind == Entity.Kind.BUILDING:
			var d: GameData.BuildingDef = data.buildings[e.type_id]
			if d.base_tier > 0 and not d.upgrades_to.is_empty() and data.buildings[d.upgrades_to].base_tier == tier:
				return d.upgrades_to
	return ""


## How a missing requirement reads: "Base T2 (Queen's Great Mound)" for a
## base tier gate, else the building's name.
func requirement_name(building_type: String) -> String:
	var d: GameData.BuildingDef = data.buildings[building_type]
	return "Base T%d (%s)" % [d.base_tier, d.name] if d.base_tier >= 2 else d.name


## A base tier gate shows up as the building that raises the base (the bot
## builds it, the UI names it "Base T2").
func _need_base_tier(player: int, need: int, missing: Array[String]) -> void:
	if need <= 1 or base_tier(player) >= need:
		return
	var up := base_upgrade_type(player, need)
	if not up.is_empty() and not missing.has(up):
		missing.append(up)


## Building ids a mutation `requires` that the player does not own finished
## (tier gates such as the Beetle Pen for T3 mutations).
func mutation_missing(player: int, m: GameData.MutationDef) -> Array[String]:
	var missing: Array[String] = []
	for req in m.requires:
		if data.buildings.has(req) and not _has_finished_building(player, req):
			missing.append(req)
	_need_base_tier(player, m.requires_base_tier, missing)
	return missing


## True when `player` owns `type_id` finished, or a later level of it (a
## base upgraded in place, or regrowing, still counts as the base it grew from).
func _has_finished_building(player: int, type_id: String) -> bool:
	for e in _entities:
		if not e.alive or e.kind != Entity.Kind.BUILDING or e.owner != player:
			continue
		var d: GameData.BuildingDef = data.buildings[e.type_id]
		if e.constructing:
			# A base regrowing in place still is the level it grows from.
			if e.upgrade_hp > 0 and not d.upgrades_from.is_empty():
				d = data.buildings[d.upgrades_from]
			else:
				continue
		if d.id == type_id:
			return true
		while not d.upgrades_from.is_empty():
			if d.upgrades_from == type_id:
				return true
			d = data.buildings[d.upgrades_from]
	return false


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


# --- Day and night ---

## "day", "dusk", "night" or "dawn" ("day" when the clock is off).
func day_phase() -> String:
	return day_night.phase_name()


## 0..1 through the day/night cycle, 0 = sunrise (display only).
func day_progress() -> float:
	return day_night.progress()


## HUD clock / lighting snapshot: {enabled, frozen, phase, icon ("sun",
## "sunset", "moon", "sunrise"), is_night, progress, phase_progress,
## daylight 0..1, seconds_to_next_phase, next_phase}. Display only.
func day_night_indicator() -> Dictionary:
	return day_night.indicator()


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


# --- Fog of war (vision.gd, docs/FOG.md) ---

## Match fog settings: {"mode": "normal"|"explored"|"off", "allow_reveal",
## "shared_vision", "reveal_map"}. Match setup, sandbox and editor only;
## during a match the reveal changes through Command.set_fog.
func configure_fog(settings: Dictionary) -> void:
	var s := {"allow_reveal": vision.allow_reveal, "shared_vision": vision.shared_vision,
		"reveal_map": vision.reveal_map}
	s.merge(settings, true)
	vision.configure(s)


## Whether `player` sees the ground at fixed-point `pos`.
func is_visible(player: int, pos: Vector2i) -> bool:
	return vision.is_visible(player, pos)


## Vision.UNEXPLORED, EXPLORED or VISIBLE for a vision cell.
func visibility(player: int, cell: Vector2i) -> int:
	return vision.visibility(player, cell)


## Whether `player` sees entity `e` (and so may target it).
func can_see(player: int, e: Entity) -> bool:
	return vision.can_see(player, e)


## This tick's unit_spotted / unit_lost events.
func vision_events() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for ev in events:
		if ev["type"] == "unit_spotted" or ev["type"] == "unit_lost":
			out.append(ev)
	return out


func _remove_dead() -> void:
	# Most ticks nobody died: a read-only scan instead of rebuilding the array.
	var any_dead := false
	for e in _entities:
		if not e.alive:
			any_dead = true
			break
	if not any_dead:
		return
	var kept: Array[Entity] = []
	for e in _entities:
		if e.alive:
			kept.append(e)
		else:
			_by_id.erase(e.id)
			defense.forget(e.id)
			if e.kind == Entity.Kind.BUILDING:
				_building_count[e.owner] = _building_count.get(e.owner, 0) - 1
			if e.kind != Entity.Kind.UNIT:
				if e.blocks_pathing:
					nav.block_shape(e.position, e.radius, e.half_extents, -1)
					nav.opened(e.position, e.radius, e.half_extents)
				_static_dirty = true
				_wake_all = true
			elif e.nav_blocked:
				nav.block_circle(e.position, e.radius, -1)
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

const RALLY_KINDS := {"move": Entity.Order.MOVE, "follow": Entity.Order.MOVE,
	"attack": Entity.Order.ATTACK_MOVE, "gather": Entity.Order.GATHER}


# --- Unit behaviour ---

# --- Movement ---
#
# Per tick, in entity-id order, every unit that wants to move calls
# _move_toward: it follows its ground path (pathfinder.gd), brakes into the
# goal, turns at its turn rate (slowing while facing away), accelerates
# toward the desired velocity, steers softly away from other moving units,
# and slides along footprints and shores. After all units acted,
# _resolve_collisions pushes every overlapping pair apart, each layer
# (ground, air, burrowed) on its own: the displacement is split by weight
# (data mass x state: idle < moving < busy), so movers shove idle friendlies
# aside while attacking or harvesting units hold their ground; a unit that
# cannot move (terrain, footprint) hands its share to the other. Workers
# walking a gather route pass through other units (SC2 mineral walk) but are
# solid while harvesting at their slot or waiting for one.


func _rebuild_indices() -> void:
	_ensure_static_index()
	var owners := players.size() + 1
	_owner_has.resize(owners)
	_owner_lo.resize(owners)
	_owner_hi.resize(owners)
	_owner_has.fill(false)
	for e in _entities:
		if not e.alive:
			continue
		if e.kind == Entity.Kind.UNIT:
			e.solid = _collides(e)
			e.cur_layer = _layer_of(e)
		if e.kind == Entity.Kind.RESOURCE or e.hidden:
			continue
		var o := e.owner + 1
		if o < 0 or o >= owners:
			continue
		var p := e.position
		if not _owner_has[o]:
			_owner_has[o] = true
			_owner_lo[o] = p
			_owner_hi[o] = p
		else:
			_owner_lo[o] = Vector2i(mini(_owner_lo[o].x, p.x), mini(_owner_lo[o].y, p.y))
			_owner_hi[o] = Vector2i(maxi(_owner_hi[o].x, p.x), maxi(_owner_hi[o].y, p.y))
		_max_target_radius = maxi(_max_target_radius, e.radius)
	_enemy_has.resize(owners)
	_enemy_lo.resize(owners)
	_enemy_hi.resize(owners)
	for o in owners:
		_enemy_has[o] = false
		for q in owners:
			if q == o or not _owner_has[q] or allied(q - 1, o - 1):
				continue
			if not _enemy_has[o]:
				_enemy_has[o] = true
				_enemy_lo[o] = _owner_lo[q]
				_enemy_hi[o] = _owner_hi[q]
			else:
				_enemy_lo[o] = Vector2i(mini(_enemy_lo[o].x, _owner_lo[q].x), mini(_enemy_lo[o].y, _owner_lo[q].y))
				_enemy_hi[o] = Vector2i(maxi(_enemy_hi[o].x, _owner_hi[q].x), maxi(_enemy_hi[o].y, _owner_hi[q].y))


func _ensure_static_index() -> void:
	if not _static_dirty:
		return
	_static_idx.clear()
	for e in _entities:
		# Statics with blocks_pathing false (neutral caches) are walked over,
		# so they are not solid to units either.
		if e.alive and e.kind != Entity.Kind.UNIT and e.blocks_pathing:
			_static_idx.insert_area(e, e.radius + _max_unit_radius + INDEX_PAD)
	_static_dirty = false


## Built on the first target scan of a tick: armies that are only walking
## never pay for it.
func _ensure_target_index() -> void:
	if _target_idx_tick == tick:
		return
	_target_idx_tick = tick
	_target_idx.clear()
	_btarget_idx.clear()
	for e in _entities:
		if e.alive and not e.hidden:
			if e.kind == Entity.Kind.UNIT:
				_target_idx.insert(e, e.owner + 2)
			elif e.kind == Entity.Kind.BUILDING:
				_btarget_idx.insert(e, e.owner + 2)
	_max_building_radius = _btarget_idx.max_radius


func _add_obstacle(e: Entity) -> void:
	if e.blocks_pathing:
		nav.block_shape(e.position, e.radius, e.half_extents, 1)
	_static_dirty = true
	_wake_all = true


## Takes part in unit-unit collision: everything visible, except workers
## walking a gather route (they stand solid while harvesting or waiting).
func _collides(u: Entity) -> bool:
	if u.hidden:
		return false
	if u.order == Entity.Order.GATHER:
		return u.gather_phase == Entity.GatherPhase.HARVEST or u.gather_slot == SLOT_WAITING
	return true


## Collision layer right now: burrowed units leave the ground layer.
static func _layer_of(u: Entity) -> int:
	return CollisionDef.LAYER_BURROWED if u.burrowed else u.layer


# --- Shapes: circles (units, resources) and rectangles (buildings) ---

static func _rect_dist(c: Vector2i, half: Vector2i, p: Vector2i) -> int:
	var dx := maxi(absi(p.x - c.x) - half.x, 0)
	var dy := maxi(absi(p.y - c.y) - half.y, 0)
	return Fixed.isqrt(dx * dx + dy * dy)


## Distance from `p` to e's solid shape (0 inside it).
static func _surface_dist(e: Entity, p: Vector2i) -> int:
	if e.half_extents == Vector2i.ZERO:
		return maxi(0, Fixed.dist(p, e.position) - e.radius)
	return _rect_dist(e.position, e.half_extents, p)


## Displacement that moves a circle (p, r) clear of e's shape, or zero.
## Rounded up so the result is really clear. `salt` picks a fixed direction
## when p is exactly on e's centre.
static func _push_out(e: Entity, p: Vector2i, r: int, salt: int) -> Vector2i:
	var c := e.position
	var h := e.half_extents
	if h == Vector2i.ZERO:
		var off := p - c
		var reach := r + e.radius
		var dd := off.x * off.x + off.y * off.y
		if dd >= reach * reach:
			return Vector2i.ZERO
		var d := Fixed.isqrt(dd)
		var k := reach - d
		if d == 0:
			off = _tiebreak_dir(salt, e.id)
			d = Fixed.TRIG_ONE
		return Vector2i((off.x * k + (d - 1) * signi(off.x)) / d, (off.y * k + (d - 1) * signi(off.y)) / d)
	var lx := p.x - c.x
	var ly := p.y - c.y
	var ax := absi(lx)
	var ay := absi(ly)
	if ax >= h.x + r or ay >= h.y + r:
		return Vector2i.ZERO
	var sx := 1 if lx > 0 or lx == 0 and (salt & 1) == 0 else -1
	var sy := 1 if ly > 0 or ly == 0 and (salt & 2) == 0 else -1
	if ax <= h.x and ay <= h.y:
		# Centre inside: out through the nearer side.
		var px := h.x + r - ax
		var py := h.y + r - ay
		return Vector2i(sx * px, 0) if px <= py else Vector2i(0, sy * py)
	if ax <= h.x:
		return Vector2i(0, sy * (h.y + r - ay))
	if ay <= h.y:
		return Vector2i(sx * (h.x + r - ax), 0)
	# Near a corner: away from the corner point.
	var q := Vector2i(c.x + sx * h.x, c.y + sy * h.y)
	var off2 := p - q
	var dd2 := off2.x * off2.x + off2.y * off2.y
	if dd2 >= r * r:
		return Vector2i.ZERO
	var d2 := Fixed.isqrt(dd2)
	var k2 := r - d2
	return Vector2i((off2.x * k2 + (d2 - 1) * signi(off2.x)) / d2, (off2.y * k2 + (d2 - 1) * signi(off2.y)) / d2)


## The point `gap` outside e's shape nearest to `p` (where a unit of radius
## gap stands to touch it).
static func _approach_point(e: Entity, p: Vector2i, gap: int) -> Vector2i:
	var c := e.position
	var h := e.half_extents
	if h == Vector2i.ZERO:
		var off := p - c
		var d := Fixed.isqrt(off.x * off.x + off.y * off.y)
		if d == 0:
			off = Vector2i(0, 1)
			d = 1
		var r := e.radius + gap
		return c + Vector2i(off.x * r / d, off.y * r / d)
	var q := Vector2i(clampi(p.x, c.x - h.x, c.x + h.x), clampi(p.y, c.y - h.y, c.y + h.y))
	if q != p:
		var o := p - q
		var od := Fixed.isqrt(o.x * o.x + o.y * o.y)
		return q + Vector2i(o.x * gap / od, o.y * gap / od)
	var lx := p.x - c.x
	var ly := p.y - c.y
	if h.x - absi(lx) <= h.y - absi(ly):
		return Vector2i(c.x + (1 if lx >= 0 else -1) * (h.x + gap), p.y)
	return Vector2i(p.x, c.y + (1 if ly >= 0 else -1) * (h.y + gap))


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
## With `foot` (a building or resource), the goal is its shape: the unit
## walks to the nearest point of it and stops with its edge `stop_dist` from
## it. Returns MOVING, ARRIVED, or BLOCKED (no progress for STALL_GIVE_UP
## ticks, or a dead-end short of an unreachable goal).
func _move_toward(u: Entity, goal: Vector2i, stop_dist: int = 0, foot: Entity = null) -> int:
	u.moved_tick = tick
	var pos := u.position
	var max_s := u.speed
	if u.speed_cap > 0 and u.speed_cap < max_s:
		max_s = u.speed_cap
	if max_s <= 0 or u.encircled and encircle.pinned(u):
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
		aim = _waypoint(u, goal, foot)
		if _wp_short:
			u.velocity = Vector2i.ZERO
			return BLOCKED
	if foot != null:
		if _wp_final:
			# Stand just touching (2 units inside, walked out next pass).
			aim = _approach_point(foot, pos, u.radius + stop_dist - 2)
		stop_dist = 0
	var to := aim - pos
	var d := Fixed.isqrt(to.x * to.x + to.y * to.y)
	# Distance left to the goal; only exact on the final leg (where it is
	# used), elsewhere "at least d" is enough.
	var goal_d := d if _wp_final else d + stop_dist + 1
	if goal_d <= stop_dist:
		u.velocity = Vector2i.ZERO
		return ARRIVED
	# Progress bookkeeping: stalls trigger re-planning, crowd arrival, give
	# up. Progress is getting closer to the current waypoint; reaching one
	# resets it (see _waypoint), so detours on a path count as progress.
	if u.best_dist == 0:
		u.best_dist = d
	elif d < u.best_dist - maxi(1, max_s / 8):
		u.best_dist = d
		u.stall_ticks = 0
	else:
		u.stall_ticks += 1
		if u.stall_ticks == STALL_REPLAN:
			u.path_version = -1
		if u.stall_ticks == STALL_GIVE_UP:
			_path_failed(u, "no progress for %d s" % (STALL_GIVE_UP / TICK_RATE), goal)
		if u.stall_ticks >= STALL_GIVE_UP:
			return BLOCKED
	if u.move_group >= 0 and _arrived_groups.has(u.move_group) \
			and (u.stall_ticks >= STALL_ARRIVE and u.stall_ticks % 8 == 0 \
			or _wp_final and goal_d <= _crowd_radius(u)) and _touches_arrived_groupmate(u):
		u.velocity = Vector2i.ZERO
		return ARRIVED
	# Desired speed: brake on the final leg unless a queued move follows.
	var want := max_s
	if _wp_final and not _continues_moving(u):
		want = mini(want, Fixed.isqrt(2 * u.accel * (goal_d - stop_dist)))
	var err := 0
	if d > 0:
		# Already facing the way (within ~0.5 degrees): skip the atan2.
		var fc := Fixed.cos_of(u.facing)
		var fs := Fixed.sin_of(u.facing)
		var dot := fc * to.x + fs * to.y
		var cr := fc * to.y - fs * to.x
		if dot <= 0 or absi(cr) * 128 > dot:
			err = _turn_toward(u, Fixed.atan2i(to.y, to.x))
	# Slow down while facing away, but keep creeping (a quarter of speed) so
	# a unit can step back the very tick after an attack (stutter step).
	want = maxi(want * Fixed.cos_of(err) / Fixed.TRIG_ONE, want / 4) if err < Fixed.ANGLE_QUARTER else want / 4
	var vd := Vector2i.ZERO
	if d > 0:
		vd = Vector2i(to.x * want / d, to.y * want / d)
	if u.sep_tick == tick - 1:
		vd += u.sep_push
	var esc := to
	if u.stall_ticks >= STALL_ARRIVE and d > 0 and u.encircle_mask != 0 and not u.air:
		# Stuck against an enemy ring: head for the nearest open sector, or
		# stop trying when there is none (no sliding along the ring).
		esc = encircle.escape_dir(u, to)
		if esc == Vector2i.ZERO:
			u.velocity = Vector2i.ZERO
			return BLOCKED
		if esc != to:
			vd = Vector2i(esc.x * max_s / d, esc.y * max_s / d)
	if u.stall_ticks >= STALL_ARRIVE and d > 0 and esc == to:
		# Stuck behind something: mostly sideways (full speed across, a
		# quarter ahead), switching sides every 8 ticks, to get around it.
		var side := 1 if ((u.id + u.stall_ticks / 8) & 1) == 0 else -1
		vd = Vector2i(to.x * (max_s / 4) / d, to.y * (max_s / 4) / d) \
			+ Vector2i(-to.y * side * max_s / d, to.x * side * max_s / d)
	var dv := vd - u.velocity
	var acc := u.accel
	if dv.x * dv.x + dv.y * dv.y > acc * acc:
		var dvl := _len(dv)
		dv = Vector2i(dv.x * acc / dvl, dv.y * acc / dvl)
	var v := u.velocity + dv
	var v2 := v.x * v.x + v.y * v.y
	if v2 > max_s * max_s:
		var vl := _len(v)
		v = Vector2i(v.x * max_s / vl, v.y * max_s / vl)
		v2 = v.x * v.x + v.y * v.y
	u.velocity = v
	var next := pos + v
	var status := MOVING
	var rest := goal_d - stop_dist
	if _wp_final and v2 > 0 and rest * rest <= v2:
		# Land exactly: on the point, or just inside stop_dist (attack range).
		if stop_dist == 0:
			next = aim
		else:
			var m := mini(d, goal_d - stop_dist + 2)
			next = pos + Vector2i(to.x * m / d, to.y * m / d)
		status = ARRIVED
	if not u.air:
		next = move_step.advance(u, pos, next, foot.id if foot != null else -1)
	u.position = next
	if status == ARRIVED and stop_dist == 0 and next != aim:
		status = MOVING
	if status == ARRIVED and not _continues_moving(u):
		u.velocity = Vector2i.ZERO
	return status


## Next point to steer at, maintaining u.path. Sets _wp_final when steering
## at the goal itself, _wp_short when the path dead-ends before an
## unreachable goal (MOVE gives up there; approaches keep pushing at it).
func _waypoint(u: Entity, goal: Vector2i, foot: Entity) -> Vector2i:
	var need_plan := u.path_version < 0
	if not need_plan and u.path_goal != goal:
		var drift := _dist(u.path_goal, goal)
		if foot == null and u.path_complete and drift <= REPLAN_DRIFT and not u.path.is_empty():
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
		if foot != null:
			# Plan to just outside the footprint's near side, not into it.
			plan_goal = _approach_point(foot, u.position, u.radius + nav.cell)
		var res: Variant = nav.plan(u.position, plan_goal)
		if res == null:
			# Over this tick's planning budget: head straight for now.
			_wp_final = true
			return goal
		u.path = res["points"]
		u.path_index = 0
		u.best_dist = 0
		u.path_goal = goal
		u.path_version = nav.version
		u.path_complete = res["complete"] and foot == null
	var n := u.path.size()
	if n == 0 or u.path_index >= n:
		# No reachable point at all, or past the end: the last stretch to a
		# footprint goes straight at it (path_index == n marks that leg).
		_wp_final = true
		_wp_short = foot == null and n == 0
		return goal
	var at := u.path_index
	var p := u.position
	while u.path_index < n - 1:
		var w: Vector2i = u.path[u.path_index]
		var wx := w.x - p.x
		var wy := w.y - p.y
		if wx * wx + wy * wy > WAYPOINT_REACH * WAYPOINT_REACH:
			break
		u.path_index += 1
	# Cheap periodic shortcut when pushed off the line or the path bends.
	if u.path_index < n - 1 and (tick + u.id) % 32 == 0 and nav.has_budget() \
			and nav.los(u.position, u.path[u.path_index + 1]):
		u.path_index += 1
	if u.path_index != at:
		u.best_dist = 0
		u.stall_ticks = 0
	if u.path_index < n - 1:
		_wp_final = false
		return u.path[u.path_index]
	if u.path_complete:
		_wp_final = true
		return goal
	# Last point of a path that ends short of the goal.
	var last := u.path[n - 1]
	if foot != null and _d2(u.position, last) <= WAYPOINT_REACH * WAYPOINT_REACH:
		u.path_index = n
		u.best_dist = 0
		_wp_final = true
		return goal
	if foot == null and _d2(u.position, last) <= WAYPOINT_REACH * WAYPOINT_REACH / 4:
		# The planner stops short of goals inside a footprint's clearance
		# band (a builder's slot, a spot hugging a wall). If the unit fits
		# at the goal and it is close, finish the stretch straight.
		if _d2(last, goal) <= 4 * nav.cell * nav.cell and _point_open(goal, u.radius):
			u.path_index = n
			u.best_dist = 0
			_wp_final = true
			return goal
		_wp_short = true
		return last
	_wp_final = foot == null
	return last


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


## Looks in the last collision pass's grid (cells cover a full contact
## distance, so the 3x3 block around the unit is enough).
func _touches_arrived_groupmate(u: Entity) -> bool:
	if _ckeys.is_empty():
		return false
	var p := u.position
	var cx := _fdiv(p.x - _gx0, _gc)
	var cy := _fdiv(p.y - _gy0, _gc)
	var layer := u.cur_layer
	for y in range(cy - 1, cy + 2):
		if y < 0 or y >= _gh:
			continue
		for x in range(cx - 1, cx + 2):
			if x < 0 or x >= _gw:
				continue
			var c := (layer * _gh + y) * _gw + x
			var k := _ckeys.bsearch(c << 20)
			var end := _ckeys.bsearch((c + 1) << 20)
			while k < end:
				var n: Entity = _cu[_ckeys[k] & 0xFFFFF]
				k += 1
				if n == u or not n.alive or n.arrived_group != u.move_group or n.order != Entity.Order.IDLE:
					continue
				var reach := u.radius + n.radius + SEP_MARGIN
				if _d2(p, n.position) <= reach * reach:
					return true
	return false


static func _fdiv(a: int, b: int) -> int:
	return a / b if a >= 0 else -((-a + b - 1) / b)


## A fixed, id-derived direction for exactly stacked units (scale TRIG_ONE).
static func _tiebreak_dir(a: int, b: int) -> Vector2i:
	var ang := (a * 1237 + b * 2903) & (Fixed.ANGLE_FULL - 1)
	return Vector2i(Fixed.cos_of(ang), Fixed.sin_of(ang))


## Keeps a ground step out of building/resource footprints (except
## `ignore_id`, the one the unit is walking up to): the step is projected
## onto the footprint's surface, so the unit slides along walls. A unit
## already inside (footprint placed on top of it) may only move outward;
## _walk_out takes it the rest of the way.
func _collide_static(u: Entity, from: Vector2i, to: Vector2i, ignore_id: int) -> Vector2i:
	return _collide_static_r(u.radius, u.id, from, to, ignore_id)


func _collide_static_r(r: int, salt: int, from: Vector2i, to: Vector2i, ignore_id: int) -> Vector2i:
	var near: Variant = _static_idx.at(to)
	if near == null:
		return to
	for b: Entity in near:
		if not b.alive or b.id == ignore_id:
			continue
		var push := _push_out(b, to, r, salt)
		if push == Vector2i.ZERO:
			continue
		if _push_out(b, from, r, salt) != Vector2i.ZERO:
			return to if _surface_dist(b, to) >= _surface_dist(b, from) else from
		to += push
	return to


## Ground units do not enter impassable cells: try the full step, then each
## axis alone (sliding along a shore), else stay put. Air never calls this.
func _terrain_step(from: Vector2i, to: Vector2i) -> Vector2i:
	if _passable.is_empty():
		return to
	if to.x >= 0 and to.y >= 0:
		var cx := to.x / _cell
		var cy := to.y / _cell
		if cx < _grid_w and cy < _grid_h and _passable[cy * _grid_w + cx] == 1:
			return to
	var slide_x := Vector2i(to.x, from.y)
	if slide_x != from and ground_passable(slide_x):
		return slide_x
	var slide_y := Vector2i(from.x, to.y)
	if slide_y != from and ground_passable(slide_y):
		return slide_y
	return from


func _is_moving(u: Entity) -> bool:
	return u.moved_tick == tick and u.velocity != Vector2i.ZERO


func _is_idle(u: Entity) -> bool:
	return u.order == Entity.Order.IDLE and not _is_moving(u) \
		or u.order == Entity.Order.GATHER and u.gather_slot == SLOT_WAITING


## Push weight: data mass times state (idle < moving < busy).
func _push_weight(u: Entity) -> int:
	if not u.pushable:
		return UNPUSHABLE
	if _is_moving(u):
		return u.mass * WEIGHT_MOVING
	if _is_idle(u):
		return u.mass * WEIGHT_IDLE
	return u.mass * WEIGHT_BUSY


## Separates overlapping units and walks ground units out of footprints.
##
## Solid units are packed into arrays and bucketed by (layer, cell) with one
## sort of packed keys; cells are at least one contact distance wide, so
## each unit only meets its own cell and the four "forward" neighbour cells
## (E, SW, S, SE) and every pair is visited exactly once. Positions are
## updated in place (Gauss-Seidel), in sorted order, which is deterministic.
## Units that neither moved nor were pushed since their last check sleep:
## a pair of sleepers is skipped.
func _resolve_collisions() -> void:
	# Everyone asleep (nothing moved or was pushed): nothing can overlap
	# that did not overlap before, so the whole pass is skipped.
	if not _wake_all:
		var any := false
		for u in _entities:
			if u.kind == Entity.Kind.UNIT and u.position != u.last_pos and u.alive:
				any = true
				break
		if not any:
			return
	_cu.clear()
	var n := 0
	var max_r := 0
	var lo_x := 1 << 60
	var lo_y := 1 << 60
	var hi_x := -(1 << 60)
	var hi_y := -(1 << 60)
	_cx.resize(_entities.size())
	_cy.resize(_entities.size())
	_cr.resize(_entities.size())
	_cl.resize(_entities.size())
	_csleep.resize(_entities.size())
	_cown.resize(_entities.size())
	_cspd.resize(_entities.size())
	_cvx.resize(_entities.size())
	_cvy.resize(_entities.size())
	_cflag.resize(_entities.size())
	_csx.resize(_entities.size())
	_csy.resize(_entities.size())
	_cw.resize(_entities.size())
	_cmass.resize(_entities.size())
	_cag.resize(_entities.size())
	_cmg.resize(_entities.size())
	_crange.resize(6)
	_cawake.resize(_entities.size())
	for u in _entities:
		if u.kind != Entity.Kind.UNIT or not u.alive:
			continue
		u.solid = _collides(u)
		u.cur_layer = _layer_of(u)
		var p := u.position
		var asleep := p == u.last_pos and not _wake_all
		if not u.solid:
			if not asleep and not u.air and not u.hidden:
				_walk_out(u)
			if u.position == p:
				u.last_pos = p
			continue
		_cu.append(u)
		_cx[n] = p.x
		_cy[n] = p.y
		_cr[n] = u.radius
		_cl[n] = u.cur_layer
		_csleep[n] = 1 if asleep else 0
		_cawake[n] = 0 if asleep else 1
		_cown[n] = u.owner
		_cspd[n] = u.speed
		_cvx[n] = u.velocity.x
		_cvy[n] = u.velocity.y

		# Inlined _is_moving / _is_idle / _push_weight (runs for every unit).
		var v := u.velocity
		var moving := u.moved_tick == tick and (v.x != 0 or v.y != 0)
		var order := u.order
		var idle := order == Entity.Order.IDLE and not moving \
			or order == Entity.Order.GATHER and u.gather_slot == SLOT_WAITING
		_cflag[n] = (1 if moving else 0) | (2 if idle else 0)
		# Units on hold position hold it (SC2), and so do workers constructing
		# from their slot: nobody pushes them, passers-by go around.
		var planted := order == Entity.Order.HOLD or order == Entity.Order.BUILD and u.build_joined \
			or not moving and (order == Entity.Order.SURROUND or order == Entity.Order.HOLD_RING)
		var mass := u.mass if u.pushable and not planted else UNPUSHABLE
		_cmass[n] = mass
		_cw[n] = UNPUSHABLE if mass == UNPUSHABLE else mass * (WEIGHT_MOVING if moving else (WEIGHT_IDLE if idle else WEIGHT_BUSY))
		_cag[n] = u.arrived_group
		_cmg[n] = u.move_group
		_csx[n] = 0
		_csy[n] = 0
		max_r = maxi(max_r, u.radius)
		lo_x = mini(lo_x, p.x)
		lo_y = mini(lo_y, p.y)
		hi_x = maxi(hi_x, p.x)
		hi_y = maxi(hi_y, p.y)
		n += 1
	_wake_all = false
	_ckeys.resize(n)
	if n == 0:
		return
	_cx0 = _cx.slice(0, n)
	_cy0 = _cy.slice(0, n)
	# Grid over the units' bounding box; cells a full contact distance wide.
	_gc = maxi(2 * max_r + SEP_MARGIN, Fixed.SCALE / 2)
	while (hi_x - lo_x) / _gc * ((hi_y - lo_y) / _gc) > 1 << 20:
		_gc *= 2
	_gx0 = lo_x
	_gy0 = lo_y
	_gw = (hi_x - lo_x) / _gc + 1
	_gh = (hi_y - lo_y) / _gc + 1
	for i in n:
		var cx := (_cx[i] - lo_x) / _gc
		var cy := (_cy[i] - lo_y) / _gc
		_ckeys[i] = (((_cl[i] * _gh + cy) * _gw + cx) << 20) | i
	_ckeys.sort()
	var keys := _ckeys
	var rng := _crange
	var awake := _cawake
	var cur_cell := -1
	for k in n:
		var key := keys[k]
		var i := key & 0xFFFFF
		# Sleepers never look; awake units look at their whole 3x3 block.
		# A pair of awake units is handled by the lower index, a sleeper by
		# the awake unit next to it, so every pair is visited once.
		if awake[i] == 0:
			continue
		var c := key >> 20
		if c != cur_cell:
			# Three rows of the block, each a contiguous key range (found
			# once per cell by binary search on the sorted keys).
			cur_cell = c
			var cx := c % _gw
			var cy := (c / _gw) % _gh
			var left := 1 if cx > 0 else 0
			var right := 2 if cx + 1 < _gw else 1
			for row in 3:
				var y := cy - 1 + row
				if y < 0 or y >= _gh:
					rng[row * 2] = 0
					rng[row * 2 + 1] = 0
				else:
					var mid := c + (row - 1) * _gw
					rng[row * 2] = keys.bsearch((mid - left) << 20)
					rng[row * 2 + 1] = keys.bsearch((mid + right) << 20)
		var ri := _cr[i]
		for q in range(0, 6, 2):
			var t := rng[q]
			var t_end := rng[q + 1]
			while t < t_end:
				var j := keys[t] & 0xFFFFF
				t += 1
				if j == i or awake[j] == 1 and j < i:
					continue
				var reach := ri + _cr[j]
				var soft := reach + SEP_MARGIN
				var ox := _cx[i] - _cx[j]
				if ox >= soft or ox <= -soft:
					continue
				var oy := _cy[i] - _cy[j]
				if oy >= soft or oy <= -soft:
					continue
				var dd := ox * ox + oy * oy
				if dd < soft * soft:
					_pair(i, j, ox, oy, dd, reach, soft)
	# Write back, walk out of footprints, and decide who sleeps next tick.
	for i in n:
		var u := _cu[i]
		u.position = Vector2i(_cx[i], _cy[i])
		if _cflag[i] & 4:
			u.sep_push = Vector2i(_csx[i], _csy[i])
			u.sep_tick = tick
		if not u.air and (_csleep[i] == 0 or u.position.x != _cx0[i] or u.position.y != _cy0[i]):
			_walk_out(u)
		# Only a check that changed nothing lets the unit sleep; if it was
		# pushed it looks again next tick.
		if u.position.x == _cx0[i] and u.position.y == _cy0[i]:
			u.last_pos = u.position


## One pair within the soft margin: avoidance push, and push-out when
## they overlap. (ox, oy) points from j to i.
func _pair(i: int, j: int, ox: int, oy: int, dd: int, reach: int, soft: int) -> void:
	var off := Vector2i(ox, oy)
	var root := Fixed.isqrt(dd)
	var d := root
	if d == 0:
		var a := _cu[i].id
		var b := _cu[j].id
		off = _tiebreak_dir(mini(a, b), maxi(a, b))
		if a > b:
			off = -off
		d = Fixed.TRIG_ONE
	# Soft avoidance for next tick's steering (see _avoid_c).
	var depth := soft - root
	if not (_cown[j] == _cown[i] and _cflag[j] & 2):
		_avoid_c(i, j, off.x, off.y, d, depth, soft)
	if not (_cown[i] == _cown[j] and _cflag[i] & 2):
		_avoid_c(j, i, -off.x, -off.y, d, depth, soft)
	_csleep[i] = 0
	_csleep[j] = 0
	if root >= reach:
		return
	# +1: integer rounding must never leave a sliver of overlap.
	var overlap := reach - root + 1
	if _cown[i] != _cown[j] and RingContact.applies(self, i, j):
		RingContact.resolve(self, i, j, off, d, overlap)
		return
	if _cflag[i] & 1 or _cflag[j] & 1:
		# Someone is walking: soft separation so crowds can compress through
		# chokes. The resolved share grows with depth (a quarter of a light
		# touch, all of it past 75%), and never less than what restores the
		# hard minimum of half the radii sum. Units at rest resolve fully, so
		# idle units settle with no overlap.
		var soft_push := overlap * (reach / 4 + overlap) / reach
		var hard_push := reach / 2 - root + 1
		overlap = clampi(maxi(soft_push, hard_push), 1, overlap)
	var wu := _cw[i]
	var wn := _cw[j]
	var same_owner := _cown[i] == _cown[j] or allied(_cown[i], _cown[j])
	# Enemies shove by raw mass only (no "make way"), and arrived
	# groupmates are bumped, not bulldozed, by the rest of the group.
	if not same_owner or _cag[i] >= 0 and _cag[i] == _cmg[j] or _cag[j] >= 0 and _cag[j] == _cmg[i]:
		wu = _cmass[i]
		wn = _cmass[j]
	if wu == UNPUSHABLE and wn == UNPUSHABLE:
		wu = 1
		wn = 1
	# The heavier unit is displaced less: u moves by wn / (wu + wn). An
	# unpushable side moves exactly zero (no rounding share).
	var mu := overlap * wn / (wu + wn)
	if wn == UNPUSHABLE:
		mu = overlap
	elif wu == UNPUSHABLE:
		mu = 0
	var mn := overlap - mu
	var want_u := Vector2i(off.x * mu / d, off.y * mu / d)
	var want_n := Vector2i(-off.x * mn / d, -off.y * mn / d)
	if same_owner:
		if _cflag[i] & 2 and _cflag[j] & 1:
			want_u += _aside_c(i, j, off, mu)
		elif _cflag[j] & 2 and _cflag[i] & 1:
			want_n += _aside_c(j, i, -off, mn)
	var got_u := _shove_c(i, want_u) if mu > 0 else Vector2i.ZERO
	var got_n := _shove_c(j, want_n) if mn > 0 else Vector2i.ZERO
	# Whoever is blocked (shore, wall) hands the rest to the other.
	if mn > 0 and got_n != want_n and _cmass[i] != UNPUSHABLE:
		_shove_c(i, got_n - want_n)
	elif mu > 0 and got_u != want_u and _cmass[j] != UNPUSHABLE:
		_shove_c(j, got_u - want_u)


## Soft avoidance for packed unit e, away from `other`: in proportion to how
## deep the margin is entered, plus a sidestep when walking into something
## that stands still. Gathered here, steered with next tick.
func _avoid_c(e: int, other: int, offx: int, offy: int, d: int, depth: int, soft: int) -> void:
	var spd := _cspd[e]
	var mag := spd * depth / soft
	var px := offx * mag / d
	var py := offy * mag / d
	var vx := _cvx[e]
	var vy := _cvy[e]
	if (vx != 0 or vy != 0) and not (_cflag[other] & 1) and vx * -offx + vy * -offy > 0:
		var half := spd / 2
		if offx * vy - offy * vx < 0:
			px += -offy * half / d
			py += offx * half / d
		else:
			px += offy * half / d
			py += -offx * half / d
	_csx[e] += px
	_csy[e] += py
	_cflag[e] |= 4


## Extra sideways nudge for an idle unit shoved by a moving one, so it steps
## out of the mover's lane instead of being bulldozed ahead of it.
## `rel` points from the mover to the idle unit.
## (Packed indices; the caller checked idle / moving / same owner.)
func _aside_c(idle: int, mover: int, rel: Vector2i, amount: int) -> Vector2i:
	var v := Vector2i(_cvx[mover], _cvy[mover])
	var vl := _len(v)
	if vl == 0:
		return Vector2i.ZERO
	var perp := Vector2i(-v.y, v.x)
	var side := rel.x * perp.x + rel.y * perp.y
	if side < 0 or side == 0 and (_cu[idle].id & 1) == 1:
		perp = -perp
	return Vector2i(perp.x * amount / vl, perp.y * amount / vl)


## Moves packed unit i by `by` as far as terrain and footprints allow;
## returns how far it actually moved.
func _shove_c(i: int, by: Vector2i) -> Vector2i:
	var from := Vector2i(_cx[i], _cy[i])
	var to := from + by
	var u := _cu[i]
	if not u.air:
		to = _terrain_step(from, _collide_static_r(u.radius, u.id, from, to, -1))
	_cx[i] = to.x
	_cy[i] = to.y
	return to - from


## Pushes a ground unit out of any footprint it overlaps: small overlaps at
## once, deep ones (a building placed on top) at twice its walking speed.
func _walk_out(u: Entity) -> void:
	var near: Variant = _static_idx.at(u.position)
	if near == null:
		return
	for b: Entity in near:
		if not b.alive:
			continue
		var push := _push_out(b, u.position, u.radius, u.id)
		if push == Vector2i.ZERO:
			continue
		var pen := _len(push)
		var step := maxi(u.speed * 2, Fixed.SCALE / 10)
		if pen > u.radius and pen > step:
			push = Vector2i(push.x * step / pen, push.y * step / pen)
		u.position = _terrain_step(u.position, u.position + push)


## Units whose data says blocks_pathing stamp their circle into the nav
## grid while standing idle, and lift it as soon as they move.
func _update_unit_nav_blocks() -> void:
	for u in _entities:
		if not u.blocks_pathing or u.kind != Entity.Kind.UNIT:
			continue
		var want := u.alive and not u.hidden and not u.air and u.order == Entity.Order.IDLE \
			and u.velocity == Vector2i.ZERO
		if want != u.nav_blocked:
			nav.block_circle(u.position, u.radius, 1 if want else -1)
			u.nav_blocked = want


# --- Free spots ---

# --- Harvest slots ---

# --- Group moves ---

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
	if sandbox and debug.is_passive(attacker.owner):
		return false
	# Units, and finished buildings with a weapon (towers, traps).
	var ad := data.attack_def(attacker.type_id)
	if ad == null:
		return false
	# Same owner never fights; neutral (-1) creeps fight players and players
	# fight creeps, like WC3 creep camps. Resources are never targets.
	return combat.can_damage(attacker.owner, ad, target) or force_attack.allows(attacker, target) \
		and combat.can_damage(attacker.owner, ad, target, true)


# --- Combat ---

## Rules live in combat.gd; these keep the unit-update call sites short.
func _engage(u: Entity) -> bool:
	# Exact shortcut: with no current target and no hostile owner within
	# reach, combat.engage can only return false without side effects. Idle
	# armies call this every tick, so skip the call chain.
	# Current sight, not base sight: at night some bugs see farther (day_night.gd).
	if u.attack_target < 0 and not _enemy_near(u, vision_range(u)):
		return false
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
	return handicapped(e.owner, abilities.max_hp(e))


## `hp` scaled by `owner`'s lobby handicap (integer, at least 1).
func handicapped(owner: int, hp: int) -> int:
	if owner < 0 or owner >= handicap.size() or handicap[owner] >= 100:
		return hp
	return maxi(1, hp * handicap[owner] / 100)


func _kill(t: Entity, killer_id: int) -> void:
	if sandbox and debug.spare(t):
		return
	t.alive = false
	t.hp = 0
	# Friendly kills (force attack) give no credit: no XP, bounty, loot or combo.
	var credited := force_attack.credit(killer_id, t)
	var friendly := credited != killer_id
	killer_id = credited
	if t.kind == Entity.Kind.BUILDING and _is_entrance(t):
		var partner := get_entity(t.linked_to)
		if partner != null:
			partner.linked_to = -1
			partner.tunnel_id = -1
	_event("died", {"id": t.id, "type_id": t.type_id, "kind": t.kind, "owner": t.owner,
		"killer": killer_id, "pos": t.position, "friendly_fire": friendly})


## The rules' win condition (win_conditions.gd).
func _check_victory() -> void:
	victory.check()


func _ever_had_building(p: int) -> bool:
	return _had_building.has(p)


# --- Burrow ---

func _apply_burrow(cmd: Command) -> void:
	var down := cmd.target_id == 1
	for u in _commandable_units(cmd):
		if u.air or not unit_has_tag(u, GameData.TAG_BURROW):
			_reject(cmd, "this unit cannot burrow")
			continue
		if u.burrowed == down:
			continue
		u.queue.clear()
		_clear_order(u)
		u.burrowed = down
		_event("burrowed" if down else "unburrowed", {"id": u.id})


# --- Tunnels ---

## Where a finished unit appears: the building's front edge, spread sideways
## by the seeded RNG so a batch does not stack on one spot.


func _can_afford(player: int, cost: Dictionary) -> bool:
	for k: String in cost:
		if players[player].get(k, 0) < cost[k]:
			return false
	return true


func _pay(player: int, cost: Dictionary) -> void:
	for k: String in cost:
		players[player][k] = players[player].get(k, 0) - cost[k]


# --- Moved to sim/world/ (entry points other code calls) ---

func _apply(cmd: Command) -> void: world_commands._apply(cmd)

func _approach(u: Entity, target: Entity) -> bool: return world_units._approach(u, target)

func _auto_link(e: Entity) -> void: world_tunnels._auto_link(e)

func _build_order_error(u: Entity, building_type: String, pos: Vector2i) -> String: return world_orders._build_order_error(u, building_type, pos)

func _can_build(u: Entity, building_type: String) -> bool: return world_orders._can_build(u, building_type)

func _chase(u: Entity, t: Entity, gap: int) -> void: world_units._chase(u, t, gap)

func _clear_order(u: Entity) -> void: world_orders._clear_order(u)

func _commandable_units(cmd: Command) -> Array[Entity]: return world_commands._commandable_units(cmd)

func _enemy_near(u: Entity, r: int) -> bool: return world_units._enemy_near(u, r)

func _exit_point(b: Entity, r: int = -1, air := false) -> Vector2i: return world_spots._exit_point(b, r, air)

func _give_order(cmd: Command, u: Entity, q: Entity.QueuedOrder) -> void: world_commands._give_order(cmd, u, q)

func _is_entrance(e: Entity) -> bool: return world_tunnels._is_entrance(e)

func _nearest_dropoff(u: Entity) -> Entity: return world_units._nearest_dropoff(u)

func _order_from(cmd: Command, u: Entity) -> Entity.QueuedOrder: return world_commands._order_from(cmd, u)

func _point_open(p: Vector2i, r: int) -> bool: return world_spots._point_open(p, r)

func _send_along_rally(u: Entity, b: Entity) -> void: world_orders._send_along_rally(u, b)

func _slot_count(node: Entity) -> int: return world_spots._slot_count(node)

func _start_next_queued(u: Entity) -> void: world_orders._start_next_queued(u)

func _start_order(u: Entity, q: Entity.QueuedOrder) -> bool: return world_orders._start_order(u, q)

func _step_unit(u: Entity, goal: Vector2i, ignore_id: int) -> void: world_units._step_unit(u, goal, ignore_id)

func _update_income(b: Entity) -> void: world_units._update_income(b)

func _update_production(b: Entity) -> void: world_units._update_production(b)

func _update_unit(u: Entity) -> void: world_units._update_unit(u)

func free_spot_for(type_id: String, p: Vector2i) -> Vector2i: return world_spots.free_spot_for(type_id, p)

func link_tunnels(a: Entity, b: Entity) -> void: world_tunnels.link_tunnels(a, b)

func target_candidates(u: Entity, r: int, out: Array) -> void: world_units.target_candidates(u, r, out)

func tunnel_in_transit(entrance: Entity) -> int: return world_tunnels.tunnel_in_transit(entrance)

func units_near(p: Vector2i, r: int, out: Array, owner: int = -999) -> void: world_units.units_near(p, r, out, owner)


## A unit gave up reaching `goal`: counted, remembered and sent as an event
## (path_failed) for the path overlay and the log.
func _path_failed(u: Entity, reason: String, goal: Vector2i) -> void:
	path_failed_count += 1
	last_path_fail[u.id] = reason
	_event("path_failed", {"id": u.id, "player": u.owner, "reason": reason, "pos": u.position, "goal": goal})
