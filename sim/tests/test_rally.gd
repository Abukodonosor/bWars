## Rally routes on buildings: set / append / clear, and units that come out
## walk every waypoint in order (move, attack-move, gather, follow).
extends "test_case.gd"

const H = preload("helpers.gd")
const Command = preload("res://sim/command.gd")
const Entity = preload("res://sim/entity.gd")
const World = preload("res://sim/world.gd")


func _hive(w: World) -> Entity:
	return w.get_entity(H.first_id(w, 0, "ant_hive"))


func _pts(list: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for p: Array in list:
		out.append({"pos": p[0], "kind": p[1], "target_id": p[2] if p.size() > 2 else -1})
	return out


func test_set_append_clear() -> void:
	var w := H.make_world(1)
	var hive := _hive(w)
	var ids: Array[int] = [hive.id]
	w.issue(Command.set_rally(0, 0, ids, _pts([[H.at(5, 5), "move"]])))
	w.step()
	check_eq(hive.rally_queue.size(), 1, "one waypoint")
	w.issue(Command.set_rally(w.tick, 0, ids, _pts([[H.at(8, 5), "move"], [H.at(8, 9), "attack"]]), true))
	w.step()
	check_eq(hive.rally_queue.size(), 3, "Shift appends two more")
	check_eq(hive.rally_queue[2].order, Entity.Order.ATTACK_MOVE, "attack-move kind kept")
	w.issue(Command.set_rally(w.tick, 0, ids, _pts([[H.at(1, 1), "move"]])))
	w.step()
	check_eq(hive.rally_queue.size(), 1, "without Shift it replaces")
	check_eq(hive.rally_queue[0].target_pos, H.at(1, 1), "the new point")
	w.issue(Command.clear_rally(w.tick, 0, ids))
	w.step()
	check(hive.rally_queue.is_empty(), "clear empties it")


func test_only_own_buildings_and_a_cap() -> void:
	var w := H.make_world(1)
	var hive := _hive(w)
	w.issue(Command.set_rally(0, 1, [hive.id] as Array[int], _pts([[H.at(5, 5), "move"]])))
	w.step()
	check(hive.rally_queue.is_empty() and H.has_event(w, "rejected"), "another player cannot set it")
	var many: Array = []
	for i in Entity.MAX_QUEUE + 5:
		many.append([H.at(i, 2), "move"])
	w.issue(Command.set_rally(w.tick, 0, [hive.id] as Array[int], _pts(many)))
	w.step()
	check_eq(hive.rally_queue.size(), Entity.MAX_QUEUE, "capped at MAX_QUEUE")


func test_trained_unit_walks_the_route_in_order() -> void:
	var w := H.make_world(1)
	H.rich(w, 0)
	var hive := _hive(w)
	var a := hive.position + H.at(6, 0)
	var b := hive.position + H.at(6, 6)
	var c := hive.position + H.at(0, 8)
	w.issue(Command.set_rally(0, 0, [hive.id] as Array[int], _pts([[a, "move"], [b, "move"], [c, "attack"]])))
	w.issue(Command.train(0, 0, hive.id, "ant_worker"))
	var t := H.run_until_event(w, "trained", 4000)
	check(t >= 0, "a worker is trained")
	var ev: Dictionary = H.events_of(w, "trained")[0]
	var u := w.get_entity(ev["id"])
	check(u.order == Entity.Order.MOVE and u.target_pos == a, "it heads for the first waypoint")
	check(u.queue.size() == 2 and u.queue[0].target_pos == b and u.queue[1].order == Entity.Order.ATTACK_MOVE,
		"the rest is queued in order (move B, attack-move C)")
	var visited: Array[Vector2i] = []
	for i in 3000:
		w.step()
		if u.order != Entity.Order.IDLE and (visited.is_empty() or visited[-1] != u.target_pos):
			visited.append(u.target_pos)
		if u.order == Entity.Order.IDLE and u.queue.is_empty():
			break
	check_eq(visited, [a, b, c] as Array[Vector2i], "walks A, then B, then C")


func test_gather_and_follow_points() -> void:
	var w := H.make_world(1)
	H.rich(w, 0)
	var hive := _hive(w)
	var node := w.get_entity(H.first_id(w, -1, "food_node"))
	var buddy := w.spawn_unit("ant_soldier", 0, H.at(14, 3))
	w.issue(Command.set_rally(0, 0, [hive.id] as Array[int], _pts([[node.position, "gather", node.id]])))
	w.issue(Command.train(0, 0, hive.id, "ant_worker"))
	H.run_until_event(w, "trained", 4000)
	var worker := w.get_entity(H.events_of(w, "trained")[0]["id"])
	check_eq(worker.order, Entity.Order.GATHER, "gather rally: the new worker mines")
	w.issue(Command.set_rally(w.tick, 0, [hive.id] as Array[int], _pts([[buddy.position, "follow", buddy.id]])))
	buddy.position = H.at(18, 4)
	w.issue(Command.train(w.tick, 0, hive.id, "ant_worker"))
	H.run_until_event(w, "trained", 4000)
	var second := w.get_entity(H.events_of(w, "trained")[0]["id"])
	check(second.order == Entity.Order.MOVE and second.target_pos == buddy.position, "follow rally: goes where the followed unit is now")


func test_fighters_turn_a_gather_point_into_a_move() -> void:
	var w := H.make_world(1)
	var hive := _hive(w)
	var node := w.get_entity(H.first_id(w, -1, "food_node"))
	w.issue(Command.set_rally(0, 0, [hive.id] as Array[int], _pts([[node.position, "gather", node.id]])))
	w.step()
	var soldier := w.spawn_unit("ant_soldier", 0, hive.position)
	w._send_along_rally(soldier, hive)
	check(soldier.order == Entity.Order.MOVE and soldier.target_pos == node.position, "a soldier just walks there")


func test_rally_is_part_of_the_state_hash_and_deterministic() -> void:
	var runs: Array = []
	for k in 2:
		var w := H.make_world(7)
		H.rich(w, 0)
		var hive := _hive(w)
		w.issue(Command.set_rally(0, 0, [hive.id] as Array[int], _pts([[H.at(10, 10), "move"], [H.at(12, 4), "attack"]])))
		w.issue(Command.train(0, 0, hive.id, "ant_worker"))
		w.run(600)
		runs.append(w.state_hash())
	check_eq(runs[0], runs[1], "same commands, same hash")
	var plain := H.make_world(7)
	var with_rally := H.make_world(7)
	with_rally.issue(Command.set_rally(0, 0, [_hive(with_rally).id] as Array[int], _pts([[H.at(3, 3), "move"]])))
	plain.step()
	with_rally.step()
	check(plain.state_hash() != with_rally.state_hash(), "the route changes the hash")
