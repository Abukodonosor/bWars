extends "test_case.gd"

const H = preload("helpers.gd")
const Command = preload("res://sim/command.gd")
const Entity = preload("res://sim/entity.gd")
const Fixed = preload("res://sim/fixed.gd")

const MUTATION_TICKS := 5 * Fixed.TICK_RATE   # fixture time: 5 s


func test_worker_in_forge_becomes_soldier() -> void:
	var w := H.make_world(1)
	w.add_resources(0, {"food": 200, "minerals": 100})
	var worker := H.first_id(w, 0, "ant_worker")
	var forge := H.first_id(w, 0, "chitin_forge")
	w.issue(Command.mutate(0, 0, worker, forge))

	var started := H.run_until_event(w, "mutation_started")
	check(started >= 0, "worker reached the forge")
	check_eq(w.players[0], {"food": 125, "minerals": 50}, "cost paid on entry")
	check(w.get_entity(worker).hidden, "worker is inside the building")

	w.run(MUTATION_TICKS - 1)
	check_eq(w.count_units(0, "ant_soldier"), 0, "not done one tick early")
	w.step()
	check(H.has_event(w, "mutated"), "mutated event")
	check_eq(w.count_units(0, "ant_soldier"), 1, "soldier spawned")
	check_eq(w.count_units(0, "ant_worker"), 3, "worker consumed")
	check(w.get_entity(worker) == null, "worker entity gone")
	var soldier := w.get_entity(H.first_id(w, 0, "ant_soldier"))
	check_eq(soldier.owner, 0, "soldier keeps owner")
	check_eq(soldier.hp, 120, "soldier stats from data")


func test_progress_query_and_supply() -> void:
	var w := H.make_world(1)
	w.add_resources(0, {"food": 200, "minerals": 100})
	var forge := H.first_id(w, 0, "chitin_forge")
	check_eq(w.supply_used(0), 4, "4 workers use 4 supply")
	w.issue(Command.mutate(0, 0, H.first_id(w, 0, "ant_worker"), forge))
	H.run_until_event(w, "mutation_started")
	check_eq(w.supply_used(0), 4, "mutating worker still counts")
	w.run(10)
	var running := w.mutations_in(forge)
	check_eq(running.size(), 1, "one mutation running")
	if running.size() == 1:
		check_eq(running[0]["to_unit"], "ant_soldier", "target unit")
		check_eq(running[0]["total"], MUTATION_TICKS, "total ticks")
		check_eq(running[0]["elapsed"], 10, "elapsed ticks")
	H.run_until_event(w, "mutated")
	check(w.mutations_in(forge).is_empty(), "done")


func test_mutation_is_explicit_by_id() -> void:
	var w := H.make_world(1)
	w.add_resources(0, {"food": 200, "minerals": 100})
	w.issue(Command.mutate(0, 0, H.first_id(w, 0, "ant_worker"), H.first_id(w, 0, "chitin_forge"), "ant_worker_to_soldier"))
	check(H.run_until_event(w, "mutated") >= 0, "mutated by explicit id")


func test_not_enough_resources() -> void:
	var w := H.make_world(1)
	w.add_resources(0, {"food": 74, "minerals": 50})
	var worker := H.first_id(w, 0, "ant_worker")
	w.issue(Command.mutate(0, 0, worker, H.first_id(w, 0, "chitin_forge")))
	w.run(600)
	check_eq(w.count_units(0, "ant_soldier"), 0, "no soldier")
	check_eq(w.players[0], {"food": 74, "minerals": 50}, "nothing spent")
	var u := w.get_entity(worker)
	check(u != null and not u.hidden and u.order == Entity.Order.IDLE, "worker outside and idle")


func test_wrong_building_rejected() -> void:
	var w := H.make_world(1)
	w.add_resources(0, {"food": 999, "minerals": 999})
	var worker := H.first_id(w, 0, "ant_worker")
	w.issue(Command.mutate(0, 0, worker, H.first_id(w, 0, "ant_hive")))
	w.step()
	check(H.has_event(w, "rejected"), "hive has no mutation for workers")
	check_eq(w.get_entity(worker).order, Entity.Order.IDLE, "order not taken")


func test_enemy_building_rejected() -> void:
	var w := H.make_world(1)
	w.add_resources(0, {"food": 999, "minerals": 999})
	w.issue(Command.mutate(0, 0, H.first_id(w, 0, "ant_worker"), H.first_id(w, 1, "chitin_forge")))
	w.step()
	check(H.has_event(w, "rejected"), "cannot mutate in enemy forge")


func test_only_matching_source_unit() -> void:
	var w := H.make_world(1)
	w.add_resources(0, {"food": 999, "minerals": 999})
	var soldier := w.spawn_unit("ant_soldier", 0, H.at(8, 4))
	w.issue(Command.mutate(0, 0, soldier.id, H.first_id(w, 0, "chitin_forge"), "ant_worker_to_soldier"))
	w.step()
	check(H.has_event(w, "rejected"), "soldier is not the mutation's from_unit")


func test_mutating_worker_ignores_orders() -> void:
	var w := H.make_world(1)
	w.add_resources(0, {"food": 200, "minerals": 100})
	var worker := H.first_id(w, 0, "ant_worker")
	w.issue(Command.mutate(0, 0, worker, H.first_id(w, 0, "chitin_forge")))
	var started := H.run_until_event(w, "mutation_started")
	w.issue(Command.move(w.tick, 0, [worker], H.at(-20, -20)))
	w.step()
	check(H.has_event(w, "rejected"), "move rejected while inside")
	check(H.run_until_event(w, "mutated") >= 0, "mutation still completes")
	check(started >= 0, "started")


func test_cancel_before_entry_is_free() -> void:
	var w := H.make_world(1)
	w.add_resources(0, {"food": 200, "minerals": 100})
	var worker := H.first_id(w, 0, "ant_worker")
	w.issue(Command.mutate(0, 0, worker, H.first_id(w, 0, "chitin_forge")))
	w.issue(Command.move(2, 0, [worker], H.at(-10, 0)))
	w.run(400)
	check_eq(w.players[0], {"food": 200, "minerals": 100}, "nothing spent")
	check_eq(w.count_units(0, "ant_soldier"), 0, "no soldier")
