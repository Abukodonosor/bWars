## A player order for the sim. The client (or a replay, or the network) only
## ever talks to the sim through these.
##
## The order factories live in sim/command/ (300-line rule); the one-line
## forwarders below keep every Command.X factory where callers expect it.
extends RefCounted

const OrdersMoveBuild = preload("command/orders_move_build.gd")
const OrdersCastMisc = preload("command/orders_cast_misc.gd")
const OrdersDebug = preload("command/orders_debug.gd")

enum Type { MOVE, GATHER, MUTATE, STOP, ATTACK_MOVE, BUILD, TRAIN, BURROW, ENTER_TUNNEL, LINK_TUNNEL, COLLAPSE_TUNNEL, ATTACK, HOLD,
	CAST, LEARN, AUTOCAST, REVIVE, PATROL, CANCEL_BUILD, PICKUP, SET_FOG, CANCEL_MUTATE, HIRE, SET_RALLY, CLEAR_RALLY,
	DEBUG, SURROUND, HOLD_RING, RESEARCH, CANCEL_QUEUE_SLOT, CANCEL_UPGRADE, DEMOLISH, FOLLOW }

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
## ATTACK on an own unit or building (or an ally's with allow_ally_attack):
## only accepted with force (sim/force_attack.gd, A-click / Ctrl+right-click).
var force := false
## Set by CommandQueue; breaks ties so same-tick commands apply in issue order.
var seq: int = -1
## DEBUG only: the sandbox operation (sim/sandbox.gd OPS) and its number
## argument (count, amount, level, or 1/0 for a toggle).
var debug_op: String = ""
var amount: int = 0


# --- Factories in command/orders_move_build.gd ---

static func move(at_tick: int, by_player: int, ids: Array[int], pos: Vector2i, shift := false, pace := false): return OrdersMoveBuild.move(at_tick, by_player, ids, pos, shift, pace)

static func attack_move(at_tick: int, by_player: int, ids: Array[int], pos: Vector2i, shift := false, pace := false): return OrdersMoveBuild.attack_move(at_tick, by_player, ids, pos, shift, pace)

static func attack(at_tick: int, by_player: int, ids: Array[int], target: int, shift := false, force := false): return OrdersMoveBuild.attack(at_tick, by_player, ids, target, shift, force)

static func gather(at_tick: int, by_player: int, ids: Array[int], node_id: int, shift := false): return OrdersMoveBuild.gather(at_tick, by_player, ids, node_id, shift)

static func build(at_tick: int, by_player: int, worker_id: int, building_type: String, pos: Vector2i, shift := false): return OrdersMoveBuild.build(at_tick, by_player, worker_id, building_type, pos, shift)

static func build_resume(at_tick: int, by_player: int, worker_id: int, building_id: int, shift := false): return OrdersMoveBuild.build_resume(at_tick, by_player, worker_id, building_id, shift)

static func build_group(at_tick: int, by_player: int, ids: Array[int], building_type: String, pos: Vector2i, shift := false): return OrdersMoveBuild.build_group(at_tick, by_player, ids, building_type, pos, shift)

static func join_build(at_tick: int, by_player: int, ids: Array[int], building_id: int, shift := false): return OrdersMoveBuild.join_build(at_tick, by_player, ids, building_id, shift)

static func cancel_build(at_tick: int, by_player: int, building_id: int): return OrdersMoveBuild.cancel_build(at_tick, by_player, building_id)

static func follow(at_tick: int, by_player: int, ids: Array[int], target: int, shift := false): return OrdersMoveBuild.follow(at_tick, by_player, ids, target, shift)

static func cancel_queue_slot(at_tick: int, by_player: int, building_id: int, slot: int): return OrdersMoveBuild.cancel_queue_slot(at_tick, by_player, building_id, slot)

static func cancel_upgrade(at_tick: int, by_player: int, building_id: int): return OrdersMoveBuild.cancel_upgrade(at_tick, by_player, building_id)

static func demolish(at_tick: int, by_player: int, building_id: int): return OrdersMoveBuild.demolish(at_tick, by_player, building_id)

static func train(at_tick: int, by_player: int, building_id: int, unit_type: String): return OrdersMoveBuild.train(at_tick, by_player, building_id, unit_type)

static func burrow(at_tick: int, by_player: int, ids: Array[int], down: bool): return OrdersMoveBuild.burrow(at_tick, by_player, ids, down)

static func enter_tunnel(at_tick: int, by_player: int, ids: Array[int], entrance_id: int, shift := false): return OrdersMoveBuild.enter_tunnel(at_tick, by_player, ids, entrance_id, shift)

static func link_tunnel(at_tick: int, by_player: int, entrance_a: int, entrance_b: int): return OrdersMoveBuild.link_tunnel(at_tick, by_player, entrance_a, entrance_b)

static func collapse_tunnel(at_tick: int, by_player: int, entrance_id: int): return OrdersMoveBuild.collapse_tunnel(at_tick, by_player, entrance_id)


# --- Factories in command/orders_cast_misc.gd ---

static func cast(at_tick: int, by_player: int, ids: Array[int], ability: String, target: int = -1, pos := Vector2i.ZERO, shift := false): return OrdersCastMisc.cast(at_tick, by_player, ids, ability, target, pos, shift)

static func learn(at_tick: int, by_player: int, hero_id: int, ability: String): return OrdersCastMisc.learn(at_tick, by_player, hero_id, ability)

static func autocast(at_tick: int, by_player: int, ids: Array[int], ability: String, on: bool): return OrdersCastMisc.autocast(at_tick, by_player, ids, ability, on)

static func revive(at_tick: int, by_player: int, altar_id: int, hero_type: String): return OrdersCastMisc.revive(at_tick, by_player, altar_id, hero_type)

static func research(at_tick: int, by_player: int, building_id: int, line: String): return OrdersCastMisc.research(at_tick, by_player, building_id, line)

static func hire(at_tick: int, by_player: int, tavern_id: int, hero_type: String): return OrdersCastMisc.hire(at_tick, by_player, tavern_id, hero_type)

static func patrol(at_tick: int, by_player: int, ids: Array[int], pos: Vector2i, shift := false): return OrdersCastMisc.patrol(at_tick, by_player, ids, pos, shift)

static func pickup(at_tick: int, by_player: int, ids: Array[int], pickup_id: int): return OrdersCastMisc.pickup(at_tick, by_player, ids, pickup_id)

static func set_fog(at_tick: int, by_player: int, reveal: Variant): return OrdersCastMisc.set_fog(at_tick, by_player, reveal)

static func set_rally(at_tick: int, by_player: int, building_ids: Array[int], points: Array[Dictionary], append := false): return OrdersCastMisc.set_rally(at_tick, by_player, building_ids, points, append)

static func clear_rally(at_tick: int, by_player: int, building_ids: Array[int]): return OrdersCastMisc.clear_rally(at_tick, by_player, building_ids)

static func stop(at_tick: int, by_player: int, ids: Array[int]): return OrdersCastMisc.stop(at_tick, by_player, ids)

static func hold(at_tick: int, by_player: int, ids: Array[int], shift := false): return OrdersCastMisc.hold(at_tick, by_player, ids, shift)

static func surround(at_tick: int, by_player: int, ids: Array[int], target: int, shift := false, hold_ring := false): return OrdersCastMisc.surround(at_tick, by_player, ids, target, shift, hold_ring)

static func mutate(at_tick: int, by_player: int, units: Variant, building_id: int, mut_id: String = "", shift := false, pick_aspect := ""): return OrdersCastMisc.mutate(at_tick, by_player, units, building_id, mut_id, shift, pick_aspect)

static func cancel_mutation(at_tick: int, by_player: int, ids: Array[int]): return OrdersCastMisc.cancel_mutation(at_tick, by_player, ids)


# --- Factories in command/orders_debug.gd ---

static func _debug(at_tick: int, by_player: int, op: String, ids: Array[int] = [] as Array[int]): return OrdersDebug._debug(at_tick, by_player, op, ids)

static func debug_spawn(at_tick: int, by_player: int, type: String, owner: int, pos: Vector2i, count := 1): return OrdersDebug.debug_spawn(at_tick, by_player, type, owner, pos, count)

static func debug_resources(at_tick: int, by_player: int, player: int, amount: int): return OrdersDebug.debug_resources(at_tick, by_player, player, amount)

static func debug_unlimited(at_tick: int, by_player: int, player: int, on: bool): return OrdersDebug.debug_unlimited(at_tick, by_player, player, on)

static func debug_instant_build(at_tick: int, by_player: int, on: bool): return OrdersDebug.debug_instant_build(at_tick, by_player, on)

static func debug_instant_mutation(at_tick: int, by_player: int, on: bool): return OrdersDebug.debug_instant_mutation(at_tick, by_player, on)

static func debug_hero_level(at_tick: int, by_player: int, hero_id: int, level: int): return OrdersDebug.debug_hero_level(at_tick, by_player, hero_id, level)

static func debug_skill_points(at_tick: int, by_player: int, hero_id: int, points: int): return OrdersDebug.debug_skill_points(at_tick, by_player, hero_id, points)

static func debug_heal_all(at_tick: int, by_player: int, owner := -999): return OrdersDebug.debug_heal_all(at_tick, by_player, owner)

static func debug_set_hp(at_tick: int, by_player: int, ids: Array[int], percent: int): return OrdersDebug.debug_set_hp(at_tick, by_player, ids, percent)

static func debug_kill(at_tick: int, by_player: int, ids: Array[int]): return OrdersDebug.debug_kill(at_tick, by_player, ids)

static func debug_remove(at_tick: int, by_player: int, ids: Array[int]): return OrdersDebug.debug_remove(at_tick, by_player, ids)

static func debug_clear_enemy(at_tick: int, by_player: int): return OrdersDebug.debug_clear_enemy(at_tick, by_player)

static func debug_god(at_tick: int, by_player: int, ids: Array[int], on: bool): return OrdersDebug.debug_god(at_tick, by_player, ids, on)

static func debug_passive(at_tick: int, by_player: int, player: int, on: bool): return OrdersDebug.debug_passive(at_tick, by_player, player, on)


static func _make(t: Type, at_tick: int, by_player: int, ids: Array[int], shift: bool):
	var c = new()
	c.type = t
	c.tick = at_tick
	c.player = by_player
	c.unit_ids = ids.duplicate()
	c.queued = shift
	return c


# --- Serialisation (sandbox snapshots, replays) ---

func to_dict() -> Dictionary:
	var d := {"type": Type.keys()[type], "tick": tick, "player": player}
	if not unit_ids.is_empty():
		d["ids"] = unit_ids.duplicate()
	if target_pos != Vector2i.ZERO:
		d["pos"] = [target_pos.x, target_pos.y]
	if target_id != -1:
		d["target"] = target_id
	for k: String in ["mutation_id", "aspect", "type_id", "ability_id", "debug_op"]:
		if not str(get(k)).is_empty():
			d[k] = get(k)
	if amount != 0:
		d["amount"] = amount
	if not rally.is_empty():
		var points: Array = []
		for r: Dictionary in rally:
			var q := r.duplicate()
			if q.get("pos") is Vector2i:
				q["pos"] = [q["pos"].x, q["pos"].y]
			points.append(q)
		d["rally"] = points
	if queued:
		d["queued"] = true
	if keep_pace:
		d["pace"] = true
	if force:
		d["force"] = true
	return d


## Inverse of to_dict; null for an unknown type (a newer build's command).
static func from_dict(d: Dictionary):
	var t: int = Type.keys().find(str(d.get("type", "")))
	if t < 0:
		return null
	var ids: Array[int] = []
	for i: Variant in d.get("ids", []):
		ids.append(int(i))
	var c = _make(t, int(d.get("tick", 0)), int(d.get("player", 0)), ids, bool(d.get("queued", false)))
	var p: Array = d.get("pos", [0, 0])
	c.target_pos = Vector2i(int(p[0]), int(p[1]))
	c.target_id = int(d.get("target", -1))
	for k: String in ["mutation_id", "aspect", "type_id", "ability_id", "debug_op"]:
		c.set(k, str(d.get(k, "")))
	c.amount = int(d.get("amount", 0))
	for r: Variant in d.get("rally", []):
		if r is Dictionary:
			var q: Dictionary = r.duplicate()
			if q.get("pos") is Array and q["pos"].size() == 2:
				q["pos"] = Vector2i(int(q["pos"][0]), int(q["pos"][1]))
			if q.has("target_id"):
				q["target_id"] = int(q["target_id"])
			c.rally.append(q)
	c.keep_pace = bool(d.get("pace", false))
	c.force = bool(d.get("force", false))
	return c


func describe() -> String:
	# Rejections describe bad commands too: an unknown type or a huge id list
	# must not crash or flood the log.
	var type_name: String = Type.keys()[type] if type >= 0 and type < Type.size() else "TYPE_%d" % type
	var ids: Variant = unit_ids if unit_ids.size() <= 16 else "[%d ids]" % unit_ids.size()
	return "%s@%d p%d %s -> %s/%d %s%s%s%s%s%s%s" % [type_name, tick, player, ids, target_pos, target_id,
		mutation_id, aspect, type_id, ability_id, " (queued)" if queued else "", " (pace)" if keep_pace else "",
		" %s(%d)" % [debug_op, amount] if type == Type.DEBUG else ""]
