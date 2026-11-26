## Golden state hashes: performance work must not change behaviour.
##   godot --headless --path client -s res://sim/tests/golden.gd [-- record] [-- only=<name>]
## Runs fixed scenarios (determinism test, movement bench scenes, shipped-data
## war and full-roster fights) and compares the state hash every CHECK_EVERY
## ticks with sim/tests/golden_hashes.json. Exits 1 and names the first
## diverging tick on a mismatch. `record` rewrites the file: only do that
## for an intended, documented behaviour change (see docs/PERF.md).
## The JSON is not committed yet: record it once on unmodified master code
## (the final hashes of that run are listed in docs/PERF.md to cross-check).
extends SceneTree

const Scenarios = preload("movement_scenarios.gd")
const Stress = preload("stress_scenarios.gd")
const H = preload("helpers.gd")
const Command = preload("res://sim/command.gd")

const FILE := "res://sim/tests/golden_hashes.json"
const CHECK_EVERY := 25

## name, ticks.
const CASES := [
	["determinism", 900],
	["move400", 300],
	["battle400", 400],
	["economy200", 300],
	["war400", 400],
	["full300", 500],
	["full600", 200],
]


func _init() -> void:
	var record := false
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a == "record":
			record = true
		elif a.begins_with("only="):
			only = a.get_slice("=", 1)
	var expected: Dictionary = {}
	if FileAccess.file_exists(FILE):
		expected = JSON.parse_string(FileAccess.get_file_as_string(FILE))
	var got := expected.duplicate()
	var failed := 0
	for c: Array in CASES:
		var name: String = c[0]
		if only != "" and name != only:
			continue
		var t0 := Time.get_ticks_msec()
		var hashes := run_case(name, c[1])
		got[name] = hashes
		var line := "%-12s final %10d  (%d ms)" % [name, hashes[hashes.size() - 1], Time.get_ticks_msec() - t0]
		if not record:
			var want: Array = expected.get(name, [])
			var bad := -1
			for i in hashes.size():
				if i >= want.size() or int(want[i]) != hashes[i]:
					bad = i
					break
			if bad >= 0:
				failed += 1
				line += "  MISMATCH from tick %d" % (bad * CHECK_EVERY)
			else:
				line += "  ok"
		print(line)
	if record:
		var f := FileAccess.open(FILE, FileAccess.WRITE)
		f.store_string(JSON.stringify(got, "\t", true) + "\n")
		print("golden: recorded ", FILE)
	else:
		print("golden: %s" % ("ok" if failed == 0 else "%d MISMATCH" % failed))
	quit(1 if failed > 0 else 0)


static func build(name: String):
	match name:
		"determinism":
			return _determinism_world()
		"move400":
			return Scenarios.river_crossing(400)
		"battle400":
			return Scenarios.battle(400)
		"economy200":
			return Scenarios.economy(200)
		"war400":
			return Scenarios.war(400)
		"full300":
			return Stress.full(300, 3)
		"full600":
			return Stress.full(600, 5)
	return null


## Hash after tick 0 and every CHECK_EVERY ticks, plus the last tick.
static func run_case(name: String, ticks: int) -> Array[int]:
	var w = build(name)
	var out: Array[int] = []
	for i in ticks:
		w.step()
		if i % CHECK_EVERY == 0 or i == ticks - 1:
			out.append(w.state_hash())
	return out


## test_determinism.gd's scenario, seed 1234.
static func _determinism_world():
	var w := H.make_world(1234)
	for p in 2:
		w.add_resources(p, {"food": 300, "minerals": 200})
		var workers := H.ids_of(w, p, "ant_worker")
		var food := H.ids_of(w, -1, "food_node")[p]
		var minerals := H.ids_of(w, -1, "minerals_node")[p]
		var forge := H.first_id(w, p, "chitin_forge")
		w.issue(Command.gather(0, p, [workers[0], workers[1]], food))
		w.issue(Command.gather(5 + p, p, [workers[2]], minerals))
		w.issue(Command.mutate(20, p, workers[3], forge))
		w.issue(Command.mutate(300, p, workers[1], forge))
		w.issue(Command.move(450, p, [workers[0]], H.at(10 + p * 60, -15)))
	return w
