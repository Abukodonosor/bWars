## Race cancel costs (docs/CANCEL.md): data "cancel_rules" in each faction
## file, with per-building overrides in the building file:
##   {"construction": {"refund_pct", "worker_loss": "none" | chance 0..1},
##    "upgrade": {"refund_pct"}, "queue": {"refund_pct"},
##    "demolish": {"refund_pct", "time" (seconds)}}
## A missing part falls back to the race's, then to DEFAULTS. Chances are
## kept as integer milli so the worker-loss roll is deterministic.
extends RefCounted

const Fixed = preload("fixed.gd")
const GameData = preload("game_data.gd")

const DEFAULTS := {
	"construction": {"refund_pct": 75, "worker_loss": "none"},
	"upgrade": {"refund_pct": 90},
	"queue": {"refund_pct": 100},
	"demolish": {"refund_pct": 30, "time": 10.0},
}
## Builders can only be lost when the site was more than this far along.
const WORKER_LOSS_MIN_PROGRESS_PCT := 30


## One part of the rules for a building: defaults < race < building.
static func part(data: GameData, b: GameData.BuildingDef, kind: String) -> Dictionary:
	var out: Dictionary = (DEFAULTS.get(kind, {}) as Dictionary).duplicate()
	var f: GameData.FactionDef = data.factions.get(b.faction) if b != null else null
	for src: Dictionary in [f.cancel_rules if f != null else {}, b.cancel_rules if b != null else {}]:
		var p: Variant = src.get(kind)
		if p is Dictionary:
			out.merge(p, true)
	return out


static func refund_pct(data: GameData, b: GameData.BuildingDef, kind: String) -> int:
	return clampi(int(part(data, b, kind).get("refund_pct", 100)), 0, 100)


## Chance in milli (0..1000) that a builder dies when its site is cancelled.
static func worker_loss_milli(data: GameData, b: GameData.BuildingDef) -> int:
	var v: Variant = part(data, b, "construction").get("worker_loss", "none")
	if v is int or v is float:
		return clampi(roundi(float(v) * 1000.0), 0, 1000)
	return 0


static func demolish_ticks(data: GameData, b: GameData.BuildingDef) -> int:
	return maxi(1, Fixed.seconds_to_ticks(float(part(data, b, "demolish").get("time", 10.0))))


## `pct` percent of every resource in `cost`, rounded down.
static func refund(cost: Dictionary, pct: int) -> Dictionary:
	var out := {}
	for k: String in cost:
		out[k] = int(cost[k]) * pct / 100
	return out
