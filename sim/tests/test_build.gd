## Placement validity, construction, production, supply gating and income.
extends "test_case.gd"

const H = preload("helpers.gd")
const Command = preload("res://sim/command.gd")
const Entity = preload("res://sim/entity.gd")
const Fixed = preload("res://sim/fixed.gd")

const FEEDER_TICKS := 30 * Fixed.TICK_RATE


func _worker(w) -> Entity:
	return w.get_entity(H.first_id(w, 0, "ant_worker"))


func test_placement_rules() -> void:
	var w := H.make_world(1)
	var hive := w.get_entity(H.first_id(w, 0, "ant_hive"))
	var food := w.get_entity(H.first_id(w, -1, "food_node"))
	check_eq(w.placement_error("ant_feeder", H.at(-12, -10)), "", "open ground is fine")
	check_eq(w.placement_error("ant_feeder", hive.position + Vector2i(1000, 0)), "overlaps a building", "overlap")
	check_eq(w.placement_error("ant_feeder", food.position + Vector2i(3500, 0)), "too close to resources",
		"keeps a gap from resources")
	check_eq(w.placement_error("ant_feeder", food.position + Vector2i(5000, 0)), "", "just outside the gap")
	w.map_bounds = Rect2i(-20000, -20000, 40000, 40000)
	check_eq(w.placement_error("ant_feeder", H.at(19, 0)), "outside the map", "footprint must fit the map")
	check_eq(w.placement_error("ant_feeder", H.at(17, -10)), "", "inside the map")
	check_eq(w.placement_error("nope", H.at(0, -10)), "unknown building", "unknown type")


func test_build_flow_pays_on_arrival_and_grows_hp() -> void:
	var w := H.make_world(1)
	w.add_resources(0, {"minerals": 120})
	var u := _worker(w)
	var site_pos := H.at(-6, -10)
	w.issue(Command.build(0, 0, u.id, "ant_feeder", site_pos))
	w.step()
	check_eq(w.players[0]["minerals"], 120, "not paid while walking")
	check(H.run_until_event(w, "construction_started") >= 0, "worker arrived and laid foundation")
	check_eq(w.players[0]["minerals"], 0, "paid on arrival")
	var site := w.get_entity(H.first_id(w, 0, "ant_feeder"))
	check(site.constructing, "unfinished")
	check_eq(site.hp, 50, "starts at 10% hp")
	check(not w.data.buildings["ant_feeder"].supply, "sanity")
	w.run(FEEDER_TICKS / 2)
	check(site.hp > 50 and site.hp < 500, "hp grows with progress: %d" % site.hp)
	check(H.run_until_event(w, "construction_finished") >= 0, "finished")
	check_eq(site.hp, 500, "full hp")
	check(not site.constructing, "complete")
	check_eq(u.order, Entity.Order.IDLE, "builder idle afterwards")


func test_build_rejects_bad_orders() -> void:
	var w := H.make_world(1)
	H.rich(w, 0)
	var u := _worker(w)
	var hive := w.get_entity(H.first_id(w, 0, "ant_hive"))
	w.issue(Command.build(0, 0, u.id, "ant_feeder", hive.position))
	var soldier := w.spawn_unit("ant_soldier", 0, H.at(0, 5))
	w.issue(Command.build(0, 0, soldier.id, "ant_feeder", H.at(-6, -12)))
	w.step()
	var reasons: Array = w.events.filter(func(e) -> bool: return e["type"] == "rejected").map(
		func(e) -> String: return e["reason"])
	check(reasons.has("overlaps a building"), "overlap rejected: %s" % [reasons])
	check(reasons.has("this unit cannot build that"), "non-builder rejected: %s" % [reasons])


func test_build_requires_tech() -> void:
	var w := H.World.new(H.fixture_data(), 1, 1)
	w.spawn_building("ant_hive", 0, H.at(0, 0))
	var u := w.spawn_unit("ant_worker", 0, H.at(0, 4))
	H.rich(w, 0)
	w.issue(Command.build(0, 0, u.id, "ant_evolution_tower", H.at(10, 0)))
	w.step()
	check_eq(w.events[0]["reason"] if not w.events.is_empty() else "", "requires chitin_forge", "tower needs a forge")
	check_eq(w.missing_requirements(0, "ant_evolution_tower"), ["chitin_forge"] as Array[String], "query")
	var forge_site := w.spawn_building("chitin_forge", 0, H.at(-10, 0), true)
	check_eq(w.missing_requirements(0, "ant_evolution_tower").size(), 1, "an unfinished forge does not count")
	forge_site.constructing = false
	check(w.missing_requirements(0, "ant_evolution_tower").is_empty(), "a finished forge does")


func test_build_fails_if_broke_on_arrival() -> void:
	var w := H.make_world(1)
	var u := _worker(w)
	w.issue(Command.build(0, 0, u.id, "ant_feeder", H.at(-6, -10)))
	w.run(200)
	check_eq(H.ids_of(w, 0, "ant_feeder").size(), 0, "no site without money")
	check_eq(u.order, Entity.Order.IDLE, "worker gives up")


func test_unfinished_site_pauses_and_resumes() -> void:
	var w := H.make_world(1)
	H.rich(w, 0)
	var u := _worker(w)
	w.issue(Command.build(0, 0, u.id, "ant_feeder", H.at(-6, -10)))
	H.run_until_event(w, "construction_started")
	w.run(40)
	var site := w.get_entity(H.first_id(w, 0, "ant_feeder"))
	w.issue(Command.move(w.tick, 0, [u.id] as Array[int], H.at(5, 5)))
	w.run(60)
	var paused := site.build_progress
	w.run(60)
	check_eq(site.build_progress, paused, "no progress without a builder")
	check_eq(w.supply_cap(0), 10, "unfinished buildings give nothing")
	w.issue(Command.build_resume(w.tick, 0, u.id, site.id))
	check(H.run_until_event(w, "construction_finished") >= 0, "resumed and finished")


func test_house_supply_gates_training() -> void:
	var w := H.make_world(1)
	H.rich(w, 0)
	var hive := H.first_id(w, 0, "ant_hive")
	# 4 workers, cap 10: six more fit, the seventh does not.
	for i in 5:
		w.issue(Command.train(0, 0, hive, "ant_worker"))
	w.step()
	check_eq(w.get_entity(hive).production.size(), 5, "queue of five")
	check_eq(w.supply_used(0), 9, "queued units reserve supply")
	w.issue(Command.train(w.tick, 0, hive, "ant_worker"))
	w.step()
	check(H.has_event(w, "rejected"), "queue full")
	# Two finish (12 s each): 6 units + 3 queued = 9 of 10.
	w.run(25 * Fixed.TICK_RATE)
	w.issue(Command.train(w.tick, 0, hive, "ant_worker"))
	w.issue(Command.train(w.tick, 0, hive, "ant_worker"))
	w.step()
	var reasons: Array = w.events.filter(func(e) -> bool: return e["type"] == "rejected").map(
		func(e) -> String: return e["reason"])
	check_eq(reasons, ["not enough supply"], "tenth fits, eleventh is supply blocked")
	# A finished fungus garden raises the cap.
	var u := _worker(w)
	w.issue(Command.build(w.tick, 0, u.id, "ant_fungus_garden", H.at(-6, -10)))
	H.run_until_event(w, "construction_finished", 4000)
	check_eq(w.supply_cap(0), 18, "house adds 8")
	w.issue(Command.train(w.tick, 0, hive, "ant_worker"))
	w.step()
	check(not H.has_event(w, "rejected"), "training resumes after the house")


func test_training_spawns_units() -> void:
	var w := H.make_world(1)
	H.rich(w, 0)
	var hive := H.first_id(w, 0, "ant_hive")
	w.issue(Command.train(0, 0, hive, "ant_worker"))
	w.issue(Command.train(0, 0, hive, "ant_soldier"))
	w.step()
	check(H.has_event(w, "rejected"), "hive cannot train soldiers")
	check_eq(w.players[0]["food"], 4950, "worker cost paid when queued")
	check(H.run_until_event(w, "trained") >= 0, "trained")
	check_eq(w.count_units(0, "ant_worker"), 5, "new worker")


func test_mutation_checks_supply() -> void:
	var w := H.make_world(1)
	H.rich(w, 0)
	w.data.units["ant_soldier"].supply = 8
	var u := _worker(w)
	w.issue(Command.mutate(0, 0, u.id, H.first_id(w, 0, "chitin_forge")))
	w.run(400)
	check_eq(w.count_units(0, "ant_soldier"), 0, "4 used - 1 + 8 > 10: blocked")
	check(not u.hidden, "worker stayed outside")
	w.data.units["ant_soldier"].supply = 7
	w.issue(Command.mutate(w.tick, 0, u.id, H.first_id(w, 0, "chitin_forge")))
	check(H.run_until_event(w, "mutated") >= 0, "4 - 1 + 7 = 10 fits exactly")


func test_feeder_income_per_minute() -> void:
	var w := H.make_world(1)
	var feeder := w.spawn_building("ant_feeder", 0, H.at(-6, -10))
	w.run(60 * Fixed.TICK_RATE)
	check_eq(w.players[0]["food"], 30, "30 food per minute")
	w.run(30 * Fixed.TICK_RATE)
	check_eq(w.players[0]["food"], 45, "pro rata, no drift")
	var site := w.spawn_building("ant_feeder", 1, H.at(54, -10), true)
	w.run(60 * Fixed.TICK_RATE)
	check_eq(w.players[1]["food"], 0, "unfinished feeder pays nothing")
	check(feeder != null and site != null, "spawned")
