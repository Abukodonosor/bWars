## Full bot-vs-bot games on the shipped map, with the checks and tables in
## docs/BOT.md. Heavy (minutes): not part of run_tests.gd.
##   godot --headless --path client -s res://sim/tests/run_bot_matches.gd [-- games=10 cap_minutes=30]
## Exits 1 when a check fails:
##   - every game ends with a winner inside the tick cap;
##   - no rejected commands at all;
##   - two identical runs give the same state hash;
##   - a bot beats a Passive bot (both factions);
##   - Hard beats Easy in at least 80% of games;
##   - mirror matches (same faction, difficulty, personality) are balanced:
##     each side wins 25-75%.
extends SceneTree

const Fixed = preload("res://sim/fixed.gd")
const DataLoader = preload("res://sim/data_loader.gd")
const MapData = preload("res://sim/map_data.gd")
const AiData = preload("res://sim/ai/ai_data.gd")
const BotMatch = preload("res://sim/ai/bot_match.gd")

var _data
var _ai
var _map
var _cap := 0
var _fails: Array[String] = []
var _games_run := 0
var _ticks := 0
var _think_usec := 0


func _init() -> void:
	var opts := {"games": 10, "cap_minutes": 30}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		if kv.size() == 2 and opts.has(kv[0]):
			opts[kv[0]] = kv[1].to_int()
	_cap = int(opts["cap_minutes"]) * 60 * Fixed.TICK_RATE
	_data = DataLoader.load_dir(DataLoader.default_data_dir())
	_ai = AiData.load_dir()
	_map = MapData.load_file(ProjectSettings.globalize_path("res://").path_join("../maps/twin_hollows.json").simplify_path())
	var n := int(opts["games"])

	print("## Full games (Medium vs Medium, balanced)\n")
	print("| seed | p0 | p1 | winner | minutes | rejected | hash |")
	print("|---|---|---|---|---|---|---|")
	for pair: Array in [["ants", "spiders"], ["spiders", "ants"]]:
		_game({"faction": pair[0], "difficulty": "medium"}, {"faction": pair[1], "difficulty": "medium"}, 1, true)

	print("\n## Determinism\n")
	var h1: int = _game({"faction": "ants", "difficulty": "hard"}, {"faction": "spiders", "difficulty": "hard"}, 3, false)["hash"]
	var h2: int = _game({"faction": "ants", "difficulty": "hard"}, {"faction": "spiders", "difficulty": "hard"}, 3, false)["hash"]
	print("hash run 1: %d\nhash run 2: %d" % [h1, h2])
	if h1 != h2:
		_fails.append("determinism: hashes differ")

	print("\n## Versus Passive\n")
	print("| bot | passive | winner |")
	print("|---|---|---|")
	for pair: Array in [["ants", "spiders"], ["spiders", "ants"]]:
		var r := _game({"faction": pair[0], "difficulty": "medium"}, {"faction": pair[1], "difficulty": "passive"}, 5, false)
		print("| %s Medium | %s Passive | %s |" % [pair[0], pair[1], _who(r["winner"])])
		if r["winner"] != 0:
			_fails.append("%s bot did not beat a passive %s bot" % pair)

	print("\n## Hard vs Easy (%d games)\n" % n)
	_series("hard", "easy", n, true)

	print("\n## Mirror matches (%d games each)\n" % n)
	for f: String in ["ants", "spiders"]:
		var wins := _series_mirror(f, n)
		var pct := wins * 100 / maxi(1, n)
		if pct < 25 or pct > 75:
			_fails.append("%s mirror unbalanced: player 0 won %d%%" % [f, pct])

	print("\n## Bot cost\n")
	print("%d games, %d ticks, think time %.3f ms per bot per tick" % [_games_run, _ticks,
		float(_think_usec) / 1000.0 / maxf(1.0, float(_ticks) * 2.0)])
	for f in _fails:
		print("FAIL: %s" % f)
	print("\n%s" % ("all bot match checks passed" if _fails.is_empty() else "%d check(s) failed" % _fails.size()))
	quit(0 if _fails.is_empty() else 1)


func _who(p: int) -> String:
	return "p%d" % p if p >= 0 else "none"


func _game(p0: Dictionary, p1: Dictionary, seed_value: int, print_row: bool) -> Dictionary:
	var m := BotMatch.new(_data, _ai, _map, {0: p0, 1: p1}, seed_value)
	var r := m.run(_cap)
	_games_run += 1
	_ticks += int(r["ticks"])
	for p: int in r["think_usec"]:
		_think_usec += int(r["think_usec"][p])
	var rej: int = r["rejected"][0] + r["rejected"][1]
	if r["winner"] < 0:
		_fails.append("seed %d %s vs %s: no winner within the cap" % [seed_value, p0, p1])
	if rej > 0:
		_fails.append("seed %d %s vs %s: %d rejected commands %s" % [seed_value, p0, p1, rej, r["reasons"]])
	if print_row:
		print("| %d | %s | %s | %s | %.1f | %d | %d |" % [seed_value, p0["faction"], p1["faction"], _who(r["winner"]),
			r["ticks"] / 1200.0, rej, r["hash"]])
	return r


func _series(strong: String, weak: String, n: int, check_80: bool) -> void:
	print("| seed | %s | %s | winner |" % [strong, weak])
	print("|---|---|---|---|")
	var wins := 0
	var factions := ["ants", "spiders"]
	for i in n:
		var swap := i % 2 == 1
		var fs: String = factions[i % 2]
		var fw: String = factions[(i / 2 + 1) % 2]
		var a := {"faction": fs, "difficulty": strong}
		var b := {"faction": fw, "difficulty": weak}
		var r := _game(b if swap else a, a if swap else b, 100 + i, false)
		var strong_side := 1 if swap else 0
		if r["winner"] == strong_side:
			wins += 1
		print("| %d | %s (p%d) | %s (p%d) | %s |" % [100 + i, fs, strong_side, fw, 1 - strong_side,
			strong if r["winner"] == strong_side else (weak if r["winner"] >= 0 else "none")])
	print("\n%s won %d of %d (%d%%)" % [strong, wins, n, wins * 100 / maxi(1, n)])
	if check_80 and wins * 100 < n * 80:
		_fails.append("%s beat %s only %d of %d" % [strong, weak, wins, n])


func _series_mirror(f: String, n: int) -> int:
	print("| seed | faction | winner |")
	print("|---|---|---|")
	var wins := 0
	for i in n:
		var p := {"faction": f, "difficulty": "hard"}
		var r := _game(p, p.duplicate(), 200 + i, false)
		if r["winner"] == 0:
			wins += 1
		print("| %d | %s | %s |" % [200 + i, f, _who(r["winner"])])
	print("\n%s mirror: player 0 won %d of %d" % [f, wins, n])
	return wins
