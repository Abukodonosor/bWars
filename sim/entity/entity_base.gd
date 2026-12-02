## Entity base (sim/entity.gd extends this; 300-line rule): kinds, orders,
## the queued order record and the identity, body, movement, combat and
## tunnel fields. Every member resolves on Entity as before.
extends RefCounted


const StateHash = preload("res://sim/state_hash.gd")
const AbilityState = preload("res://sim/ability_state.gd")
const EvoRecord = preload("res://sim/evo_record.gd")
const EvoExperience = preload("res://sim/evo_experience.gd")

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
