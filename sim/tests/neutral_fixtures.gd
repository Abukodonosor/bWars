## Shared fixtures for the neutral structure and plant tests: the shipped
## data (loaded once), a rich two-player world and a camp at (20, 20).
extends RefCounted

const H = preload("helpers.gd")
const World = preload("res://sim/world.gd")
const Entity = preload("res://sim/entity.gd")
const DataLoader = preload("res://sim/data_loader.gd")

const CAMP := 200

static var _data = null


static func real():
	if _data == null:
		_data = DataLoader.load_dir(DataLoader.default_data_dir())
		assert(_data.is_valid(), "data invalid: %s" % [_data.errors])
	return _data


static func world(seed_value: int = 1, data = null) -> World:
	var w := World.new(data if data != null else real(), seed_value, 2)
	H.rich(w, 0)
	H.rich(w, 1)
	return w


static func camp(w: World, units: Array, structures: Array = [], extra: Dictionary = {}) -> Dictionary:
	var c := {"id": CAMP, "x": 20.0, "y": 20.0, "guard_radius": 6.0, "difficulty": "medium"}
	c.merge(extra, true)
	w.neutral.add_camp(c)
	var out := {"units": [] as Array[Entity], "structures": [] as Array[Entity]}
	for s: String in structures:
		var b := w.spawn_building(s, -1, H.at(20, 20))
		w.neutral.add_structure(b, CAMP)
		out["structures"].append(b)
	for i in units.size():
		var e := w.spawn_unit(units[i], -1, H.at(17.0 + 1.5 * i, 23.0))
		w.neutral.add_creep(e, CAMP)
		out["units"].append(e)
	return out


static func ids(arr: Array) -> Array[int]:
	var out: Array[int] = []
	for e: Entity in arr:
		out.append(e.id)
	return out
