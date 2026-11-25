extends "test_case.gd"

const H = preload("helpers.gd")
const Command = preload("res://sim/command.gd")
const Entity = preload("res://sim/entity.gd")
const Fixed = preload("res://sim/fixed.gd")


func test_move_arrives_in_expected_ticks() -> void:
	var w := H.make_world(1)
	# Open ground: the base workers stand in a row that would be in the way.
	var u := w.spawn_unit("ant_worker", 0, H.at(0, 30))
	var id := u.id
	var dest := u.position + Vector2i(10 * Fixed.SCALE, 0)
	w.issue(Command.move(0, 0, [id], dest))
	var speed := u.speed
	var expected := ceili(10.0 * Fixed.SCALE / speed)
	w.run(expected - 1)
	check(u.position != dest, "not there one tick early")
	# Speeding up and braking cost a couple of ticks over the ideal time.
	var extra := 0
	while u.order != Entity.Order.IDLE and extra < 10:
		w.step()
		extra += 1
	check_eq(u.position, dest, "arrived exactly")
	check(extra <= 3, "within 3 ticks of the full-speed time (took %d more)" % extra)
	check_eq(u.velocity, Vector2i.ZERO, "stopped")


func test_move_into_building_stops_at_edge() -> void:
	var w := H.make_world(1)
	var hive := w.get_entity(H.first_id(w, 0, "ant_hive"))
	var u := w.get_entity(H.first_id(w, 0, "ant_worker"))
	w.issue(Command.move(0, 0, [u.id] as Array[int], hive.position))
	w.run(200)
	check_eq(u.order, Entity.Order.IDLE, "gives up at the footprint")
	check(Fixed.dist(u.position, hive.position) >= hive.radius + u.radius - 1, "outside the footprint")


func test_future_command_waits_for_its_tick() -> void:
	var w := H.make_world(1)
	var id := H.first_id(w, 0, "ant_worker")
	var start := w.get_entity(id).position
	w.issue(Command.move(10, 0, [id], start + Vector2i(5000, 0)))
	w.run(10)
	check_eq(w.get_entity(id).position, start, "unmoved before tick 10")
	w.step()
	check(w.get_entity(id).position != start, "moving on tick 10")


func test_cannot_command_enemy_units() -> void:
	var w := H.make_world(1)
	var enemy := H.first_id(w, 1, "ant_worker")
	var start := w.get_entity(enemy).position
	w.issue(Command.move(0, 0, [enemy], Vector2i.ZERO))
	w.step()
	check(H.has_event(w, "rejected"), "rejected")
	w.run(20)
	check_eq(w.get_entity(enemy).position, start, "enemy unit unmoved")


func test_gather_round_trip_conserves_resources() -> void:
	var w := H.make_world(1)
	var food_node := H.first_id(w, -1, "food_node")
	var workers := H.ids_of(w, 0, "ant_worker")
	w.issue(Command.gather(0, 0, workers, food_node))
	w.run(30 * Fixed.TICK_RATE)
	var banked: int = w.players[0]["food"]
	check(banked > 0, "food banked: %d" % banked)
	var carried := 0
	for id in workers:
		carried += w.get_entity(id).carry_amount
	var left := w.get_entity(food_node).resource_amount
	check_eq(banked + carried + left, 500, "food conserved (banked %d carried %d left %d)" % [banked, carried, left])
	check_eq(w.players[1]["food"], 0, "other player untouched")


func test_depleted_node_is_removed() -> void:
	var w := H.make_world(1)
	var node := w.spawn_resource("minerals", 5, H.at(3, 3))
	var id := H.first_id(w, 0, "ant_worker")
	w.issue(Command.gather(0, 0, [id], node.id))
	check(H.run_until_event(w, "depleted") >= 0, "node depleted")
	check(w.get_entity(node.id) == null, "node removed")
	H.run_until_event(w, "deposited")
	check_eq(w.players[0]["minerals"], 5, "last load banked")
	check_eq(w.get_entity(id).order, Entity.Order.IDLE, "worker idles when node is gone")


func test_resource_node_remembers_its_starting_amount() -> void:
	var w := H.make_world(1)
	var node := w.spawn_resource("minerals", 2000, H.at(3, 3))
	check_eq(node.resource_max, 2000, "max is the spawn amount")
	node.resource_amount -= 550
	check_eq(node.resource_max, 2000, "max stays as the node is mined")


func test_gather_respects_resource_list() -> void:
	var w := H.make_world(1)
	w.data.units["ant_worker"].gather_resources.assign(["food"])
	var id := H.first_id(w, 0, "ant_worker")
	w.issue(Command.gather(0, 0, [id], H.first_id(w, -1, "minerals_node")))
	w.step()
	check(H.has_event(w, "rejected"), "food-only worker cannot mine minerals")
	w.issue(Command.gather(w.tick, 0, [id], H.first_id(w, -1, "food_node")))
	w.step()
	check_eq(w.get_entity(id).order, Entity.Order.GATHER, "but can gather food")


func test_stop_halts_movement() -> void:
	var w := H.make_world(1)
	var id := H.first_id(w, 0, "ant_worker")
	w.issue(Command.move(0, 0, [id], H.at(40, 0)))
	w.run(5)
	w.issue(Command.stop(w.tick, 0, [id]))
	w.step()
	var stopped_at := w.get_entity(id).position
	w.run(10)
	check_eq(w.get_entity(id).position, stopped_at, "no movement after stop")
	check_eq(w.get_entity(id).order, Entity.Order.IDLE, "idle")


func test_spawn_faction_start() -> void:
	var w := H.World.new(H.fixture_data(), 1, 2)
	w.spawn_faction_start(1, "ants", H.at(10, 10))
	check_eq(H.ids_of(w, 1, "ant_hive").size(), 1, "start building")
	check_eq(w.count_units(1, "ant_worker"), 4, "start workers")
	check_eq(w.players[1], {"food": 200, "minerals": 100}, "start resources")


func test_supply_cap_is_clamped_by_match_setting() -> void:
	var w := H.make_world(1)
	w.data.buildings["ant_hive"].supply = 60
	check_eq(w.supply_cap(0), 60, "one hive")
	w.spawn_building("ant_hive", 0, H.at(-20, -20))
	check_eq(w.supply_cap(0), 100, "two hives clamp to max_supply")
	w.max_supply = 150
	check_eq(w.supply_cap(0), 120, "raised max")


func test_non_gatherer_cannot_gather() -> void:
	var w := H.make_world(1)
	var soldier := w.spawn_unit("ant_soldier", 0, H.at(0, 6))
	w.issue(Command.gather(0, 0, [soldier.id], H.first_id(w, -1, "food_node")))
	w.step()
	check(H.has_event(w, "rejected"), "rejected")
	check_eq(soldier.order, Entity.Order.IDLE, "still idle")
