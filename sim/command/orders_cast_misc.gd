## Command factories moved out of command.gd (300-line rule): cast, learn, autocast, revive, research, hire,
## patrol, pickup, fog, rally, stop, hold, surround and mutate orders.
## Code is verbatim; command.gd forwards each one, so Command.X still works.
## _make and Type resolve to Command's own (instances are Commands).
extends RefCounted

const Command = preload("res://sim/command.gd")
const Type = Command.Type


static func _make(t: Command.Type, at_tick: int, by_player: int, ids: Array[int], shift: bool):
	return Command._make(t, at_tick, by_player, ids, shift)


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
## Research the next level of `line` (data/upgrades) at `building_id`.
static func research(at_tick: int, by_player: int, building_id: int, line: String):
	var c = _make(Type.RESEARCH, at_tick, by_player, [] as Array[int], false)
	c.target_id = building_id
	c.ability_id = line
	return c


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


## Drops the current order. Units already inside a building mutating keep
## going (the cost is paid; WC3/SC2 morphs are not interruptible by Stop).
static func stop(at_tick: int, by_player: int, ids: Array[int]):
	return _make(Type.STOP, at_tick, by_player, ids, false)


## Hold position: stay put and only fight what comes into attack range.
## New types go at the end of the enum so recorded replays keep their meaning.
static func hold(at_tick: int, by_player: int, ids: Array[int], shift := false):
	return _make(Type.HOLD, at_tick, by_player, ids, shift)


## Ring an enemy unit (sim/surround.gd): evenly spaced at attack range, held
## and re-formed until it dies. `hold_ring`: keep the ring for the rules'
## hold_ring_seconds, then stop.
static func surround(at_tick: int, by_player: int, ids: Array[int], target: int, shift := false, hold_ring := false):
	var c = _make(Type.HOLD_RING if hold_ring else Type.SURROUND, at_tick, by_player, ids, shift)
	c.target_id = target
	return c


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
