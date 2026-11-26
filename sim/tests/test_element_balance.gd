## The element ring on real data: Water > Fire > Metal > Earth > Water.
## Duel format (docs/EVOLUTION_TREES.md, "Element balance"): Soldiers with two
## points of one element, 4v4, the row side starting at 100/85/70/55%
## HP, both spawn sides: 8 games per pair. A counter must win 60-75% (it
## overcomes most handicaps, not all) and no element may win over 60% of its
## games overall.
extends "test_case.gd"

const DataLoader = preload("res://sim/data_loader.gd")
const World = preload("res://sim/world.gd")
const Command = preload("res://sim/command.gd")
const EvoRecord = preload("res://sim/evo_record.gd")
const Fixed = preload("res://sim/fixed.gd")

const ELEMENTS: Array[String] = ["fire", "water", "earth", "metal"]
## attacker -> the element it counters.
const BEATS := {"water": "fire", "fire": "metal", "metal": "earth", "earth": "water"}
const SIZES: Array[int] = [4]
const HANDICAPS: Array[int] = [100, 85, 70, 55]

var _data


func test_ring_holds_and_no_element_dominates() -> void:
	_data = DataLoader.load_dir(DataLoader.default_data_dir())
	var rate := {}
	for a in ELEMENTS:
		for b in ELEMENTS:
			if a != b:
				rate[a + ">" + b] = _win_rate(a, b)
	for a in ELEMENTS:
		var line := "    %-6s" % a
		var total := 0.0
		for b in ELEMENTS:
			if a == b:
				line += "    -"
				continue
			line += " %4d" % roundi(100.0 * rate[a + ">" + b])
			total += rate[a + ">" + b]
		var overall := total / 3.0
		print(line, "   overall %d%%" % roundi(100.0 * overall))
		check(overall <= 0.6, "%s wins %d%% overall (max 60%%)" % [a, roundi(100.0 * overall)])
	for a: String in BEATS:
		var r: float = rate[a + ">" + BEATS[a]]
		check(r >= 0.6 and r <= 0.75, "%s counters %s: %d%% (want 60-75%%)" % [a, BEATS[a], roundi(100.0 * r)])


func _win_rate(a: String, b: String) -> float:
	var wins := 0.0
	var games := 0
	for size in SIZES:
		for hp in HANDICAPS:
			for side in 2:
				var r := _duel(a, b, size, hp, side == 1)
				wins += 1.0 if r > 0 else (0.5 if r == 0 else 0.0)
				games += 1
	return wins / games


## +1 when `a` (starting at hp_pct) wins, -1 when `b` wins, 0 for a draw.
func _duel(a: String, b: String, n: int, hp_pct: int, swap: bool) -> int:
	var w := World.new(_data, n * 7, 2)
	var side_a := 1 if swap else 0
	var ia := _army(w, side_a, n, 5.0 if swap else -5.0, a, hp_pct)
	var ib := _army(w, 1 - side_a, n, -5.0 if swap else 5.0, b, 100)
	w.issue(Command.attack_move(0, side_a, ia, Vector2i(Fixed.from_float(-8.0 if swap else 8.0), 0)))
	w.issue(Command.attack_move(0, 1 - side_a, ib, Vector2i(Fixed.from_float(8.0 if swap else -8.0), 0)))
	for t in 2400:
		w.step()
		var alive := [0, 0]
		for e in w.entities():
			if e.is_unit() and e.alive and e.owner >= 0:
				alive[e.owner] += 1
		if alive[0] == 0 or alive[1] == 0:
			if alive[side_a] > 0:
				return 1
			return -1 if alive[1 - side_a] > 0 else 0
	return 0


func _army(w, owner: int, n: int, x: float, element: String, hp_pct: int) -> Array[int]:
	var ids: Array[int] = []
	for i in n:
		var u = w.spawn_unit("ant_soldier", owner, Vector2i(Fixed.from_float(x), Fixed.from_float((i - n / 2.0) * 1.3)))
		var r := EvoRecord.new()
		r.aspects[element] = 2
		r.last_aspect = element
		w.evolution.attach(u, r)
		u.hp = maxi(1, w.max_hp(u) * hp_pct / 100)
		ids.append(u.id)
	return ids
