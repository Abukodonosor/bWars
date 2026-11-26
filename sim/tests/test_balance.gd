## Balance sanity on the shipped data: loose limits that catch data mistakes
## (a typo'd cooldown, a 10x cost, a broken damage table), not tuning.
## The full numbers: res://sim/tests/balance_report.gd.
extends "test_case.gd"

const Balance = preload("res://sim/balance.gd")
const DataLoader = preload("res://sim/data_loader.gd")
const GameData = preload("res://sim/game_data.gd")
const Fixed = preload("res://sim/fixed.gd")


func _data() -> GameData:
	var data := DataLoader.load_dir(DataLoader.default_data_dir())
	check(data.is_valid(), "shipped data loads: %s" % [data.errors])
	return data


func test_cost_follows_the_mutation_chain() -> void:
	var data := _data()
	check_eq(Balance.total_cost(data, "ant_soldier"), {"food": 90, "minerals": 50}, "worker + mutation")
	check_eq(Balance.total_cost(data, "ant_major"), {"food": 160, "minerals": 190}, "worker + soldier + major mutations")


func test_attack_profiles_are_sane() -> void:
	var data := _data()
	for id: String in data.units:
		var u: GameData.UnitDef = data.units[id]
		if u.attack_damage <= 0:
			continue
		check(Balance.dps(u) > 0.5 and Balance.dps(u) < 60.0, "%s DPS %.1f" % [id, Balance.dps(u)])
		check(u.attack_windup_ticks < u.attack_cooldown_ticks, "%s windup shorter than cooldown" % id)
		if u.is_ranged():
			check(u.attack_range > Fixed.SCALE * 3 / 2, "%s ranged reach" % id)
			# A homing shot at max range should land within a second, or it
			# misses too much. Ballistic siege (min range, lobbed arc) is slow on
			# purpose so movers dodge it: up to a second and a half.
			var flight := (u.attack_range + Fixed.SCALE) / u.projectile_speed
			var limit := Fixed.TICK_RATE if u.projectile_homing or u.attack_min_range == 0 else Fixed.TICK_RATE * 3 / 2
			check(flight <= limit, "%s flight time %d ticks" % [id, flight])
		else:
			check(u.attack_range <= Fixed.SCALE * 3 / 2, "%s melee reach" % id)


func test_no_fighter_is_far_off_the_efficiency_curve() -> void:
	var data := _data()
	var scores: Array[float] = []
	for id in Balance.line_fighters(data):
		scores.append(Balance.power_per_cost2(data, data.units[id]))
	scores.sort()
	var median := scores[scores.size() / 2]
	for id in Balance.line_fighters(data):
		var s := Balance.power_per_cost2(data, data.units[id])
		# Upper bound 3x: ambushers and raiders trade HP for burst on purpose (the
		# balance matrix, not this crude score, decides their cost).
		check(s >= median * 0.3 and s <= median * 3.0, "%s power/cost² %.2f vs median %.2f" % [id, s, median])


func test_damage_table_shape() -> void:
	var data := _data()
	for dt in GameData.DAMAGE_TYPES:
		for at in GameData.ARMOR_TYPES:
			var p := data.damage_percent(dt, at)
			check(p >= 25 and p <= 150, "%s vs %s = %d%% stays in 25..150" % [dt, at, p])
	for dt in GameData.DAMAGE_TYPES:
		check(data.damage_percent("acid", "structure") >= data.damage_percent(dt, "structure"), "acid is best vs buildings (%s)" % dt)
		check(data.damage_percent("pierce", "armored") <= data.damage_percent(dt, "armored"), "pierce is worst vs armored (%s)" % dt)


func test_equal_budget_duels_follow_the_design() -> void:
	var data := _data()
	# BALANCE_NOTES: a capital beats about four T1 units of the same cost.
	for capital in ["ant_rhino_beetle", "spider_giant_tarantula"]:
		for t1 in ["ant_soldier", "ant_spitter", "spider_trapdoor"]:
			check_eq(Balance.duel(data, capital, t1, 600)["winner"], 0, "%s beats %s" % [capital, t1])
	# Higher tiers pack more power per body: a Major beats Soldiers for the same money.
	check_eq(Balance.duel(data, "ant_major", "ant_soldier", 600)["winner"], 0, "major beats soldiers")
