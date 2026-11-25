## Terrain grid: water/cliffs block ground units (air ignores them), and
## placement respects pathing and diggability.
extends "test_case.gd"

const H = preload("helpers.gd")
const Command = preload("res://sim/command.gd")
const Entity = preload("res://sim/entity.gd")
const World = preload("res://sim/world.gd")
const Fixed = preload("res://sim/fixed.gd")
const MapData = preload("res://sim/map_data.gd")
const TerrainGrid = preload("res://sim/terrain_grid.gd")

const W := 20
const CELL := 2000  # 2 world units


## 40x40 world units. A river fills cell columns 8-9 (x 16..20) except a ford
## in rows 15+ (y >= 30). Only columns 0-4 (x < 10) are diggable.
func _river_world(ford := true) -> World:
	var w := World.new(H.fixture_data(), 1, 2)
	var passable := PackedByteArray()
	var diggable := PackedByteArray()
	passable.resize(W * W)
	diggable.resize(W * W)
	for y in W:
		for x in W:
			var water := (x == 8 or x == 9) and (y < 15 or not ford)
			passable[y * W + x] = 0 if water else 1
			diggable[y * W + x] = 1 if x < 5 else 0
	w.set_terrain(W, W, CELL, passable, diggable)
	w.map_bounds = Rect2i(0, 0, W * CELL, W * CELL)
	return w


func _in_river(p: Vector2i) -> bool:
	return p.x >= 16000 and p.x < 20000 and p.y < 30000


func test_grid_queries() -> void:
	var w := _river_world()
	check(w.ground_passable(H.at(5, 5)), "land")
	check(not w.ground_passable(H.at(17, 5)), "river")
	check(w.ground_passable(H.at(17, 31)), "ford")
	check(not w.ground_passable(H.at(-1, 5)), "outside the map")
	check(w.diggable(H.at(3, 3)) and not w.diggable(H.at(12, 3)), "diggable columns")
	var open := H.make_world(1)
	check(open.ground_passable(H.at(-50, 3)), "no grid: open everywhere")


func test_ground_unit_stops_at_the_shore() -> void:
	var w := _river_world(false)
	var u := w.spawn_unit("ant_soldier", 0, H.at(10, 10))
	w.issue(Command.move(0, 0, [u.id] as Array[int], H.at(30, 10)))
	w.run(400)
	check(u.position.x < 16000, "never entered the river (x=%d)" % u.position.x)
	check(u.position.x > 14000, "walked to the near shore (x=%d)" % u.position.x)
	check_eq(u.order, Entity.Order.IDLE, "gives up when the far side is unreachable")


## The straight line crosses the river; the path goes down to the ford.
func test_ground_unit_paths_around_water() -> void:
	var w := _river_world()
	var u := w.spawn_unit("ant_soldier", 0, H.at(10, 10))
	w.issue(Command.move(0, 0, [u.id] as Array[int], H.at(30, 10)))
	var wet := false
	var max_y := 0
	for i in 1500:
		w.step()
		wet = wet or _in_river(u.position)
		max_y = maxi(max_y, u.position.y)
		if u.order == Entity.Order.IDLE:
			break
	check(not wet, "path never touched water")
	check(max_y >= 30000, "went through the ford (max y %d)" % max_y)
	check_eq(u.position, H.at(30, 10), "arrived on the far bank")


func test_ground_unit_slides_along_shore_to_the_ford() -> void:
	var w := _river_world()
	var u := w.spawn_unit("ant_soldier", 0, H.at(10, 10))
	w.issue(Command.move(0, 0, [u.id] as Array[int], H.at(30, 36)))
	var wet := false
	for i in 1500:
		w.step()
		wet = wet or _in_river(u.position)
		if u.order == Entity.Order.IDLE:
			break
	check(not wet, "path never touched water")
	check_eq(u.position, H.at(30, 36), "crossed at the ford")


func test_air_flies_over_water() -> void:
	var w := _river_world()
	var f := w.spawn_unit("ant_flyer", 0, H.at(10, 10))
	w.issue(Command.move(0, 0, [f.id] as Array[int], H.at(30, 10)))
	var crossed := false
	for i in 400:
		w.step()
		crossed = crossed or _in_river(f.position)
	check(crossed, "flew straight over the river")
	check_eq(f.position, H.at(30, 10), "arrived")


func test_placement_respects_terrain() -> void:
	var w := _river_world()
	check_eq(w.placement_error("chitin_forge", H.at(17, 5)), "can't build on water or cliffs", "on water")
	check_eq(w.placement_error("chitin_forge", H.at(14.5, 5)), "can't build on water or cliffs", "footprint edge in water")
	check_eq(w.placement_error("chitin_forge", H.at(12, 5)), "", "dry land")
	check_eq(w.placement_error("ant_tunnel_mouth", H.at(14, 25)), "ground here can't be dug", "tunnels need diggable ground")
	check_eq(w.placement_error("ant_tunnel_mouth", H.at(4, 25)), "", "diggable ground")


func test_terrain_grid_from_editor_map() -> void:
	var m: MapData = MapData.load_file(ProjectSettings.globalize_path("res://sim/tests/map_fixtures/tiny.json"))
	check(m.is_valid(), "fixture map loads: %s" % [m.errors])
	var w := World.new(H.fixture_data(), 1, 2)
	TerrainGrid.apply(w, m)
	var agree := true
	for y in m.height:
		for x in m.width:
			var c := Vector2((x + 0.5) * m.cell_size, (y + 0.5) * m.cell_size)
			var fp := Vector2i(Fixed.from_float(c.x), Fixed.from_float(c.y))
			agree = agree and w.ground_passable(fp) == m.is_passable(c, "ground") and w.diggable(fp) == m.is_diggable(c)
	check(agree, "sim grid matches MapData cell for cell")


func test_map_setup_installs_the_grid() -> void:
	var m: MapData = MapData.load_file(ProjectSettings.globalize_path("res://sim/tests/map_fixtures/tiny.json"))
	var w := World.new(H.fixture_data(), 1, 2)
	check(w.ground_passable(H.at(-5, -5)), "no grid before setup")
	const MapSetup = preload("res://sim/map_setup.gd")
	MapSetup.populate(w, m, {0: "ants", 1: "ants"}, {})
	check(not w.ground_passable(H.at(-5, -5)), "populate installed the map's grid (outside is blocked)")


func test_terrain_determinism() -> void:
	var hashes: Array[int] = []
	for run in 2:
		var w := _river_world()
		var ids: Array[int] = []
		for i in 4:
			ids.append(w.spawn_unit("ant_soldier", 0, H.at(6 + i, 6 + i)).id)
		w.issue(Command.move(0, 0, ids, H.at(32, 34)))
		w.run(800)
		hashes.append(w.state_hash())
	check_eq(hashes[0], hashes[1], "same hash")
