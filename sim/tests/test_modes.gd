## Game modes: Rules defaults and overrides, applying a mode to a match,
## every win condition kind, mode waves, budget armies, and replay
## determinism with a mode (docs/MODES.md).
extends "test_case.gd"

const H = preload("helpers.gd")
const World = preload("res://sim/world.gd")
const Entity = preload("res://sim/entity.gd")
const Command = preload("res://sim/command.gd")
const Rules = preload("res://sim/rules.gd")
const ModeSetup = preload("res://sim/mode_setup.gd")
const MapData = preload("res://sim/map_data.gd")
const MapSetup = preload("res://sim/map_setup.gd")
const DataLoader = preload("res://sim/data_loader.gd")
const GameData = preload("res://sim/game_data.gd")
const Fixed = preload("res://sim/fixed.gd")

const MAP := "../maps/twin_hollows.json"

static var _data: GameData
static var _modes := {}


static func real_data() -> GameData:
	if _data == null:
		_data = DataLoader.load_dir(DataLoader.default_data_dir())
	return _data


static func mode(id: String) -> Dictionary:
	if not _modes.has(id):
		var path := DataLoader.default_data_dir().path_join("modes").path_join(id + ".json")
		_modes[id] = JSON.parse_string(FileAccess.get_file_as_string(path))
	return _modes[id]


static func map_data() -> MapData:
	return MapData.load_file(ProjectSettings.globalize_path("res://").path_join(MAP).simplify_path())


## A twin_hollows match with `rules`: red ants (player 0) vs spiders (1),
## built the way the client builds one (set_rules, then populate).
static func match_world(rules, seed_value: int = 3) -> World:
	var map := map_data()
	var w := World.new(real_data(), seed_value, maxi(map.players, 2))
	w.set_rules(rules)
	var factions := {0: "ants", 1: "spiders"}
	var res := MapSetup.populate(w, map, factions, MapSetup.read_faction_starts(DataLoader.default_data_dir()),
		{0: "red_ants"}, 1 if not rules.ai_enabled else -1)
	var size := map.world_size()
	w.map_bounds = Rect2i(0, 0, Fixed.from_float(size.x), Fixed.from_float(size.y))
	assert(res["errors"].is_empty(), "populate: %s" % [res["errors"]])
	return w


static func count(w: World, owner: int, pred: Callable) -> int:
	var n := 0
	for e in w.entities():
		if e.alive and e.owner == owner and pred.call(e):
			n += 1
	return n


static func is_worker(e: Entity) -> bool:
	return e.is_unit() and e.type_id == "ant_worker"


# --- Rules ---

func test_defaults_match_the_sim_before_modes() -> void:
	var r := Rules.new()
	check_eq(r.supply_cap, 100, "supply cap")
	check_eq(r.gather_amount(5), 5, "gather unchanged")
	check_eq(r.capped_gain(10_000, 50), 50, "no income cap")
	# Stage 1 (7158df7): fog, day/night, raids and loot are parked off by default.
	check_eq(r.fog, "off", "fog off")
	check(not r.day_night, "day/night off")
	check_eq(r.pressure, "off", "no raids")
	check(not r.loot, "no loot")
	check_eq(r.neutral_copies(0) + r.neutral_copies(1) + r.neutral_copies(2), 3, "every creep spawns")
	check_eq(r.win_conditions, [{"kind": "destroy_all_buildings"}] as Array[Dictionary], "win condition")
	check_eq(r.start_block({"units": [{"id": "w", "count": 5}]}, "w"), {"units": [{"id": "w", "count": 5}]}, "start untouched")
	check(not r.waves_enabled and not r.start_with_hero and r.army_budget == 0, "no extras")
	var w := World.new(H.fixture_data(), 1, 2)
	check_eq(w.max_supply, 100, "world uses the default cap")


func test_mode_rules_and_overrides() -> void:
	var r = Rules.from_mode(mode("combat_sim"))
	check_eq(r.mode_id, "combat_sim", "id")
	check_eq(r.pressure, "high", "high pressure")
	check(r.evo_xp_gating, "evolution gated by combat")
	check_eq(r.hero_max_level, 10, "heroes to 10")
	check_eq(r.game_speed, "faster", "fast speed")
	check_eq(r.start_workers, 4, "small economy")
	var custom = Rules.from_mode(mode("combat_sim"), {"fog": "off", "raids": {"pressure": "low"}})
	check_eq(custom.fog, "off", "override fog")
	check_eq(custom.pressure, "low", "override nested")
	check_eq(custom.start_workers, 4, "untouched fields keep the mode")
	check_eq(custom.diff_from(r), {"fog": "off", "raids": {"pressure": "low"}}, "diff is the customization")
	check(r.diff_from(Rules.from_mode(mode("combat_sim"))).is_empty(), "reset = no diff")
	var junk = Rules.from_dict({"fog": "purple", "supply_cap": 9999, "win_conditions": [{"kind": "nope"}]})
	check_eq(junk.fog, Rules.new().fog, "bad enum falls back to the default")
	check_eq(junk.supply_cap, 400, "clamped")
	check_eq(junk.win_conditions.size(), 1, "unknown kinds dropped, default kept")


func test_rules_text() -> void:
	var r = Rules.from_mode(mode("survival"))
	check(r.win_lines()[0] == "Survive 15 minutes", "win line: %s" % [r.win_lines()])
	check(r.summary().any(func(l: String) -> bool: return l.begins_with("Waves every 45 s")), "summary: %s" % [r.summary()])
	check_eq(Rules.win_text({"kind": "survive", "minutes": 7.5}), "Survive 7:30", "half minutes")


func test_rules_change_the_hash() -> void:
	var a := World.new(H.fixture_data(), 1, 2)
	var b := World.new(H.fixture_data(), 1, 2)
	b.set_rules(Rules.from_dict({"fog": "off"}))
	check(a.state_hash() != b.state_hash(), "rules are part of the state hash")


func test_day_night_settings() -> void:
	var r = Rules.from_dict({"day_night": {"enabled": true, "cycle_seconds": 240}})
	var s: Dictionary = r.day_night_settings({"day_seconds": 300.0, "night_seconds": 180.0, "twilight_seconds": 30.0})
	check(is_equal_approx(s["day_seconds"] + s["night_seconds"], 240.0), "cycle rescaled: %s" % [s])
	check(is_equal_approx(s["day_seconds"] / s["night_seconds"], 300.0 / 180.0), "ratio kept")
	check_eq(Rules.from_dict({"day_night": {"enabled": false}}).day_night_settings({}), {"enabled": false}, "off")


func test_filters() -> void:
	var r = Rules.from_dict({"factions": {"allowed": ["ants"], "species": ["red_ants"]},
		"maps": {"ids": ["twin_hollows"], "max_players": 2}})
	check(r.side_allowed("red_ants", "ants", true), "allowed species")
	check(not r.side_allowed("yellow_ants", "ants", true), "other species filtered")
	check(r.side_allowed("ants", "ants", false), "plain faction")
	check(not r.side_allowed("spiders", "spiders", false), "faction filtered")
	check(r.map_allowed({"id": "twin_hollows", "players": 2}), "map allowed")
	check(not r.map_allowed({"id": "grand_meadow", "players": 2}), "map id filter")
	check(not Rules.from_dict({"maps": {"min_players": 3}}).map_allowed({"id": "x", "players": 2}), "player filter")


# --- Applying a mode ---

func test_combat_sim_start() -> void:
	var w := match_world(Rules.from_mode(mode("combat_sim")))
	check_eq(w.players[0]["food"], 150, "mode food")
	check_eq(w.players[0]["minerals"], 100, "mode minerals")
	check_eq(count(w, 0, is_worker), 4, "mode workers")
	check_eq(count(w, 0, func(e: Entity) -> bool: return w.heroes.is_hero(e)), 1, "starts with a hero")
	var fighters := count(w, 0, func(e: Entity) -> bool:
		return e.is_unit() and not is_worker(e) and not w.heroes.is_hero(e))
	check(fighters > 0, "budget army spawned (%d)" % fighters)
	check_eq(w.rules.fog, "normal", "fog flag")
	check(w.rules.raids_enabled() and w.rules.pressure_level() == 3, "raids flag: high")
	check_eq(w.max_supply, 100, "supply cap")


## Classic is the original game again (47cb823): the default start (same
## bank and workers as plain Rules), no raids, no fog, no free hero.
func test_classic_is_the_original_game() -> void:
	var w := match_world(Rules.from_mode(mode("classic")))
	var base := match_world(Rules.new())
	check_eq(w.players[0]["food"], base.players[0]["food"], "classic food = default start")
	check_eq(count(w, 0, is_worker), count(base, 0, is_worker), "classic workers = default start")
	check_eq(count(w, 0, func(e: Entity) -> bool: return w.heroes.is_hero(e)), 0, "no free hero")
	check_eq(w.rules.pressure, "off", "no raids")


func test_neutral_density() -> void:
	var full := match_world(Rules.new())
	var none := match_world(Rules.from_dict({"neutrals": {"density_percent": 0}}))
	var half := match_world(Rules.from_dict({"neutrals": {"density_percent": 50}}))
	var double := match_world(Rules.from_dict({"neutrals": {"density_percent": 200}}))
	var creeps := func(w: World) -> int: return count(w, -1, func(e: Entity) -> bool: return e.is_unit())
	var n: int = creeps.call(full)
	check(n > 0, "map has creeps")
	check_eq(creeps.call(none), 0, "density 0")
	check_eq(creeps.call(half), n / 2, "density 50")
	check_eq(creeps.call(double), n * 2, "density 200")


func test_gather_rate_and_income_cap() -> void:
	var w := H.make_world(1)
	w.set_rules(Rules.from_dict({"economy": {"gather_rate_percent": 200, "income_cap": 60}}))
	var workers := H.ids_of(w, 0, "ant_worker")
	w.issue(Command.gather(0, 0, [workers[0]], H.ids_of(w, -1, "food_node")[0]))
	var ev := H.step_until(w, "deposited", 1200)
	check_eq(int(ev.get("amount", 0)), 2 * int(w.data.units["ant_worker"].gather_amount), "double trip")
	w.add_resources(0, {"food": 500})
	check_eq(w.players[0]["food"], 60, "income capped")


func test_no_economy_rejects_gathering() -> void:
	var w := H.make_world(1)
	w.set_rules(Rules.from_dict({"economy": {"enabled": false}}))
	var workers := H.ids_of(w, 0, "ant_worker")
	w.issue(Command.gather(0, 0, [workers[0]], H.ids_of(w, -1, "food_node")[0]))
	w.step()
	check(H.events_of(w, "rejected").size() > 0, "gather rejected")


func test_hero_rules() -> void:
	var w := H.hero_world()
	w.set_rules(Rules.from_dict({"heroes": {"max_level": 3}}))
	var hero := w.spawn_unit("hero_test_queen", 0, H.at(0, 0))
	w.heroes.add_xp(hero, 100_000)
	check_eq(w.heroes.level_of(hero), 3, "level capped by the mode")
	var banned := H.hero_world()
	banned.set_rules(Rules.from_dict({"heroes": {"allowed": false}}))
	check_eq(banned.heroes.train_error(0, "hero_test_queen"), "hero limit reached", "heroes banned")
	var start := H.hero_world()
	start.set_rules(Rules.from_dict({"heroes": {"start_level": 4}}))
	var h2 := start.spawn_unit("hero_test_queen", 0, H.at(0, 0))
	ModeSetup.grant_level(start, h2, 4)
	check_eq(start.heroes.level_of(h2), 4, "start level")


func test_draft_army_spends_within_budget() -> void:
	var data := real_data()
	var army := ModeSetup.draft_army(data, "ants", "red_ants", 1200)
	var spent := 0
	var kinds := 0
	for e in army:
		spent += ModeSetup.army_price(data, e["id"]) * int(e["count"])
		kinds += 1
	check(spent <= 1200 and spent > 600, "spent %d of 1200" % spent)
	check(kinds >= 2, "mixed army (%d kinds)" % kinds)
	check_eq(ModeSetup.draft_army(data, "ants", "red_ants", 1200), army, "deterministic")
	check(not army.any(func(e: Dictionary) -> bool: return e["id"] == "yellow_runner"), "other species excluded")


# --- Win conditions ---

func _kill_all(w: World, owner: int, pred: Callable) -> void:
	for e in w.entities():
		if e.alive and e.owner == owner and pred.call(e):
			w._kill(e, -1)


func test_destroy_all_buildings() -> void:
	var w := H.make_world(1)
	w.step()
	_kill_all(w, 1, func(e: Entity) -> bool: return e.kind == Entity.Kind.BUILDING)
	w.step()
	check(w.game_over and w.winner == 0, "player 0 wins")
	check_eq(w.victory.result_for(0), "victory", "result p0")
	check_eq(w.victory.result_for(1), "defeat", "result p1")


func test_destroy_main_base() -> void:
	var w := H.make_world(1)
	w.set_rules(Rules.from_dict({"win_conditions": [{"kind": "destroy_main_base"}]}))
	w.step()
	_kill_all(w, 1, func(e: Entity) -> bool: return e.type_id == "chitin_forge")
	w.step()
	check(not w.game_over, "losing a side building is fine")
	_kill_all(w, 1, func(e: Entity) -> bool: return e.type_id == "ant_hive")
	w.step()
	check(w.game_over and w.winner == 0, "hive down: player 0 wins")


func test_kill_hero() -> void:
	var w := H.hero_world()
	w.set_rules(Rules.from_dict({"win_conditions": [{"kind": "kill_hero"}]}))
	w.spawn_unit("hero_test_queen", 0, H.at(0, 0))
	var foe := w.spawn_unit("hero_test_queen", 1, H.at(30, 0))
	w.step()
	check(not w.game_over, "both heroes alive")
	w._kill(foe, -1)
	w.step()
	check(w.game_over and w.winner == 0, "enemy hero died: player 0 wins")


func test_eliminate_all() -> void:
	var w := World.new(H.fixture_data(), 1, 4)
	w.set_rules(Rules.from_dict({"win_conditions": [{"kind": "eliminate_all"}]}))
	w.spawn_unit("ant_soldier", 0, H.at(0, 0))
	var foes: Array = [w.spawn_unit("ant_soldier", 1, H.at(20, 0)), w.spawn_unit("ant_soldier", 1, H.at(22, 0))]
	w.step()
	w._kill(foes[0], -1)
	w.step()
	check(not w.game_over, "one unit left")
	w._kill(foes[1], -1)
	w.step()
	check(w.game_over and w.winner == 0, "wiped out; empty slots 2 and 3 do not count")


func test_survive() -> void:
	var w := H.make_world(1)
	w.set_rules(Rules.from_dict({"win_conditions": [{"kind": "survive", "minutes": 0.05}, {"kind": "destroy_all_buildings"}]}))
	w.run(59)
	check(not w.game_over, "not yet")
	w.step()
	check(w.game_over, "3 s survived")
	check_eq(w.victory.winners, [0, 1] as Array[int], "everyone standing wins")
	check_eq(w.victory.result_for(1), "victory", "co-op: both win")
	check_eq(w.victory.ended_by, "survive", "ended by")


func test_kill_units() -> void:
	var w := World.new(H.fixture_data(), 1, 2)
	w.set_rules(Rules.from_dict({"win_conditions": [{"kind": "kill_units", "count": 2}]}))
	var killer := w.spawn_unit("ant_soldier", 0, H.at(0, 0))
	var a := w.spawn_unit("ant_worker", 1, H.at(30, 0))
	var b := w.spawn_unit("ant_worker", 1, H.at(32, 0))
	w._kill(a, killer.id)
	w.step()
	check(not w.game_over and int(w.victory.kills.get(0, 0)) == 1, "one kill")
	w._kill(b, killer.id)
	w.step()
	check(w.game_over and w.winner == 0, "two kills win")


func test_hold_points() -> void:
	var w := World.new(H.fixture_data(), 1, 2)
	w.set_rules(Rules.from_dict({"win_conditions": [{"kind": "hold_points", "seconds": 1,
		"points": [{"x": 0, "y": 0, "radius": 4}]}]}))
	w.spawn_unit("ant_soldier", 0, H.at(0, 0))
	var rival := w.spawn_unit("ant_soldier", 1, H.at(1.5, 0))
	w.run(40)
	check(not w.game_over, "contested point is held by nobody")
	w._kill(rival, -1)
	w.run(19)
	check(not w.game_over, "not held long enough")
	w.run(2)
	check(w.game_over and w.winner == 0, "held for a second")


func test_time_limit_most_kills() -> void:
	var w := World.new(H.fixture_data(), 1, 2)
	w.set_rules(Rules.from_dict({"time_limit_minutes": 0.05}))
	w.spawn_building("ant_hive", 0, H.at(0, 0))
	w.spawn_building("ant_hive", 1, H.at(40, 0))
	var k := w.spawn_unit("ant_soldier", 0, H.at(0, 8))
	w._kill(w.spawn_unit("ant_worker", 1, H.at(40, 8)), k.id)
	w.run(60)
	check(w.game_over and w.winner == 0 and w.victory.ended_by == "time_limit", "most kills at the limit")
	var tie := World.new(H.fixture_data(), 1, 2)
	tie.set_rules(Rules.from_dict({"time_limit_minutes": 0.05}))
	tie.spawn_building("ant_hive", 0, H.at(0, 0))
	tie.spawn_building("ant_hive", 1, H.at(40, 0))
	tie.run(60)
	check(tie.game_over and tie.winner == -1 and tie.victory.result_for(0) == "draw", "equal kills: draw")


# --- Waves ---

func test_survival_waves() -> void:
	var rules = Rules.from_mode(mode("survival"))
	var w := match_world(rules)
	check(w.waves.enabled and w.waves.owner == 1, "waves owned by the opponent slot")
	check_eq(count(w, 1, func(e: Entity) -> bool: return e.kind == Entity.Kind.BUILDING), 0, "no enemy base")
	check_eq(w.waves.size_of(0), 4, "first wave")
	check_eq(w.waves.size_of(1), 4, "4 * 1.2 rounds down")
	check_eq(w.waves.size_of(3), 6, "compounding growth")
	w.run(roundi(rules.wave_first_seconds * Fixed.TICK_RATE) + 1)
	check_eq(w.waves.sent, 1, "first wave sent")
	check_eq(count(w, 1, func(e: Entity) -> bool: return e.is_unit()), 4, "wave units spawned")
	check(not w.game_over, "waves owner is not knocked out for having no buildings")


func test_wave_owner_beats_a_wiped_survivor() -> void:
	var w := match_world(Rules.from_mode(mode("survival")))
	w.step()
	_kill_all(w, 0, func(e: Entity) -> bool: return e.kind == Entity.Kind.BUILDING)
	w.step()
	check(w.game_over, "over")
	check_eq(w.victory.result_for(0), "defeat", "survivor lost")


func test_arena_duel_start() -> void:
	var w := match_world(Rules.from_mode(mode("arena_duel")))
	check_eq(count(w, 0, func(e: Entity) -> bool: return e.kind == Entity.Kind.BUILDING), 0, "no buildings")
	check_eq(count(w, 0, is_worker), 0, "no workers")
	var heroes := w.entities().filter(func(e: Entity) -> bool: return e.alive and w.heroes.is_hero(e))
	check_eq(heroes.size(), 2, "a hero each")
	check_eq(w.heroes.level_of(heroes[0]), 5, "hero at level 5")
	check(count(w, 1, func(e: Entity) -> bool: return e.is_unit()) > 3, "budget army")


# --- Determinism ---

func _mode_run(id: String, seed_value: int) -> int:
	var w := match_world(Rules.from_mode(mode(id)), seed_value)
	var workers := H.ids_of(w, 0, "ant_worker")
	var food := H.ids_of(w, -1, "food_node")
	if not workers.is_empty() and not food.is_empty():
		w.issue(Command.gather(5, 0, workers, food[0]))
	w.run(1400)
	return w.state_hash()


func test_replay_with_a_mode_is_deterministic() -> void:
	for id in ["combat_sim", "survival"]:
		check_eq(_mode_run(id, 11), _mode_run(id, 11), "%s replayed hash" % id)
	check(_mode_run("combat_sim", 11) != _mode_run("classic", 11), "the mode changes the match")
