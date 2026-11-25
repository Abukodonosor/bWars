## World clock: phases, events, settings sources, freeze, save/load.
extends "test_case.gd"

const H = preload("helpers.gd")
const World = preload("res://sim/world.gd")
const Fixed = preload("res://sim/fixed.gd")
const MapData = preload("res://sim/map_data.gd")
const MapSetup = preload("res://sim/map_setup.gd")
const DataLoader = preload("res://sim/data_loader.gd")

## 10 s day (2 s dusk), 6 s night (2 s dawn): 320 ticks a cycle.
const SHORT := {"day_seconds": 10, "night_seconds": 6, "twilight_seconds": 2, "start_seconds": 0}
const TR := Fixed.TICK_RATE


func _world(settings: Dictionary = SHORT) -> World:
	var w := World.new(H.fixture_data(), 1, 2)
	w.day_night.configure(settings)
	return w


## [{type, tick}] of phase events over `n` ticks.
func _phase_events(w: World, n: int) -> Array:
	var out := []
	for i in n:
		w.step()
		for ev in w.events:
			if ev["type"].ends_with("_begins"):
				out.append([ev["type"], ev["tick"]])
	return out


func test_clock_is_off_without_rules() -> void:
	var w := World.new(H.fixture_data(), 1, 2)
	check(not w.day_night.enabled, "fixtures have no rules file")
	w.run(100)
	check_eq(w.day_phase(), "day", "always day")
	check_eq(w.day_progress(), 0.0, "no progress")


func test_phases_and_events_over_a_full_cycle() -> void:
	var w := _world()
	check_eq(w.day_phase(), "day", "starts at sunrise")
	var evs := _phase_events(w, 25 * TR)
	# Time t is reached on the step that runs at tick t - 1 (the clock moves first).
	check_eq(evs, [["dusk_begins", 8 * TR - 1], ["night_begins", 10 * TR - 1], ["dawn_begins", 14 * TR - 1],
		["day_begins", 16 * TR - 1], ["dusk_begins", 24 * TR - 1]], "phase events in order and on time")


func test_phase_and_progress_queries() -> void:
	var w := _world()
	var seen := {}
	for i in 16 * TR:
		w.step()
		var p := w.day_progress()
		check(p >= 0.0 and p < 1.0, "progress in [0, 1): %f" % p)
		var pp := w.day_night.phase_progress()
		check(pp >= 0.0 and pp < 1.0, "phase progress in [0, 1): %f at %d" % [pp, w.day_night.time])
		seen[w.day_phase()] = true
	check_eq(seen.keys().size(), 4, "visited day, dusk, night, dawn: %s" % [seen.keys()])
	w.day_night.time = 4 * TR
	check(is_equal_approx(w.day_progress(), 0.25), "time 4 s of 16 s = 0.25")
	check(is_equal_approx(w.day_night.phase_progress(), 0.5), "4 s into a 8 s full day = 0.5")
	check_eq(w.day_night.ticks_to_next_phase(), 4 * TR, "dusk in 4 s")


func test_start_time_and_freeze() -> void:
	var w := _world({"day_seconds": 10, "night_seconds": 6, "twilight_seconds": 2, "start_seconds": 11})
	check_eq(w.day_phase(), "night", "start_seconds 11 is night")
	w.day_night.frozen = true
	var evs := _phase_events(w, 40 * TR)
	check(evs.is_empty(), "frozen clock never changes phase")
	check_eq(w.day_night.time, 11 * TR, "nor advances")
	check_eq(w.day_night.ticks_to_next_phase(), -1, "no next phase while frozen")
	var off := _world({"enabled": false})
	off.run(40 * TR)
	check_eq(off.day_phase(), "day", "disabled clock stays day")


func test_shipped_rules_configure_the_clock() -> void:
	var data := DataLoader.load_dir(DataLoader.default_data_dir())
	check(data.is_valid(), "loads: %s" % [data.errors])
	var w := World.new(data, 1, 2)
	check(w.day_night.enabled, "rules file turns the clock on")
	check_eq(w.day_night.cycle_ticks(), Fixed.seconds_to_ticks(float(data.day_night["day_seconds"]))
		+ Fixed.seconds_to_ticks(float(data.day_night["night_seconds"])), "cycle from rules")


func test_map_overrides_rules_field_by_field() -> void:
	var m: MapData = MapData.load_file(ProjectSettings.globalize_path("res://sim/tests/map_fixtures/tiny.json"))
	m.day_night = {"start_seconds": 12, "night_seconds": 8}
	var again: MapData = MapData.from_dict(m.to_dict())
	check_eq(again.day_night, m.day_night, "day_night survives save/load of the map")
	var data := H.fixture_data()
	data.day_night = {"day_seconds": 10, "night_seconds": 6, "twilight_seconds": 2}
	var w := World.new(data, 1, 2)
	MapSetup.populate(w, again, {0: "ants"}, {"ants": {"resources": {}, "buildings": ["ant_hive"], "units": []}})
	check_eq(w.day_night.night_ticks, 8 * TR, "map night length wins")
	check_eq(w.day_night.day_ticks, 10 * TR, "rules day length kept")
	check_eq(w.day_phase(), "night", "map start time applied")


func test_clock_save_and_load_continues_exactly() -> void:
	var a := _world()
	a.run(7 * TR + 13)
	var saved := a.day_night.to_dict()
	var b := _world({"day_seconds": 99, "night_seconds": 99})
	b.tick = a.tick
	b.day_night.from_dict(saved)
	check_eq(b.day_night.to_dict(), saved, "round trip")
	check_eq(b.state_hash(), a.state_hash(), "loaded world hashes the same")
	var ea := _phase_events(a, 20 * TR)
	var eb := _phase_events(b, 20 * TR)
	check_eq(eb, ea, "same phase events after loading")
	check_eq(b.state_hash(), a.state_hash(), "and the same state")


func test_clock_feeds_the_hash() -> void:
	var w := _world()
	var h := w.state_hash()
	w.day_night.time += 1
	check(w.state_hash() != h, "time is hashed")
