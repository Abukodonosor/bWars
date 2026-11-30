## Balance matrix for the unit roster (docs/UNIT_ROSTER.md, Agent Q).
##   godot --headless --path client -s res://sim/tests/balance_matrix.gd [-- quick]
## Runs deterministic equal-cost battles and exits 1 when balance breaks:
## 1. Every roster unit, fielded as half of an army next to its faction's T1
##    escort, against every other unit fielded the same way (three budgets).
##    Its win rate against that average must stay within 30-70%.
## 2. Counter relationships from the roster doc hold (no inverted counter).
## 3. Colony vs Silk Court, and the Hive (bees) vs each, mixed armies by tier,
##    by day, by night and with the clock off: roughly even (35-65%).
## 4. Red vs Yellow Ants (species overrides applied), by day and by night.
## "quick" runs one budget instead of two; "only=<part>" runs one part.
extends "balance_matrix_counters.gd"


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	quick = args.has("quick")
	# only=matrix|counters|factions|species runs one part (while tuning).
	var only := ""
	for a in args:
		if a.begins_with("only="):
			only = a.substr(5)
	var t0 := Time.get_ticks_msec()
	var data := RB.data_for()
	if only in ["", "matrix"]:
		unit_matrix(data)
	if only in ["", "counters"]:
		counters(data)
	if only in ["", "factions"]:
		factions(data)
	if only in ["", "species"]:
		species()
	print("\nbalance matrix: %d s" % ((Time.get_ticks_msec() - t0) / 1000))
	if failures.is_empty():
		print("balance matrix: ok")
		quit(0)
	else:
		print("balance matrix: %d failure(s)" % failures.size())
		for f in failures:
			print("  - " + f)
		quit(1)


func unit_matrix(data: GameData) -> void:
	print("== unit matrix (row's army vs column's army, win %, each army = unit 50% (supports, healers, kamikazes 25%) + its faction's T1 escort)")
	var ids := roster(data)
	var n := ids.size()
	var wins := []
	for i in n:
		var row := []
		row.resize(n)
		row.fill(0.0)
		wins.append(row)
	var budgets: Array = [BUDGETS[1]] if quick else BUDGETS
	for i in n:
		for j in range(i + 1, n):
			for budget: int in budgets:
				var r := RB.fight(data, army_for(data, ids[i], budget), army_for(data, ids[j], budget))
				var s := score(r)
				wins[i][j] += s / budgets.size()
				wins[j][i] += (1.0 - s) / budgets.size()
	var header := "%-24s" % ""
	for j in n:
		header += " %3s" % _short(ids[j])
	print(header + "   rate")
	for i in n:
		var line := "%-24s" % ids[i]
		var total := 0.0
		for j in n:
			line += "   -" if i == j else " %3d" % roundi(wins[i][j] * 100.0)
			total += 0.0 if i == j else wins[i][j]
		var rate := total / (n - 1)
		print(line + "   %3d%%" % roundi(rate * 100.0))
		expect(rate >= RATE_MIN and rate <= RATE_MAX, "%s win rate %d%% within %d-%d%%" % [ids[i],
			roundi(rate * 100.0), roundi(RATE_MIN * 100), roundi(RATE_MAX * 100)])


static func _short(id: String) -> String:
	var parts := id.split("_")
	return (parts[0][0] + parts[parts.size() - 1].substr(0, 2)).to_upper()


## Faction pairs for the mixed-army check (first name = side 0).
const FACTION_PAIRS := [["ants", "spiders"], ["bees", "ants"], ["bees", "spiders"]]


func factions(data: GameData) -> void:
	for pair in FACTION_PAIRS:
		print("== %s vs %s (mixed armies at %s, by tier and time of day)" % [pair[0], pair[1], FACTION_BUDGETS])
		var total := 0.0
		var games := 0
		for tier in 3:
			var line := "  T%d:" % (tier + 1)
			for tod in ["", "day", "night"]:
				line += "  %s %s" % [tod if tod != "" else "clock off", pair[0]]
				for budget: int in FACTION_BUDGETS:
					var r := RB.fight(data, RB.army(data, COMPS[pair[0]][tier], budget),
						RB.army(data, COMPS[pair[1]][tier], budget), RB.Formation.LINE, RB.Formation.LINE, tod, 2400)
					line += " %s(%.2f/%.2f)" % [_wl(r), r.value[0], r.value[1]]
					total += score(r)
					games += 1
			print(line)
		var rate := total / games
		expect(rate >= FACTION_MIN and rate <= FACTION_MAX, "%s win %d%% of mixed-army games vs %s (%d-%d%%)" % [
			pair[0], roundi(rate * 100.0), pair[1], roundi(FACTION_MIN * 100), roundi(FACTION_MAX * 100)])


func species() -> void:
	print("== Red vs Yellow Ants (species overrides applied), and each vs Silk Court")
	var data := RB.species_matchup_data(["red_ants", "yellow_ants"])
	var pairs := [["red_ants", "yellow_ants"], ["red_ants", "spiders"], ["yellow_ants", "spiders"]]
	for p in pairs:
		var total := 0.0
		var games := 0
		var line := "  %s vs %s:" % p
		for tier in 3:
			for tod in ["day", "night"]:
				line += " T%d %s " % [tier + 1, tod]
				for budget: int in FACTION_BUDGETS:
					var a := RB.army(data, RB.species_mix(data, p[0], COMPS[p[0]][tier]), budget)
					var b := RB.army(data, RB.species_mix(data, p[1], COMPS[p[1]][tier]), budget)
					var r := RB.fight(data, a, b, RB.Formation.LINE, RB.Formation.LINE, tod, 2400)
					line += _wl(r)
					total += score(r)
					games += 1
		print(line)
		var rate := total / games
		expect(rate >= FACTION_MIN - 0.05 and rate <= FACTION_MAX + 0.05, "%s win %d%% vs %s (%d-%d%%)" % [p[0],
			roundi(rate * 100.0), p[1], roundi((FACTION_MIN - 0.05) * 100), roundi((FACTION_MAX + 0.05) * 100)])


static func _wl(r: Dictionary) -> String:
	return "W" if r.winner == 0 else ("L" if r.winner == 1 else "D")
