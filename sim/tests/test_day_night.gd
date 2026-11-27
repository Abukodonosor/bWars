## World clock: phases, events, settings sources, freeze, save/load.
extends "test_case.gd"

const H = preload("helpers.gd")
const World = preload("res://sim/world.gd")
const Fixed = preload("res://sim/fixed.gd")
const MapData = preload("res://sim/map_data.gd")
const MapSetup = preload("res://sim/map_setup.gd")
const DataLoader = preload("res://sim/data_loader.gd")
const DayNight = preload("res://sim/day_night.gd")
const Balance = preload("res://sim/balance.gd")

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
	var w := H.with_rules(World.new(data, 1, 2), {"day_night": {"enabled": true}})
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


# --- Effects ---

const Command = preload("res://sim/command.gd")
const GameData = preload("res://sim/game_data.gd")
const Entity = preload("res://sim/entity.gd")


## Fixture soldier as a day bug, fixture spitter as a night bug.
func _biased(settings: Dictionary = SHORT) -> World:
	var data := H.fixture_data()
	var day: GameData.UnitDef = data.units["ant_soldier"]
	day.circadian = {"day": {"damage": 10, "speed": 10, "armor": 20}, "night": {"damage": -10, "speed": -10, "armor": -20}}
	day.vision_day = Fixed.from_float(8.0)
	day.vision_night = Fixed.from_float(5.0)
	day.tags.append("diurnal")
	var night: GameData.UnitDef = data.units["ant_spitter"]
	night.circadian = {"day": {"damage": -10, "regen": -20}, "night": {"damage": 20, "regen": 50}}
	night.tags.append("nocturnal")
	var w := World.new(data, 1, 2)
	w.configure_day_night(settings)
	return w


## Steps until the clock is in `phase`.
func _until(w: World, phase: String) -> void:
	for i in 40 * TR:
		if w.day_phase() == phase:
			return
		w.step()
	check(false, "never reached %s" % phase)


func test_modifiers_follow_the_phase() -> void:
	var w := _biased()
	var s := w.spawn_unit("ant_soldier", 0, H.at(10, 10))
	var p := w.spawn_unit("ant_spitter", 0, H.at(12, 10))
	var base_speed: int = w.data.units["ant_soldier"].speed
	# Day: +10 / -10. Dusk: midpoint 0. Night: -10 / +20. Dawn: midpoint again.
	var expect := {"day": [110, 90, 6, 110], "dusk": [100, 105, 5, 100], "night": [90, 120, 4, 90], "dawn": [100, 105, 5, 100]}
	for phase: String in ["day", "dusk", "night", "dawn"]:
		_until(w, phase)
		var e: Array = expect[phase]
		check_eq(w.abilities.attack_damage(s, 100), e[0], "%s: day bug damage" % phase)
		check_eq(w.abilities.attack_damage(p, 100), e[1], "%s: night bug damage" % phase)
		check_eq(w.abilities.armor(s, 5), e[2], "%s: armor (5 points +-20%%, rounded)" % phase)
		check_eq(s.speed, DayNight.scaled(base_speed, e[3] - 100), "%s: speed set in one step" % phase)


func test_units_with_ability_state_get_the_same_speed() -> void:
	var w := _biased()
	w.data.units["ant_soldier"].mana = 10
	var s := w.spawn_unit("ant_soldier", 0, H.at(10, 10))
	check(s.ability_state != null, "caster: speed re-derived every tick")
	_until(w, "night")
	w.step()
	check_eq(s.speed, w.data.units["ant_soldier"].speed * 90 / 100, "night slow through _derive")


func test_spawned_units_start_with_the_current_phase() -> void:
	var w := _biased({"day_seconds": 10, "night_seconds": 6, "twilight_seconds": 2, "start_seconds": 11})
	var s := w.spawn_unit("ant_soldier", 0, H.at(10, 10))
	check_eq(s.speed, w.data.units["ant_soldier"].speed * 90 / 100, "born at night, slow at once")


func test_real_hit_damage_changes_with_the_phase() -> void:
	var dealt := {}
	for start in [0, 11]:
		var w := _biased({"day_seconds": 10, "night_seconds": 6, "twilight_seconds": 2, "start_seconds": start})
		w.data.units["ant_soldier"].attack_damage = 50
		var s := w.spawn_unit("ant_soldier", 0, H.at(10, 10))
		var t := w.spawn_unit("ant_worker", 1, H.at(11, 10))
		t.hp = 1000
		t.speed = 0
		w.issue(Command.attack(0, 0, [s.id] as Array[int], t.id))
		H.run_until_event(w, "damaged", 100)
		dealt[w.day_phase()] = 1000 - t.hp
	check_eq(dealt, {"day": 55, "night": 45}, "50 dmg: +10% by day, -10% at night")


func test_vision_shrinks_at_night_for_day_bugs() -> void:
	var w := _biased()
	var s := w.spawn_unit("ant_soldier", 0, H.at(10, 10))
	var t := w.spawn_unit("ant_worker", 1, H.at(16.5, 10))
	t.speed = 0
	check_eq(w.vision_range(s), Fixed.from_float(8.0), "day vision")
	w.step()
	check_eq(s.attack_target, t.id, "sees 6 units away by day")
	w.issue(Command.stop(w.tick, 0, [s.id] as Array[int]))
	s.position = H.at(10, 10)
	_until(w, "night")
	check_eq(w.vision_range(s), Fixed.from_float(5.0), "night vision")
	s.attack_target = -1
	s.position = H.at(10, 10)
	w.step()
	check_eq(s.attack_target, -1, "not at night")
	var other := w.spawn_unit("ant_worker", 0, H.at(0, 0))
	check_eq(w.vision_range(other), w.data.units["ant_worker"].acquire_range, "no bias: normal sight")


func test_creeps_sleep_and_wake() -> void:
	# A long night so the whole test happens in the dark.
	var w := _biased({"day_seconds": 10, "night_seconds": 30, "twilight_seconds": 2, "start_seconds": 0})
	w.data.units["ant_soldier"].sleeps_at = "night"
	var creep := w.spawn_unit("ant_soldier", -1, H.at(20, 20))
	var mate := w.spawn_unit("ant_soldier", -1, H.at(22, 20))
	var far := w.spawn_unit("ant_soldier", -1, H.at(40, 20))
	check(not creep.sleeping, "awake by day")
	_until(w, "night")
	check(creep.sleeping and mate.sleeping and far.sleeping, "asleep at night")
	var player := w.spawn_unit("ant_worker", 0, H.at(21, 21.5))
	player.speed = 0
	w.run(40)
	check_eq(player.hp, 40, "sleeping creeps ignore a worker in reach")
	var hitter := w.spawn_unit("ant_spitter", 0, H.at(25, 20))
	w.issue(Command.attack(w.tick, 0, [hitter.id] as Array[int], creep.id))
	var woke := []
	for i in 80:
		w.step()
		for ev in w.events:
			if ev["type"] == "creep_awake":
				woke.append(ev["id"])
	check(not creep.sleeping and not mate.sleeping, "hit creep and its camp-mate wake")
	check(far.sleeping, "a creep 18 away keeps sleeping")
	check(woke.has(creep.id) and woke.has(mate.id), "awake events: %s" % [woke])
	_until(w, "dawn")
	check(not far.sleeping, "everyone is awake once night ends")


func test_ability_filters_can_target_diurnal_or_nocturnal() -> void:
	var w := _biased()
	var caster := w.spawn_unit("ant_worker", 1, H.at(0, 0))
	var dayb := w.spawn_unit("ant_soldier", 0, H.at(1, 0))
	var nightb := w.spawn_unit("ant_spitter", 0, H.at(2, 0))
	var filter: Array[String] = ["enemy", "nocturnal"]
	check(w.abilities._passes_filter(caster, nightb, filter, "enemy"), "nocturnal target passes")
	check(not w.abilities._passes_filter(caster, dayb, filter, "enemy"), "diurnal target filtered out")


## A mixed fight with creeps across a full short cycle, compared every tick.
func _cycle_battle() -> World:
	var w := _biased()
	w.data.units["ant_worker"].sleeps_at = "day"
	for i in 6:
		w.spawn_unit("ant_soldier", 0, H.at(10 + i, 10))
		w.spawn_unit("ant_spitter", 1, H.at(10 + i, 30))
		w.spawn_unit("ant_worker", -1, H.at(30 + i, 20))
	w.issue(Command.attack_move(40, 0, H.ids_of(w, 0, "ant_soldier"), H.at(20, 30)))
	w.issue(Command.attack_move(60, 1, H.ids_of(w, 1, "ant_spitter"), H.at(20, 10)))
	return w


func test_full_cycle_is_deterministic() -> void:
	var a := _cycle_battle()
	var b := _cycle_battle()
	var seen := {}
	for i in 17 * TR:
		a.step()
		b.step()
		for ev in a.events:
			seen[ev["type"]] = true
		if a.state_hash() != b.state_hash():
			check(false, "desync at tick %d (%s)" % [a.tick, a.day_phase()])
			return
	for t in ["dusk_begins", "night_begins", "dawn_begins", "day_begins", "creep_awake", "damaged"]:
		check(seen.has(t), "cycle exercised %s" % t)


func test_shipped_biases() -> void:
	var data := DataLoader.load_dir(DataLoader.default_data_dir())
	var w := World.new(data, 1, 2)
	var noon := Balance.frozen_clock(data, "day")
	var midnight := Balance.frozen_clock(data, "night")
	var ant := w.spawn_unit("ant_soldier", 0, H.at(0, 0))
	var spider := w.spawn_unit("spider_trapdoor", 1, H.at(20, 0))
	var queen := w.spawn_unit("hero_queen_ant", 0, H.at(0, 20))
	w.configure_day_night(noon)
	check_eq(w.day_phase(), "day", "noon")
	check_eq(w.abilities.attack_damage(ant, 100), 110, "ants +10% by day")
	check_eq(w.abilities.attack_damage(spider, 100), 90, "spiders -10% by day")
	check_eq(w.vision_range(ant), Fixed.from_float(8.0), "ant day vision 8")
	w.configure_day_night(midnight)
	check_eq(w.day_phase(), "night", "midnight")
	check_eq(w.abilities.attack_damage(ant, 100), 90, "ants -10% at night")
	check_eq(w.abilities.attack_damage(spider, 100), 110, "spiders +10% at night")
	check_eq(w.vision_range(ant), Fixed.from_float(5.0), "ant night vision 5")
	check_eq(w.vision_range(spider), Fixed.from_float(9.0), "spider night vision 9")
	check(queen.alive, "hero spawned")
	for u: GameData.UnitDef in data.units.values():
		if u.circadian.is_empty():
			continue
		check(u.has_tag("diurnal") != u.has_tag("nocturnal"), "%s tagged with one bias" % u.id)
		for phase: String in ["day", "night"]:
			for stat: String in (u.circadian[phase] as Dictionary):
				check(absi(u.circadian[phase][stat]) <= 20, "%s %s %s within 20%%" % [u.id, phase, stat])


func test_shipped_map_creeps_sleep_in_their_weak_phase() -> void:
	var data := DataLoader.load_dir(DataLoader.default_data_dir())
	var m: MapData = MapData.load_file(ProjectSettings.globalize_path("res://../maps/twin_hollows.json"))
	var w := World.new(data, 1, 2)
	MapSetup.populate(w, m, {0: "ants", 1: "spiders"}, {})
	var spiders := 0
	var ants := 0
	for clock in ["day", "night"]:
		w.configure_day_night(Balance.frozen_clock(data, clock))
		for e in w.entities():
			if e.is_unit() and e.owner == -1:
				var nocturnal: bool = data.units[e.type_id].has_tag("nocturnal")
				# Night bugs sleep by day, day bugs at night.
				check_eq(e.sleeping, nocturnal == (clock == "day"), "%s at %s" % [e.type_id, clock])
				if nocturnal:
					spiders += 1
				else:
					ants += 1
	check(spiders > 0 and ants > 0, "map has both kinds of creeps (%d/%d)" % [spiders, ants])
	# Player units never sleep, whatever their data says.
	for e in w.entities():
		if e.is_unit() and e.owner >= 0:
			check(not e.sleeping, "%s (player %d) awake" % [e.type_id, e.owner])


func test_hud_indicator_and_daylight() -> void:
	var w := _world()
	var ind := w.day_night_indicator()
	check_eq([ind["phase"], ind["icon"], ind["is_night"], ind["daylight"]], ["day", "sun", false, 1.0], "noon")
	check_eq(ind["next_phase"], "dusk", "next is dusk")
	check(is_equal_approx(ind["seconds_to_next_phase"], 8.0), "8 s to dusk")
	w.day_night.time = 9 * TR
	w.day_night.phase = w.day_night.phase_at(w.day_night.time)
	ind = w.day_night_indicator()
	check_eq([ind["phase"], ind["icon"]], ["dusk", "sunset"], "dusk icon")
	check(is_equal_approx(ind["daylight"], 0.5), "half light mid-dusk: %f" % ind["daylight"])
	w.day_night.time = 12 * TR
	w.day_night.phase = w.day_night.phase_at(w.day_night.time)
	ind = w.day_night_indicator()
	check_eq([ind["phase"], ind["icon"], ind["is_night"], ind["daylight"]], ["night", "moon", true, 0.0], "night")
	w.day_night.time = 15 * TR
	w.day_night.phase = w.day_night.phase_at(w.day_night.time)
	check_eq(w.day_night_indicator()["icon"], "sunrise", "dawn icon")
	check(is_equal_approx(w.day_night.daylight(), 0.5), "half light mid-dawn")
	var off := World.new(H.fixture_data(), 1, 2)
	check_eq([off.day_night_indicator()["daylight"], off.day_night_indicator()["seconds_to_next_phase"]], [1.0, -1.0], "off: full light, no countdown")
