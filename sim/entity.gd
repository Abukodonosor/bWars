## One simulated thing: a unit, a building, or a resource node.
##
## A flat record rather than a component system: the sim is small enough for
## now, and a flat record hashes and serialises trivially.
extends RefCounted

const StateHash = preload("state_hash.gd")

enum Kind { UNIT, BUILDING, RESOURCE }
enum Order { IDLE, MOVE, GATHER, MUTATE }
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
## True while a worker is inside a building mutating: not rendered, not selectable.
var hidden := false

# --- Order state ---
var order: Order = Order.IDLE
var target_pos := Vector2i.ZERO
var target_id: int = -1
var timer: int = 0

# Gathering
var gather_phase: GatherPhase = GatherPhase.TO_NODE
var carry_resource: String = ""
var carry_amount: int = 0

# Mutation
var mutation_id: String = ""
## True once the worker is inside the building and the cost is paid.
var mutating := false

# Resource node
var resource_kind: String = ""
var resource_amount: int = 0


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
