## A player order for the sim. The client (or a replay, or the network) only
## ever talks to the sim through these.
extends RefCounted

enum Type { MOVE, GATHER, MUTATE, STOP, ATTACK_MOVE, BUILD, TRAIN }

var type: Type
## Tick on which the command takes effect. Lockstep schedules commands a few
## ticks ahead; local play uses the next tick.
var tick: int
var player: int
var unit_ids: Array[int] = []
var target_pos := Vector2i.ZERO
## Resource node (GATHER) or building (MUTATE).
var target_id: int = -1
var mutation_id: String = ""
## Building type (BUILD) or unit type (TRAIN).
var type_id: String = ""
## Shift-click: append to each unit's order queue instead of replacing it.
var queued := false
## Set by CommandQueue; breaks ties so same-tick commands apply in issue order.
var seq: int = -1


static func move(at_tick: int, by_player: int, ids: Array[int], pos: Vector2i, shift := false):
	var c = _make(Type.MOVE, at_tick, by_player, ids, shift)
	c.target_pos = pos
	return c


## Move, engaging enemies on the way once combat exists (M3); until then it
## moves like MOVE but is kept distinct so queues and UI show intent.
static func attack_move(at_tick: int, by_player: int, ids: Array[int], pos: Vector2i, shift := false):
	var c = _make(Type.ATTACK_MOVE, at_tick, by_player, ids, shift)
	c.target_pos = pos
	return c


static func gather(at_tick: int, by_player: int, ids: Array[int], node_id: int, shift := false):
	var c = _make(Type.GATHER, at_tick, by_player, ids, shift)
	c.target_id = node_id
	return c


## Worker places `building_type` centred on `pos` and constructs it. Use
## build_resume to send a worker back to an unfinished building.
static func build(at_tick: int, by_player: int, worker_id: int, building_type: String, pos: Vector2i, shift := false):
	var ids: Array[int] = [worker_id]
	var c = _make(Type.BUILD, at_tick, by_player, ids, shift)
	c.type_id = building_type
	c.target_pos = pos
	return c


static func build_resume(at_tick: int, by_player: int, worker_id: int, building_id: int, shift := false):
	var ids: Array[int] = [worker_id]
	var c = _make(Type.BUILD, at_tick, by_player, ids, shift)
	c.target_id = building_id
	return c


## Queue a unit in a building's production (cost paid now, supply reserved now).
static func train(at_tick: int, by_player: int, building_id: int, unit_type: String):
	var ids: Array[int] = []
	var c = _make(Type.TRAIN, at_tick, by_player, ids, false)
	c.target_id = building_id
	c.type_id = unit_type
	return c


static func _make(t: Type, at_tick: int, by_player: int, ids: Array[int], shift: bool):
	var c = new()
	c.type = t
	c.tick = at_tick
	c.player = by_player
	c.unit_ids = ids.duplicate()
	c.queued = shift
	return c


## Drops the current order. Units already inside a building mutating keep
## going (the cost is paid; WC3/SC2 morphs are not interruptible by Stop).
static func stop(at_tick: int, by_player: int, ids: Array[int]):
	return _make(Type.STOP, at_tick, by_player, ids, false)


## `mut_id` may be empty: the World then picks the first mutation the building
## offers for that worker type.
static func mutate(at_tick: int, by_player: int, worker_id: int, building_id: int, mut_id: String = "", shift := false):
	var ids: Array[int] = [worker_id]
	var c = _make(Type.MUTATE, at_tick, by_player, ids, shift)
	c.target_id = building_id
	c.mutation_id = mut_id
	return c


func describe() -> String:
	return "%s@%d p%d %s -> %s/%d %s%s%s" % [Type.keys()[type], tick, player, unit_ids, target_pos, target_id,
		mutation_id, type_id, " (queued)" if queued else ""]
