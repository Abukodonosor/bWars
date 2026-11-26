## A player order for the sim. The client (or a replay, or the network) only
## ever talks to the sim through these.
extends RefCounted

enum Type { MOVE, GATHER, MUTATE, STOP, ATTACK_MOVE, BUILD, TRAIN, BURROW, ENTER_TUNNEL, LINK_TUNNEL, COLLAPSE_TUNNEL, ATTACK, HOLD,
	CAST, LEARN, AUTOCAST, REVIVE, PATROL, CANCEL_BUILD, PICKUP, SET_FOG, CANCEL_MUTATE, HIRE, SET_RALLY, CLEAR_RALLY }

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
## MUTATE at a fork building: the aspect picked ("" = the building's first).
var aspect: String = ""
## Building type (BUILD), unit type (TRAIN) or hero type (REVIVE).
var type_id: String = ""
## CAST / LEARN / AUTOCAST: the ability.
var ability_id: String = ""
## Shift-click: append to each unit's order queue instead of replacing it.
var queued := false
## SET_RALLY waypoints: [{"pos": Vector2i, "kind": "move" | "attack" |
## "gather" | "follow", "target_id": int}] (unit_ids are the buildings).
var rally: Array[Dictionary] = []
## MOVE / ATTACK_MOVE with several units: everyone moves at the slowest
## unit's speed so the group arrives together (WC3-style formation move).
var keep_pace := false
## Set by CommandQueue; breaks ties so same-tick commands apply in issue order.
var seq: int = -1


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


## Attack one enemy unit or building until it dies (chasing it).
static func attack(at_tick: int, by_player: int, ids: Array[int], target: int, shift := false):
	var c = _make(Type.ATTACK, at_tick, by_player, ids, shift)
	c.target_id = target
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


## Cast an ability. Unit-target abilities use `target`, point abilities `pos`,
## no-target abilities neither. Shift queues the cast after current orders.
## Toggle abilities flip at once without touching the current order.
static func cast(at_tick: int, by_player: int, ids: Array[int], ability: String, target: int = -1,
		pos := Vector2i.ZERO, shift := false):
	var c = _make(Type.CAST, at_tick, by_player, ids, shift)
	c.ability_id = ability
	c.target_id = target
	c.target_pos = pos
	return c


## Spend a hero skill point on the next rank of `ability`.
static func learn(at_tick: int, by_player: int, hero_id: int, ability: String):
	var c = _make(Type.LEARN, at_tick, by_player, [hero_id] as Array[int], false)
	c.ability_id = ability
	return c


## Switch autocast of `ability` on or off for the units.
static func autocast(at_tick: int, by_player: int, ids: Array[int], ability: String, on: bool):
	var c = _make(Type.AUTOCAST, at_tick, by_player, ids, false)
	c.ability_id = ability
	c.target_id = 1 if on else 0
	return c


## Revive the player's dead hero of `hero_type` at an own altar (pays now).
static func revive(at_tick: int, by_player: int, altar_id: int, hero_type: String):
	var c = _make(Type.REVIVE, at_tick, by_player, [] as Array[int], false)
	c.target_id = altar_id
	c.type_id = hero_type
	return c


## Hire mercenary `hero_type` at neutral tavern `tavern_id` (instant, pays now).
static func hire(at_tick: int, by_player: int, tavern_id: int, hero_type: String):
	var c = _make(Type.HIRE, at_tick, by_player, [] as Array[int], false)
	c.target_id = tavern_id
	c.type_id = hero_type
	return c


## Patrol between the unit's position and `pos`, fighting on the way. Shift
## while patrolling adds `pos` as another waypoint of the loop.
static func patrol(at_tick: int, by_player: int, ids: Array[int], pos: Vector2i, shift := false):
	var c = _make(Type.PATROL, at_tick, by_player, ids, shift)
	c.target_pos = pos
	return c


## Right-click on loot: the first of the units that can use the pickup
## (world.loot.pickups() id) walks over and consumes it.
static func pickup(at_tick: int, by_player: int, ids: Array[int], pickup_id: int):
	var c = _make(Type.PICKUP, at_tick, by_player, ids, false)
	c.target_id = pickup_id
	return c


## Map reveal on or off for the whole match (vs bot, sandbox). The sim
## rejects it unless the match allows reveal (world.vision.allow_reveal).
## `reveal`: true / "reveal" = everything visible, false / "normal" = fog.
static func set_fog(at_tick: int, by_player: int, reveal: Variant):
	var c = _make(Type.SET_FOG, at_tick, by_player, [] as Array[int], false)
	c.type_id = "reveal" if (reveal is bool and reveal) or str(reveal) == "reveal" else "normal"
	return c


## Rally route for buildings: new units walk the waypoints in order. With
## `append` the points go after the existing route (Shift), else replace it.
static func set_rally(at_tick: int, by_player: int, building_ids: Array[int], points: Array[Dictionary], append := false):
	var c = _make(Type.SET_RALLY, at_tick, by_player, building_ids, append)
	c.rally.assign(points)
	return c


static func clear_rally(at_tick: int, by_player: int, building_ids: Array[int]):
	return _make(Type.CLEAR_RALLY, at_tick, by_player, building_ids, false)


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


## Hold position: stay put and only fight what comes into attack range.
## New types go at the end of the enum so recorded replays keep their meaning.
static func hold(at_tick: int, by_player: int, ids: Array[int], shift := false):
	return _make(Type.HOLD, at_tick, by_player, ids, shift)


## Units walk into `building_id` and evolve. `units` is one id or an array:
## a group spreads over the player's buildings of that type, nearest free
## slot first (sim/mutation_rules.gd). `mut_id` may be empty: each unit then
## takes the building's default step for its type (a type mutation, else the
## ascension it qualifies for, else the infusion). `aspect` picks at a fork.
static func mutate(at_tick: int, by_player: int, units: Variant, building_id: int, mut_id: String = "",
		shift := false, pick_aspect := ""):
	var ids: Array[int] = []
	if units is Array:
		for id: Variant in units:
			ids.append(int(id))
	else:
		ids.append(int(units))
	var c = _make(Type.MUTATE, at_tick, by_player, ids, shift)
	c.target_id = building_id
	c.mutation_id = mut_id
	c.aspect = pick_aspect
	return c


## Units inside a building come back out with the full cost refunded; units
## still walking or queued at the door just stop.
static func cancel_mutation(at_tick: int, by_player: int, ids: Array[int]):
	return _make(Type.CANCEL_MUTATE, at_tick, by_player, ids, false)


func describe() -> String:
	# Rejections describe bad commands too: an unknown type or a huge id list
	# must not crash or flood the log.
	var type_name: String = Type.keys()[type] if type >= 0 and type < Type.size() else "TYPE_%d" % type
	var ids: Variant = unit_ids if unit_ids.size() <= 16 else "[%d ids]" % unit_ids.size()
	return "%s@%d p%d %s -> %s/%d %s%s%s%s%s%s" % [type_name, tick, player, ids, target_pos, target_id,
		mutation_id, aspect, type_id, ability_id, " (queued)" if queued else "", " (pace)" if keep_pace else ""]
