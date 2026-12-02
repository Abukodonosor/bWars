## Shared fixtures for the neutral suites (test_neutral.gd and
## test_neutral_2.gd), split to keep each file under the line limit.
extends "test_case.gd"

const H = preload("helpers.gd")
const World = preload("res://sim/world.gd")
const Entity = preload("res://sim/entity.gd")
const Command = preload("res://sim/command.gd")
const DataLoader = preload("res://sim/data_loader.gd")
const Fixed = preload("res://sim/fixed.gd")
const Neutral = preload("res://sim/neutral.gd")
const MapData = preload("res://sim/map_data.gd")
const MapSetup = preload("res://sim/map_setup.gd")

const CAMP := 100
const TPS := Fixed.TICK_RATE

static var _data = null


## Real data, loaded once (the tests never edit it except where noted).
static func _real():
	if _data == null:
		_data = DataLoader.load_dir(DataLoader.default_data_dir())
		assert(_data.is_valid(), "data invalid: %s" % [_data.errors])
	return _data


func _world(seed_value: int = 1) -> World:
	var w := World.new(_real(), seed_value, 2)
	H.rich(w, 0)
	H.rich(w, 1)
	return w


## A camp at (20, 20) with the given creeps in a small ring.
func _camp(w: World, units: Array, extra: Dictionary = {}) -> Array[Entity]:
	var c := {"id": CAMP, "name": "Test camp", "x": 20.0, "y": 20.0, "guard_radius": 6.0, "difficulty": "easy",
		"hero_level": 1}
	c.merge(extra, true)
	w.neutral.add_camp(c)
	var out: Array[Entity] = []
	for i in units.size():
		var e := w.spawn_unit(units[i], -1, H.at(20.0 + 1.5 * i, 20.0))
		w.neutral.add_creep(e, CAMP)
		out.append(e)
	return out


func _ids(arr: Array) -> Array[int]:
	var out: Array[int] = []
	for e: Entity in arr:
		out.append(e.id)
	return out


func _saw(w: World, type: String, ticks: int) -> Dictionary:
	return H.step_until(w, type, ticks)
