## Self-defence for non-fighters. Every unit can attack (user rule), but
## workers and healers must not wander off to start fights:
## while idle they only answer a unit that hit them in the last few seconds,
## and give up once it gets a short leash away. A unit with the data flag
## `worker_flees` steps away from its attacker instead. Explicit Attack and
## attack-move orders are not affected: those units fight like any other.
extends RefCounted

const Fixed = preload("fixed.gd")
const GameData = preload("game_data.gd")
const Entity = preload("entity.gd")

## Tags that make a unit a non-fighter for idle auto-acquire. Not "support":
## combat supports such as the Orb Weaver (ranged buffer) fight normally.
const PASSIVE_TAGS: Array[String] = ["worker", "healer"]
## How long a hit is remembered as a reason to fight back.
const RETALIATE_TICKS := 3 * Fixed.TICK_RATE
## Farther than attack range plus this from its attacker: stop chasing.
const LEASH := 3 * Fixed.SCALE
## How far a fleeing unit runs from its attacker per hit.
const FLEE_DISTANCE := 4 * Fixed.SCALE

var _world_ref: WeakRef
## victim id -> [attacker id, tick]
var _last_hit: Dictionary = {}

var world:
	get:
		return _world_ref.get_ref()


func _init(owner_world) -> void:
	_world_ref = weakref(owner_world)


static func is_passive(ud: GameData.UnitDef) -> bool:
	for t in PASSIVE_TAGS:
		if ud.has_tag(t):
			return true
	return false


func hash_into(h) -> void:
	var ids := _last_hit.keys()
	ids.sort()
	for id: int in ids:
		h.add_int(id)
		h.add_int(_last_hit[id][0])
		h.add_int(_last_hit[id][1])


## Called by every damage path (combat and abilities).
func on_hit(t: Entity, attacker_id: int) -> void:
	if attacker_id < 0 or not t.is_unit():
		return
	_last_hit[t.id] = [attacker_id, world.tick]
	var ud: GameData.UnitDef = world.data.units.get(t.type_id)
	if ud != null and ud.worker_flees and t.order == Entity.Order.IDLE:
		_flee(t, world.get_entity(attacker_id))


## The idle non-fighter's target this tick: its recent attacker while that
## stays within the leash, else nothing (returns -1).
func idle_target(u: Entity, ud: GameData.UnitDef) -> int:
	var rec: Array = _last_hit.get(u.id, [])
	if rec.is_empty() or world.tick - int(rec[1]) > RETALIATE_TICKS or ud.worker_flees:
		return -1
	var t: Entity = world.get_entity(int(rec[0]))
	if t == null or not world.can_attack(u, t):
		return -1
	if Fixed.dist(u.position, t.position) - t.radius - u.radius > ud.attack_range + LEASH:
		return -1
	return t.id


func _flee(u: Entity, from: Entity) -> void:
	if from == null:
		return
	var d := Fixed.dist(u.position, from.position)
	if d <= 0:
		return
	var q := Entity.QueuedOrder.new()
	q.order = Entity.Order.MOVE
	q.target_pos = world.clamp_to_map(u.position + (u.position - from.position) * FLEE_DISTANCE / d)
	world._start_order(u, q)


## Drops records of units that died (called from World._remove_dead).
func forget(id: int) -> void:
	_last_hit.erase(id)
