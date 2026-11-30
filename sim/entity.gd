## One simulated thing: a unit, a building, or a resource node.
##
## A flat record rather than a component system: the sim is small enough for
## now, and a flat record hashes and serialises trivially.
extends RefCounted

const StateHash = preload("state_hash.gd")
const AbilityState = preload("ability_state.gd")
const EvoRecord = preload("evo_record.gd")
const EvoExperience = preload("evo_experience.gd")

enum Kind { UNIT, BUILDING, RESOURCE }
enum Order { IDLE, MOVE, GATHER, MUTATE, ATTACK_MOVE, BUILD, ENTER_TUNNEL, ATTACK, HOLD, CAST, PATROL, SURROUND, HOLD_RING, FOLLOW }
enum GatherPhase { TO_NODE, HARVEST, TO_DROPOFF }

var id: int
var kind: Kind
## Data id of the unit/building/resource definition.
var type_id: String
## Player index; -1 for neutral (resource nodes, creeps).
var owner: int = -1
var position := Vector2i.ZERO
var hp: int = 0
## Its UnitDef / BuildingDef (null for resources): hot paths read it
## instead of looking the type up by id. Not state: the data is.
var def = null
## Max speed, fixed-point units per tick.
var speed: int = 0
## Fixed-point units per tick^2 and angle units per tick (from data).
var accel: int = 1
var turn_rate: int = 1
## Fixed-point contact radius. Buildings are rectangles (half_extents);
## their radius is the larger half side, for spacing and visuals.
var radius: int = 0
## Buildings: half width/height of the solid footprint (zero = a circle).
var half_extents := Vector2i.ZERO
## Collision from data: mass x100, layer (CollisionDef.LAYER_*, before
## burrowing), pushable by others, blocks pathing while standing still.
var mass: int = 100
var layer: int = 0
var pushable := true
var blocks_pathing := false
## True while this unit's footprint is stamped into the nav grid.
var nav_blocked := false
## False once removed; the World drops dead entities at the end of a tick.
var alive := true
## True while a worker is inside a building mutating or a unit travels a
## tunnel: not rendered, not selectable, not targetable.
var hidden := false
## Flying unit (from data): ignores ground steering and tunnels.
var air := false
## Underground (burrow tag units): cannot move, attack, or be attacked.
var burrowed := false
## Neutral creep asleep (day/night sleeps_at): does not acquire targets
## until hit, or a camp-mate is hit.
var sleeping := false

# Movement (see World "Movement"). Read-only for the client.
## Current velocity, fixed-point units per tick (zero when standing).
var velocity := Vector2i.ZERO
## Facing in 1/Fixed.ANGLE_FULL turns: 0 = +x, ANGLE_FULL/4 = +y (client +z).
var facing: int = 0
## Ground path toward path_goal: waypoints, the one being steered to, and
## the nav version it was checked against (-1 = no path yet).
var path: Array[Vector2i] = []
var path_index: int = 0
var path_goal := Vector2i.ZERO
var path_version: int = -1
## False when the goal is unreachable and the path ends as near as it gets.
var path_complete := true
## Ticks without getting closer to the goal, and the closest distance so far.
var stall_ticks: int = 0
var best_dist: int = 0
## Group move: speed cap (0 = none), command that formed the group, its size,
## and the group this unit arrived with (arrived units stop later groupmates
## that bump into them, as in SC2).
var speed_cap: int = 0
var move_group: int = -1
var group_size: int = 1
var arrived_group: int = -1
## Soft-avoidance push gathered by the collision pass of tick sep_tick, and
## steered with on the next tick.
var sep_push := Vector2i.ZERO
var sep_tick: int = -1
## Position after the unit's last collision check, and the tick of that
## check: a unit still standing there is asleep and costs nothing.
var last_pos := Vector2i(-2147483648, -2147483648)  # int32 min: never a real position
var awake_tick: int = -1
## Per-tick caches of World._collides / _layer_of (not hashed: derived from
## hashed state at the start of each tick and refreshed in the collision pass).
var solid := false
var cur_layer: int = 0
## Tick on which the unit last steered (not hashed: only meaningful within
## the tick it was set).
var moved_tick: int = -1
## Fog of war bookkeeping (vision.gd): this source's stamp record, the
## position it was last checked at, and which players saw it at the last
## event pass (bit per player). Derived state; vision.gd hashes the stamps.
var vision_rec := PackedInt32Array()
var vision_pos := Vector2i(-1, -1)
var vision_seen := 0

# Combat
## Enemy currently being fought (explicit ATTACK target or auto-acquired).
var attack_target: int = -1
## Ticks until the next attack may start.
var attack_cooldown: int = 0
## Ticks left in the current attack's windup (0 = not winding up). The strike
## or launch happens when it reaches 0, against windup_target.
var windup_timer: int = 0
var windup_target: int = -1

# Tunnels. On entrances: tunnel_id (shared by linked ends) and linked_to (the
# other entrance's id), the same names the map format uses. On a travelling
# unit: in_tunnel, target_id = exit entrance, tunnel_from = entry entrance.
## Ring status (sim/encircle.gd, docs/SURROUND.md): blocked sectors bitmask,
## blocked share in percent, and the flags the client reads.
var encircle_mask: int = 0
var encircle_pct: int = 0
var encircled := false
var isolated := false
var tunnel_id: int = -1
var linked_to: int = -1
var in_tunnel := false
var tunnel_from: int = -1
## On entrances: unit ids waiting for a free transit slot, first come first served.
var tunnel_waiting: Array[int] = []

## A queued order (shift-click). Same fields as the live order state.
class QueuedOrder:
	var order: int
	var target_pos := Vector2i.ZERO
	var target_id: int = -1
	var mutation_id: String = ""
	var mutation_aspect: String = ""
	var build_type: String = ""
	## Group move fields (see Entity.speed_cap / move_group / group_size).
	var speed_cap: int = 0
	var group: int = -1
	var group_size: int = 1
	var ability_id: String = ""

	func hash_into(h) -> void:
		h.add_int(order)
		h.add_vec(target_pos)
		h.add_int(target_id)
		h.add_str(mutation_id)
		h.add_str(mutation_aspect)
		h.add_str(build_type)
		h.add_int(speed_cap)
		h.add_int(group)
		h.add_int(group_size)
		h.add_str(ability_id)


## Upper bound on queued orders per unit (commands are external input).
const MAX_QUEUE := 16

## Buildings: the rally route new units walk (set_rally). Each entry is an
## order the unit gets in turn: MOVE (target_id >= 0: follow that unit),
## ATTACK_MOVE, GATHER (target_id = node). At most MAX_QUEUE.
var rally_queue: Array[QueuedOrder] = []

# --- Order state ---
var order: Order = Order.IDLE
var target_pos := Vector2i.ZERO
var target_id: int = -1
var timer: int = 0

# Gathering
var gather_phase: GatherPhase = GatherPhase.TO_NODE
var carry_resource: String = ""
var carry_amount: int = 0
## Harvest slot around the resource node (-1 none, -2 waiting for one).
var gather_slot: int = -1
## Drop-off picked for the current return trip (-1 = pick the nearest).
var dropoff_id: int = -1

## Orders to run after the current one, oldest first.
var queue: Array[QueuedOrder] = []

# Building construction (BUILD order on the worker; fields below on the building)
## Building type the worker will place (BUILD order, before the site exists).
var build_type: String = ""
var constructing := false
## Work done / needed (see construction.gd: base rate is WORK_PER_TICK per
## tick). Use the ratio for progress bars.
var build_progress: int = 0
var build_total: int = 0
## On a site: worker id per build slot (-1 = free), sized workers_max.
var build_slots: Array[int] = []
## On a site: where each claimed slot's builder stands (set when claimed).
var build_slot_at: Array[Vector2i] = []
## On a site: workers actually building this tick, and the resulting rate in
## percent (0 = waiting for workers).
var build_active: int = 0
var build_rate: int = 0
## On a site: true while construction cannot progress (too few workers).
var build_waiting := false
## On a mound regrowing in place (upgrades_to): its HP when the regrowth
## began, the HP floor while it grows and what a cancel restores. 0 = no.
var upgrade_hp: int = 0
## On a builder: its slot on the site (-1 = none) and whether it has reached
## the slot and is working.
var build_slot: int = -1
var build_joined := false

# Production (buildings): unit type ids, head is in progress.
var production: Array[String] = []
var production_timer: int = 0
## Income accumulators, resource id -> partial amount (see World._update_income).
var income_acc: Dictionary = {}

# Mutation
var mutation_id: String = ""
## True once the worker is inside the building and the cost is paid.
var mutating := false
## The unit type this mutation produces (resolved when the order is taken:
## infusions keep the type, ascensions pick the super form variant).
var mutation_to: String = ""
## Aspect picked at a fork building ("" = the building's first aspect).
var mutation_aspect: String = ""
## True while standing at a full building's door (in its mutation_waiting).
var mutation_waiting_door := false
## What the evolution so far gave this unit (null = never evolved).
var evolution: EvoRecord = null
## Combat experience toward the next evolution (player units; null until spawned as one).
var evo_xp: EvoExperience = null
## What the mutation in progress cost (refunded exactly on cancel).
var mutation_paid: Dictionary = {}
## Fusion (sim/mutation_fusion.gd): held inside the building waiting for the
## other inputs (since tick), and the carrier id of a running fusion (-1 = none).
var fusion_held := false
var fusion_since: int = 0
var fusion_group: int = -1
## On fusion buildings: unit ids held for their partners, in arrival order.
var fusion_buffer: Array[int] = []
## On mutation buildings: unit ids waiting for a free slot, first come first served.
var mutation_waiting: Array[int] = []

# Resource node
var resource_kind: String = ""
var resource_amount: int = 0
## Amount the node started with (for "1450 / 2000" and depletion visuals).
var resource_max: int = 0

# Abilities and micro (sim/abilities.gd, sim/micro_orders.gd)
## CAST order: the ability being cast (target_id / target_pos hold its target).
var ability_id: String = ""
## PATROL order: the route walked in a loop and the waypoint being walked to.
var patrol: Array[Vector2i] = []
var patrol_index: int = 0
## Mana, cooldowns, buffs, cast phase; null for units without any of those.
var ability_state: AbilityState = null


func is_unit() -> bool:
	return kind == Kind.UNIT


func hash_into(h: StateHash) -> void:
	h.add_int(id)
	h.add_int(kind)
	h.add_str(type_id)
	h.add_int(owner)
	h.add_vec(position)
	h.add_int(hp)
	h.add_int(1 if hidden else 0)
	h.add_int(order)
	h.add_vec(target_pos)
	h.add_int(target_id)
	h.add_int(timer)
	h.add_int(gather_phase)
	h.add_str(carry_resource)
	h.add_int(carry_amount)
	h.add_str(mutation_id)
	h.add_int(1 if mutating else 0)
	h.add_str(mutation_to)
	h.add_str(mutation_aspect)
	h.add_int(1 if mutation_waiting_door else 0)
	h.add_int(mutation_waiting.size())
	for w in mutation_waiting:
		h.add_int(w)
	if evolution != null:
		evolution.hash_into(h)
	if evo_xp != null:
		evo_xp.hash_into(h)
	h.add_int(1 if fusion_held else 0)
	h.add_int(fusion_since)
	h.add_int(fusion_group)
	h.add_int(fusion_buffer.size())
	for f in fusion_buffer:
		h.add_int(f)
	var paid := mutation_paid.keys()
	paid.sort()
	for k: String in paid:
		h.add_str(k)
		h.add_int(mutation_paid[k])
	h.add_str(resource_kind)
	h.add_int(resource_amount)
	h.add_int(resource_max)
	h.add_int(attack_target)
	h.add_int(attack_cooldown)
	h.add_vec(velocity)
	h.add_int(facing)
	h.add_int(path.size())
	for p in path:
		h.add_vec(p)
	h.add_int(path_index)
	h.add_vec(path_goal)
	h.add_int(path_version)
	h.add_int(1 if path_complete else 0)
	h.add_int(stall_ticks)
	h.add_int(best_dist)
	h.add_int(speed_cap)
	h.add_int(move_group)
	h.add_int(group_size)
	h.add_int(arrived_group)
	h.add_int(gather_slot)
	h.add_int(dropoff_id)
	h.add_vec(sep_push)
	h.add_int(sep_tick)
	h.add_vec(last_pos)
	h.add_int(awake_tick)
	h.add_int(1 if nav_blocked else 0)
	h.add_int(windup_timer)
	h.add_int(windup_target)
	h.add_int(1 if air else 0)
	h.add_int(1 if burrowed else 0)
	h.add_int(1 if sleeping else 0)
	h.add_int(tunnel_id)
	h.add_int(linked_to)
	h.add_int(1 if in_tunnel else 0)
	h.add_int(tunnel_from)
	h.add_int(tunnel_waiting.size())
	for w in tunnel_waiting:
		h.add_int(w)
	h.add_int(queue.size())
	for q in queue:
		q.hash_into(h)
	h.add_int(rally_queue.size())
	for q in rally_queue:
		q.hash_into(h)
	h.add_str(build_type)
	h.add_int(1 if constructing else 0)
	h.add_int(build_progress)
	h.add_int(build_total)
	h.add_int(build_slots.size())
	for s in build_slots:
		h.add_int(s)
	for p in build_slot_at:
		h.add_int(p.x)
		h.add_int(p.y)
	h.add_int(build_active)
	h.add_int(build_rate)
	h.add_int(1 if build_waiting else 0)
	h.add_int(build_slot)
	h.add_int(1 if build_joined else 0)
	h.add_int(production.size())
	for p in production:
		h.add_str(p)
	h.add_int(production_timer)
	var keys := income_acc.keys()
	keys.sort()
	for k: String in keys:
		h.add_str(k)
		h.add_int(income_acc[k])
	h.add_str(ability_id)
	h.add_int(patrol_index)
	h.add_int(patrol.size())
	for p in patrol:
		h.add_vec(p)
	h.add_int(speed)
	if ability_state != null:
		ability_state.hash_into(h)
