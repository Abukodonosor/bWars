## World layer 1 (extends world_base.gd): the simulation state. All vars live
## here so every later layer (and the parts in sim/world/) can reach them.
extends "world_base.gd"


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
