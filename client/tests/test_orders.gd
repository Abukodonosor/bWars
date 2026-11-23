extends "res://sim/tests/test_case.gd"

const H = preload("res://sim/tests/helpers.gd")
const Orders = preload("res://scripts/orders.gd")
const Command = preload("res://sim/command.gd")
const Entity = preload("res://sim/entity.gd")


func test_smart_on_ground_moves() -> void:
	var w := H.make_world(1)
	var ws := H.ids_of(w, 0, "ant_worker")
	var cmds := Orders.smart(w, 0, ws, null, H.at(5, 5))
	check_eq(cmds.size(), 1, "one move")
	check_eq(cmds[0].type, Command.Type.MOVE, "move")
	check_eq(cmds[0].unit_ids, ws, "all units")


func test_smart_on_resource_splits_gatherers_and_movers() -> void:
	var w := H.make_world(1)
	var soldier: Entity = w.spawn_unit("ant_soldier", 0, H.at(1, 1))
	var worker := H.first_id(w, 0, "ant_worker")
	var food := w.get_entity(H.first_id(w, -1, "food_node"))
	var cmds := Orders.smart(w, 0, [worker, soldier.id] as Array[int], food, food.position)
	var types := cmds.map(func(c: Command) -> int: return c.type)
	check(types.has(Command.Type.GATHER) and types.has(Command.Type.MOVE), "gather + move: %s" % [types])
	for c in cmds:
		if c.type == Command.Type.GATHER:
			check_eq(c.unit_ids, [worker] as Array[int], "only the worker gathers")


func test_smart_on_own_forge_mutates() -> void:
	var w := H.make_world(1)
	var ws := H.ids_of(w, 0, "ant_worker")
	var forge := w.get_entity(H.first_id(w, 0, "chitin_forge"))
	var cmds := Orders.smart(w, 0, [ws[0], ws[1]] as Array[int], forge, forge.position)
	check_eq(cmds.size(), 2, "one mutate per worker")
	for c in cmds:
		check_eq(c.type, Command.Type.MUTATE, "mutate")
		check_eq(c.target_id, forge.id, "into the forge")


func test_smart_on_enemy_forge_moves() -> void:
	var w := H.make_world(1)
	var forge := w.get_entity(H.first_id(w, 1, "chitin_forge"))
	var cmds := Orders.smart(w, 0, H.ids_of(w, 0, "ant_worker"), forge, forge.position)
	check_eq(cmds.size(), 1, "single command")
	check_eq(cmds[0].type, Command.Type.MOVE, "move, not mutate")


func test_orders_ignore_enemy_units() -> void:
	var w := H.make_world(1)
	var enemy := H.ids_of(w, 1, "ant_worker")
	check(Orders.smart(w, 0, enemy, null, H.at(1, 1)).is_empty(), "smart")
	check(Orders.stop(w, 0, enemy).is_empty(), "stop")
	check(Orders.move(w, 0, enemy, H.at(1, 1)).is_empty(), "move")


func test_card_mutate_uses_nearest_own_building() -> void:
	var w := H.make_world(1)
	var near_forge: Entity = w.spawn_building("chitin_forge", 0, H.at(-1, 6))
	var worker := H.first_id(w, 0, "ant_worker")
	var cmds := Orders.mutate(w, 0, [worker] as Array[int], "ant_worker_to_soldier")
	check_eq(cmds.size(), 1, "one mutate")
	check_eq(cmds[0].target_id, near_forge.id, "nearest forge")


func test_mutation_options() -> void:
	var w := H.make_world(1)
	var ws := H.ids_of(w, 0, "ant_worker")
	var opts := Orders.mutation_options(w, 0, ws)
	check_eq(opts.size(), 1, "one mutation for workers")
	check(opts[0]["available"], "forge owned")
	check(not opts[0]["affordable"], "no resources yet")
	w.add_resources(0, {"food": 75, "minerals": 50})
	check(Orders.mutation_options(w, 0, ws)[0]["affordable"], "affordable now")
	var soldier: Entity = w.spawn_unit("ant_soldier", 0, H.at(1, 1))
	check(Orders.mutation_options(w, 0, [soldier.id] as Array[int]).is_empty(), "soldiers have none")


func test_commands_round_trip_through_sim() -> void:
	# Commands built here must be accepted by the sim (no rejected events).
	var w := H.make_world(1)
	w.add_resources(0, {"food": 500, "minerals": 500})
	var ws := H.ids_of(w, 0, "ant_worker")
	var food := w.get_entity(H.first_id(w, -1, "food_node"))
	for c in Orders.gather(w, 0, [ws[0], ws[1]] as Array[int], food):
		w.issue(c)
	for c in Orders.mutate(w, 0, [ws[2]] as Array[int], "ant_worker_to_soldier"):
		w.issue(c)
	w.step()
	check(not H.has_event(w, "rejected"), "accepted: %s" % [w.events])
	check(H.run_until_event(w, "mutated") >= 0, "mutation finished")
	check(w.players[0]["food"] > 500 - 75, "gathering paid in")
