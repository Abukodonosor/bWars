## Loads game definitions from a directory tree of JSON files.
##
## Follows the data conventions in schema/ (Agent A): a file's type comes from
## its nearest ancestor folder (units/, buildings/, mutations/, heroes/, ...),
## and a file holds one object or an array of objects. Types the sim does not
## run yet (maps) are recorded as skipped. Heroes load twice: as a UnitDef
## (tag "hero", stats from base_stats) and as a HeroDef (growth, XP, revive).
## Schema validation is tools/validate.py's job; this loader only checks what
## the sim itself depends on.
## Files are read in sorted path order so load results never depend on the
## filesystem's listing order.
##
## The loader is an inheritance chain in sim/data_loader/ (300-line rule),
## base first: loader_base (consts, field helpers) <- loader_units <-
## loader_abilities <- loader_buildings <- loader_evolution <- this script
## (directory walk, file parsing and dispatch). All functions are static and
## inherited, so DataLoader.X still resolves.
extends "data_loader/loader_evolution.gd"


## Default data location: <repo>/data, i.e. ../data relative to the client project.
static func default_data_dir() -> String:
	return RepoPaths.path("data")


static func load_dir(dir_path: String) -> GameData:
	return load_dirs([dir_path])


## Several trees into one GameData (tests layer extra fixtures on the base set).
static func load_dirs(dir_paths: Array) -> GameData:
	var data := GameData.new()
	for dir_path: String in dir_paths:
		if not DirAccess.dir_exists_absolute(dir_path):
			data.errors.append("data dir not found: %s" % dir_path)
			return data
		var files: Array[String] = []
		_collect_json(dir_path, files)
		files.sort()
		for f in files:
			_load_file(f, data, dir_path)
	_validate_refs(data)
	return data


static func _collect_json(dir_path: String, out: Array[String]) -> void:
	for name in DirAccess.get_files_at(dir_path):
		if name.get_extension().to_lower() == "json":
			out.append(dir_path.path_join(name))
	for sub in DirAccess.get_directories_at(dir_path):
		if not sub.begins_with("."):
			_collect_json(dir_path.path_join(sub), out)


static func _load_file(path: String, data: GameData, root_dir: String = "") -> void:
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
	# Category comes from folders below the data root only, so a checkout
	# under e.g. .worktrees/buildings/ does not turn every file into a building.
	var rel := path.trim_prefix(root_dir) if root_dir != "" else path
	var category := _category_from_path(rel)
	if category == "evolution":
		category = _EVOLUTION_FILES.get(path.get_file().get_basename(), "")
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
		"trait", "aspect", "combo", "set_bonus", "super_form", "element_matrix":
			_add_evolution(category, d, id, path, data)
		"faction":
			_add_faction(d, id, path, data)
		"ability":
			_add_ability(d, id, path, data)
		"hero":
			_add_hero(d, id, path, data)
		"damage_table":
			_add_damage_table(d, path, data)
		"rules":
			# Only the sections a rules file has are set.
			var dn: Variant = d.get("day_night")
			if d.get("encircle") is Dictionary:
				data.encircle = (d["encircle"] as Dictionary).duplicate()
			if dn is Dictionary:
				data.day_night = (dn as Dictionary).duplicate()
		"burn_zone":
			data.burn_zones[id] = d.duplicate(true)
		"upgrade":
			data.upgrades[id] = d.duplicate(true)
		"pickup":
			LootDefs.add_pickup(d, id, path, data)
		"loot_table":
			LootDefs.add_table(d, id, path, data)
		"healing_rules":
			var hr := data.healing
			hr.fatigue_per_100hp_milli = int(roundf(_num(d, "fatigue_per_100_hp", 15.0, path, data) * 1000.0))
			hr.fatigue_max_pct = mini(95, int(_num(d, "fatigue_max_percent", 60.0, path, data)))
			hr.fatigue_decay_milli_per_tick = _per_tick_milli(_num(d, "fatigue_decay_per_second", 10.0, path, data))
			hr.recent_damage_ticks = _ticks(_num(d, "recent_damage_seconds", 2.0, path, data))
			hr.recent_damage_pct = mini(100, int(_num(d, "recent_damage_heal_percent", 70.0, path, data)))
		"raid_rules":
			if not data.raid_rules.is_empty():
				data.errors.append("%s: only one raid rules file" % path)
			data.raid_rules = d.duplicate(true)
		"species":
			# Only the add lists matter to the sim for now (species-only
			# content); overrides apply when species are picked in matches.
			data.species[id] = str(d.get("faction", ""))
			var add: Variant = d.get("add", {})
			if add is Dictionary:
				for key: String in add:
					for content_id in _str_list(add[key]):
						if not data.species_only.has(content_id):
							data.species_only[content_id] = []
						data.species_only[content_id].append(id)
			var remove: Variant = d.get("remove", {})
			if remove is Dictionary:
				for key: String in remove:
					for content_id in _str_list(remove[key]):
						if not data.species_removed.has(content_id):
							data.species_removed[content_id] = []
						data.species_removed[content_id].append(id)
