## Bot base layer: shared state, the money and supply ledger, and small
## helpers. Pending spending (builders and mutators still walking) is held
## here until the sim pays it, so no order fails for lack of money.
## bot_orders.gd extends this; bot.gd extends that.
extends RefCounted

const Fixed = preload("../fixed.gd")
const GameData = preload("../game_data.gd")
const Entity = preload("../entity.gd")
const Snapshot = preload("snapshot.gd")
const BotLog = preload("bot_log.gd")

var world
var player := 0
var difficulty: Dictionary = {}
var snap := Snapshot.new()
## Commands left this tick (the APM budget).
var commands_left := 0
## Counters for tests and the HUD.
var stats := {"commands": 0, "rejected": 0, "reasons": {}, "last_rejected": ""}
## Short description of the last decision (HUD).
var last_action := "Starting up":
	set(v):
		if v != last_action:
			debug_log.add(world.tick if world != null else 0, "decide", v)
		last_action = v
## Decision and rejection log (off unless enabled; bot_log.gd).
var debug_log := BotLog.new()

## Pending spending: key -> {"kind", "cost", "supply", "units", "tick", "type", "pos"}.
var _jobs: Dictionary = {}
## Money set aside for the next build-order step (production leaves it alone).
var soft_reserve: Dictionary = {}
var _paid_seq := 0


# --- Money ledger ---

func bank(res: String) -> int:
	return int(world.players[player].get(res, 0))


func reserved(res: String) -> int:
	var n := 0
	for k: String in _jobs:
		n += int(_jobs[k]["cost"].get(res, 0))
	return n


func reserved_supply() -> int:
	var n := 0
	for k: String in _jobs:
		n += int(_jobs[k]["supply"])
	return n


## What can still be spent: the bank minus pending jobs (and, unless
## `ignore_soft`, minus what the build order is saving for).
func available(res: String, ignore_soft := false) -> int:
	var n := bank(res) - reserved(res)
	if not ignore_soft:
		n -= int(soft_reserve.get(res, 0))
	return n


func can_afford(cost: Dictionary, ignore_soft := false) -> bool:
	for k: String in cost:
		if available(k, ignore_soft) < int(cost[k]):
			return false
	return true


func free_supply() -> int:
	return snap.supply_cap - snap.supply_used - reserved_supply()


func add_job(key: String, kind: String, cost: Dictionary, supply: int, units: Array, type_id := "",
		pos := Vector2i.ZERO) -> void:
	_jobs[key] = {"kind": kind, "cost": cost.duplicate(), "supply": supply, "units": units.duplicate(),
		"tick": world.tick, "type": type_id, "pos": pos}


func has_job(key: String) -> bool:
	return _jobs.has(key)


func jobs_of_kind(kind: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for k: String in _jobs:
		if _jobs[k]["kind"] == kind:
			out.append(_jobs[k])
	return out


## Drops jobs the sim has paid for (or that can no longer happen).
func _reconcile_jobs() -> void:
	for key: String in _jobs.keys():
		var j: Dictionary = _jobs[key]
		if world.tick <= int(j["tick"]):
			continue
		var pending := false
		for id: int in j["units"]:
			var u: Entity = world.get_entity(id)
			if u == null:
				continue
			if j["kind"] == "build" and u.order == Entity.Order.BUILD and u.target_id < 0 \
					and u.build_type == j["type"] and u.target_pos == j["pos"]:
				pending = true
			elif j["kind"] == "mutate" and u.order == Entity.Order.MUTATE and not u.mutating:
				pending = true
		if not pending:
			_jobs.erase(key)


## Unit ids with a pending job (builders walking, mutators walking).
func busy_unit(id: int) -> bool:
	for k: String in _jobs:
		if (_jobs[k]["units"] as Array).has(id):
			return true
	return false


# --- Helpers shared by the managers ---

func unit_def(e: Entity) -> GameData.UnitDef:
	return world.data.units.get(e.type_id)


func is_night() -> bool:
	var dn = world.get("day_night")
	return dn != null and dn.has_method("is_night") and dn.is_night()


## Game seconds since the match began.
func seconds() -> int:
	return world.tick / Fixed.TICK_RATE


## Fixed-point direction from `a` toward `b`, scaled to `len`.
static func toward(a: Vector2i, b: Vector2i, length: int) -> Vector2i:
	var d := Fixed.dist(a, b)
	if d <= 0:
		return Vector2i.ZERO
	return Vector2i((b.x - a.x) * length / d, (b.y - a.y) * length / d)
