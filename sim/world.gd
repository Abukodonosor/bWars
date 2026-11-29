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

## Per-system CPU time in microseconds, accumulated while prof_on (stress
## and bench tools only; play never turns it on). Indexed by PROF_*.
## Nested systems are exclusive: combat excludes the chasing it triggers
## (movement), movement excludes path planning.
enum { PROF_COMMANDS, PROF_PROJECTILES, PROF_INDEX, PROF_COMBAT, PROF_MOVEMENT, PROF_PATHING,
	PROF_ECONOMY, PROF_BUILDINGS, PROF_ABILITIES, PROF_SEPARATION, PROF_CLEANUP, PROF_COUNT }
const PROF_NAMES: Array[String] = ["commands", "projectiles", "index", "combat", "movement", "pathing",
	"economy", "buildings", "abilities", "separation", "cleanup"]
var prof_on := false
var prof := PackedInt64Array()
var _prof_in_move := false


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
	return missing


## Building ids a mutation `requires` that the player does not own finished
## (tier gates such as the Beetle Pen for T3 mutations).
func mutation_missing(player: int, m: GameData.MutationDef) -> Array[String]:
	var missing: Array[String] = []
	for req in m.requires:
		if data.buildings.has(req) and not _has_finished_building(player, req):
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
	if prof_on:
		_step_profiled()
		return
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


## step() with per-system timers (prof_on). Must do exactly what step() does.
func _step_profiled() -> void:
	if prof.size() != PROF_COUNT:
		prof.resize(PROF_COUNT)
		prof.fill(0)
	var t := Time.get_ticks_usec()
	_begin_tick_events()
	nav.begin_tick()
	for cmd in queue.pop_due(tick):
		_apply(cmd)
	if sandbox:
		debug.tick()
	t = _prof_lap(PROF_COMMANDS, t)
	combat.update_projectiles()
	t = _prof_lap(PROF_PROJECTILES, t)
	_rebuild_indices()
	t = _prof_lap(PROF_INDEX, t)
	for e in _entities.duplicate():
		if not e.alive:
			continue
		if e.kind == Entity.Kind.UNIT:
			var m0 := prof[PROF_MOVEMENT] + prof[PROF_PATHING]
			if e.order == Entity.Order.IDLE and not e.queue.is_empty():
				_start_next_queued(e)
			_update_unit(e)
			if e.moved_tick != tick:
				e.velocity = Vector2i.ZERO
			var cat := PROF_COMBAT
			match e.order:
				Entity.Order.CAST:
					cat = PROF_ABILITIES
				Entity.Order.GATHER, Entity.Order.MUTATE, Entity.Order.BUILD, Entity.Order.ENTER_TUNNEL:
					cat = PROF_ECONOMY
				Entity.Order.MOVE:
					cat = PROF_MOVEMENT
			var now := Time.get_ticks_usec()
			prof[cat] += now - t - (prof[PROF_MOVEMENT] + prof[PROF_PATHING] - m0)
			t = now
		else:
			if e.kind == Entity.Kind.BUILDING and not e.constructing:
				_update_production(e)
				_update_income(e)
				combat.update_building(e)
			elif e.kind == Entity.Kind.BUILDING:
				construction.update_site(e)
			t = _prof_lap(PROF_BUILDINGS, t)
	abilities.tick()
	metamorphosis.tick()
	t = _prof_lap(PROF_ABILITIES, t)
	_resolve_collisions()
	t = _prof_lap(PROF_SEPARATION, t)
	encircle.tick()
	_update_unit_nav_blocks()
	_remove_dead()
	if not sandbox:
		_check_victory()
	tick += 1
	_events_seen = events.size()
	_prof_lap(PROF_CLEANUP, t)


func _prof_lap(slot: int, since: int) -> int:
	var now := Time.get_ticks_usec()
	prof[slot] += now - since
	return now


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

func _apply(cmd: Command) -> void:
	# Commands come from clients, replays and the network: validate the
	# envelope before any handler indexes players[] (players[-1] would read
	# the last player's bank in GDScript) or loops over the ids.
	if cmd.player < 0 or cmd.player >= players.size():
		_reject(cmd, "unknown player")
		return
	if cmd.type < 0 or cmd.type >= Command.Type.size():
		_reject(cmd, "unknown command")
		return
	if cmd.unit_ids.size() > MAX_COMMAND_UNITS:
		_reject(cmd, "too many units in one command")
		return
	match cmd.type:
		Command.Type.DEBUG:
			if sandbox:
				debug.apply(cmd)
			else:
				_reject(cmd, "debug commands need sandbox mode")
		Command.Type.SET_RALLY, Command.Type.CLEAR_RALLY:
			_apply_rally(cmd)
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
		Command.Type.MUTATE:
			mutation_rules.apply_command(cmd)
		Command.Type.CANCEL_MUTATE:
			mutation_rules.apply_cancel(cmd)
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
		Command.Type.PICKUP:
			loot.apply_command(cmd)
		Command.Type.SET_FOG:
			if not vision.allow_reveal:
				_reject(cmd, "map reveal is not allowed in this match")
			else:
				vision.reveal_map = cmd.type_id == "reveal"
				_event("fog_changed", {"player": cmd.player, "reveal": vision.reveal_map})
		Command.Type.HIRE:
			heroes.apply_hire(cmd)
		_:
			if cmd.type == Command.Type.CAST and abilities.try_toggle(cmd):
				return
			var orders: Array = []
			for u in _commandable_units(cmd):
				var q := _order_from(cmd, u)
				if q == null:
					continue
				if cmd.queued and q.order == Entity.Order.PATROL and MicroOrders.extend_patrol(u, q.target_pos):
					continue
				orders.append([u, q])
			if cmd.type == Command.Type.MOVE or cmd.type == Command.Type.ATTACK_MOVE:
				_plan_formation(cmd, orders)
			for pair: Array in orders:
				_give_order(cmd, pair[0], pair[1])


## Shift appends to a busy unit's queue; otherwise the order replaces it.
func _give_order(cmd: Command, u: Entity, q: Entity.QueuedOrder) -> void:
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
	var seen := {}
	for id in cmd.unit_ids:
		# A repeated id would give the same unit two orders (and count twice
		# in a formation or a build crew).
		if seen.has(id):
			continue
		seen[id] = true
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
	if cmd.type == Command.Type.MOVE or cmd.type == Command.Type.ATTACK_MOVE or cmd.type == Command.Type.PATROL \
			or cmd.type == Command.Type.CAST:
		# A point off the map (minimap edge, out-of-map rally, a bad peer)
		# walks to the nearest point on it; far-off int32 targets would also
		# overflow target - position.
		q.target_pos = clamp_to_map(cmd.target_pos)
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
		Command.Type.HOLD:
			q.order = Entity.Order.HOLD
		Command.Type.SURROUND, Command.Type.HOLD_RING:
			q.order = Entity.Order.SURROUND if cmd.type == Command.Type.SURROUND else Entity.Order.HOLD_RING
			reason = surround.order_error(cmd.player, u, get_entity(cmd.target_id))
		Command.Type.ATTACK:
			q.order = Entity.Order.ATTACK
			var t := get_entity(cmd.target_id)
			if t != null and not is_hostile(cmd.player, t.owner):
				reason = "cannot attack a friendly target"
			elif not can_attack(u, t):
				reason = "cannot attack that"
			elif not vision.can_see(cmd.player, t):
				reason = "target is not visible"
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
				q.target_pos = PlacementRules.snap(self, u.owner, cmd.type_id, cmd.target_pos)
		_:
			reason = "unsupported command"
	if not reason.is_empty():
		_reject(cmd, reason)
		return null
	return q


const RALLY_KINDS := {"move": Entity.Order.MOVE, "follow": Entity.Order.MOVE,
	"attack": Entity.Order.ATTACK_MOVE, "gather": Entity.Order.GATHER}


func _apply_rally(cmd: Command) -> void:
	for id in cmd.unit_ids:
		var b := get_entity(id)
		if b == null or b.kind != Entity.Kind.BUILDING or b.owner != cmd.player:
			_reject(cmd, "rally needs your own building")
			continue
		if cmd.type == Command.Type.CLEAR_RALLY or not cmd.queued:
			b.rally_queue.clear()
		if cmd.type == Command.Type.CLEAR_RALLY:
			continue
		for p: Dictionary in cmd.rally:
			if b.rally_queue.size() >= Entity.MAX_QUEUE:
				_reject(cmd, "rally route full")
				break
			var kind := str(p.get("kind", "move"))
			if not RALLY_KINDS.has(kind):
				_reject(cmd, "unknown rally kind %s" % kind)
				continue
			var q := Entity.QueuedOrder.new()
			q.order = RALLY_KINDS[kind]
			# Rally points arrive in an untyped Dictionary from the client or
			# the network: a non-Vector2i would raise mid-tick, and an
			# off-map point would send every new unit off the map.
			var pos: Variant = p.get("pos", b.position)
			if typeof(pos) != TYPE_VECTOR2I:
				_reject(cmd, "bad rally point")
				continue
			q.target_pos = clamp_to_map(pos)
			q.target_id = int(p.get("target_id", -1)) if kind == "gather" or kind == "follow" else -1
			b.rally_queue.append(q)


## A unit that just came out of `b` (trained or mutated) takes the rally
## route as its orders: the first now, the rest queued. Follow points aim at
## the followed unit's current spot; gather points become moves for units
## that cannot gather there.
func _send_along_rally(u: Entity, b: Entity) -> void:
	if b == null or b.rally_queue.is_empty():
		return
	var started := false
	for rq in b.rally_queue:
		var q := Entity.QueuedOrder.new()
		q.order = rq.order
		q.target_pos = rq.target_pos
		q.target_id = rq.target_id
		if q.order == Entity.Order.MOVE and q.target_id >= 0:
			var t := get_entity(q.target_id)
			if t != null:
				q.target_pos = t.position
			q.target_id = -1
		elif q.order == Entity.Order.GATHER and not _gather_error(u, get_entity(q.target_id)).is_empty():
			q.order = Entity.Order.MOVE
			q.target_id = -1
		if not started:
			started = _start_order(u, q)
		elif u.queue.size() < Entity.MAX_QUEUE:
			u.queue.append(q)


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
			u.speed_cap = q.speed_cap
			u.move_group = q.group
			u.group_size = q.group_size
			u.arrived_group = -1
		Entity.Order.PATROL:
			MicroOrders.start_patrol(u, q.target_pos)
		Entity.Order.SURROUND, Entity.Order.HOLD_RING:
			return surround.start(u, q)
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
			var m := data.any_mutation(q.mutation_id)
			if b == null or b.constructing or m == null:
				return false
			u.order = Entity.Order.MUTATE
			u.target_id = b.id
			u.mutation_id = q.mutation_id
			u.mutation_aspect = q.mutation_aspect
			u.mutation_to = mutation_rules.result_type(u, m)
		Entity.Order.ATTACK:
			var t := get_entity(q.target_id)
			if not can_attack(u, t) or not vision.can_see(u.owner, t):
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


func _can_build(u: Entity, building_type: String) -> bool:
	var ud: GameData.UnitDef = data.units[u.type_id]
	var bd: GameData.BuildingDef = data.buildings.get(building_type)
	if bd == null or bd.faction != ud.faction or bd.build_ticks <= 0:
		return false
	# Flyers build only when tagged builder (worker bees), and never dig.
	if bd.is_tunnel():
		return ud.has_tag(GameData.TAG_DIGGER) and not ud.air
	return ud.has_tag(GameData.TAG_BUILDER)


## Checked when the order is given and again when the worker arrives, since
## the site or the bank can change in between.
func _build_order_error(u: Entity, building_type: String, pos: Vector2i) -> String:
	if not _can_build(u, building_type):
		return "this unit cannot build that"
	var missing := missing_requirements(u.owner, building_type)
	if not missing.is_empty():
		return "requires %s" % data.buildings[missing[0]].name
	return placement_error(building_type, pos, u.owner)


func _apply_train(cmd: Command) -> void:
	var b := get_entity(cmd.target_id)
	if b != null and b.kind == Entity.Kind.BUILDING and b.owner < 0 and data.buildings[b.type_id].is_mercenary():
		neutral.hire(cmd, b)
		return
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
	# Hero rules first: "requires a tier 3 building" is the real blocker, not
	# the supply or the bank that may also be short.
	elif not heroes.train_error(cmd.player, ud.id).is_empty():
		_reject(cmd, heroes.train_error(cmd.player, ud.id))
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
	if u.order == Entity.Order.BUILD:
		construction.release(u, "reassigned")
	if u.order == Entity.Order.CAST:
		abilities.on_cast_cleared(u)
	if u.order == Entity.Order.MUTATE:
		mutation_rules.on_order_cleared(u)
	u.patrol.clear()
	combat.cancel_windup(u)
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
	u.gather_slot = SLOT_NONE
	u.dropoff_id = -1


# --- Unit behaviour ---

func _update_unit(u: Entity) -> void:
	if u.attack_cooldown > 0:
		u.attack_cooldown -= 1
	# Riders in a carrier (sim/carry.gd) only cast cast_from_carrier abilities.
	if u.hidden and abilities.carry.update_rider(u):
		return
	# Stunned units (or rooted ones trying to walk) do nothing this tick.
	# (Guards skip the calls when they cannot apply: stun and root are buffs.)
	if u.ability_state != null and not u.ability_state.buffs.is_empty() and abilities.blocks_update(u):
		return
	# Mid-swing units finish (or lose) the attack before doing anything else.
	if u.windup_timer > 0 and combat.update_windup(u):
		return
	# Camp creeps run their own AI (aggro, leash, return home).
	if u.owner < 0 and neutral.update_creep(u):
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
			elif u.encircled and not abilities.taunt._taunted.has(u.id) and combat.gap(u, t) > data.attack_def(u.type_id).attack_range:
				# Ringed in: drop the out-of-reach target and fight the ring.
				_clear_order(u)
			elif not vision.can_see(u.owner, t):
				# Lost in the fog: attack-move to where it was last seen.
				var last := t.position
				_clear_order(u)
				u.order = Entity.Order.ATTACK_MOVE
				u.target_pos = last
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
		Entity.Order.CAST:
			abilities.update_cast(u)
		Entity.Order.PATROL:
			MicroOrders.update_patrol(self, u)
		Entity.Order.SURROUND, Entity.Order.HOLD_RING:
			surround.update(u)


## Moves toward `target` until touching it. Returns true once touching.
func _approach(u: Entity, target: Entity) -> bool:
	if _touching(u, target, 0):
		_face(u, target.position)
		return true
	if target.kind == Entity.Kind.UNIT:
		_move_toward(u, target.position, u.radius + target.radius)
	else:
		_move_toward(u, target.position, 0, target)
	return _touching(u, target, 0)


## Whether u's edge is within `gap` of t's shape (circle or footprint).
func _touching(u: Entity, t: Entity, gap: int) -> bool:
	return _surface_dist(t, u.position) <= u.radius + gap


## One tick of walking toward `goal` (combat, abilities and patrol use this).
## `ignore_id` is the building or resource the unit walks up to, if any.
func _step_unit(u: Entity, goal: Vector2i, ignore_id: int) -> void:
	var foot := get_entity(ignore_id) if ignore_id >= 0 else null
	# Walking up to the footprint itself, or to a point next to it (a
	# builder's slot): only the former is "reach the shape".
	if foot != null and (foot.kind == Entity.Kind.UNIT or goal != foot.position):
		foot = null
	_move_toward(u, goal, 0, foot)


## One tick of closing in on `t` until u's edge is `gap` from t's edge
## (attack range): stops exactly there instead of walking into the target.
func _chase(u: Entity, t: Entity, gap: int) -> void:
	if t.kind == Entity.Kind.UNIT:
		_move_toward(u, t.position, gap + u.radius + t.radius)
	else:
		_move_toward(u, t.position, gap, t)


## Possible targets for `u` within `r` (edge distance) of it: enemy units
## and buildings from the per-tick target index, appended to `out`. Exact
## superset of what a full entity scan would accept; empty fast when no
## hostile owner is anywhere near.
func target_candidates(u: Entity, r: int, out: Array) -> void:
	if not _enemy_near(u, r):
		return
	var p := u.position
	_ensure_target_index()
	for q in range(-1, players.size()):
		if q == u.owner or allied(q, u.owner):
			continue
		_target_idx.query(p, r + _max_unit_radius + INDEX_PAD, q + 2, out)
		_btarget_idx.query(p, r + _max_building_radius + INDEX_PAD, q + 2, out)


## Every visible unit (any owner) within about `r` of `p`, from the
## per-tick target index; callers check exact distances.
## `owner` other than -999 limits it to that owner's units.
func units_near(p: Vector2i, r: int, out: Array, owner: int = -999) -> void:
	_ensure_target_index()
	for q in range(-1, players.size()):
		if owner == -999 or q == owner:
			_target_idx.query(p, r + _max_unit_radius + INDEX_PAD, q + 2, out)


## Is anything hostile to u (any other owner) within about `r` of it? One
## bounding-box test per owner set, from the start of the tick.
func _enemy_near(u: Entity, r: int) -> bool:
	var o := u.owner + 1
	if o < 0 or o >= _enemy_has.size() or not _enemy_has[o]:
		return false
	var reach := r + _max_target_radius + INDEX_PAD
	var p := u.position
	var lo := _enemy_lo[o]
	var hi := _enemy_hi[o]
	return not (p.x + reach < lo.x or p.x - reach > hi.x or p.y + reach < lo.y or p.y - reach > hi.y)


func _finish_move(u: Entity) -> void:
	var group := u.move_group
	_clear_order(u)
	u.arrived_group = group
	if group >= 0:
		_arrived_groups[group] = true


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
	if prof_on and not _prof_in_move:
		_prof_in_move = true
		var p0 := prof[PROF_PATHING]
		var t0 := Time.get_ticks_usec()
		var r := _move_toward(u, goal, stop_dist, foot)
		prof[PROF_MOVEMENT] += Time.get_ticks_usec() - t0 - (prof[PROF_PATHING] - p0)
		_prof_in_move = false
		return r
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
		next = _collide_static(u, pos, next, foot.id if foot != null else -1)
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
		var tp := Time.get_ticks_usec() if prof_on else 0
		var res: Variant = nav.plan(u.position, plan_goal)
		if prof_on:
			prof[PROF_PATHING] += Time.get_ticks_usec() - tp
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

## Nearest spot around `b` where a unit of radius `r` stands clear of other
## units (same layer), footprints and water: rings outward from the
## building's edge, starting at its front (+y, seeded spread so batches fan
## out) and alternating sides.
func _exit_point(b: Entity, r: int = -1, air := false) -> Vector2i:
	if r < 0:
		r = _max_unit_radius
	var spread := Fixed.ANGLE_FULL / 16
	var base := Fixed.ANGLE_QUARTER + rng.range_int(-spread, spread)
	var step_out := 2 * r + EXIT_GAP
	var reach := b.radius + r + EXIT_RINGS * step_out + _max_unit_radius
	var layer := CollisionDef.LAYER_AIR if air else CollisionDef.LAYER_GROUND
	var near: Array = []
	for e in _entities:
		if e.alive and e.kind == Entity.Kind.UNIT and _collides(e) and _layer_of(e) == layer \
				and absi(e.position.x - b.position.x) <= reach and absi(e.position.y - b.position.y) <= reach:
			near.append(e)
	_ensure_static_index()
	for ring in EXIT_RINGS:
		var out := r + EXIT_GAP + ring * step_out
		var around := b.radius + out
		var count := maxi(8, around * 6283 / 1000 / step_out)
		for k in count:
			var idx := (k + 1) / 2 * (1 if k % 2 == 1 else -1)
			var ang := base + idx * Fixed.ANGLE_FULL / count
			var c := Fixed.cos_of(ang)
			var s := Fixed.sin_of(ang)
			# Distance from the centre to the footprint edge along (c, s).
			var edge := b.radius
			if b.half_extents != Vector2i.ZERO:
				var tx := b.half_extents.x * Fixed.TRIG_ONE / absi(c) if c != 0 else 1 << 40
				var ty := b.half_extents.y * Fixed.TRIG_ONE / absi(s) if s != 0 else 1 << 40
				edge = mini(tx, ty)
			var p := b.position + Vector2i(c * (edge + out) / Fixed.TRIG_ONE, s * (edge + out) / Fixed.TRIG_ONE)
			if _spot_free(p, r, air, near):
				return p
	return b.position + Vector2i(0, b.radius + r + EXIT_GAP)


## Nearest spot to `p` where a new `type_id` unit stands clear of units of
## its layer, footprints and water: `p` itself, else rings around it.
## Eggs and summons use this so they never hatch on top of each other.
func free_spot_for(type_id: String, p: Vector2i) -> Vector2i:
	var ud: GameData.UnitDef = data.units.get(type_id)
	if ud == null:
		return p
	var r := ud.radius
	var step_out := 2 * r + EXIT_GAP
	var reach := (EXIT_RINGS + 1) * step_out + _max_unit_radius
	var layer := CollisionDef.LAYER_AIR if ud.air else CollisionDef.LAYER_GROUND
	var near: Array = []
	for e in _entities:
		if e.alive and e.kind == Entity.Kind.UNIT and _collides(e) and _layer_of(e) == layer \
				and absi(e.position.x - p.x) <= reach and absi(e.position.y - p.y) <= reach:
			near.append(e)
	_ensure_static_index()
	if _spot_free(p, r, ud.air, near):
		return p
	for ring in range(1, EXIT_RINGS * 2 + 1):
		var dist := ring * step_out
		var count := maxi(6, dist * 6283 / 1000 / step_out)
		for k in count:
			var ang := k * Fixed.ANGLE_FULL / count + ring * 97
			var q := p + Vector2i(Fixed.cos_of(ang) * dist / Fixed.TRIG_ONE, Fixed.sin_of(ang) * dist / Fixed.TRIG_ONE)
			if _spot_free(q, r, ud.air, near):
				return q
	return p


## Dry ground with room for a circle of radius r clear of every footprint.
func _point_open(p: Vector2i, r: int) -> bool:
	if not ground_passable(p):
		return false
	_ensure_static_index()
	var statics: Variant = _static_idx.at(p)
	if statics != null:
		for s: Entity in statics:
			if s.alive and _push_out(s, p, r, 0) != Vector2i.ZERO:
				return false
	return true


func _spot_free(p: Vector2i, r: int, air: bool, near: Array) -> bool:
	if not air:
		if not ground_passable(p):
			return false
		var statics: Variant = _static_idx.at(p)
		if statics != null:
			for s: Entity in statics:
				if s.alive and _push_out(s, p, r, 0) != Vector2i.ZERO:
					return false
	for n: Entity in near:
		var reach := r + n.radius
		if _d2(p, n.position) < reach * reach:
			return false
	return true


# --- Harvest slots ---

func _slot_count(node: Entity) -> int:
	var around := node.radius + _max_gatherer_radius
	return maxi(1, around * 6283 / 1000 / (2 * _max_gatherer_radius + SLOT_GAP))


func _slot_point(u: Entity, node: Entity, slot: int) -> Vector2i:
	var ang := slot * Fixed.ANGLE_FULL / _slot_count(node)
	var r := node.radius + u.radius
	return node.position + Vector2i(Fixed.cos_of(ang) * r / Fixed.TRIG_ONE, Fixed.sin_of(ang) * r / Fixed.TRIG_ONE)


## Free harvest slot nearest to the worker (lowest index on ties), or -1.
func _claim_slot(u: Entity, node: Entity) -> int:
	var best := -1
	var best_d := 0
	for s in _slot_count(node):
		var holder := get_entity(_slot_owner.get(node.id * 256 + s, -1))
		if holder != null and holder != u and holder.order == Entity.Order.GATHER \
				and holder.target_id == node.id and holder.gather_slot == s:
			continue
		var p := _slot_point(u, node, s)
		if not u.air and not _slot_open(u, node, p):
			continue
		var d := _d2(u.position, p)
		if best < 0 or d < best_d:
			best = s
			best_d = d
	return best


## Walks a gathering worker to its slot: straight in when the slot is close
## in angle, else along the outer ring in eighth-turn hops (never through
## the node).
func _step_to_slot(u: Entity, node: Entity, sp: Vector2i) -> void:
	var rel := u.position - node.position
	var cur := Fixed.atan2i(rel.y, rel.x)
	var want := Fixed.atan2i(sp.y - node.position.y, sp.x - node.position.x)
	var diff := Fixed.angle_diff(cur, want)
	var aim := sp
	if absi(diff) > Fixed.ANGLE_FULL / 8:
		var ang := cur + (Fixed.ANGLE_FULL / 8 if diff > 0 else -Fixed.ANGLE_FULL / 8)
		var r := node.radius + 3 * u.radius + SLOT_GAP
		aim = node.position + Vector2i(Fixed.cos_of(ang) * r / Fixed.TRIG_ONE, Fixed.sin_of(ang) * r / Fixed.TRIG_ONE)
	var next := Fixed.step_toward(u.position, aim, maxi(u.speed, 1))
	u.velocity = next - u.position
	u.moved_tick = tick
	if u.velocity != Vector2i.ZERO:
		_turn_toward(u, Fixed.atan2i(u.velocity.y, u.velocity.x))
	u.position = next if u.air else _terrain_step(u.position, next)


## A slot is usable when a worker standing there is on dry ground and clear
## of every footprint except the node itself.
func _slot_open(u: Entity, node: Entity, p: Vector2i) -> bool:
	if not ground_passable(p):
		return false
	_ensure_static_index()
	var statics: Variant = _static_idx.at(p)
	if statics != null:
		for s: Entity in statics:
			if s != node and s.alive and _push_out(s, p, u.radius, 0) != Vector2i.ZERO:
				return false
	return true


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
	# Vector2i is 32-bit: start the box from int32 extremes, not 1 << 60.
	var lo := Vector2i(2147483647, 2147483647)
	var hi := Vector2i(-2147483648, -2147483648)
	for pair: Array in orders:
		var a := _plan_anchor(pair[0], cmd.queued)
		anchors.append(a)
		sum += a
		lo = Vector2i(mini(lo.x, a.x), mini(lo.y, a.y))
		hi = Vector2i(maxi(hi.x, a.x), maxi(hi.y, a.y))
	var t := clamp_to_map(cmd.target_pos)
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
		(orders[i][1] as Entity.QueuedOrder).target_pos = clamp_to_map(t + off)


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
				return
			if u.gather_slot < 0:
				# Walk up to the outer ring (passing through other workers),
				# then take the nearest free slot; with none free, wait there,
				# solid, clear of the workers harvesting on the inner ring.
				var queue_gap := 2 * u.radius + SLOT_GAP
				if not _touching(u, node, queue_gap + 2):
					_move_toward(u, node.position, queue_gap, node)
					if not _touching(u, node, queue_gap + 2):
						return
				var s := _claim_slot(u, node)
				u.gather_slot = s if s >= 0 else SLOT_WAITING
				if s < 0:
					u.velocity = Vector2i.ZERO
					return
				_slot_owner[node.id * 256 + s] = u.id
			var sp := _slot_point(u, node, u.gather_slot)
			if u.position != sp:
				_step_to_slot(u, node, sp)
				if u.position != sp:
					return
			_face(u, node.position)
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
			u.gather_slot = SLOT_NONE
			u.dropoff_id = -1
			u.gather_phase = Entity.GatherPhase.TO_DROPOFF
		Entity.GatherPhase.TO_DROPOFF:
			# Nearest drop-off, chosen once per trip (not rescanned every tick).
			var drop := get_entity(u.dropoff_id)
			if drop == null or drop.owner != u.owner or drop.constructing:
				drop = _nearest_dropoff(u)
				u.dropoff_id = drop.id if drop != null else -1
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


## Walk in, wait for a slot, pay, evolve: rules in mutation_rules.gd.
func _update_mutate(u: Entity) -> void:
	mutation_rules.update(u)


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
	var out := spawn_unit(ud.id, b.owner, _exit_point(b, ud.radius, ud.air))
	out.facing = Fixed.ANGLE_QUARTER
	_event("trained", {"id": out.id, "unit": ud.id, "building": b.id, "player": b.owner})
	_send_along_rally(out, b)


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
	if sandbox and debug.is_passive(attacker.owner):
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
	if t.kind == Entity.Kind.BUILDING and _is_entrance(t):
		var partner := get_entity(t.linked_to)
		if partner != null:
			partner.linked_to = -1
			partner.tunnel_id = -1
	_event("died", {"id": t.id, "type_id": t.type_id, "kind": t.kind, "owner": t.owner,
		"killer": killer_id, "pos": t.position})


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
	if u.encircled and not encircle.tunnel_error(u).is_empty():
		return encircle.tunnel_error(u)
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
			u.position = _exit_point(out, u.radius, u.air)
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


func _can_afford(player: int, cost: Dictionary) -> bool:
	for k: String in cost:
		if players[player].get(k, 0) < cost[k]:
			return false
	return true


func _pay(player: int, cost: Dictionary) -> void:
	for k: String in cost:
		players[player][k] = players[player].get(k, 0) - cost[k]
