## Movement and collision: determinism with many units, no stacking, group
## moves, building exits, worker lines, narrow crossings. Push weights, attack
## range stops and the rest are in test_movement_2.gd.
extends "test_movement_base.gd"


func test_determinism_200_moving_units() -> void:
	var hashes: Array = []
	for run in 2:
		var w := Scenarios.river_crossing(200, 42)
		var trail: Array[int] = []
		for i in 240:
			w.step()
			if i % 40 == 39:
				trail.append(w.state_hash())
		hashes.append(trail)
	check_eq(hashes[1], hashes[0], "same seed + commands, same hash every 40 ticks")


## 100 units spawned on one point push apart until nobody overlaps.
func test_pile_on_one_point_spreads_out() -> void:
	var hashes: Array[int] = []
	for run in 2:
		var w := H.make_world(3)
		for i in 100:
			w.spawn_unit("ant_soldier" if i % 3 else "ant_worker", 0, H.at(30, 30))
		w.run(400)
		var stats := _ground_overlap(w, EPS)
		check_eq(stats["pairs"], 0, "no ground overlap after settling (worst %d)" % stats["worst"])
		hashes.append(w.state_hash())
	check_eq(hashes[1], hashes[0], "pile-up resolves deterministically")


func test_air_units_never_stack() -> void:
	var w := H.make_world(1)
	var flyers: Array = []
	for i in 30:
		flyers.append(w.spawn_unit("ant_flyer", 0, H.at(20, 20)))
	w.run(200)
	var worst := 0
	for i in flyers.size():
		for j in range(i + 1, flyers.size()):
			var a: Entity = flyers[i]
			var b: Entity = flyers[j]
			worst = maxi(worst, a.radius + b.radius - Fixed.dist(a.position, b.position))
	check(worst <= EPS, "flyers spread out (worst overlap %d)" % worst)


## Formation move: the block keeps its shape (relative order on both axes)
## and with keep_pace arrives together.
func test_group_arrival_keeps_order_and_pace() -> void:
	var w := H.make_world(1)
	var ids: Array[int] = []
	for y in 3:
		for x in 4:
			var t := "ant_worker" if (x + y) % 2 == 0 else "ant_soldier"
			ids.append(w.spawn_unit(t, 0, H.at(20 + x * 1.5, 20 + y * 1.5)).id)
	var start: Dictionary = {}
	for id in ids:
		start[id] = w.get_entity(id).position
	w.issue(Command.move(0, 0, ids, H.at(45, 30), false, true))
	var arrived: Dictionary = {}
	for i in 800:
		w.step()
		for id in ids:
			if not arrived.has(id) and w.get_entity(id).order == Entity.Order.IDLE:
				arrived[id] = w.tick
		if arrived.size() == ids.size():
			break
	check_eq(arrived.size(), ids.size(), "everyone arrived")
	var first := 1 << 30
	var last := 0
	for id in arrived:
		first = mini(first, arrived[id])
		last = maxi(last, arrived[id])
	check(last - first <= 2 * Fixed.TICK_RATE, "arrived together (spread %d ticks)" % (last - first))
	var swapped := 0
	for a in ids:
		for b in ids:
			var sa: Vector2i = start[a]
			var sb: Vector2i = start[b]
			var ea := w.get_entity(a).position
			var eb := w.get_entity(b).position
			if sa.x + 1000 < sb.x and ea.x > eb.x + 500 or sa.y + 1000 < sb.y and ea.y > eb.y + 500:
				swapped += 1
	check_eq(swapped, 0, "formation order kept")
	var stats := _ground_overlap(w, EPS)
	check_eq(stats["pairs"], 0, "no overlap at the goal (worst %d)" % stats["worst"])


func test_units_exit_building_on_free_spots() -> void:
	var w := H.make_world(1)
	H.rich(w, 0)
	w.data.buildings["ant_hive"].supply = 50
	var hive := w.get_entity(H.first_id(w, 0, "ant_hive"))
	for i in 5:
		w.issue(Command.train(0, 0, hive.id, "ant_worker"))
	var spawned: Array[int] = []
	for i in 2000:
		w.step()
		for ev in w.events:
			if ev["type"] == "trained":
				spawned.append(ev["id"])
				# Checked on the tick it appears, before any pushing.
				var u := w.get_entity(ev["id"])
				check(World._surface_dist(hive, u.position) >= u.radius, "spawned outside the footprint")
				for e in w.entities():
					if e != u and e.is_unit() and not e.air and e.order != Entity.Order.GATHER:
						check(Fixed.dist(e.position, u.position) >= e.radius + u.radius,
							"spawned on a free spot (unit %d vs %d)" % [u.id, e.id])
		if spawned.size() == 5:
			break
	check_eq(spawned.size(), 5, "all trained")


func test_building_placed_on_units_walks_them_out() -> void:
	var w := H.make_world(1)
	var us: Array = []
	for i in 6:
		us.append(w.spawn_unit("ant_soldier", 0, H.at(29 + i * 0.4, 30)))
	var b := w.spawn_building("chitin_forge", 0, H.at(30, 30))
	w.run(60)
	for u: Entity in us:
		check(World._surface_dist(b, u.position) >= u.radius - 2, "unit %d walked out" % u.id)


## Ten workers on one node: walking workers pass through each other, the
## ones standing at the node never overlap, and the line keeps flowing.
func test_worker_line_at_resource_node() -> void:
	var w := World.new(H.fixture_data(), 1, 1)
	w.spawn_building("ant_hive", 0, H.at(0, 0))
	var node := w.spawn_resource("minerals", 100000, H.at(0, 9))
	var ids: Array[int] = []
	for i in 10:
		ids.append(w.spawn_unit("ant_worker", 0, H.at(-5 + i, 4)).id)
	w.issue(Command.gather(0, 0, ids, node.id))
	var trips := {}
	var worst := 0
	for i in 90 * Fixed.TICK_RATE:
		w.step()
		for ev in w.events:
			if ev["type"] == "deposited":
				trips[ev["id"]] = trips.get(ev["id"], 0) + 1
		var standing: Array = []
		for id in ids:
			var u := w.get_entity(id)
			if u.gather_phase == Entity.GatherPhase.HARVEST or u.gather_slot == World.SLOT_WAITING:
				standing.append(u)
		for a in standing.size():
			for b in range(a + 1, standing.size()):
				var ua: Entity = standing[a]
				var ub: Entity = standing[b]
				worst = maxi(worst, ua.radius + ub.radius - Fixed.dist(ua.position, ub.position))
	check(worst <= EPS, "workers at the node never stand on each other (worst %d)" % worst)
	check_eq(trips.size(), 10, "every worker made trips: %s" % [trips])
	var total := 0
	for id in trips:
		total += trips[id]
	check(total >= 60, "the line keeps flowing (%d trips in 90 s)" % total)


## A river with a 2-unit bridge; two squads cross in opposite directions.
func test_narrow_bridge_crossing_does_not_deadlock() -> void:
	var w := World.new(H.fixture_data(), 1, 2)
	const N := 20
	var passable := PackedByteArray()
	passable.resize(N * N)
	for y in N:
		for x in N:
			passable[y * N + x] = 0 if (x == 9 or x == 10) and y != 10 else 1
	var dig := PackedByteArray()
	dig.resize(N * N)
	w.set_terrain(N, N, 2000, passable, dig)
	var west: Array[int] = []
	var east: Array[int] = []
	for i in 6:
		west.append(w.spawn_unit("ant_soldier", 0, H.at(8 + (i % 3) * 1.2, 18 + (i / 3) * 1.2)).id)
		east.append(w.spawn_unit("ant_soldier", 0, H.at(28 + (i % 3) * 1.2, 18 + (i / 3) * 1.2)).id)
	w.issue(Command.move(0, 0, west, H.at(30, 24)))
	w.issue(Command.move(0, 0, east, H.at(8, 24)))
	var wet := false
	for i in 60 * Fixed.TICK_RATE:
		w.step()
		for e in w.entities():
			wet = wet or not w.ground_passable(e.position)
	var crossed := 0
	for id in west:
		if w.get_entity(id).position.x > 22000:
			crossed += 1
	for id in east:
		if w.get_entity(id).position.x < 18000:
			crossed += 1
	check_eq(crossed, 12, "both squads got across")
	check(not wet, "nobody stood in the river")
	check_eq(_ground_overlap(w, EPS)["pairs"], 0, "no overlap afterwards")


## Heavier units are displaced less: overlap is split by the mass ratio.
