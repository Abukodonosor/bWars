## End of match: per-player stats from events, the announcement then the
## panel, error ends, the baseless countdown and the sim contract guards.
extends "res://sim/tests/test_case.gd"

const H = preload("res://sim/tests/helpers.gd")
const Entity = preload("res://sim/entity.gd")
const World = preload("res://sim/world.gd")
const MatchStats = preload("res://scripts/match_stats.gd")
const EndScreen = preload("res://scripts/ui/end_screen.gd")
const MatchEnd = preload("res://scripts/game/match_end.gd")
const StatusBadge = preload("res://scripts/ui/match_status_badge.gd")
const SimContract = preload("res://scripts/sim_contract.gd")


func test_stats_count_per_player() -> void:
	var w := H.make_world(1)
	var killer: Entity = w.spawn_unit("ant_soldier", 0, H.at(2, 2))
	var s := MatchStats.new()
	s.on_events(w, [
		{"type": "trained", "player": 0, "unit": "ant_worker"},
		{"type": "trained", "player": 1, "unit": "ant_worker"},
		{"type": "died", "id": 99, "kind": Entity.Kind.UNIT, "owner": 1, "killer": killer.id},
		{"type": "died", "id": 98, "kind": Entity.Kind.BUILDING, "owner": 1, "killer": killer.id},
		{"type": "deposited", "player": 0, "amount": 25, "resource": "food"},
		{"type": "hero_level_up", "player": 1, "id": 5}])
	check_eq(s.row(0)["trained"], 1, "player 0 trained one")
	check_eq(s.row(0)["killed"], 1, "unit kill goes to the killer's owner")
	check_eq(s.row(0)["razed"], 1, "building kill counts as destroyed")
	check_eq(s.row(1)["lost"], 1, "the victim's owner lost one")
	check_eq(s.row(0)["gathered"], 25, "gathered")
	check_eq(s.row(1)["hero_levels"], 1, "hero levels")
	w.tick = 0
	s.on_events(w, [])
	check(int(s.row(0)["army"]) > 0, "largest army sampled once a second")


func _screen() -> EndScreen:
	# Never enters the tree: no frame runs in these suites.
	var es := EndScreen.new()
	return es


func test_announcement_then_panel() -> void:
	var es := _screen()
	es.show_end({"result": "victory", "time": 125})
	check(es.visible and es.announce.visible, "GAME OVER first")
	check(not es.panel_shown(), "panel waits for the announcement")
	check_eq(es._title.text, "VICTORY", "banner")
	es.announce.skip()
	check(es.panel_shown(), "panel after the announcement")
	check_eq(es._time.text, "Match time 02:05", "match time")
	es.free()


func test_error_end_and_table() -> void:
	var w := H.make_world(1)
	var es := _screen()
	var s := MatchStats.new()
	s.row(0)["killed"] = 3
	es.show_end({"result": "error", "reason": "desync", "world": w, "stats": s, "players": [0, 1] as Array[int],
		"names": {0: "You", 1: "Bot"}, "winners": [], "local": 0, "announce": false})
	check(es.panel_shown(), "no announcement when asked")
	check_eq(es._reason.text, "MATCH ENDED: error: desync", "error reason")
	check_eq(es._table.get_child_count(), (MatchStats.COLUMNS.size() + 1) * 3, "header + one row per player")
	es.free()


func test_baseless_seconds_and_badge() -> void:
	check_eq(MatchEnd.seconds_of({"seconds_left": 252}), 252.0, "seconds_left")
	check_eq(MatchEnd.seconds_of({"ticks_left": World.TICK_RATE * 2}), 2.0, "ticks_left")
	check_eq(MatchEnd.seconds_of({}), -1.0, "unknown")
	var w := H.make_world(1)
	var b := StatusBadge.new()
	b.world = w
	b._ready()
	b.start_baseless(252)
	check_eq(b.text, "No base: 4:12 left", "countdown text")
	b.set_over()
	check_eq(b.text, "Match over", "match over")
	b.free()


func test_sim_contract_guards() -> void:
	check(SimContract.has_func("move"), "existing builder found")
	check(not SimContract.has_func("no_such_builder"), "missing builder")
	check(SimContract.command("no_such_builder", []) == null, "missing builder gives null")
	check(SimContract.arg_count("attack") >= 4, "attack arity")
