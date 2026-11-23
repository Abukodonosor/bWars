## Loads game definitions from a directory tree of JSON files.
##
## Follows the data conventions in schema/ (Agent A): a file's type comes from
## its nearest ancestor folder (units/, buildings/, mutations/, heroes/, ...),
## and a file holds one object or an array of objects. Types the sim does not
## run yet (heroes, abilities, factions, species, maps) are recorded as skipped.
## Schema validation is tools/validate.py's job; this loader only checks what
## the sim itself depends on.
## Files are read in sorted path order so load results never depend on the
## filesystem's listing order.
extends RefCounted

const Fixed = preload("fixed.gd")
const GameData = preload("game_data.gd")

## Folder name -> category. "" marks data that is valid but not simulated yet.
const _CATEGORY_BY_DIR := {
	"units": "unit",
	"buildings": "building",
	"mutations": "mutation",
	"heroes": "",
	"abilities": "",
	"factions": "",
	"species": "",
	"maps": "",
}

## Defaults for optional fields, in data units (seconds, world units).
const DEFAULT_SPEED := 3.0
const DEFAULT_UNIT_RADIUS := 0.5
const DEFAULT_BUILDING_RADIUS := 2.0
const DEFAULT_BUILD_TIME := 10.0
const DEFAULT_GATHER_AMOUNT := 5
const DEFAULT_GATHER_TIME := 1.0
## Refuse absurd files rather than parsing them (data is external input).
const MAX_FILE_BYTES := 4 * 1024 * 1024


## Default data location: <repo>/data, i.e. ../data relative to the client project.
static func default_data_dir() -> String:
	return ProjectSettings.globalize_path("res://").path_join("../data").simplify_path()


static func load_dir(dir_path: String) -> GameData:
	var data := GameData.new()
	if not DirAccess.dir_exists_absolute(dir_path):
		data.errors.append("data dir not found: %s" % dir_path)
		return data
	var files: Array[String] = []
	_collect_json(dir_path, files)
	files.sort()
	for f in files:
		_load_file(f, data)
	_validate_refs(data)
	return data


static func _collect_json(dir_path: String, out: Array[String]) -> void:
	for name in DirAccess.get_files_at(dir_path):
		if name.get_extension().to_lower() == "json":
			out.append(dir_path.path_join(name))
	for sub in DirAccess.get_directories_at(dir_path):
		if not sub.begins_with("."):
			_collect_json(dir_path.path_join(sub), out)


static func _load_file(path: String, data: GameData) -> void:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		data.errors.append("%s: cannot open (%s)" % [path, error_string(FileAccess.get_open_error())])
		return
	if file.get_length() > MAX_FILE_BYTES:
		data.errors.append("%s: file too large" % path)
		return
	var json := JSON.new()
	if json.parse(file.get_as_text()) != OK:
		data.errors.append("%s:%d: %s" % [path, json.get_error_line(), json.get_error_message()])
		return
	var category := _category_from_path(path)
	if category == "":
		data.skipped.append(path)
		return
	var root: Variant = json.data
	if root is Array:
		for item: Variant in root:
			_load_def(item, category, path, data)
	else:
		_load_def(root, category, path, data)


## Category of the nearest ancestor folder with a known name, or "" (skip).
## Nearest wins so data/factions/ants/units/x.json is a unit, not a faction.
static func _category_from_path(path: String) -> String:
	var parts := path.get_base_dir().split("/")
	for i in range(parts.size() - 1, -1, -1):
		if _CATEGORY_BY_DIR.has(parts[i]):
			return _CATEGORY_BY_DIR[parts[i]]
	return ""


static func _load_def(item: Variant, category: String, path: String, data: GameData) -> void:
	if not item is Dictionary:
		data.errors.append("%s: definition must be an object" % path)
		return
	var d: Dictionary = item
	var id := str(d.get("id", ""))
	if not _is_valid_id(id):
		data.errors.append("%s: missing or invalid id '%s'" % [path, id])
		return
	match category:
		"unit":
			_add_unit(d, id, path, data)
		"building":
			_add_building(d, id, path, data)
		"mutation":
			_add_mutation(d, id, path, data)


static func _add_unit(d: Dictionary, id: String, path: String, data: GameData) -> void:
	if data.units.has(id):
		data.errors.append("%s: duplicate unit id '%s'" % [path, id])
		return
	var u := GameData.UnitDef.new()
	u.id = id
	u.faction = str(d.get("faction", ""))
	u.hp = _req_positive_int(d, "hp", path, data)
	u.speed = Fixed.speed_per_tick(_num(d, "speed", DEFAULT_SPEED, path, data))
	u.radius = Fixed.from_float(_num(d, "radius", DEFAULT_UNIT_RADIUS, path, data))
	u.tags = _str_list(d.get("tags", []))
	u.cost = _cost(d.get("cost", {}), path, data)
	u.build_ticks = Fixed.seconds_to_ticks(_num(d, "build_time", DEFAULT_BUILD_TIME, path, data))
	var gather: Variant = d.get("gather")
	if gather is Dictionary:
		u.gather_amount = int(_num(gather, "amount", DEFAULT_GATHER_AMOUNT, path, data))
		u.gather_ticks = Fixed.seconds_to_ticks(_num(gather, "time", DEFAULT_GATHER_TIME, path, data))
		u.gather_resources = _str_list(gather.get("resources", []))
	elif u.has_tag(GameData.TAG_WORKER):
		u.gather_amount = DEFAULT_GATHER_AMOUNT
		u.gather_ticks = Fixed.seconds_to_ticks(DEFAULT_GATHER_TIME)
	data.units[id] = u


static func _add_building(d: Dictionary, id: String, path: String, data: GameData) -> void:
	if data.buildings.has(id):
		data.errors.append("%s: duplicate building id '%s'" % [path, id])
		return
	var b := GameData.BuildingDef.new()
	b.id = id
	b.faction = str(d.get("faction", ""))
	b.hp = _req_positive_int(d, "hp", path, data)
	b.radius = Fixed.from_float(_num(d, "radius", DEFAULT_BUILDING_RADIUS, path, data))
	b.tags = _str_list(d.get("tags", []))
	data.buildings[id] = b


static func _add_mutation(d: Dictionary, id: String, path: String, data: GameData) -> void:
	if data.mutations.has(id):
		data.errors.append("%s: duplicate mutation id '%s'" % [path, id])
		return
	var m := GameData.MutationDef.new()
	m.id = id
	m.from_unit = str(d.get("from_unit", ""))
	m.building = str(d.get("building", ""))
	m.to_unit = str(d.get("to_unit", ""))
	m.cost = _cost(d.get("cost", {}), path, data)
	if not d.has("time"):
		data.errors.append("%s: mutation '%s' needs 'time' (seconds)" % [path, id])
	m.ticks = Fixed.seconds_to_ticks(_num(d, "time", 1.0, path, data))
	data.mutations[id] = m


## Cross-file checks, run once everything is loaded.
static func _validate_refs(data: GameData) -> void:
	for m: GameData.MutationDef in data.mutations.values():
		if not data.units.has(m.from_unit):
			data.errors.append("mutation '%s': unknown from_unit '%s'" % [m.id, m.from_unit])
		if not data.units.has(m.to_unit):
			data.errors.append("mutation '%s': unknown to_unit '%s'" % [m.id, m.to_unit])
		if not data.buildings.has(m.building):
			data.errors.append("mutation '%s': unknown building '%s'" % [m.id, m.building])


# --- Field helpers ---

static func _is_valid_id(id: String) -> bool:
	if id.is_empty() or id.length() > 64:
		return false
	var re := RegEx.create_from_string("^[a-z][a-z0-9_]*$")
	return re.search(id) != null


static func _num(d: Dictionary, key: String, fallback: float, path: String, data: GameData) -> float:
	if not d.has(key):
		return fallback
	var v: Variant = d[key]
	if not (v is float or v is int) or float(v) < 0.0:
		data.errors.append("%s: '%s' must be a non-negative number" % [path, key])
		return fallback
	return float(v)


static func _req_positive_int(d: Dictionary, key: String, path: String, data: GameData) -> int:
	var v: Variant = d.get(key)
	if not (v is float or v is int) or float(v) < 1.0:
		data.errors.append("%s: '%s' is required and must be >= 1" % [path, key])
		return 1
	return int(v)


static func _cost(v: Variant, path: String, data: GameData) -> Dictionary:
	var out := {}
	if not v is Dictionary:
		data.errors.append("%s: cost must be an object" % path)
		return out
	for k: Variant in v:
		var amount: Variant = v[k]
		if not (amount is float or amount is int) or float(amount) < 0.0:
			data.errors.append("%s: cost.%s must be a non-negative integer" % [path, k])
			continue
		out[str(k)] = int(amount)
	return out


static func _str_list(v: Variant) -> Array[String]:
	var out: Array[String] = []
	if v is Array:
		for x: Variant in v:
			out.append(str(x))
	return out
