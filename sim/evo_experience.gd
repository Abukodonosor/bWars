## Combat experience a unit has earned toward its next evolution: hits
## landed, kills, distinct battles, damage dealt and taken, healing done and
## time alive. Counted from the sim's own events (Evolution.count), so it is
## deterministic. Each evolution consumes part of it (MutationDef.consume_pct)
## and the new unit carries the rest, so the next step needs fresh fighting.
extends RefCounted

const Fixed = preload("fixed.gd")

## Ticks without hitting or being hit before the next fight counts as a new battle.
const BATTLE_GAP_TICKS := 5 * Fixed.TICK_RATE

const STATS: Array[String] = ["hits", "kills", "battles", "damage_dealt", "damage_taken", "heals_done", "time_alive"]

var hits: int = 0
var kills: int = 0
var battles: int = 0
var damage_dealt: int = 0
var damage_taken: int = 0
var heals_done: int = 0
## time_alive = now - alive_since (ticks); consuming moves alive_since forward.
var alive_since: int = 0
## Last tick this unit hit or was hit (-1 = never): battles start after a gap.
var last_combat: int = -1


func value(stat: String, now: int) -> int:
	if stat == "time_alive":
		return now - alive_since
	return int(get(stat))


## Marks combat this tick; a new battle when the last one ended a while ago.
func touch_combat(now: int) -> void:
	if last_combat < 0 or now - last_combat > BATTLE_GAP_TICKS:
		battles += 1
	last_combat = now


## What remains after an evolution consumes `pct` percent of everything.
func consumed(pct: int, now: int):
	var keep := 100 - clampi(pct, 0, 100)
	var r = get_script().new()
	r.hits = hits * keep / 100
	r.kills = kills * keep / 100
	r.battles = battles * keep / 100
	r.damage_dealt = damage_dealt * keep / 100
	r.damage_taken = damage_taken * keep / 100
	r.heals_done = heals_done * keep / 100
	r.alive_since = now - (now - alive_since) * keep / 100
	r.last_combat = last_combat
	return r


func to_dict(now: int) -> Dictionary:
	var out := {}
	for s in STATS:
		out[s] = value(s, now)
	return out


func hash_into(h) -> void:
	for v in [hits, kills, battles, damage_dealt, damage_taken, heals_done, alive_since, last_combat]:
		h.add_int(v)
