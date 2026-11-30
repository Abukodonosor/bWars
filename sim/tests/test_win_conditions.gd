## Win rule base_loss_or_all_buildings (sim/win_conditions.gd,
## docs/WIN_CONDITIONS.md): the baseless timer, losing every building, the
## defeated player's leftovers, teams, the main-base rebuild gate.
extends "test_case.gd"

const H = preload("helpers.gd")
const World = preload("res://sim/world.gd")
const Entity = preload("res://sim/entity.gd")
const Rules = preload("res://sim/rules.gd")
const Command = preload("res://sim/command.gd")
const MainBase = preload("res://sim/main_base.gd")


func _world(block: Dictionary = {}) -> World:
	var w := H.make_world(1)
	w.set_rules(Rules.from_dict(block))
	H.rich(w, 0)
	H.rich(w, 1)
	w.step()
	return w


func _kill(w: World, owner: int, type_id: String) -> void:
	for e in w.entities():
		if e.alive and e.owner == owner and (type_id.is_empty() and e.kind == Entity.Kind.BUILDING or e.type_id == type_id):
			w._kill(e, -1)


func _count(w: World, owner: int, kind: Entity.Kind) -> int:
	var n := 0
	for e in w.entities():
		if e.alive and e.owner == owner and e.kind == kind:
			n += 1
	return n


func test_default_rule() -> void:
	check_eq(Rules.new().win, "base_loss_or_all_buildings", "default")
	check_eq(Rules.new().baseless_seconds, 300, "five minutes")
	check(not Rules.new().allow_extra_main_bases, "no extra halls by default")


func test_baseless_timer_defeats() -> void:
	var w := _world({"baseless_seconds": 3})
	_kill(w, 1, "ant_hive")
	var ev := H.step_until(w, "baseless_started", 10)
	check_eq(int(ev.get("seconds_left", -1)), 3, "timer started with the full time")
	check_eq(w.victory.baseless_seconds_left(1), 3, "HUD query")
	check(not w.game_over, "side buildings keep the match going for now")
	check(H.step_until(w, "baseless_tick", 30).get("player", -1) == 1, "ticks every second")
	var out := H.step_until(w, "player_defeated", 4 * 20)
	check_eq(out.get("reason", ""), "baseless", "defeated for having no main base")
	check(w.game_over and w.winner == 0, "player 0 wins")
	check(H.has_event(w, "match_over"), "match_over event")
	w.step()
	check_eq(_count(w, 1, Entity.Kind.BUILDING), 0, "defeated: buildings destroyed")
	check(_count(w, 1, Entity.Kind.UNIT) > 0, "defeated: units remain")


func test_new_base_clears_the_timer() -> void:
	var w := _world({"baseless_seconds": 60})
	_kill(w, 1, "ant_hive")
	H.step_until(w, "baseless_started", 10)
	var site := w.spawn_building("ant_hive", 1, H.at(60, -14), true)
	w.run(8)
	check(w.victory.baseless_since.has(1), "an unfinished hall does not count")
	site.constructing = false
	check(not H.step_until(w, "baseless_cleared", 10).is_empty(), "finished hall clears the timer")
	check_eq(w.victory.baseless_seconds_left(1), -1, "no timer")
	_kill(w, 1, "ant_hive")
	H.step_until(w, "baseless_started", 10)
	check_eq(w.victory.baseless_seconds_left(1), 60, "the timer restarts from full")


func test_all_buildings_is_immediate() -> void:
	var w := _world()
	_kill(w, 1, "")
	w.step()
	check(w.game_over and w.winner == 0, "every building gone: out at once")
	check_eq(w.victory.reasons.get(1, ""), "all_buildings_destroyed", "reason")
	check(_count(w, 1, Entity.Kind.UNIT) > 0, "units alone do not keep a player alive")


func test_a_site_keeps_a_player_alive() -> void:
	var w := _world()
	w.spawn_building("chitin_forge", 1, H.at(70, -10), true)
	_kill(w, 1, "ant_hive")
	_kill(w, 1, "chitin_forge")
	w.run(2)
	check(w.game_over, "the site died with the rest")
	var w2 := _world()
	_kill(w2, 1, "ant_hive")
	_kill(w2, 1, "chitin_forge")
	w2.spawn_building("chitin_forge", 1, H.at(70, -10), true)
	w2.run(2)
	check(not w2.game_over, "a building site alone keeps the player in")


func test_other_conditions() -> void:
	var w := _world({"win": "base_loss_only", "baseless_seconds": 1})
	_kill(w, 1, "chitin_forge")
	w.run(30)
	check(not w.game_over, "base_loss_only ignores side buildings")
	_kill(w, 1, "ant_hive")
	w.run(30)
	check(w.game_over, "base gone long enough")
	var d := _world({"win": "destroy_all_buildings", "baseless_seconds": 1})
	_kill(d, 1, "ant_hive")
	d.run(40)
	check(not d.game_over, "destroy_all_buildings has no timer")
	check_eq(Rules.from_dict({"win": "destroy_main_base"}).win, "destroy_main_base", "old name accepted")


func test_team_loses_together() -> void:
	var w := World.new(H.fixture_data(), 1, 3)
	w.set_rules(Rules.new())
	w.set_teams([0, 1, 1])
	for p in 3:
		w.spawn_building("ant_hive", p, H.at(p * 40, 0))
	w.step()
	_kill(w, 1, "")
	w.run(2)
	check(not w.game_over, "one of two allies out: the team plays on")
	check(w.defeated.has(1), "player 1 out")
	_kill(w, 2, "")
	w.run(2)
	check(w.game_over and w.winner == 0, "whole team out")


func test_rebuild_gate() -> void:
	var w := _world()
	var hall := MainBase.t1_hall(w, "ants")
	check_eq(hall, "ant_hive", "T1 hall of the race")
	check_eq(MainBase.build_error(w, 1, hall), "you already have a main base", "no second hall")
	check_eq(MainBase.build_error(w, 1, "chitin_forge"), "", "other buildings unaffected")
	_kill(w, 1, "ant_hive")
	w.step()
	check_eq(MainBase.build_error(w, 1, hall), "", "rebuild allowed without a base")
	var ids := H.ids_of(w, 1, "ant_worker")
	w.issue(Command.build_group(w.tick, 1, [ids[0], ids[1]], hall, H.at(60, -14)))
	check(not H.step_until(w, "construction_started", 20 * 30).is_empty(), "normal build command rebuilds it")
	var extra := _world({"allow_extra_main_bases": true})
	check_eq(MainBase.build_error(extra, 1, hall), "", "option allows extra halls")
