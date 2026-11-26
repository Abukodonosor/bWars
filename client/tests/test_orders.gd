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
	check_eq(cmds.size(), 1, "one group mutate (the sim spreads it over free slots)")
	for c in cmds:
		check_eq(c.type, Command.Type.MUTATE, "mutate")
		check_eq(c.target_id, forge.id, "into the forge")
		check_eq(c.unit_ids, [ws[0], ws[1]] as Array[int], "both workers")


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


func test_smart_shift_and_contexts() -> void:
	var w := H.make_world(1)
	H.rich(w, 0)
	var ws := H.ids_of(w, 0, "ant_worker")
	var cmds := Orders.smart(w, 0, ws, null, H.at(5, 5), true)
	check(cmds[0].queued, "shift flag carried")
	var site := w.spawn_building("ant_feeder", 0, H.at(-8, -10), true)
	cmds = Orders.smart(w, 0, [ws[0]] as Array[int], site, site.position)
	check_eq(cmds[0].type, Command.Type.BUILD, "right-click own site resumes building")
	cmds = Orders.smart(w, 0, [ws[0]] as Array[int], w.get_entity(H.first_id(w, 0, "chitin_forge")), H.at(8, 0))
	check_eq(cmds[0].type, Command.Type.MUTATE, "finished forge still mutates")


func test_build_sends_nearest_builder() -> void:
	var w := H.make_world(1)
	H.rich(w, 0)
	var ws := H.ids_of(w, 0, "ant_worker")
	var far := w.get_entity(ws[0])
	var near := w.get_entity(ws[3])
	var cmds := Orders.build(w, 0, ws, "ant_feeder", near.position + Vector2i(5000, -12000))
	check_eq(cmds.size(), 1, "one builder goes")
	check_eq(cmds[0].unit_ids, [near.id] as Array[int], "the nearest one")
	check(far.id != near.id, "sanity")
	var soldier := w.spawn_unit("ant_soldier", 0, H.at(0, 6))
	check(Orders.build(w, 0, [soldier.id] as Array[int], "ant_feeder", H.at(-8, -10)).is_empty(), "non-builders cannot")


func test_build_sends_a_crew_for_cooperative_buildings() -> void:
	var w := H.make_world(1)
	H.rich(w, 0)
	var def = w.data.buildings["chitin_forge"]
	def.workers_required = 2
	def.workers_max = 3
	var ws := H.ids_of(w, 0, "ant_worker")
	var site := w.get_entity(ws[3]).position + Vector2i(5000, -12000)
	var cmds := Orders.build(w, 0, ws, "chitin_forge", site)
	check_eq(cmds.size(), 1, "one BUILD group")
	check_eq(Orders.crew_of(cmds), 3, "every selected builder goes, up to workers_max (3 of %d)" % ws.size())
	check(cmds[0].target_pos == site and cmds[0].type_id == "chitin_forge", "same site")
	var two: Array[int] = [ws[0], ws[1]]
	check_eq(Orders.crew_of(Orders.build(w, 0, two, "chitin_forge", site)), 2, "two selected: both go")
	var single := Orders.build(w, 0, [ws[0]] as Array[int], "chitin_forge", site)
	check_eq(Orders.crew_of(single), 1, "one selected: one goes (the game warns it needs another)")
	def.workers_required = 1
	def.workers_max = 1


func test_train_picks_shortest_queue() -> void:
	var w := H.make_world(1)
	H.rich(w, 0)
	var h1 := H.first_id(w, 0, "ant_hive")
	var h2 := w.spawn_building("ant_hive", 0, H.at(-15, -15)).id
	w.issue(Command.train(0, 0, h1, "ant_worker"))
	w.step()
	var cmds := Orders.train(w, 0, [h1, h2] as Array[int], "ant_worker")
	check_eq(cmds[0].target_id, h2, "empty hive gets the next worker")
	check_eq(Orders.trainable(w, 0, [h1] as Array[int]), ["ant_worker"] as Array[String], "trainable from data")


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
