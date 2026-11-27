## Lobby teams: allies never fight, a team shares victory, handicap scales
## max HP, and lobby slots validate and resolve deterministically.
##   godot --headless --path client -s res://sim/tests/run_one.gd -- test_teams
extends "test_case.gd"

const H = preload("helpers.gd")
const World = preload("res://sim/world.gd")
const MatchSlots = preload("res://sim/match_slots.gd")


func _world4() -> World:
	var w := World.new(H.fixture_data(), 7, 4)
	w.rules.win_conditions = [{"kind": "destroy_all_buildings"}] as Array[Dictionary]
	w.set_teams([1, 1, 2, 2])
	return w


func test_allies_do_not_attack() -> void:
	var w := _world4()
	var a := w.spawn_unit("ant_soldier", 0, H.at(30, 30))
	var ally := w.spawn_unit("ant_worker", 1, H.at(31, 30))
	var foe := w.spawn_unit("ant_worker", 2, H.at(29, 30))
	check(not w.can_attack(a, ally), "ally is not a target")
	check(w.can_attack(a, foe), "other team is a target")
	check(w.allied(0, 1) and not w.allied(1, 2) and not w.allied(-1, 0), "allied()")


func test_team_shares_victory() -> void:
	var w := _world4()
	var bases: Array = []
	for p in 4:
		bases.append(w.spawn_building("ant_hive", p, H.at(10 + p * 30, 10)))
	w.step()
	# Team 1 loses player 0's base; team 1 still stands through player 1.
	w._kill(bases[0], -1)
	w.step()
	check(not w.game_over, "team with one base left plays on")
	w._kill(bases[2], -1)
	w._kill(bases[3], -1)
	for i in 3:
		w.step()
	check(w.game_over, "last team standing wins")
	check_eq(w.victory.winners, [0, 1] as Array[int], "both allies win")


func test_handicap_scales_hp() -> void:
	var w := World.new(H.fixture_data(), 1, 2)
	w.handicap.assign([50, 100])
	var a := w.spawn_unit("ant_worker", 0, H.at(0, 0))
	var b := w.spawn_unit("ant_worker", 1, H.at(5, 0))
	check_eq(w.max_hp(a) * 2, w.max_hp(b), "50% max hp")
	check_eq(a.hp, w.max_hp(a), "spawns at full handicapped hp")


func test_slots_validate_and_resolve() -> void:
	var slots := MatchSlots.defaults(4)
	check_eq(slots.size(), 4, "one row per start")
	check_eq(MatchSlots.validate(slots, 4), "", "default lobby is valid")
	slots[0]["team"] = 1
	slots[1]["team"] = 1
	check(not MatchSlots.validate(slots, 4).is_empty(), "one team cannot start")
	slots[1]["team"] = 2
	slots[0]["start_location"] = 2
	slots[1]["start_location"] = 2
	check(not MatchSlots.validate(slots, 4).is_empty(), "duplicate start rejected")
	slots[1]["start_location"] = MatchSlots.AUTO
	slots[2]["kind"] = "bot"
	var sides := {"ants": ["red_ants", "yellow_ants"], "spiders": []}
	var r := MatchSlots.resolve(slots, 4, sides, 9)
	check_eq(r.size(), 3, "three players")
	check_eq(r[0]["start"], 2, "fixed start kept")
	check_eq([r[1]["start"], r[2]["start"]], [0, 1], "auto starts fill the free ones")
	check_eq(r, MatchSlots.resolve(slots, 4, sides, 9), "deterministic")
	var starts := [{"player": 0, "x": 1.0, "y": 1.0}, {"player": 1, "x": 2.0, "y": 2.0},
		{"player": 2, "x": 3.0, "y": 3.0}, {"player": 3, "x": 4.0, "y": 4.0}]
	var m := MatchSlots.remap_starts(starts, r)
	check_eq(m.size(), 3, "unused start dropped")
	check_eq([m[0]["player"], m[0]["x"]], [0, 3.0], "player 0 on start 3")
