extends "res://sim/tests/test_case.gd"

const H = preload("res://sim/tests/helpers.gd")
const OrderPaths = preload("res://scripts/order_paths.gd")
const Placement = preload("res://scripts/placement.gd")
const Command = preload("res://sim/command.gd")
const Entity = preload("res://sim/entity.gd")


func test_path_points_follow_the_queue() -> void:
	var w := H.make_world(1)
	H.rich(w, 0)
	var id := H.first_id(w, 0, "ant_worker")
	var ids: Array[int] = [id]
	var food := H.first_id(w, -1, "food_node")
	w.issue(Command.move(0, 0, ids, H.at(0, 12)))
	w.issue(Command.attack_move(0, 0, ids, H.at(5, 12), true))
	w.issue(Command.gather(0, 0, ids, food, true))
	w.issue(Command.build(0, 0, id, "ant_feeder", H.at(-8, -10), true))
	w.issue(Command.mutate(0, 0, id, H.first_id(w, 0, "chitin_forge"), "", true))
	w.step()
	var u := w.get_entity(id)
	var pts := OrderPaths.waypoints(w, u)
	var kinds: Array = pts.map(func(p: Dictionary) -> String: return p["kind"])
	check_eq(kinds, ["start", "move", "attack", "gather", "build", "mutate"], "one point per order, in order")
	check_eq(pts[0]["pos"], u.position, "starts at the unit")
	check_eq(pts[2]["pos"], H.at(5, 12), "waypoint position")
	check_eq(pts[3]["pos"], w.get_entity(food).position, "entity targets resolve to their position")
	for k: String in ["move", "attack", "gather", "build"]:
		check(OrderPaths.COLORS.has(k), "colour for %s" % k)
	check_eq(OrderPaths.COLORS["move"].g > 0.9 and OrderPaths.COLORS["attack"].r > 0.9, true, "green move, red attack")


func test_idle_and_hidden_units_draw_nothing() -> void:
	var w := H.make_world(1)
	var u := w.get_entity(H.first_id(w, 0, "ant_worker"))
	check(OrderPaths.waypoints(w, u).is_empty(), "idle")
	w.issue(Command.move(0, 0, [u.id] as Array[int], H.at(3, 3)))
	w.step()
	u.hidden = true
	check(OrderPaths.waypoints(w, u).is_empty(), "hidden")


func test_snap_and_ghost_validity_match_sim() -> void:
	var w := H.make_world(1)
	check_eq(Placement.snap(Vector3(1.26, 0.4, -3.74)), Vector3(1.5, 0.4, -3.5), "half-metre grid, ground height kept")
	check_eq(Placement.check(w, 0, "ant_feeder", Vector3(-8, 0, -10)), "not enough minerals", "cost shown on ghost")
	H.rich(w, 0)
	check_eq(Placement.check(w, 0, "ant_feeder", Vector3(-8, 0, -10)), "", "green on open ground")
	check_eq(Placement.check(w, 0, "ant_feeder", Vector3(0.2, 0, 0.1)), "overlaps a building", "red on the hive")
	check_eq(Placement.check(w, 0, "ant_feeder", Vector3(-6, 0, 12)), "too close to resources", "red on resources")
	check_eq(Placement.check(w, 0, "ant_evolution_tower", Vector3(-8, 0, -10)), "", "forge owned: tower allowed")
	# Whatever the ghost calls green, the sim must accept.
	var u := H.first_id(w, 0, "ant_worker")
	var site := Placement.to_fixed(Placement.snap(Vector3(-8.2, 0, -9.9)))
	w.issue(Command.build(0, 0, u, "ant_feeder", site))
	w.step()
	check(not H.has_event(w, "rejected"), "sim accepts the green site")
