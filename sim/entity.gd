## One simulated thing: a unit, a building, or a resource node.
##
## A flat record rather than a component system: the sim is small enough for
## now, and a flat record hashes and serialises trivially.
extends RefCounted

const StateHash = preload("state_hash.gd")
const AbilityState = preload("ability_state.gd")

enum Kind { UNIT, BUILDING, RESOURCE }
enum Order { IDLE, MOVE, GATHER, MUTATE, ATTACK_MOVE, BUILD, ENTER_TUNNEL, ATTACK, HOLD, CAST, PATROL }
enum GatherPhase { TO_NODE, HARVEST, TO_DROPOFF }

var id: int
var kind: Kind
## Data id of the unit/building/resource definition.
var type_id: String
## Player index; -1 for neutral (resource nodes, creeps).
var owner: int = -1
var position := Vector2i.ZERO
var hp: int = 0
## Fixed-point units per tick.
var speed: int = 0
## Fixed-point interaction radius (how close others must get to "touch" it).
var radius: int = 0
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
	var build_type: String = ""
	var ability_id: String = ""

	func hash_into(h) -> void:
		h.add_int(order)
		h.add_vec(target_pos)
		h.add_int(target_id)
		h.add_str(mutation_id)
		h.add_str(build_type)
		h.add_str(ability_id)


## Upper bound on queued orders per unit (commands are external input).
const MAX_QUEUE := 16

# --- Order state ---
var order: Order = Order.IDLE
var target_pos := Vector2i.ZERO
var target_id: int = -1
var timer: int = 0

# Gathering
var gather_phase: GatherPhase = GatherPhase.TO_NODE
var carry_resource: String = ""
var carry_amount: int = 0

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
## On a site: workers actually building this tick, and the resulting rate in
## percent (0 = waiting for workers).
var build_active: int = 0
var build_rate: int = 0
## On a site: true while construction cannot progress (too few workers).
var build_waiting := false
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

# Resource node
var resource_kind: String = ""
var resource_amount: int = 0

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
	h.add_str(resource_kind)
	h.add_int(resource_amount)
	h.add_int(attack_target)
	h.add_int(attack_cooldown)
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
	h.add_str(build_type)
	h.add_int(1 if constructing else 0)
	h.add_int(build_progress)
	h.add_int(build_total)
	h.add_int(build_slots.size())
	for s in build_slots:
		h.add_int(s)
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
