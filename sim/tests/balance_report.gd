## Headless balance report for the shipped data:
##   godot --headless --path client -s res://sim/tests/balance_report.gd [-- --budget 600]
## Prints per-unit attack profile, DPS (raw and vs each armor type), eHP and
## cost efficiency, then an equal-budget duel matrix run in the real sim.
## Not a test: it never fails. test_balance.gd holds the hard limits.
extends SceneTree

const Balance = preload("res://sim/balance.gd")
const DataLoader = preload("res://sim/data_loader.gd")
const GameData = preload("res://sim/game_data.gd")
const Fixed = preload("res://sim/fixed.gd")


func _init() -> void:
	var budget := 600
	var args := OS.get_cmdline_user_args()
	var i := args.find("--budget")
	if i >= 0 and i + 1 < args.size():
		budget = int(args[i + 1])
	var data := DataLoader.load_dir(DataLoader.default_data_dir())
	if not data.is_valid():
		printerr("data invalid: %s" % [data.errors])
		quit(1)
		return
	_unit_table(data)
	_duels(data, budget)
	_day_night(data, budget)
	quit(0)


func _unit_table(data: GameData) -> void:
	print("## Units (DPS vs armor type assumes 0 armor points; power = DPS x eHP / cost^2 x 100)\n")
	var head := "| unit | kind | dmg type | armor | cost f/m | range | DPS | vs light | vs medium | vs armored | vs structure | eHP | power/cost² |"
	print(head)
	print("|" + "---|".repeat(head.count("|") - 1))
	var ids := data.units.keys()
	ids.sort()
	for id: String in ids:
		var u: GameData.UnitDef = data.units[id]
		if u.attack_damage <= 0:
			continue
		var c := Balance.total_cost(data, id)
		var kind := "ranged" if u.is_ranged() else "melee"
		if u.is_ranged():
			kind += " (%s%s)" % ["homing" if u.projectile_homing else "ballistic",
				", splash %.1f" % Fixed.to_float(u.splash_radius) if u.splash_radius > 0 else ""]
		elif u.splash_radius > 0:
			kind += " (cleave %.1f)" % Fixed.to_float(u.splash_radius)
		print("| %s | %s | %s | %s %d | %d/%d | %.1f | %.1f | %.1f | %.1f | %.1f | %.1f | %d | %.2f |" % [
			id, kind, u.damage_type, u.armor_type, u.armor, c.get("food", 0), c.get("minerals", 0),
			Fixed.to_float(u.attack_range), Balance.dps(u),
			Balance.dps_vs(data, u, "light"), Balance.dps_vs(data, u, "medium"),
			Balance.dps_vs(data, u, "armored"), Balance.dps_vs(data, u, "structure"),
			roundi(Balance.ehp(u)), Balance.power_per_cost2(data, u)])


## Ants are diurnal, spiders nocturnal: the same cross-faction duels at
## noon and at midnight show how much the clock swings a fight.
func _day_night(data: GameData, budget: int) -> void:
	print("\n## Day vs night (%d resources a side; winner and %% of its HP left)\n" % budget)
	print("| ants | spiders | clock off | day | night |")
	print("|---|---|---|---|---|")
	for pair: Array in [["ant_soldier", "spider_trapdoor"], ["ant_spitter", "spider_weaver"],
			["ant_major", "spider_widow"], ["ant_rhino_beetle", "spider_giant_tarantula"]]:
		var cells: Array[String] = []
		for tod: String in ["", "day", "night"]:
			var r := Balance.duel(data, pair[0], pair[1], budget, 4000, tod)
			var who: String = ["ants", "spiders"][r["winner"]] if r["winner"] >= 0 else "draw"
			cells.append("%s %d%%" % [who, roundi(r["hp_left"] * 100)] if r["winner"] >= 0 else who)
		print("| %s | %s | %s |" % [pair[0], pair[1], " | ".join(PackedStringArray(cells))])


func _duels(data: GameData, budget: int) -> void:
	var ids := Balance.fighters(data)
	print("\n## Equal-budget duels (%d resources a side, open ground, attack-move)\n" % budget)
	print("Cell = row unit's result vs column unit: W/L with % of the winner's HP left, = for a draw.\n")
	var head := "| | " + " | ".join(PackedStringArray(ids)) + " | wins |"
	print(head)
	print("|" + "---|".repeat(ids.size() + 2))
	for a: String in ids:
		var cells: Array[String] = []
		var wins := 0
		for b: String in ids:
			if a == b:
				cells.append("-")
				continue
			var r := Balance.duel(data, a, b, budget)
			match r["winner"]:
				0:
					wins += 1
					cells.append("W %d%%" % roundi(r["hp_left"] * 100))
				1:
					cells.append("L")
				_:
					cells.append("=")
		print("| %s | %s | %d |" % [a, " | ".join(PackedStringArray(cells)), wins])
