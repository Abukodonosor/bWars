## Match options (sim/rules.gd, docs/OPTIONS.md): Classic is the original
## game, --rules overrides it, the start block scales, and the three win
## conditions end the match.
extends "test_case.gd"

const H = preload("helpers.gd")
const World = preload("res://sim/world.gd")
const Entity = preload("res://sim/entity.gd")
const Rules = preload("res://sim/rules.gd")


func test_classic_is_the_original_game() -> void:
	var r = Rules.new()
	check_eq(r.fog, "normal", "fog of war always on (stage 1)")
	check(not r.day_night and not r.loot and not r.raids_enabled(), "no clock, loot or raids")
	check(r.heroes_allowed and r.hero_max_level == 10, "heroes as before")
	check_eq(r.start_resources_pct, 100, "faction start")
	check_eq(r.win, "base_loss_or_all_buildings", "win (user order: base loss or every building)")
	check_eq(r.game_speed, "", "saved speed")


func test_flag_overrides_classic() -> void:
	var r = Rules.from_flag('{"fog": "off", "raids": "low", "nonsense": 1}')
	check_eq(r.fog, "off", "fog")
	check_eq(r.pressure, "low", "raids")
	check(not r.loot, "rest stays Classic")
	check_eq(Rules.from_flag("not json").to_dict(), Rules.new().to_dict(), "bad JSON keeps Classic")
	check_eq(r.diff_from(Rules.new()), {"fog": "off", "raids": "low"}, "diff")


func test_start_block_scales_resources() -> void:
	var r = Rules.from_dict({"start_resources_percent": 200})
	var b: Dictionary = r.start_block({"resources": {"food": 100, "minerals": 50}, "units": []})
	check_eq(b["resources"], {"food": 200, "minerals": 100}, "doubled")
	check_eq(Rules.new().start_block({"resources": {"food": 100}}), {"resources": {"food": 100}}, "untouched")


func test_options_change_the_hash() -> void:
	var a := World.new(H.fixture_data(), 1, 2)
	var b := World.new(H.fixture_data(), 1, 2)
	a.set_rules(Rules.new())
	b.set_rules(Rules.from_flag('{"fog": "off"}'))
	check(a.state_hash() != b.state_hash(), "options are part of the state hash")


func _kill_all(w: World, owner: int, pred: Callable) -> void:
	for e in w.entities():
		if e.alive and e.owner == owner and pred.call(e):
			w._kill(e, -1)


func test_destroy_all_buildings() -> void:
	var w := H.make_world(1)
	w.set_rules(Rules.new())
	w.step()
	_kill_all(w, 1, func(e: Entity) -> bool: return e.kind == Entity.Kind.BUILDING)
	w.step()
	check(w.game_over and w.winner == 0, "player 0 wins")
	check_eq(w.victory.result_for(1), "defeat", "player 1 lost")


func test_destroy_main_base() -> void:
	var w := H.make_world(1)
	# Old name for base_loss_only: the main base gone for baseless_seconds.
	w.set_rules(Rules.from_dict({"win": "destroy_main_base", "baseless_seconds": 1}))
	w.step()
	_kill_all(w, 1, func(e: Entity) -> bool: return e.type_id == "chitin_forge")
	w.run(8)
	check(not w.game_over, "a side building is not the main base")
	_kill_all(w, 1, func(e: Entity) -> bool: return e.type_id == "ant_hive")
	w.run(30)
	check(w.game_over and w.winner == 0, "hive down for a second: player 0 wins")


func test_survive() -> void:
	var w := H.make_world(1)
	w.set_rules(Rules.from_dict({"win": "survive", "survive_minutes": 1}))
	w.run(60 * 20 - 1)
	check(not w.game_over, "not yet")
	w.step()
	check(w.game_over, "over at the time")
	check_eq(w.victory.winners, [0, 1] as Array[int], "both standing players win")
	check_eq(w.victory.result_for(0), "victory", "result")


func test_bare_world_never_ends() -> void:
	var w := World.new(H.fixture_data(), 1, 2)
	w.spawn_unit("ant_soldier", 0, H.at(0, 0))
	w.run(40)
	check(not w.game_over, "no buildings, nobody knocked out")
