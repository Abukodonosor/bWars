## Shared fixtures for the fog suites (test_fog.gd and test_fog_2.gd), split
## to keep each file under the line limit.
extends "test_case.gd"

const H = preload("helpers.gd")
const DataLoader = preload("res://sim/data_loader.gd")
const World = preload("res://sim/world.gd")
const Vision = preload("res://sim/vision.gd")
const Command = preload("res://sim/command.gd")
const MapData = preload("res://sim/map_data.gd")
const TerrainGrid = preload("res://sim/terrain_grid.gd")
const AbilityState = preload("res://sim/ability_state.gd")
const Fixed = preload("res://sim/fixed.gd")
const FOG_FIXTURES := "res://sim/tests/fixtures_fog"
const NightWorld = preload("fog_night_world.gd")


static func fog_data():
	var data = DataLoader.load_dirs([ProjectSettings.globalize_path(H.FIXTURES), ProjectSettings.globalize_path(FOG_FIXTURES)])
	assert(data.is_valid(), "fog fixtures invalid: %s" % [data.errors])
	return data


## Empty 2-player world with the shroud on.
static func fog_world(players := 2, settings := {}) -> World:
	var w := World.new(fog_data(), 1, players)
	var s := {"mode": "normal"}
	s.merge(settings, true)
	w.configure_fog(s)
	return w


static func cell_of(w: World, x: float, y: float) -> Vector2i:
	return Vector2i(int(x * Fixed.SCALE) / w.vision.cell, int(y * Fixed.SCALE) / w.vision.cell)


## A 32x32-cell map with a plateau (level +2) in the east half.
static func plateau_world() -> World:
	var map = MapData.create(32, 32, "plateau")
	for y in 33:
		for x in range(16, 33):
			map.set_vertex_height(Vector2i(x, y), 20)
	var w := World.new(fog_data(), 1, 2)
	TerrainGrid.apply(w, map)
	w.configure_fog({"mode": "normal"})
	return w
