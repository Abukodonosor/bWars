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
	"factions": "faction",
	"species": "species",
	"combat": "damage_table",
	"maps": "",
}

## Defaults for optional fields, in data units (seconds, world units).
const DEFAULT_SPEED := 3.0
const DEFAULT_UNIT_RADIUS := 0.5
const DEFAULT_BUILDING_RADIUS := 2.0
const DEFAULT_BUILD_TIME := 10.0
## Build slots around a site (the sim places workers on 8 compass points).
const MAX_BUILD_WORKERS := 8
const DEFAULT_GATHER_AMOUNT := 5
const DEFAULT_GATHER_TIME := 1.0
const DEFAULT_FLIGHT_HEIGHT := 2.5
## Acquire range when a unit has no "sight" (world units).
const DEFAULT_SIGHT := 8.0
## Legacy attacks without "kind" longer than this are ranged (world units).
const LEGACY_MELEE_MAX_RANGE := 1.5
## World units per second when a ranged attack has no projectile_speed.
const DEFAULT_PROJECTILE_SPEED := 12.0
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
		"faction":
			_add_faction(d, id, path, data)
		"damage_table":
			_add_damage_table(d, path, data)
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


static func _add_unit(d: Dictionary, id: String, path: String, data: GameData) -> void:
	if data.units.has(id):
		data.errors.append("%s: duplicate unit id '%s'" % [path, id])
		return
	var u := GameData.UnitDef.new()
	u.id = id
	u.name = str(d.get("name", id))
	u.faction = str(d.get("faction", ""))
	u.hp = _req_positive_int(d, "hp", path, data)
	u.armor = int(_num(d, "armor", 0.0, path, data))
	u.supply = int(_num(d, "supply", 1.0, path, data))
	u.acquire_range = Fixed.from_float(_num(d, "sight", DEFAULT_SIGHT, path, data))
	u.armor_type = _enum(d, "armor_type", "medium", GameData.ARMOR_TYPES, path, data)
	var attack: Variant = d.get("attack")
	if attack is Dictionary:
		_load_attack(u, attack, path, data)
	var movement := str(d.get("movement", "ground"))
	if movement != "ground" and movement != "air":
		data.errors.append("%s: movement must be 'ground' or 'air'" % path)
	u.air = movement == "air"
	if u.air:
		u.flight_height = Fixed.from_float(_num(d, "flight_height", DEFAULT_FLIGHT_HEIGHT, path, data))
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


static func _load_attack(u: GameData.UnitDef, attack: Dictionary, path: String, data: GameData) -> void:
	u.attack_damage = int(roundf(_num(attack, "dmg", 0.0, path, data)))
	var range_f := _num(attack, "range", 0.0, path, data)
	u.attack_range = Fixed.from_float(range_f)
	u.attack_min_range = Fixed.from_float(_num(attack, "min_range", 0.0, path, data))
	u.attack_cooldown_ticks = Fixed.seconds_to_ticks(_num(attack, "cooldown", 1.0, path, data))
	var windup := _num(attack, "windup", 0.0, path, data)
	# Clamped so a strike always lands before the next attack may start.
	u.attack_windup_ticks = mini(Fixed.seconds_to_ticks(windup), u.attack_cooldown_ticks) if windup > 0.0 else 0
	var default_kind := "ranged" if range_f > LEGACY_MELEE_MAX_RANGE else "melee"
	var kind := _enum(attack, "kind", default_kind, ["melee", "ranged"], path, data)
	u.attack_kind = GameData.ATTACK_RANGED if kind == "ranged" else GameData.ATTACK_MELEE
	if u.is_ranged():
		u.projectile_speed = maxi(1, Fixed.speed_per_tick(_num(attack, "projectile_speed", DEFAULT_PROJECTILE_SPEED, path, data)))
		u.projectile_homing = bool(attack.get("homing", true))
	u.splash_radius = Fixed.from_float(_num(attack, "splash_radius", 0.0, path, data))
	u.damage_type = _enum(attack, "damage_type", "pierce" if u.is_ranged() else "bite", GameData.DAMAGE_TYPES, path, data)
	var bonus: Variant = attack.get("bonus_vs", {})
	if bonus is Dictionary:
		for tag: Variant in bonus:
			u.bonus_vs[str(tag)] = int(_num(bonus, tag, 100.0, path, data))
	# can_target_* win over the deprecated "targets" list.
	if attack.has("targets"):
		u.attack_targets = _str_list(attack["targets"])
	if attack.has("can_target_ground") or attack.has("can_target_air"):
		u.attack_targets = []
		if bool(attack.get("can_target_ground", true)):
			u.attack_targets.append("ground")
		if bool(attack.get("can_target_air", false)):
			u.attack_targets.append("air")


static func _add_damage_table(d: Dictionary, path: String, data: GameData) -> void:
	if not data.damage_table.is_empty():
		data.errors.append("%s: only one damage table is allowed" % path)
		return
	var rows: Variant = d.get("multipliers", {})
	if not rows is Dictionary:
		data.errors.append("%s: multipliers must be an object" % path)
		return
	for dt: Variant in rows:
		var row: Variant = rows[dt]
		if not GameData.DAMAGE_TYPES.has(str(dt)) or not row is Dictionary:
			data.errors.append("%s: bad damage type row '%s'" % [path, dt])
			continue
		var out := {}
		for at: Variant in row:
			if not GameData.ARMOR_TYPES.has(str(at)):
				data.errors.append("%s: unknown armor type '%s'" % [path, at])
				continue
			out[str(at)] = int(_num(row, at, 100.0, path, data))
		data.damage_table[str(dt)] = out


static func _add_building(d: Dictionary, id: String, path: String, data: GameData) -> void:
	if data.buildings.has(id):
		data.errors.append("%s: duplicate building id '%s'" % [path, id])
		return
	var b := GameData.BuildingDef.new()
	b.id = id
	b.name = str(d.get("name", id))
	b.faction = str(d.get("faction", ""))
	b.hp = _req_positive_int(d, "hp", path, data)
	b.armor = int(_num(d, "armor", 0.0, path, data))
	b.supply = int(_num(d, "supply", 0.0, path, data))
	b.tier = int(_num(d, "tier", 1.0, path, data))
	b.cost = _cost(d.get("cost", {}), path, data)
	var build: Variant = d.get("build")
	if build is Dictionary:
		b.build_ticks = Fixed.seconds_to_ticks(_num(build, "time", DEFAULT_BUILD_TIME, path, data))
		b.workers_required = clampi(int(_num(build, "workers_required", 1.0, path, data)), 1, MAX_BUILD_WORKERS)
		b.workers_max = clampi(int(_num(build, "workers_max", b.workers_required, path, data)), b.workers_required, MAX_BUILD_WORKERS)
		b.build_speedup = int(_num(build, "speedup", 0.0, path, data))
		b.cancel_refund = mini(100, int(_num(build, "cancel_refund", 75.0, path, data)))
	elif d.has("build_time"):
		b.build_ticks = Fixed.seconds_to_ticks(_num(d, "build_time", 0.0, path, data))
	b.requires = _str_list(d.get("requires", []))
	b.produces = _str_list(d.get("produces", []))
	b.income = _cost(d.get("income", {}), path, data)
	var tunnel: Variant = d.get("tunnel")
	if tunnel is Dictionary:
		b.tunnel_travel_ticks = Fixed.seconds_to_ticks(_num(tunnel, "travel_time", 2.0, path, data))
		b.tunnel_capacity = int(_num(tunnel, "capacity", 0.0, path, data))
	b.radius = Fixed.from_float(_num(d, "radius", DEFAULT_BUILDING_RADIUS, path, data))
	b.tags = _str_list(d.get("tags", []))
	b.armor_type = _enum(d, "armor_type", "structure", GameData.ARMOR_TYPES, path, data)
	b.role = _enum(d, "role", "", GameData.BUILDING_ROLES, path, data)
	var attack: Variant = d.get("attack")
	if attack is Dictionary:
		var wpn := GameData.UnitDef.new()
		wpn.id = id
		wpn.name = b.name
		wpn.faction = b.faction
		wpn.hp = b.hp
		wpn.armor_type = b.armor_type
		wpn.tags = b.tags
		_load_attack(wpn, attack, path, data)
		# A tower notices exactly what it can shoot (edge to edge).
		wpn.acquire_range = wpn.attack_range + b.radius
		b.weapon = wpn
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


static func _add_faction(d: Dictionary, id: String, path: String, data: GameData) -> void:
	if data.factions.has(id):
		data.errors.append("%s: duplicate faction id '%s'" % [path, id])
		return
	var f := GameData.FactionDef.new()
	f.id = id
	f.name = str(d.get("name", id))
	f.worker = str(d.get("worker", ""))
	var start: Variant = d.get("start", {})
	if start is Dictionary:
		f.start_resources = _cost(start.get("resources", {}), path, data)
		f.start_buildings = _str_list(start.get("buildings", []))
		var units: Variant = start.get("units", [])
		if units is Array:
			for entry: Variant in units:
				if entry is Dictionary and entry.has("id"):
					f.start_units.append({"id": str(entry["id"]), "count": maxi(0, int(entry.get("count", 1)))})
				else:
					data.errors.append("%s: start.units entries need an id" % path)
	data.factions[id] = f


## Cross-file checks, run once everything is loaded.
static func _validate_refs(data: GameData) -> void:
	for m: GameData.MutationDef in data.mutations.values():
		if not data.units.has(m.from_unit):
			data.errors.append("mutation '%s': unknown from_unit '%s'" % [m.id, m.from_unit])
		if not data.units.has(m.to_unit):
			data.errors.append("mutation '%s': unknown to_unit '%s'" % [m.id, m.to_unit])
		if not data.buildings.has(m.building):
			data.errors.append("mutation '%s': unknown building '%s'" % [m.id, m.building])
	for f: GameData.FactionDef in data.factions.values():
		if not f.worker.is_empty() and not data.units.has(f.worker):
			data.errors.append("faction '%s': unknown worker '%s'" % [f.id, f.worker])
		for b in f.start_buildings:
			if not data.buildings.has(b):
				data.errors.append("faction '%s': unknown start building '%s'" % [f.id, b])
		for entry in f.start_units:
			if not data.units.has(entry["id"]):
				data.errors.append("faction '%s': unknown start unit '%s'" % [f.id, entry["id"]])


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


static func _enum(d: Dictionary, key: String, fallback: String, allowed: Array, path: String, data: GameData) -> String:
	if not d.has(key):
		return fallback
	var v := str(d[key])
	if not allowed.has(v):
		data.errors.append("%s: '%s' must be one of %s" % [path, key, allowed])
		return fallback
	return v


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
