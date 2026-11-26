## Bot decision rules in isolation (sim/ai): focus fire, retreat, kiting,
## healer targeting, ability classes, attack timing, roles and data fallbacks.
extends "res://sim/tests/test_case.gd"

const Fixed = preload("res://sim/fixed.gd")
const DataLoader = preload("res://sim/data_loader.gd")
const GameData = preload("res://sim/game_data.gd")
const Micro = preload("res://sim/ai/micro.gd")
const Army = preload("res://sim/ai/army.gd")
const AiData = preload("res://sim/ai/ai_data.gd")
const Metrics = preload("res://sim/ai/metrics.gd")

const S := Fixed.SCALE


static func _real_data() -> GameData:
	return DataLoader.load_dir(DataLoader.default_data_dir())


# --- Focus fire ---

func test_healer_outranks_an_equal_fighter() -> void:
	var fighter := Micro.target_score(15000, "melee", 200, 40000, 5 * S)
	var healer := Micro.target_score(0, "healer", 200, 40000, 5 * S)
	check(healer > fighter, "a healer is worth more than a plain fighter (%d vs %d)" % [healer, fighter])


func test_weak_target_beats_a_healthy_one() -> void:
	var weak := Micro.target_score(15000, "melee", 40, 40000, 5 * S)
	var healthy := Micro.target_score(15000, "melee", 400, 40000, 5 * S)
	check(weak > healthy, "the one dying faster is hit first")


func test_dangerous_target_beats_a_harmless_one() -> void:
	var dangerous := Micro.target_score(40000, "ranged", 200, 40000, 5 * S)
	var harmless := Micro.target_score(5000, "melee", 200, 40000, 5 * S)
	check(dangerous > harmless, "more damage, more urgent")


func test_near_target_beats_a_far_one_and_peeling_counts() -> void:
	var near := Micro.target_score(15000, "melee", 200, 40000, 2 * S)
	var far := Micro.target_score(15000, "melee", 200, 40000, 20 * S)
	check(near > far, "distance lowers the score")
	var peel := Micro.target_score(15000, "melee", 200, 40000, 5 * S, true)
	check(peel > Micro.target_score(15000, "melee", 200, 40000, 5 * S), "enemies on our backline are peeled")


func test_harass_squads_go_for_workers() -> void:
	var w := Micro.target_score(5000, "worker", 60, 40000, 5 * S, false, true)
	var f := Micro.target_score(15000, "melee", 200, 40000, 5 * S, false, true)
	check(w > f, "harassers kill workers first")


func test_focus_fire_spreads_instead_of_overkilling() -> void:
	# Two targets; the best one dies to two units, so the third goes elsewhere.
	var targets := [
		{"id": 10, "pos": Vector2i(5 * S, 0), "score": 900, "ehp": 40},
		{"id": 11, "pos": Vector2i(5 * S, S), "score": 500, "ehp": 400},
	]
	var units := []
	for i in 3:
		units.append({"id": i + 1, "pos": Vector2i(0, i * S), "reach": 5 * S, "dps": 15000})
	var plan := Micro.assign_focus(units, targets)
	check_eq(plan[1], 10, "first unit takes the best target")
	check_eq(plan[2], 10, "second unit finishes it")
	check_eq(plan[3], 11, "third unit is not wasted on overkill")


func test_focus_fire_still_picks_when_every_quota_is_full() -> void:
	var targets := [{"id": 7, "pos": Vector2i.ZERO, "score": 100, "ehp": 1}]
	var units := [{"id": 1, "pos": Vector2i.ZERO, "reach": S, "dps": 90000},
		{"id": 2, "pos": Vector2i.ZERO, "reach": S, "dps": 90000}]
	var plan := Micro.assign_focus(units, targets)
	check_eq(plan[2], 7, "with one target everyone hits it")


func test_focus_prefers_reachable_targets() -> void:
	var targets := [
		{"id": 1, "pos": Vector2i(40 * S, 0), "score": 600, "ehp": 300},
		{"id": 2, "pos": Vector2i(3 * S, 0), "score": 500, "ehp": 300},
	]
	var plan := Micro.assign_focus([{"id": 9, "pos": Vector2i.ZERO, "reach": 4 * S, "dps": 10000}], targets)
	check_eq(plan[9], 2, "a slightly worse target in reach beats a far one")


# --- Kiting and retreat ---

func test_kite_point_steps_directly_away() -> void:
	var p := Micro.kite_point(Vector2i(10 * S, 0), Vector2i(7 * S, 0), 2 * S)
	check_eq(p, Vector2i(12 * S, 0), "two units further from the threat")
	var q := Micro.kite_point(Vector2i(0, 0), Vector2i(3 * S, 4 * S), 5 * S)
	check_eq(q, Vector2i(-3 * S, -4 * S), "along the diagonal, same length")


func test_kite_point_on_top_of_the_threat_still_moves() -> void:
	var p := Micro.kite_point(Vector2i(S, S), Vector2i(S, S), 2 * S)
	check(p != Vector2i(S, S), "no zero vector")


func test_should_kite_only_between_shots_and_when_reached() -> void:
	check(Micro.should_kite(20, 6, 2 * S, S), "cooling down and the chaser is close: step back")
	check(not Micro.should_kite(3, 6, 2 * S, S), "about to shoot: shoot instead")
	check(not Micro.should_kite(20, 6, 9 * S, S), "chaser far away: stand and shoot")


func test_retreat_below_threshold_only_when_threatened() -> void:
	check(Micro.should_retreat(20, 100, 30, true), "low and under attack: out")
	check(not Micro.should_retreat(20, 100, 30, false), "low but safe: stay")
	check(not Micro.should_retreat(50, 100, 30, true), "healthy enough: fight")
	check(not Micro.should_retreat(5, 100, 0, true), "difficulty without retreat")


# --- Healers ---

func test_healer_picks_the_most_wounded_in_range() -> void:
	var pick := Micro.healer_pick([
		{"id": 1, "hp": 90, "max_hp": 100, "hero": false, "in_range": true},
		{"id": 2, "hp": 30, "max_hp": 100, "hero": false, "in_range": true},
		{"id": 3, "hp": 5, "max_hp": 100, "hero": false, "in_range": false},
	])
	check_eq(pick, 2, "lowest share that can be reached")


func test_healer_favours_the_hero_and_skips_full_units() -> void:
	var pick := Micro.healer_pick([
		{"id": 1, "hp": 50, "max_hp": 100, "hero": false, "in_range": true},
		{"id": 2, "hp": 600, "max_hp": 1000, "hero": true, "in_range": true},
	])
	check_eq(pick, 2, "a hero at 60% beats a soldier at 50%")
	check_eq(Micro.healer_pick([{"id": 1, "hp": 99, "max_hp": 100, "hero": false, "in_range": true}]), -1,
		"nobody needs healing")


# --- Area spells and ability classes ---

func test_best_cluster_finds_the_clump() -> void:
	var pts := [Vector2i(0, 0), Vector2i(30 * S, 0), Vector2i(30 * S, S), Vector2i(31 * S, 0)]
	var c: Variant = Micro.best_cluster(pts, 2 * S, 3)
	check(c != null and Fixed.dist(c, Vector2i(30 * S, 0)) <= S, "centre on the three together")
	check(Micro.best_cluster(pts, 2 * S, 4) == null, "no clump of four")


func test_abilities_are_classified_from_data() -> void:
	var data := _real_data()
	check_eq(Micro.classify(data.abilities["matriarch_web_snare"]), "disable_unit", "root = disable")
	check_eq(Micro.classify(data.abilities["ant_soldier_charge"]), "disable_unit", "charge with stun")
	check_eq(Micro.classify(data.abilities["queen_formic_spray"]), "aoe_point", "area damage")
	check_eq(Micro.classify(data.abilities["queen_lay_eggs"]), "summon_point", "eggs")
	check_eq(Micro.classify(data.abilities["queen_royal_jelly"]), "heal_unit", "ally heal")
	check_eq(Micro.classify(data.abilities["spider_tarantula_stomp"]), "self_aoe", "stomp")
	check_eq(Micro.classify(data.abilities["matriarch_venom_fang"]), "nuke_unit", "damage over time")
	check_eq(Micro.classify(data.abilities["queen_colony_aura"]), "", "auras are not cast")
	check_eq(Micro.classify(data.abilities["spider_burrow"]), "", "burrow is not a combat cast")


# --- Strategy ---

func test_attack_waits_for_supply_and_ratio() -> void:
	check(not Army.should_attack(1000, 5, 100, 125, 16, false), "too small an army")
	check(not Army.should_attack(1000, 20, 900, 125, 16, false), "not enough of an edge")
	check(Army.should_attack(1200, 20, 900, 125, 16, false), "edge reached")
	check(Army.should_attack(10, 2, 9999, 125, 16, true), "maxed armies always go")


func test_roles_come_from_tags() -> void:
	var data := _real_data()
	check_eq(AiData.role_of(data.units["ant_soldier"]), "melee", "soldier")
	check_eq(AiData.role_of(data.units["ant_spitter"]), "ranged", "spitter")
	check_eq(AiData.role_of(data.units["ant_nurse"]), "healer", "nurse")
	check_eq(AiData.role_of(data.units["ant_rhino_beetle"]), "siege", "rhino")
	check_eq(AiData.role_of(data.units["ant_worker"]), "worker", "worker")
	check_eq(AiData.role_of(data.units["hero_queen_ant"]), "hero", "hero")


func test_power_grows_with_hp_and_damage() -> void:
	var data := _real_data()
	check(Metrics.type_power(data.units["ant_major"]) > Metrics.type_power(data.units["ant_soldier"]), "major > soldier")
	check(Metrics.type_power(data.units["ant_soldier"]) > Metrics.type_power(data.units["ant_worker"]), "soldier > worker")


func test_ai_data_loads_and_falls_back() -> void:
	var ai = AiData.load_dir()
	check(ai.errors.is_empty(), "bot data parses: %s" % [ai.errors])
	for id: String in ["practice", "passive", "easy", "medium", "hard", "brutal"]:
		check(ai.difficulties.has(id), "difficulty %s shipped" % id)
	for id: String in ["balanced", "rusher", "turtle", "macro", "harasser"]:
		check(ai.personalities.has(id), "personality %s shipped" % id)
	check_eq(ai.difficulty("normal")["id"], "medium", "game modes' 'normal' is Medium")
	check_eq(ai.difficulty("nonsense")["id"], "medium", "unknown difficulty falls back")
	var rusher: Dictionary = ai.plan("ants", "rusher")
	check(not (rusher["prefer"] as Dictionary).is_empty(), "rusher inherits balanced's prefer list")
	check_eq(ai.plan("nobody", "balanced")["army"], AiData.FALLBACK_ARMY, "unknown faction gets a default army")
	var empty = AiData.load_dir("/nonexistent")
	check_eq(empty.personality("rusher")["id"], "balanced", "no data at all still plays")
