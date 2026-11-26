## Balance numbers for reports and sanity tests: real cost through the
## mutation chain, DPS (raw and through the damage table), effective HP, a
## Lanchester-style efficiency score, and equal-budget sim duels.
## Floats are fine here: nothing in this file feeds sim state.
extends RefCounted

const Fixed = preload("fixed.gd")
const GameData = preload("game_data.gd")
const World = preload("world.gd")
const Command = preload("command.gd")

## Units with this tag cost nothing (hero summons) and are left out of
## efficiency comparisons.
const TAG_SUMMONED := "summoned"


## Resources to field one `unit_id`: its own cost plus, for mutated units, the
## cheapest source unit and mutation (a Soldier = Worker + mutation).
static func total_cost(data: GameData, unit_id: String, _seen: Dictionary = {}) -> Dictionary:
	var u: GameData.UnitDef = data.units[unit_id]
	var best := u.cost.duplicate()
	if _seen.has(unit_id):
		return best
	_seen[unit_id] = true
	var ids := data.mutations.keys()
	ids.sort()
	var best_sum := -1
	for mid: String in ids:
		var m: GameData.MutationDef = data.mutations[mid]
		if m.to_unit != unit_id or not data.units.has(m.from_unit):
			continue
		var c := _add(_add(total_cost(data, m.from_unit, _seen.duplicate()), m.cost), u.cost)
		if best_sum < 0 or cost_sum(c) < best_sum:
			best = c
			best_sum = cost_sum(c)
	return best


## Clock settings frozen mid-day or mid-night (rules lengths), or {} (off).
static func frozen_clock(data: GameData, time_of_day: String) -> Dictionary:
	if time_of_day.is_empty() or data.day_night.is_empty():
		return {}
	var s := data.day_night.duplicate()
	var day := float(s.get("day_seconds", 300.0))
	var night := float(s.get("night_seconds", 180.0))
	s["frozen"] = true
	s["start_seconds"] = day / 2.0 if time_of_day == "day" else day + night / 2.0
	return s


static func cost_sum(c: Dictionary) -> int:
	var n := 0
	for k: String in c:
		n += int(c[k])
	return n


static func _add(a: Dictionary, b: Dictionary) -> Dictionary:
	var out := a.duplicate()
	for k: String in b:
		out[k] = int(out.get(k, 0)) + int(b[k])
	return out


static func cooldown_seconds(u: GameData.UnitDef) -> float:
	return float(u.attack_cooldown_ticks) / Fixed.TICK_RATE


static func dps(u: GameData.UnitDef) -> float:
	if u.attack_damage <= 0:
		return 0.0
	return u.attack_damage / cooldown_seconds(u)


## DPS against an armor type with `armor` points, through the sim's damage
## math (table, then armor), ignoring bonus_vs tags.
static func dps_vs(data: GameData, u: GameData.UnitDef, armor_type: String, armor: int = 0) -> float:
	if u.attack_damage <= 0:
		return 0.0
	var raw := u.attack_damage * data.damage_percent(u.damage_type, armor_type) / 100
	var hit := World.damage_against(raw, armor) if raw > 0 else 0
	return hit / cooldown_seconds(u)


## WC3-style effective HP (armor 6% per point), as in BALANCE_NOTES.
static func ehp(u: GameData.UnitDef) -> float:
	return u.hp * (1.0 + 0.06 * u.armor)


## DPS x eHP / cost^2 x 100: doubles when a unit is as good for half the price.
static func power_per_cost2(data: GameData, u: GameData.UnitDef) -> float:
	var c := cost_sum(total_cost(data, u.id))
	if c <= 0:
		return 0.0
	return dps(u) * ehp(u) / float(c * c) * 100.0


## Combat units worth comparing: they attack, cost something and aren't workers.
## Units whose value is not DPS x HP (a kamikaze dies on its first hit, a
## buffer, trapper or volley archer works through abilities): sim/tests/balance_matrix.gd
## measures them in armies instead of with power/cost².
const NOT_LINE_TAGS: Array[String] = ["kamikaze", "support", "trapper", "volley"]


## Line fighters only (see NOT_LINE_TAGS).
static func line_fighters(data: GameData) -> Array[String]:
	var out: Array[String] = []
	for id in fighters(data):
		var u: GameData.UnitDef = data.units[id]
		var line := true
		for tag in NOT_LINE_TAGS:
			if u.has_tag(tag):
				line = false
		if line:
			out.append(id)
	return out


static func fighters(data: GameData) -> Array[String]:
	var out: Array[String] = []
	for id: String in data.units:
		var u: GameData.UnitDef = data.units[id]
		if u.attack_damage > 0 and not u.has_tag(GameData.TAG_WORKER) and not u.has_tag(TAG_SUMMONED) \
				and cost_sum(total_cost(data, id)) > 0:
			out.append(id)
	out.sort()
	return out


## Equal-budget fight on open ground: as many of each as `budget` buys (at
## least one), lined up 12 apart and attack-moving into each other.
## Returns {"winner": 0|1|-1, "a": n, "b": n, "left_a": n, "left_b": n,
## "hp_left": fraction of the winner's starting HP, "ticks": n}.
## `time_of_day` "" fights with the clock off (base stats, no day/night bias);
## "day" or "night" freezes the clock in the middle of that phase.
static func duel(data: GameData, a: String, b: String, budget: int, max_ticks: int = 4000,
		time_of_day: String = "") -> Dictionary:
	var w := World.new(data, 7, 2)
	w.configure_day_night(frozen_clock(data, time_of_day))
	var counts := []
	var start_hp := [0, 0]
	for side in 2:
		var id := a if side == 0 else b
		var n := maxi(1, roundi(float(budget) / maxf(1.0, cost_sum(total_cost(data, id)))))
		counts.append(n)
		var ids: Array[int] = []
		for i in n:
			var x := 0.0 if side == 0 else 12.0
			var y := (i - n / 2.0) * 1.4
			var e := w.spawn_unit(id, side, Vector2i(Fixed.from_float(x - (i % 2) * 1.2 * (1 - 2 * side)), Fixed.from_float(y)))
			ids.append(e.id)
			start_hp[side] += e.hp
		w.issue(Command.attack_move(0, side, ids, Vector2i(Fixed.from_float(12.0 - 12.0 * side), 0)))
	var left := [0, 0]
	var hp := [0, 0]
	for t in max_ticks:
		w.step()
		left = [0, 0]
		hp = [0, 0]
		for e in w.entities():
			if e.is_unit():
				left[e.owner] += 1
				hp[e.owner] += e.hp
		if left[0] == 0 or left[1] == 0:
			break
	var winner := -1
	if left[0] > 0 and left[1] == 0:
		winner = 0
	elif left[1] > 0 and left[0] == 0:
		winner = 1
	return {"winner": winner, "a": counts[0], "b": counts[1], "left_a": left[0], "left_b": left[1],
		"hp_left": float(hp[winner]) / start_hp[winner] if winner >= 0 else 0.0, "ticks": w.tick}
