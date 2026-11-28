## Paths replan when a blocker is removed (pathfinder.opened): a unit that
## planned round a wall takes the short way once the wall dies.
extends "test_case.gd"

const H = preload("helpers.gd")
const World = preload("res://sim/world.gd")
const Command = preload("res://sim/command.gd")
const Fixed = preload("res://sim/fixed.gd")
const Pathfinder = preload("res://sim/pathfinder.gd")


func test_opened_cells_invalidate_old_paths() -> void:
	var nav := Pathfinder.new()
	var v0 := nav.version
	var pts: Array[Vector2i] = [H.at(10, 0)]
	nav.block_shape(H.at(50, 50), 2000, Vector2i(2000, 2000), 1)
	check(nav.path_still_clear(v0, H.at(0, 0), pts, 0), "a block far from the path keeps it")
	var v1 := nav.version
	nav.block_shape(H.at(50, 50), 2000, Vector2i(2000, 2000), -1)
	nav.opened(H.at(50, 50), 2000, Vector2i(2000, 2000))
	check(not nav.path_still_clear(v1, H.at(0, 0), pts, 0), "a freed footprint makes old paths replan")


func test_unit_takes_the_short_way_once_a_wall_dies() -> void:
	var w := World.new(H.fixture_data(), 1, 2)
	var wall := w.spawn_building("ant_hive", 1, H.at(0, 0))
	var u := w.spawn_unit("ant_worker", 0, H.at(-6, 0))
	w.issue(Command.move(0, 0, [u.id] as Array[int], H.at(6, 0)))
	w.run(3)
	var detour := u.path.duplicate()
	w._kill(wall, -1)
	w.run(3)
	check(u.path != detour, "the path was replanned after the wall died (%s -> %s)" % [detour, u.path])
