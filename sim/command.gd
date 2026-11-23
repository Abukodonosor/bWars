## A player order for the sim. The client (or a replay, or the network) only
## ever talks to the sim through these.
extends RefCounted

enum Type { MOVE, GATHER, MUTATE, STOP }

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
## Set by CommandQueue; breaks ties so same-tick commands apply in issue order.
var seq: int = -1


static func move(at_tick: int, by_player: int, ids: Array[int], pos: Vector2i):
	var c = new()
	c.type = Type.MOVE
	c.tick = at_tick
	c.player = by_player
	c.unit_ids = ids.duplicate()
	c.target_pos = pos
	return c


static func gather(at_tick: int, by_player: int, ids: Array[int], node_id: int):
	var c = new()
	c.type = Type.GATHER
	c.tick = at_tick
	c.player = by_player
	c.unit_ids = ids.duplicate()
	c.target_id = node_id
	return c


## Drops the current order. Units already inside a building mutating keep
## going (the cost is paid; WC3/SC2 morphs are not interruptible by Stop).
static func stop(at_tick: int, by_player: int, ids: Array[int]):
	var c = new()
	c.type = Type.STOP
	c.tick = at_tick
	c.player = by_player
	c.unit_ids = ids.duplicate()
	return c


## `mut_id` may be empty: the World then picks the first mutation the building
## offers for that worker type.
static func mutate(at_tick: int, by_player: int, worker_id: int, building_id: int, mut_id: String = ""):
	var c = new()
	c.type = Type.MUTATE
	c.tick = at_tick
	c.player = by_player
	var ids: Array[int] = [worker_id]
	c.unit_ids = ids
	c.target_id = building_id
	c.mutation_id = mut_id
	return c


func describe() -> String:
	return "%s@%d p%d %s -> %s/%d %s" % [Type.keys()[type], tick, player, unit_ids, target_pos, target_id, mutation_id]
