## Command factories moved out of command.gd (300-line rule): movement, gather, build, train, follow, cancel and
## tunnel orders.
## Code is verbatim; command.gd forwards each one, so Command.X still works.
## _make and Type resolve to Command's own (instances are Commands).
extends RefCounted

const Command = preload("res://sim/command.gd")
const Type = Command.Type


static func _make(t: Command.Type, at_tick: int, by_player: int, ids: Array[int], shift: bool):
	return Command._make(t, at_tick, by_player, ids, shift)


static func move(at_tick: int, by_player: int, ids: Array[int], pos: Vector2i, shift := false, pace := false):
	var c = _make(Type.MOVE, at_tick, by_player, ids, shift)
	c.target_pos = pos
	c.keep_pace = pace
	return c


## Move, fighting any enemy met on the way, then continue to the point.
static func attack_move(at_tick: int, by_player: int, ids: Array[int], pos: Vector2i, shift := false, pace := false):
	var c = _make(Type.ATTACK_MOVE, at_tick, by_player, ids, shift)
	c.target_pos = pos
	c.keep_pace = pace
	return c


## Attack one enemy unit or building until it dies (chasing it). force:
## the target may be friendly (docs/FORCE_ATTACK.md).
static func attack(at_tick: int, by_player: int, ids: Array[int], target: int, shift := false, force := false):
	var c = _make(Type.ATTACK, at_tick, by_player, ids, shift)
	c.target_id = target
	c.force = force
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


## Several workers place `building_type` at `pos` and build it together: the
## first to arrive lays the foundation (and pays), the rest join it.
static func build_group(at_tick: int, by_player: int, ids: Array[int], building_type: String, pos: Vector2i, shift := false):
	var c = _make(Type.BUILD, at_tick, by_player, ids, shift)
	c.type_id = building_type
	c.target_pos = pos
	return c


## Several workers join an unfinished building (right-click on the site).
static func join_build(at_tick: int, by_player: int, ids: Array[int], building_id: int, shift := false):
	var c = _make(Type.BUILD, at_tick, by_player, ids, shift)
	c.target_id = building_id
	return c


## Cancels an unfinished building: refunds BuildingDef.cancel_refund percent
## of its cost and sends its builders idle.
static func cancel_build(at_tick: int, by_player: int, building_id: int):
	var c = _make(Type.CANCEL_BUILD, at_tick, by_player, [] as Array[int], false)
	c.target_id = building_id
	return c


## Follow a unit (sim/follow.gd): escort a friendly at follow distance, or
## chase a hostile and attack it in range. Ends when it dies or is lost.
static func follow(at_tick: int, by_player: int, ids: Array[int], target: int, shift := false):
	var c = _make(Type.FOLLOW, at_tick, by_player, ids, shift)
	c.target_id = target
	return c


## Cancels one production queue slot (0 = the unit in training) for the
## race's queue refund (sim/cancellation.gd).
static func cancel_queue_slot(at_tick: int, by_player: int, building_id: int, slot: int):
	var c = _make(Type.CANCEL_QUEUE_SLOT, at_tick, by_player, [] as Array[int], false)
	c.target_id = building_id
	c.amount = slot
	return c


## Cancels the research in progress, or a base regrowing to its next level.
static func cancel_upgrade(at_tick: int, by_player: int, building_id: int):
	var c = _make(Type.CANCEL_UPGRADE, at_tick, by_player, [] as Array[int], false)
	c.target_id = building_id
	return c


## Demolishes a finished building over time for the race's demolish refund;
## cancel_build on it stops the demolition.
static func demolish(at_tick: int, by_player: int, building_id: int):
	var c = _make(Type.DEMOLISH, at_tick, by_player, [] as Array[int], false)
	c.target_id = building_id
	return c


## Queue a unit in a building's production (cost paid now, supply reserved now).
static func train(at_tick: int, by_player: int, building_id: int, unit_type: String):
	var ids: Array[int] = []
	var c = _make(Type.TRAIN, at_tick, by_player, ids, false)
	c.target_id = building_id
	c.type_id = unit_type
	return c


## Toggle underground state for units with the burrow tag (the spider_burrow
## ability in data is the button for this).
static func burrow(at_tick: int, by_player: int, ids: Array[int], down: bool):
	var c = _make(Type.BURROW, at_tick, by_player, ids, false)
	c.target_id = 1 if down else 0
	return c


## Walk into an own linked entrance and come out at the other end.
static func enter_tunnel(at_tick: int, by_player: int, ids: Array[int], entrance_id: int, shift := false):
	var c = _make(Type.ENTER_TUNNEL, at_tick, by_player, ids, shift)
	c.target_id = entrance_id
	return c


## Link two own finished entrances into one tunnel (re-linking unlinks old pairs).
static func link_tunnel(at_tick: int, by_player: int, entrance_a: int, entrance_b: int):
	var ids: Array[int] = []
	var c = _make(Type.LINK_TUNNEL, at_tick, by_player, ids, false)
	c.target_id = entrance_a
	c.unit_ids = [entrance_b] as Array[int]
	return c


## Collapse (destroy) an own entrance; units travelling toward it come back out.
static func collapse_tunnel(at_tick: int, by_player: int, entrance_id: int):
	var ids: Array[int] = []
	var c = _make(Type.COLLAPSE_TUNNEL, at_tick, by_player, ids, false)
	c.target_id = entrance_id
	return c
