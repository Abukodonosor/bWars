## Movement and collision: determinism with many units, no stacking, group
## moves, building exits, worker lines, narrow crossings, push weights.
extends "test_case.gd"

const H = preload("helpers.gd")
const Scenarios = preload("movement_scenarios.gd")
const Bench = preload("bench_movement.gd")
const Command = preload("res://sim/command.gd")
const Entity = preload("res://sim/entity.gd")
const World = preload("res://sim/world.gd")
const Fixed = preload("res://sim/fixed.gd")

## Largest overlap tolerated between two settled units (0.02 world units).
const EPS := 20


func _ground_overlap(w: World, slack: int) -> Dictionary:
	return Scenarios.overlap_stats(w, slack)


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
func test_push_split_follows_mass() -> void:
	var w := H.make_world(1)
	var light := w.spawn_unit("ant_worker", 0, H.at(30, 30))
	var heavy := w.spawn_unit("ant_soldier", 0, H.at(30.6, 30))
	heavy.mass = 900
	var l0 := light.position
	var h0 := heavy.position
	w.step()
	var dl := Fixed.dist(light.position, l0)
	var dh := Fixed.dist(heavy.position, h0)
	check(dl > 0 and dh > 0, "both moved (%d, %d)" % [dl, dh])
	check(dl >= dh * 8, "light one moved ~9x further (%d vs %d)" % [dl, dh])
	check(Fixed.dist(light.position, heavy.position) >= light.radius + heavy.radius, "resolved in one tick")


func test_unpushable_unit_holds_its_ground() -> void:
	var w := H.make_world(1)
	var rock := w.spawn_unit("ant_soldier", 0, H.at(30, 30))
	rock.pushable = false
	var u := w.spawn_unit("ant_worker", 0, H.at(30.3, 30))
	var p0 := rock.position
	w.run(5)
	check_eq(rock.position, p0, "not pushed")
	check(Fixed.dist(u.position, rock.position) >= u.radius + rock.radius, "the other one moved")


## Ranged units walk until exactly in range and stop there.
func test_stops_exactly_at_attack_range() -> void:
	var w := H.make_world(1)
	var s := w.spawn_unit("ant_spitter", 0, H.at(20, 30))
	var t := w.spawn_unit("ant_soldier", 1, H.at(40, 30))
	t.speed = 0
	w.issue(Command.attack(0, 0, [s.id] as Array[int], t.id))
	check(H.run_until_event(w, "attacked", 600) >= 0, "fires")
	var range_fp: int = w.data.units["ant_spitter"].attack_range
	var gap := Fixed.dist(s.position, t.position) - s.radius - t.radius
	check(gap <= range_fp and gap >= range_fp - 50, "stopped at range (gap %d, range %d)" % [gap, range_fp])
	var at := s.position
	w.run(40)
	check_eq(s.position, at, "stands still while shooting")


func test_facing_and_velocity_exposed() -> void:
	var w := H.make_world(1)
	var u := w.spawn_unit("ant_soldier", 0, H.at(30, 30))
	w.issue(Command.move(0, 0, [u.id] as Array[int], H.at(30, 40)))
	w.run(10)
	check(u.velocity.y > 0 and absi(u.velocity.x) <= 2, "velocity points +y: %s" % u.velocity)
	check_eq(u.facing, Fixed.ANGLE_QUARTER, "facing +y")
	w.run(200)
	check_eq(u.velocity, Vector2i.ZERO, "stopped")


func test_collision_data_is_loaded() -> void:
	var d := H.fixture_data()
	check_eq(d.units["ant_worker"].radius, 500, "worker radius from collision block")
	check_eq(d.buildings["ant_hive"].half_extents, Vector2i(2000, 2000), "hive footprint 4x4")
	check_eq(d.buildings["ant_tunnel_mouth"].half_extents, Vector2i(1000, 1000), "tunnel footprint 2x2")
	const DataLoader = preload("res://sim/data_loader.gd")
	var real := DataLoader.load_dir(DataLoader.default_data_dir())
	check(real.is_valid(), "shipped data loads: %s" % [real.errors])
	if real.is_valid():
		check(real.units["ant_rhino_beetle"].mass > real.units["ant_soldier"].mass * 5, "capitals are heavy")
		check(real.units["ant_worker"].radius < real.units["ant_soldier"].radius, "workers are small")
		check(real.units["spider_widow"].radius > real.units["ant_spitter"].radius, "spiders are wide")


## Not a timing assertion (machines vary): the benchmark runs, units move
## and arrive, and planning stays shared (few full searches per unit).
func test_benchmark_sanity() -> void:
	var r: Dictionary = Bench.run(80, 120)
	check(r["mean"] > 0.0, "timed")
	check(r["searches"] <= 20, "group paths are shared (%d searches for 80 units)" % r["searches"])
	var w: World = r["world"]
	var moved := 0
	for e in w.entities():
		if e.is_unit() and e.position.x > 40000:
			moved += 1
	check(moved >= 30, "the army is crossing (%d units past x=40)" % moved)


## Regression (Agent I): a goal inside a footprint's clearance band (a
## builder's slot) made the planner aim at cell (0, 0), the map origin, so
## a builder walked to the Hive and the site never progressed.
func test_builder_reaches_its_slot_away_from_the_origin() -> void:
	const DataLoader = preload("res://sim/data_loader.gd")
	var w := World.new(DataLoader.load_dir(DataLoader.default_data_dir()), 1, 2)
	w.spawn_building("ant_hive", 0, Vector2i(0, 0))
	var u := w.spawn_unit("ant_worker", 0, H.at(-18, 2))
	w.add_resources(0, {"minerals": 1000, "food": 1000})
	w.issue(Command.build(0, 0, u.id, "ant_feeder", H.at(-10, 2)))
	var progressed := false
	for i in 600:
		w.step()
		var site := w.get_entity(H.first_id(w, 0, "ant_feeder"))
		if site != null and site.build_progress > 0:
			progressed = true
			break
	check(progressed, "construction progresses (worker at %s, joined %s)" % [u.position, u.build_joined])
	check(Fixed.dist(u.position, H.at(-10, 2)) < 5 * Fixed.SCALE, "worker stayed at the site, not the Hive")


func test_nearest_walkable_is_never_a_made_up_cell() -> void:
	const Pathfinder = preload("res://sim/pathfinder.gd")
	var nav := Pathfinder.new()
	nav.block_circle(H.at(-10, 2), 1500, 1)
	var c: Variant = nav._nearest_walkable(nav.cell_of(H.at(-10, 2)), H.at(-10, 2), H.at(-18, 2))
	check(c != null and Fixed.dist(nav.center(c), H.at(-10, 2)) < 4 * Fixed.SCALE, "next to the blocked goal: %s" % [c])
