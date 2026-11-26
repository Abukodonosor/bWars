## The demo tour (tools/demo_script.json) run headless: it completes without
## rejected commands, does what its captions claim, skips steps whose ids are
## missing, and is deterministic.
extends "test_case.gd"

const H = preload("helpers.gd")
const DemoTour = preload("res://sim/demo_tour.gd")
const DataLoader = preload("res://sim/data_loader.gd")
const MapData = preload("res://sim/map_data.gd")
const MapSetup = preload("res://sim/map_setup.gd")

const SCRIPT := "../tools/demo_script.json"


static func _script() -> Dictionary:
	var path := ProjectSettings.globalize_path("res://").path_join(SCRIPT).simplify_path()
	return JSON.parse_string(FileAccess.get_file_as_string(path))


## Plays the whole tour; returns the runner (its world is runner.world).
static func play(script: Dictionary) -> DemoTour:
	var dir := DataLoader.default_data_dir()
	var data := DataLoader.load_dir(dir)
	var map_path := ProjectSettings.globalize_path("res://").path_join("../maps/%s.json" % script["map"]).simplify_path()
	var map: MapData = MapData.load_file(map_path)
	var w = DemoTour.make_world(data, map, DemoTour.factions_of(data, script), MapSetup.read_faction_starts(dir),
		int(script.get("seed", 1)), DemoTour.species_of(data, script))
	var tour := DemoTour.new(w, script)
	var guard := 0
	while not tour.done() and guard < 20000:
		tour.update()
		w.step()
		tour.on_events(w.events)
		guard += 1
	return tour


func test_tour_completes_and_shows_what_it_says() -> void:
	var tour := play(_script())
	check(tour.done(), "finished")
	check(tour.errors.is_empty(), "no rejected tour commands: %s" % [tour.errors])
	var w = tour.world
	check(w.count_units(0, "ant_soldier") >= 1, "soldiers exist")
	check(w.get_entity(tour.alive("house")[0]) != null and not w.get_entity(tour.alive("house")[0]).constructing
		if not tour.alive("house").is_empty() else false, "house built by the crew")
	var recruit := tour.alive("recruit")
	check(not recruit.is_empty() and w.get_entity(recruit[0]).type_id == "ant_soldier", "recruit mutated")
	var queen := tour.alive("queen")
	check(not queen.is_empty() and w.heroes.record_of(w.get_entity(queen[0])).level >= 6, "queen levelled")
	check(tour.alive("trap").is_empty(), "siege destroyed the trap")
	check(not tour.alive("wounded").is_empty(), "wounded survived")
	for id in tour.alive("wounded"):
		check(w.get_entity(id).hp > w.max_hp(w.get_entity(id)) * 30 / 100, "healed above 30%")
	check(not tour.caption.is_empty(), "captions shown")


func test_missing_ids_skip_with_note() -> void:
	var tour := play(_script())
	# Master has no catapult: that step is skipped, the beetle step runs.
	var skipped := tour.notes.filter(func(n: String) -> bool: return n.contains("ant_catapult"))
	var has_catapult: bool = tour.world.data.units.has("ant_catapult")
	check_eq(skipped.size(), 0 if has_catapult else 1, "catapult step skipped only when missing: %s" % [tour.notes])


func test_tour_is_deterministic() -> void:
	var a := play(_script())
	var b := play(_script())
	check_eq(b.world.state_hash(), a.world.state_hash(), "same end hash")
	print("    demo tour end hash: %d (tick %d)" % [a.world.state_hash(), a.world.tick])


func test_unknown_ids_in_custom_script() -> void:
	var script := {"map": "demo_arena", "end": 3, "steps": [
		{"time": 0, "caption": "ghost", "do": [{"spawn": "no_such_bug", "at": [20, 20]}]},
		{"time": 0.5, "caption": "real", "do": [{"spawn": "ant_worker", "at": [20, 20], "as": "w"}]}]}
	var tour := play(script)
	check_eq(tour.notes.size(), 1, "one note")
	check_eq(tour.caption, "real", "skipped step shows nothing")
	check_eq(tour.alive("w").size(), 1, "next step ran")
