## Shift-queued orders: sequencing, replacement, validation, determinism.
extends "test_case.gd"

const H = preload("helpers.gd")
const Command = preload("res://sim/command.gd")
const Entity = preload("res://sim/entity.gd")
const World = preload("res://sim/world.gd")


func test_queued_moves_run_in_order() -> void:
	var w := H.make_world(1)
	var id := H.first_id(w, 0, "ant_worker")
	var ids: Array[int] = [id]
	var u := w.get_entity(id)
	w.issue(Command.move(0, 0, ids, H.at(0, 10)))
	w.issue(Command.move(0, 0, ids, H.at(10, 10), true))
	w.issue(Command.attack_move(0, 0, ids, H.at(16, 10), true))
	w.step()
	check_eq(u.queue.size(), 2, "two queued")
	var reached: Array[Vector2i] = []
	for i in 600:
		var before := u.queue.size()
		w.step()
		if u.queue.size() != before or (u.order == Entity.Order.IDLE and reached.size() < 3):
			reached.append(u.position)
		if u.order == Entity.Order.IDLE and u.queue.is_empty():
			break
	check_eq(u.position, H.at(16, 10), "ends at the last waypoint")
	check(reached.has(H.at(0, 10)) and reached.has(H.at(10, 10)), "passed every waypoint in order: %s" % [reached])


func test_unqueued_order_replaces_queue() -> void:
	var w := H.make_world(1)
	var ids: Array[int] = [H.first_id(w, 0, "ant_worker")]
	w.issue(Command.move(0, 0, ids, H.at(0, 30)))
	w.issue(Command.move(0, 0, ids, H.at(30, 30), true))
	w.issue(Command.move(1, 0, ids, H.at(-5, 0)))
	w.run(2)
	var u := w.get_entity(ids[0])
	check(u.queue.is_empty(), "queue dropped")
	check_eq(u.target_pos, H.at(-5, 0), "new order active")


func test_shift_on_idle_unit_starts_immediately() -> void:
	var w := H.make_world(1)
	var ids: Array[int] = [H.first_id(w, 0, "ant_worker")]
	w.issue(Command.move(0, 0, ids, H.at(3, 3), true))
	w.step()
	check_eq(w.get_entity(ids[0]).order, Entity.Order.MOVE, "runs now")


func test_stop_clears_queue() -> void:
	var w := H.make_world(1)
	var ids: Array[int] = [H.first_id(w, 0, "ant_worker")]
	w.issue(Command.move(0, 0, ids, H.at(0, 30)))
	w.issue(Command.move(0, 0, ids, H.at(30, 30), true))
	w.issue(Command.stop(1, 0, ids))
	w.run(3)
	var u := w.get_entity(ids[0])
	check(u.queue.is_empty() and u.order == Entity.Order.IDLE, "stopped and empty")


func test_move_then_gather_then_build_queue() -> void:
	var w := H.make_world(1)
	H.rich(w, 0)
	var id := H.first_id(w, 0, "ant_worker")
	var ids: Array[int] = [id]
	w.issue(Command.build(0, 0, id, "ant_feeder", H.at(-8, -10)))
	w.issue(Command.move(0, 0, ids, H.at(-8, 5), true))
	w.issue(Command.gather(0, 0, ids, H.first_id(w, -1, "food_node"), true))
	check(H.run_until_event(w, "construction_finished", 2000) >= 0, "built first")
	w.run(5)
	var u := w.get_entity(id)
	check_eq(u.order, Entity.Order.MOVE, "then moves")
	check(H.run_until_event(w, "deposited", 2000) >= 0, "then gathers")


func test_queued_target_that_vanished_is_skipped() -> void:
	var w := H.make_world(1)
	var id := H.first_id(w, 0, "ant_worker")
	var ids: Array[int] = [id]
	var tiny := w.spawn_resource("food", 5, H.at(2, 2))
	var other := H.first_id(w, 0, "ant_worker") + 1
	w.issue(Command.gather(0, 0, [other] as Array[int], tiny.id))
	w.issue(Command.move(0, 0, ids, H.at(-15, 15)))
	w.issue(Command.gather(0, 0, ids, tiny.id, true))
	w.issue(Command.move(0, 0, ids, H.at(-15, -5), true))
	w.run(800)
	var u := w.get_entity(id)
	check_eq(u.position, H.at(-15, -5), "skipped the dead node and ran the next order")


func test_queue_is_bounded() -> void:
	var w := H.make_world(1)
	var ids: Array[int] = [H.first_id(w, 0, "ant_worker")]
	w.issue(Command.move(0, 0, ids, H.at(0, 50)))
	for i in 20:
		w.issue(Command.move(0, 0, ids, H.at(i, 50), true))
	w.step()
	check_eq(w.get_entity(ids[0]).queue.size(), Entity.MAX_QUEUE, "capped")
	check(H.has_event(w, "rejected"), "overflow rejected")


func _queue_scenario(seed_value: int) -> World:
	var w := H.make_world(seed_value)
	H.rich(w, 0)
	H.rich(w, 1)
	for p in 2:
		var ws := H.ids_of(w, p, "ant_worker")
		var ox := 0.0 if p == 0 else 60.0
		w.issue(Command.move(0, p, ws, H.at(ox, 12)))
		w.issue(Command.move(0, p, ws, H.at(ox + 5, 12), true))
		w.issue(Command.gather(0, p, [ws[0], ws[1]] as Array[int], H.ids_of(w, -1, "food_node")[p], true))
		w.issue(Command.build(0, p, ws[2], "ant_feeder", H.at(ox - 8, -10), true))
		w.issue(Command.mutate(0, p, ws[3], H.first_id(w, p, "chitin_forge"), "", true))
		w.issue(Command.train(30, p, H.first_id(w, p, "ant_hive"), "ant_worker"))
	return w


func test_queue_determinism() -> void:
	var a := _queue_scenario(5)
	var b := _queue_scenario(5)
	for i in 1500:
		a.step()
		b.step()
		if a.state_hash() != b.state_hash():
			check(false, "desync at tick %d" % a.tick)
			return
	check(a.count_units(0, "ant_soldier") == 1 and H.ids_of(a, 0, "ant_feeder").size() == 1,
		"scenario exercised mutate + build")
