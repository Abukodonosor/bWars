## Movement and collision, part 2: push weights, attack range stops, facing,
## collision data, benchmark sanity, builder slots and nearest walkable cells.
extends "test_movement_base.gd"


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
