## The combo guide (data/combos, docs/COMBOS.md) for the Tech Map Combos tab
## and the evolve panel's "works with" hint. Pure data, read once.
extends RefCounted

const DataLoader = preload("res://sim/data_loader.gd")

const ROLE_NAMES := {"zone": "Zone", "fire": "Fire", "taunt": "Taunt", "carry": "Carry", "aggro": "Lure",
	"tank": "Tank", "heal": "Heal", "control": "Hold", "damage": "Damage"}

static var _all: Array = []


## Every combo, sorted by race then id (cached).
static func all() -> Array:
	if not _all.is_empty():
		return _all
	var dir := DataLoader.default_data_dir().path_join("combos")
	if not DirAccess.dir_exists_absolute(dir):
		return _all
	var files := Array(DirAccess.get_files_at(dir))
	files.sort()
	for f: String in files:
		if not f.ends_with(".json"):
			continue
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(dir.path_join(f)))
		if d is Dictionary and d.has("steps"):
			_all.append(d)
	_all.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a["race"] < b["race"] if a["race"] != b["race"] else a["id"] < b["id"])
	return _all


static func for_race(faction: String) -> Array:
	return all().filter(func(c: Dictionary) -> bool: return c["race"] == faction)


## Combos that use `unit_id` in a step.
static func using(unit_id: String) -> Array:
	return all().filter(func(c: Dictionary) -> bool:
		return (c["steps"] as Array).any(func(s: Dictionary) -> bool: return s["unit"] == unit_id))


## "works with: Resin Layer, Fire Spitter (Resin Inferno)" for a unit, "" when
## it is in no combo. `name_of` maps a unit id to its display name.
static func works_with(unit_id: String, name_of: Callable) -> String:
	var parts: Array[String] = []
	for c: Dictionary in using(unit_id):
		var others: Array[String] = []
		for s: Dictionary in c["steps"]:
			var n: String = name_of.call(s["unit"])
			if s["unit"] != unit_id and not others.has(n):
				others.append(n)
		parts.append("%s (%s)" % [", ".join(others), c["name"]])
	return "" if parts.is_empty() else "Works with: " + "; ".join(parts)
