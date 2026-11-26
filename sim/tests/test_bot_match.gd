## Bot in a real match on the shipped map (short windows, so run_tests stays
## quick; full games, win rates and mirror balance: run_bot_matches.gd).
extends "res://sim/tests/test_case.gd"

const Fixed = preload("res://sim/fixed.gd")
const DataLoader = preload("res://sim/data_loader.gd")
const MapData = preload("res://sim/map_data.gd")
const AiData = preload("res://sim/ai/ai_data.gd")
const BotMatch = preload("res://sim/ai/bot_match.gd")



static func _match(p0: Dictionary, p1: Dictionary, seed_value: int) -> BotMatch:
	var data := DataLoader.load_dir(DataLoader.default_data_dir())
	var map: MapData = MapData.load_file(ProjectSettings.globalize_path("res://").path_join("../maps/twin_hollows.json").simplify_path())
	return BotMatch.new(data, AiData.load_dir(), map, {0: p0, 1: p1}, seed_value)


func test_practice_dummy_issues_no_commands() -> void:
	var m := _match({"faction": "ants", "difficulty": "practice"}, {"faction": "spiders", "difficulty": "practice"}, 1)
	m.run(400)
	check_eq(m.bots[0].stats["commands"], 0, "the dummy stays still")
	check_eq(m.world.queue.size(), 0, "nothing queued")


func test_opening_is_legal_and_builds() -> void:
	var m := _match({"faction": "ants", "difficulty": "hard"}, {"faction": "spiders", "difficulty": "hard"}, 2)
	var r := m.run(150 * Fixed.TICK_RATE)
	for p: int in [0, 1]:
		check_eq(r["rejected"][p], 0, "player %d: no rejected commands (%s)" % [p, r["reasons"]])
		check(m.bots[p].stats["commands"] > 20, "player %d plays" % p)
		check(m.bots[p].snap.buildings.size() >= 3, "player %d built something (%d buildings)" % [p, m.bots[p].snap.buildings.size()])
		check(m.bots[p].snap.workers.size() > 5, "player %d trained workers" % p)


func test_two_identical_matches_hash_the_same() -> void:
	var hashes: Array[int] = []
	for i in 2:
		var m := _match({"faction": "ants", "difficulty": "brutal", "personality": "rusher"},
			{"faction": "red_ants", "difficulty": "medium", "personality": "harasser"}, 7)
		hashes.append(int(m.run(90 * Fixed.TICK_RATE)["hash"]))
	check_eq(hashes[0], hashes[1], "same seed and options, same match")
