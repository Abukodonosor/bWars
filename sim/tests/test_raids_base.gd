## Shared fixtures for the raids suites (test_raids.gd and
## test_raids_2.gd), split to keep each file under the line limit.
extends "test_case.gd"

const H = preload("helpers.gd")
const World = preload("res://sim/world.gd")
const Entity = preload("res://sim/entity.gd")
const Command = preload("res://sim/command.gd")
const DataLoader = preload("res://sim/data_loader.gd")
const Fixed = preload("res://sim/fixed.gd")
const Neutral = preload("res://sim/neutral.gd")
const Raids = preload("res://sim/raids.gd")

const TPS := Fixed.TICK_RATE
const MINUTE := 60 * TPS

static var _data = null


static func _real():
	if _data == null:
		_data = DataLoader.load_dir(DataLoader.default_data_dir())
		assert(_data.is_valid(), "data invalid: %s" % [_data.errors])
	return _data


## Fresh data whose wave table holds only the named waves (min_minute 0).
static func _only_waves(ids: Array) -> Variant:
	var d = DataLoader.load_dir(DataLoader.default_data_dir())
	var keep: Array = []
	for w: Dictionary in d.raid_rules["waves"]:
		if ids.has(w["id"]):
			var c := w.duplicate(true)
			c["min_minute"] = 0
			c.erase("min_level")
			c["time"] = "any"
			keep.append(c)
	d.raid_rules["waves"] = keep
	return d


## Two bases on a 128x128 map (raids need one); pressure goes into world.rules.
func _world(pressure: String = "normal", seed_value: int = 1, data = null) -> World:
	var w := World.new(data if data != null else _real(), seed_value, 2)
	w.neutral.set_map_size(Vector2(128, 128))
	w.spawn_building("ant_hive", 0, H.at(20, 20))
	w.spawn_building("spider_nest", 1, H.at(108, 108))
	w.neutral.raids.set_pressure(pressure)
	return w


func _events(w: World, type: String, ticks: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i in ticks:
		w.step()
		out.append_array(H.events_of(w, type))
	return out


func _first_tick(w: World, type: String, limit: int) -> int:
	for i in limit:
		w.step()
		if not H.events_of(w, type).is_empty():
			return w.tick - 1
	return -1
