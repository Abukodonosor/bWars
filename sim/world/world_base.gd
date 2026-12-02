## World layer 0 (base of the chain ending in sim/world.gd): preloads and
## constants. Every layer and World itself inherit them (World.TICK_RATE...).
extends RefCounted


const Research = preload("res://sim/research.gd")
const WorldCommands = preload("res://sim/world/world_commands.gd")
const WorldOrders = preload("res://sim/world/world_orders.gd")
const WorldUnits = preload("res://sim/world/world_units.gd")
const WorldSpots = preload("res://sim/world/world_spots.gd")
const WorldTunnels = preload("res://sim/world/world_tunnels.gd")
const Fixed = preload("res://sim/fixed.gd")
const Rng = preload("res://sim/rng.gd")
const StateHash = preload("res://sim/state_hash.gd")
const GameData = preload("res://sim/game_data.gd")
const Entity = preload("res://sim/entity.gd")
const Command = preload("res://sim/command.gd")
const CommandQueue = preload("res://sim/command_queue.gd")
const Pathfinder = preload("res://sim/pathfinder.gd")
const ExpansionSites = preload("res://sim/expansion_sites.gd")
const SpatialIndex = preload("res://sim/spatial_index.gd")
const CollisionDef = preload("res://sim/collision_def.gd")
const Abilities = preload("res://sim/abilities.gd")
const Heroes = preload("res://sim/heroes.gd")
const Combat = preload("res://sim/combat.gd")
const Defender = preload("res://sim/defender.gd")
const Projectile = preload("res://sim/projectile.gd")
const Construction = preload("res://sim/construction.gd")
const PlacementRules = preload("res://sim/placement_rules.gd")
const Evolution = preload("res://sim/evolution.gd")
const MutationRules = preload("res://sim/mutation_rules.gd")
const Metamorphosis = preload("res://sim/metamorphosis.gd")
const DayNight = preload("res://sim/day_night.gd")
const Loot = preload("res://sim/loot.gd")
const Vision = preload("res://sim/vision.gd")
const Rules = preload("res://sim/rules.gd")
const WinConditions = preload("res://sim/win_conditions.gd")
const Sandbox = preload("res://sim/sandbox.gd")
const Neutral = preload("res://sim/neutral.gd")
const Encircle = preload("res://sim/encircle.gd")
const Surround = preload("res://sim/surround.gd")
const RingContact = preload("res://sim/ring_contact.gd")
const MoveStep = preload("res://sim/move_step.gd")
const TuningApply = preload("res://sim/tuning_apply.gd")
const Cancellation = preload("res://sim/cancellation.gd")
const ForceAttack = preload("res://sim/force_attack.gd")
const Follow = preload("res://sim/follow.gd")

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

# --- Commands ---

const RALLY_KINDS := {"move": Entity.Order.MOVE, "follow": Entity.Order.MOVE,
	"attack": Entity.Order.ATTACK_MOVE, "gather": Entity.Order.GATHER}
