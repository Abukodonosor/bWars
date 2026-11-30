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
extends RefCounted

## Effect types that hurt or hinder: no friendly fire on "any" (see _effect).
const HARMFUL_EFFECTS: Array[String] = ["damage", "dot", "stun", "root", "knockback", "barrage", "taunt", "attach", "plague", "aggro_pull"]
const Fixed = preload("fixed.gd")
const GameData = preload("game_data.gd")
const CollisionDef = preload("collision_def.gd")
const LootDefs = preload("loot_defs.gd")

## Folder name -> category. "" marks data that is valid but not simulated yet.
const _CATEGORY_BY_DIR := {
	"units": "unit",
	"buildings": "building",
	"mutations": "mutation",
	"heroes": "hero",
	"abilities": "ability",
	"healing": "healing_rules",
	"loot": "pickup",
	"loot_tables": "loot_table",
	"factions": "faction",
	"species": "species",
	"combat": "damage_table",
	"raids": "raid_rules",
	"rules": "rules",
	"maps": "",
	"evolution": "evolution",
	"zones": "burn_zone",
	"upgrades": "upgrade",
	"combos": "",
}
## data/evolution/<stem>.json -> category (one folder, one file per kind).
const _EVOLUTION_FILES := {
	"traits": "trait", "aspects": "aspect", "combos": "combo", "set_bonuses": "set_bonus",
	"super_forms": "super_form", "element_matrix": "element_matrix",
}

## Defaults for optional fields, in data units (seconds, world units).
const DEFAULT_SPEED := 3.0
## World units per second^2: a speed-3 unit is at full speed in ~0.15 s
## (SC2 units feel near-instant; slower acceleration is opt-in per unit).
const DEFAULT_ACCELERATION := 20.0
## Degrees per second: a full about-face takes ~0.25 s.
const DEFAULT_TURN_RATE := 720.0
const DEFAULT_BUILD_TIME := 10.0
## Build slots around a site (the sim places workers on 8 compass points).
const MAX_BUILD_WORKERS := 8
const DEFAULT_GATHER_AMOUNT := 5
const DEFAULT_GATHER_TIME := 1.0
const DEFAULT_FLIGHT_HEIGHT := 2.5
## Acquire range when a unit has no "sight" (world units).
const DEFAULT_SIGHT := 8.0
## Building vision when data gives no "sight" (world units); main buildings
## (role "base") see farther.
const DEFAULT_BUILDING_SIGHT := 7.0
const DEFAULT_MAIN_SIGHT := 10.0
## Heroes are bigger than line units unless data says otherwise.
const DEFAULT_HERO_RADIUS := 0.8
## WC3-like hero XP curve: total XP for levels 2..10 (each step costs 100 more).
const DEFAULT_XP_TABLE: Array[int] = [200, 500, 900, 1400, 2000, 2700, 3500, 4400, 5400]
const DEFAULT_XP_RADIUS := 12.0
## Effect types the sim runs. reveal marks a unit as detected and stealth
## hides it from enemies without detection (vision.gd).
const EFFECT_TYPES: Array[String] = ["damage", "heal", "dot", "stat_mod", "stun", "root", "summon",
	"spawn_eggs", "knockback", "dash", "burrow", "ground_flyer", "reveal", "stealth", "mana", "hot", "heal_zone", "barrage", "taunt",
	"load", "unload", "carry", "aggro_pull", "attach", "plague", "cleanse"]
## Legacy attacks without "kind" longer than this are ranged (world units).
const LEGACY_MELEE_MAX_RANGE := 1.5
## Peak height of a ballistic arc when the data gives none (world units).
const DEFAULT_ARC_HEIGHT := 3.0
## World units per second when a ranged attack has no projectile_speed.
const DEFAULT_PROJECTILE_SPEED := 12.0
## Hero attribute keys (Strength, Agility, Intelligence).
const ATTRIBUTES: Array[String] = ["str", "agi", "int"]
## Kinds of hero level unlocks (see GameData.HeroDef.unlocks).
const UNLOCK_KINDS: Array[String] = ["ability", "choice", "aura_radius", "mutation_speed", "item_slot", "revive"]
## Refuse absurd files rather than parsing them (data is external input).
const MAX_FILE_BYTES := 4 * 1024 * 1024


## Default data location: <repo>/data, i.e. ../data relative to the client project.
static func default_data_dir() -> String:
	return ProjectSettings.globalize_path("res://").path_join("../data").simplify_path()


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


static func _add_unit(d: Dictionary, id: String, path: String, data: GameData) -> void:
	if data.units.has(id):
		data.errors.append("%s: duplicate unit id '%s'" % [path, id])
		return
	var u := GameData.UnitDef.new()
	u.id = id
	u.name = str(d.get("name", id))
	u.description = str(d.get("description", ""))
	u.tooltip = str(d.get("tooltip", ""))
	u.faction = str(d.get("faction", ""))
	u.hp = _req_positive_int(d, "hp", path, data)
	u.armor = int(_num(d, "armor", 0.0, path, data))
	u.supply = int(_num(d, "supply", 1.0, path, data))
	u.acquire_range = Fixed.from_float(_num(d, "sight", DEFAULT_SIGHT, path, data))
	u.detection = Fixed.from_float(_num(d, "detection", 0.0, path, data))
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
	elif d.has("flight_height"):
		# Hover: a low flyer that stays on the ground layer (ground melee
		# reaches it, it walks around walls); the height is for the client.
		u.flight_height = Fixed.from_float(_num(d, "flight_height", 0.0, path, data))
	if u.air and CollisionDef.blocks_pathing(d, false):
		data.errors.append("%s: flying units cannot block pathing" % path)
	if not u.air and u.attack_damage > 0 and not u.is_ranged() and u.attack_targets.has("air"):
		data.errors.append("%s: a ground melee attack cannot hit air (set can_target_air false)" % path)
	u.speed = Fixed.speed_per_tick(_num(d, "speed", DEFAULT_SPEED, path, data))
	u.acceleration = Fixed.accel_per_tick(_num(d, "acceleration", DEFAULT_ACCELERATION, path, data))
	u.turn_rate = Fixed.turn_rate_per_tick(_num(d, "turn_rate", DEFAULT_TURN_RATE, path, data))
	u.follow_match_speed = bool(d.get("follow_match_speed", false))
	u.radius = Fixed.from_float(CollisionDef.unit_radius(d))
	u.mass = maxi(1, roundi(CollisionDef.unit_mass(d) * 100.0))
	u.layer = CollisionDef.LAYERS[CollisionDef.unit_layer(d)]
	if (u.layer == CollisionDef.LAYER_AIR) != u.air:
		data.errors.append("%s: collision.layer does not match movement" % path)
	u.can_be_pushed = CollisionDef.can_be_pushed(d)
	u.blocks_pathing = CollisionDef.blocks_pathing(d, false)
	u.tags = _str_list(d.get("tags", []))
	_load_circadian(u, d.get("circadian"), path, data)
	if d.has("sleeps_at"):
		u.sleeps_at = _enum(d, "sleeps_at", "", ["day", "night"], path, data)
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
	u.tier = int(_num(d, "tier", 1.0, path, data))
	u.level = maxi(1, int(_num(d, "level", float(u.tier), path, data)))
	u.mana = int(_num(d, "mana", 0.0, path, data))
	u.mana_regen_milli = _per_tick_milli(_num(d, "mana_regen", 0.0, path, data))
	u.hp_regen_milli = _per_tick_milli(_num(d, "hp_regen", 0.0, path, data))
	u.abilities = _str_list(d.get("abilities", []))
	u.xp_bounty = int(_num(d, "xp", -1.0, path, data)) if d.has("xp") else -1
	u.encircle_resist = clampi(int(_num(d, "encircle_resist", -1.0, path, data)), -1, 100) if d.has("encircle_resist") else -1
	u.taunt_resist = clampi(int(_num(d, "taunt_resist", -1.0, path, data)), -1, 100) if d.has("taunt_resist") else -1
	u.energy = bool(d.get("energy", false))
	u.worker_flees = bool(d.get("worker_flees", false))
	u.combat_class = str(d.get("combat_class", ""))
	u.zone = (d.get("zone", {}) as Dictionary).duplicate(true) if d.get("zone") is Dictionary else {}
	u.ignites = bool(d.get("ignites", false))
	var meta: Variant = d.get("metamorphosis")
	if meta is Dictionary:
		u.pupa_into = str(meta.get("into", ""))
		u.pupa_ticks = maxi(1, Fixed.seconds_to_ticks(_num(meta, "time", 20.0, path, data)))
		u.pupa_cancel_to = str(meta.get("cancel_to", ""))
	_load_creep(u, d, path, data)
	data.units[id] = u


## Neutral creep extras: bounty, threat class, death ability, life
## (docs/NEUTRALS.md). Loot comes from sim/loot.gd tables; sleeps_at above.
static func _load_creep(u: GameData.UnitDef, d: Dictionary, path: String, data: GameData) -> void:
	var creep: Variant = d.get("creep")
	if not creep is Dictionary:
		return
	u.creep_size = str(creep.get("size", ""))
	u.death_ability = str(creep.get("death_ability", ""))
	u.threat_class = str(creep.get("threat_class", ""))
	u.boss = bool(creep.get("boss", false))
	var life := _num(creep, "life", 0.0, path, data)
	u.creep_life_ticks = Fixed.seconds_to_ticks(life) if life > 0.0 else 0
	u.creep_bounty = _cost(creep.get("bounty", {}), path, data)



## Per-second rate -> milli per tick (integer, load time only).
static func _per_tick_milli(per_second: float) -> int:
	return int(roundf(per_second * 1000.0 / Fixed.TICK_RATE))


## Seconds -> ticks where 0 stays 0 (cooldowns, cast times, durations).
static func _ticks(seconds: float) -> int:
	return 0 if seconds <= 0.0 else Fixed.seconds_to_ticks(seconds)


## Signed number (per-level deltas may be negative).
static func _snum(d: Dictionary, key: String, fallback: float, path: String, data: GameData) -> float:
	if not d.has(key):
		return fallback
	var v: Variant = d[key]
	if not (v is float or v is int):
		data.errors.append("%s: '%s' must be a number" % [path, key])
		return fallback
	return float(v)


static func _add_ability(d: Dictionary, id: String, path: String, data: GameData) -> void:
	if data.abilities.has(id):
		data.errors.append("%s: duplicate ability id '%s'" % [path, id])
		return
	var a := GameData.AbilityDef.new()
	a.id = id
	a.name = str(d.get("name", id))
	a.description = str(d.get("description", ""))
	a.tooltip = str(d.get("tooltip", ""))
	a.kind = str(d.get("kind", "target"))
	if not ["target", "aura", "passive"].has(a.kind):
		data.errors.append("%s: kind must be target, aura or passive" % path)
	a.target = str(d.get("target", "self" if a.kind == "target" else ""))
	if a.kind == "target" and not ["unit", "point", "self"].has(a.target):
		data.errors.append("%s: target must be unit, point or self" % path)
	a.target_filter = _str_list(d.get("target_filter", []))
	a.trigger = str(d.get("trigger", ""))
	a.toggle = bool(d.get("toggle", false))
	a.ultimate = bool(d.get("ultimate", false))
	a.autocast = bool(d.get("autocast", false))
	a.autocast_threshold_pct = int(_num(d, "autocast_threshold", 75.0, path, data))
	a.hotkey = str(d.get("hotkey", "")).to_upper()
	a.ignites = bool(d.get("ignites", false))
	a.cast_from_carrier = bool(d.get("cast_from_carrier", false))
	a.max_level = maxi(1, int(_num(d, "max_level", 1.0, path, data)))
	a.cooldown_ticks = _ticks(_num(d, "cooldown", 0.0, path, data))
	a.cooldown_per_level_ticks = int(roundf(_snum(d, "cooldown_per_level", 0.0, path, data) * Fixed.TICK_RATE))
	a.mana = int(_num(d, "mana", 0.0, path, data))
	a.mana_per_level = int(_snum(d, "mana_per_level", 0.0, path, data))
	a.cost = _cost(d.get("cost", {}), path, data)
	a.range = Fixed.from_float(_num(d, "range", 0.0, path, data))
	a.radius = Fixed.from_float(_num(d, "radius", 0.0, path, data))
	a.cast_ticks = _ticks(_num(d, "cast_time", 0.0, path, data))
	a.channel_ticks = _ticks(_num(d, "channel_time", 0.0, path, data))
	a.channel_interval_ticks = maxi(1, _ticks(_num(d, "channel_interval", 1.0, path, data)))
	var default_duration := _num(d, "duration", 0.0, path, data)
	var effects: Variant = d.get("effects", [])
	if not effects is Array or (effects as Array).is_empty():
		data.errors.append("%s: ability needs at least one effect" % path)
		effects = []
	for raw: Variant in effects:
		if not raw is Dictionary:
			data.errors.append("%s: effects must be objects" % path)
			continue
		a.effects.append(_effect(raw, a, default_duration, path, data))
	data.abilities[id] = a


static func _effect(e: Dictionary, a: GameData.AbilityDef, default_duration: float, path: String,
		data: GameData) -> GameData.EffectDef:
	var f := GameData.EffectDef.new()
	f.type = str(e.get("type", ""))
	if not EFFECT_TYPES.has(f.type):
		data.errors.append("%s: unknown effect type '%s'" % [path, f.type])
	var fallback_affects := "enemy"
	if a.target_filter.has("ally") or f.type in ["heal", "mana"]:
		fallback_affects = "ally"
	if f.type in ["summon", "spawn_eggs", "dash", "burrow"]:
		fallback_affects = "self"
	f.affects = str(e.get("affects", fallback_affects))
	if not ["enemy", "ally", "self", "any"].has(f.affects):
		data.errors.append("%s: effect affects must be enemy, ally, self or any" % path)
	# No friendly fire unless the data asks for it: a harmful effect on "any"
	# hits enemies only, unless the effect says "friendly_fire": true.
	if f.affects == "any" and f.type in HARMFUL_EFFECTS and not bool(e.get("friendly_fire", false)):
		f.affects = "enemy"
	f.amount = int(roundf(_snum(e, "amount", 0.0, path, data)))
	f.amount_per_level = int(roundf(_snum(e, "amount_per_level", 0.0, path, data)))
	f.stat = str(e.get("stat", ""))
	if f.type == "stat_mod" and not ["damage", "armor", "speed", "attack_speed", "hp_regen", "mana_regen", "gather", "build"].has(f.stat):
		data.errors.append("%s: stat_mod stat '%s' is not supported" % [path, f.stat])
	f.mul_pct = int(roundf(_snum(e, "mul", 1.0, path, data) * 100.0))
	f.mul_per_level_pct = int(roundf(_snum(e, "mul_per_level", 0.0, path, data) * 100.0))
	f.add_milli = int(roundf(_snum(e, "add", 0.0, path, data) * 1000.0))
	f.add_per_level_milli = int(roundf(_snum(e, "add_per_level", 0.0, path, data) * 1000.0))
	# Damage and heal over time share the per-tick fields ("dps" / "hps" in data).
	var rate_key := "hps" if f.type in ["hot", "heal_zone"] else "dps"
	f.dps_milli_per_tick = _per_tick_milli(_snum(e, rate_key, 0.0, path, data))
	f.dps_per_level_milli_per_tick = _per_tick_milli(_snum(e, rate_key + "_per_level", 0.0, path, data))
	f.unit = str(e.get("unit", ""))
	f.count = int(_num(e, "count", 1.0, path, data))
	f.count_per_level = int(_snum(e, "count_per_level", 0.0, path, data))
	# Negative knockback distance pulls toward the source (pitcher plants).
	f.distance = Fixed.from_float(_snum(e, "distance", 0.0, path, data))
	f.stacks = bool(e.get("stacks", false))
	f.max_stacks = maxi(1, int(_num(e, "max_stacks", 5.0 if f.stacks else 1.0, path, data)))
	f.min_level = maxi(1, int(_num(e, "min_level", 1.0, path, data)))
	f.channel = bool(e.get("channel", false))
	f.below_hp_pct = clampi(int(_num(e, "below_hp_pct", 0.0, path, data)), 0, 100)
	# taunt: seconds the taunter runs faster (at "mul") once the taunt is over.
	f.flee_ticks = _ticks(_num(e, "flee", 0.0, path, data))
	f.splash = Fixed.from_float(_num(e, "splash", 0.0, path, data))
	f.speed = maxi(1, Fixed.speed_per_tick(_num(e, "speed", 9.0, path, data)))
	# attach / plague read their own keys (sim/attach.gd, sim/effects/plague.gd).
	if f.type in ["attach", "plague"]:
		f.params = e
	var duration := _num(e, "duration", default_duration, path, data)
	var duration_step := _snum(e, "duration_per_level", 0.0, path, data)
	if f.type in ["heal", "hot", "heal_zone"]:
		fallback_affects = "ally"
		f.affects = str(e.get("affects", fallback_affects))
	if f.type == "unload":
		f.delay_ticks = _ticks(_num(e, "delay", 0.0, path, data))
	if f.type == "summon" or f.type == "spawn_eggs":
		# For spawners "duration" is the summons' life time; eggs also wait "delay".
		f.life_ticks = _ticks(duration)
		f.delay_ticks = _ticks(_num(e, "delay", 0.0, path, data))
	else:
		f.duration_ticks = _ticks(duration)
		f.duration_per_level_ticks = int(roundf(duration_step * Fixed.TICK_RATE))
	return f


static func _add_hero(d: Dictionary, id: String, path: String, data: GameData) -> void:
	if data.heroes.has(id) or data.units.has(id):
		data.errors.append("%s: duplicate hero id '%s'" % [path, id])
		return
	var base: Variant = d.get("base_stats", {})
	if not base is Dictionary:
		data.errors.append("%s: base_stats must be an object" % path)
		return
	var b: Dictionary = base
	# The hero's unit side, as if it were a unit file.
	var unit := {"id": id, "name": d.get("name", id), "faction": d.get("faction", ""),
		"description": d.get("description", ""), "tooltip": d.get("tooltip", ""),
		"hp": b.get("hp", 1), "armor": b.get("armor", 0), "speed": b.get("speed", DEFAULT_SPEED),
		"mana": b.get("mana", 0), "mana_regen": b.get("mana_regen", 0.0), "hp_regen": b.get("hp_regen", 0.0),
		"cost": d.get("cost", {}), "build_time": d.get("build_time", DEFAULT_BUILD_TIME),
		"supply": d.get("supply", 1), "radius": d.get("radius", DEFAULT_HERO_RADIUS),
		"tags": [GameData.TAG_HERO, "ground"] + _str_list(d.get("tags", [])), "tier": 3}
	if d.has("circadian"):
		unit["circadian"] = d["circadian"]
	# A flying hero (collision layer "air", e.g. the Hornet Raider) moves as a flyer.
	var coll_v: Variant = d.get("collision", {})
	if coll_v is Dictionary and str((coll_v as Dictionary).get("layer", "ground")) == "air":
		unit["movement"] = "air"
		unit["tags"] = [GameData.TAG_HERO, "air"] + _str_list(d.get("tags", []))
	for k in ["sight", "detection", "attack", "armor_type"]:
		if b.has(k):
			unit[k] = b[k]
	# Heroes are solid like every unit: their collision block (radius, mass)
	# comes from the hero file's top level.
	for k in ["collision", "acceleration", "turn_rate", "flight_height"]:
		if d.has(k):
			unit[k] = d[k]
	_add_unit(unit, id, path, data)
	var h := GameData.HeroDef.new()
	h.id = id
	h.faction = str(d.get("faction", ""))
	h.mercenary = bool(d.get("mercenary", false))
	h.allied = bool(d.get("allied", false))
	var aff: Variant = d.get("affinity", {})
	if aff is Dictionary:
		h.element = str((aff as Dictionary).get("element", ""))
		h.time_affinity = str((aff as Dictionary).get("time", ""))
	h.abilities = _str_list(d.get("abilities", []))
	h.aura = str(d.get("aura", ""))
	h.role = str(d.get("hero_role", ""))
	h.role_text = str(d.get("role_text", ""))
	h.max_level = maxi(1, int(_num(d, "max_level", 10.0, path, data)))
	h.ultimate_level = maxi(1, int(_num(d, "ultimate_level", 6.0, path, data)))
	h.ability_level_step = maxi(1, int(_num(d, "ability_level_step", 2.0, path, data)))
	var per: Variant = d.get("per_level", {})
	if per is Dictionary:
		h.hp_per_level = int(_num(per, "hp", 0.0, path, data))
		h.mana_per_level = int(_num(per, "mana", 0.0, path, data))
		h.dmg_per_level_milli = int(roundf(_num(per, "dmg", 0.0, path, data) * 1000.0))
		h.armor_per_level_milli = int(roundf(_num(per, "armor", 0.0, path, data) * 1000.0))
		h.speed_per_level = Fixed.speed_per_tick(_num(per, "speed", 0.0, path, data))
	var attrs: Variant = d.get("attributes", {})
	if attrs is Dictionary and not (attrs as Dictionary).is_empty():
		h.primary = str(attrs.get("primary", ""))
		if not ATTRIBUTES.has(h.primary):
			data.errors.append("%s: attributes.primary must be str, agi or int" % path)
		for a in ATTRIBUTES:
			var spec: Variant = attrs.get(a, {})
			if not spec is Dictionary:
				data.errors.append("%s: attributes.%s must be an object" % [path, a])
				continue
			h.attr_base_milli[a] = int(roundf(_num(spec, "base", 0.0, path, data) * 1000.0))
			h.attr_per_level_milli[a] = int(roundf(_num(spec, "per_level", 0.0, path, data) * 1000.0))
	var rules: Variant = d.get("attribute_rules", {})
	if rules is Dictionary:
		h.hp_per_str = int(_num(rules, "hp_per_str", 25.0, path, data))
		h.hp_regen_per_str_milli = int(roundf(_num(rules, "hp_regen_per_str", 0.05, path, data) * 1000.0))
		h.armor_per_agi_milli = int(roundf(_num(rules, "armor_per_agi", 0.3, path, data) * 1000.0))
		h.attack_speed_per_agi_milli = int(roundf(_num(rules, "attack_speed_percent_per_agi", 1.0, path, data) * 1000.0))
		h.mana_per_int = int(_num(rules, "mana_per_int", 15.0, path, data))
		h.mana_regen_per_int_milli = int(roundf(_num(rules, "mana_regen_per_int", 0.05, path, data) * 1000.0))
		h.damage_per_primary_milli = int(roundf(_num(rules, "damage_per_primary", 1.0, path, data) * 1000.0))
	if h.role.is_empty():
		h.role = {"str": "fighter", "agi": "assassin", "int": "caster"}.get(h.primary, "fighter")
	var xp: Variant = d.get("xp", {})
	if xp is Dictionary:
		var table: Array[int] = []
		for v: Variant in (xp.get("table", DEFAULT_XP_TABLE) as Array):
			table.append(int(v))
		h.xp_table = table
		h.xp_radius = Fixed.from_float(_num(xp, "radius", DEFAULT_XP_RADIUS, path, data))
		h.xp_unit_base = int(_num(xp, "unit_base", 10.0, path, data))
		h.xp_unit_per_tier = int(_num(xp, "unit_per_tier", 15.0, path, data))
		h.xp_hero_per_level = int(_num(xp, "hero_per_level", 100.0, path, data))
		h.xp_creep_pct = int(_num(xp, "creep_percent", 100.0, path, data))
		h.xp_falloff_pct = int(_num(xp, "level_falloff_percent", 0.0, path, data))
		h.xp_min_pct = mini(100, int(_num(xp, "min_percent", 100.0, path, data)))
	var revive: Variant = d.get("revive", {})
	if revive is Dictionary:
		h.revive_cost_pct = int(_num(revive, "cost_percent", 40.0, path, data))
		h.revive_cost_per_level_pct = int(_num(revive, "cost_per_level_percent", 10.0, path, data))
		h.revive_ticks = _ticks(_num(revive, "time", 20.0, path, data))
		h.revive_per_level_ticks = _ticks(_num(revive, "time_per_level", 5.0, path, data))
	var unit_ids: Array[String] = [id]
	var raw_forms: Variant = d.get("forms", [])
	for f: Variant in (raw_forms if raw_forms is Array else []):
		if not f is Dictionary or not f.has("id") or not f.has("level"):
			data.errors.append("%s: each form needs an id and a level" % path)
			continue
		var fid := str(f["id"])
		if data.units.has(fid) or not _is_valid_id(fid):
			data.errors.append("%s: form id '%s' is invalid or taken" % [path, fid])
			continue
		# A form is the hero's unit with overrides: its own model id, size,
		# speed and (merged) attack, so combat and rendering need no special case.
		var fu: Dictionary = unit.duplicate(true)
		fu["id"] = fid
		fu["name"] = f.get("name", fid)
		fu["radius"] = f.get("radius", unit["radius"])
		if f.has("radius") and unit.get("collision") is Dictionary:
			var coll: Dictionary = (unit["collision"] as Dictionary).duplicate()
			coll["radius"] = f["radius"]
			fu["collision"] = coll
		fu["speed"] = float(unit["speed"]) + float(f.get("speed_bonus", 0.0))
		# Reached by levelling, never bought: no cost keeps forms out of
		# production and balance tooling (revive prices use the base hero).
		fu["cost"] = {}
		# Keep the hero's own extra tags (e.g. diurnal), as its circadian block is kept too;
		# a flying hero's forms fly too.
		fu["tags"] = [GameData.TAG_HERO, unit["tags"][1], GameData.TAG_HERO_FORM] + _str_list(d.get("tags", []))
		if f.get("attack") is Dictionary and unit.get("attack") is Dictionary:
			var atk: Dictionary = (unit["attack"] as Dictionary).duplicate(true)
			atk.merge(f["attack"], true)
			fu["attack"] = atk
		_add_unit(fu, fid, path, data)
		var bonus := {}
		var fattrs: Variant = f.get("attributes", {})
		if fattrs is Dictionary:
			for a in ATTRIBUTES:
				bonus[a] = int(roundf(_num(fattrs, a, 0.0, path, data) * 1000.0))
		h.forms.append({"level": int(f["level"]), "id": fid, "name": str(f.get("name", fid)),
			"attr_bonus_milli": bonus, "abilities": _str_list(f.get("abilities", []))})
		unit_ids.append(fid)
	h.forms.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["level"] < b["level"])
	var raw_unlocks: Variant = d.get("unlocks", [])
	for u: Variant in (raw_unlocks if raw_unlocks is Array else []):
		if not u is Dictionary or not UNLOCK_KINDS.has(str(u.get("kind", ""))):
			data.errors.append("%s: unlocks need a kind (%s)" % [path, ", ".join(UNLOCK_KINDS)])
			continue
		h.unlocks.append({"level": int(_num(u, "level", 1.0, path, data)), "kind": str(u["kind"]),
			"name": str(u.get("name", "")), "description": str(u.get("description", "")),
			"ability": str(u.get("ability", "")), "options": _str_list(u.get("options", [])),
			"radius_bonus": Fixed.from_float(_num(u, "radius_bonus", 0.0, path, data)),
			"percent": int(_num(u, "percent", 0.0, path, data)),
			"radius": Fixed.from_float(_num(u, "radius", 0.0, path, data)),
			"cost_percent": int(_snum(u, "cost_percent", 0.0, path, data)),
			"time_percent": int(_snum(u, "time_percent", 0.0, path, data))})
	h.unlocks.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["level"] < b["level"])
	for uid in unit_ids:
		# Bake level 1 attributes into the unit side, so everything reading the
		# UnitDef (panels, balance, the editor) sees the real level 1 hero.
		if not h.primary.is_empty():
			var lv1: Dictionary = h.derived(1)
			var u: GameData.UnitDef = data.units[uid]
			u.hp += lv1["hp"]
			u.mana += lv1["mana"]
			u.armor += lv1["armor"]
			u.attack_damage += lv1["damage"]
		# Forms resolve to the same HeroDef, so hero lookups by type just work.
		data.heroes[uid] = h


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
		u.trajectory = "homing" if u.projectile_homing else "direct"
		if attack.has("trajectory"):
			u.trajectory = _enum(attack, "trajectory", u.trajectory, ["homing", "direct", "ballistic"], path, data)
			u.projectile_homing = u.trajectory == "homing"
		if u.trajectory == "ballistic":
			u.arc_height = Fixed.from_float(_num(attack, "arc_height", DEFAULT_ARC_HEIGHT, path, data))
	u.splash_radius = Fixed.from_float(_num(attack, "splash_radius", 0.0, path, data))
	u.splash_edge_pct = clampi(int(_num(attack, "splash_falloff", 100.0, path, data)), 0, 100)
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


## circadian {day: {damage_pct, armor_pct, speed_pct, regen_pct, vision}, night: {...}}
## -> UnitDef.circadian {phase: {damage, armor, speed, regen}} + vision_day/night.
static func _load_circadian(u: GameData.UnitDef, block: Variant, path: String, data: GameData) -> void:
	if not block is Dictionary:
		return
	for phase: String in ["day", "night"]:
		var p: Variant = (block as Dictionary).get(phase, {})
		if not p is Dictionary:
			continue
		var mods := {}
		for stat: String in ["damage", "armor", "speed", "regen"]:
			var key := stat + "_pct"
			if (p as Dictionary).has(key):
				var v: Variant = p[key]
				if not (v is int or v is float) or absf(float(v)) > 100.0:
					data.errors.append("%s: circadian.%s.%s must be a percent" % [path, phase, key])
					continue
				mods[stat] = int(v)
		u.circadian[phase] = mods
		if (p as Dictionary).has("vision"):
			var vis := Fixed.from_float(_num(p, "vision", 0.0, path, data))
			if phase == "day":
				u.vision_day = vis
			else:
				u.vision_night = vis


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
	b.description = str(d.get("description", ""))
	b.tooltip = str(d.get("tooltip", ""))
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
	b.mutation_slots = maxi(0, int(_num(d, "mutation_slots", 0.0, path, data)))
	b.produces = _str_list(d.get("produces", []))
	b.income = _cost(d.get("income", {}), path, data)
	var tunnel: Variant = d.get("tunnel")
	if tunnel is Dictionary:
		b.tunnel_travel_ticks = Fixed.seconds_to_ticks(_num(tunnel, "travel_time", 2.0, path, data))
		b.tunnel_capacity = int(_num(tunnel, "capacity", 0.0, path, data))
	var place: Variant = d.get("placement")
	if place is Dictionary:
		b.place_near = _str_list(place.get("near", []))
		b.place_gap = Fixed.from_float(_num(place, "radius", 0.0, path, data))
		b.place_dig = bool(place.get("dig", false))
	b.upgrades_to = str(d.get("upgrades_to", ""))
	b.base_tier = int(_num(d, "base_tier", 0.0, path, data))
	b.requires_base_tier = maxi(1, int(_num(d, "requires_base_tier", 1.0, path, data)))
	var tavern: Variant = d.get("tavern")
	if tavern is Dictionary:
		b.tavern_radius = Fixed.from_float(_num(tavern, "hire_radius", 8.0, path, data))
		b.tavern_hires = maxi(1, int(_num(tavern, "hires_per_player", 1.0, path, data)))
	var fp := CollisionDef.footprint(d)
	b.half_extents = Vector2i(fp.x * Fixed.SCALE / 2, fp.y * Fixed.SCALE / 2)
	b.radius = maxi(b.half_extents.x, b.half_extents.y)
	b.blocks_pathing = CollisionDef.blocks_pathing(d, true)
	b.tags = _str_list(d.get("tags", []))
	b.armor_type = _enum(d, "armor_type", "structure", GameData.ARMOR_TYPES, path, data)
	b.role = _enum(d, "role", "", GameData.BUILDING_ROLES, path, data)
	b.is_main_base = bool(d.get("is_main_base", false))
	b.purpose = str(d.get("purpose", ""))
	b.slot = str(d.get("slot", ""))
	b.slot_hint = str(d.get("slot_hint", ""))
	b.cancel_rules = d.get("cancel_rules", {}) if d.get("cancel_rules") is Dictionary else {}
	# Main buildings (role "base": hive, nest) see farther.
	var default_sight := DEFAULT_BUILDING_SIGHT
	if b.role == "base":
		default_sight = DEFAULT_MAIN_SIGHT
	b.sight = Fixed.from_float(_num(d, "sight", default_sight, path, data))
	b.detection = Fixed.from_float(_num(d, "detection", 0.0, path, data))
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
	var dest: Variant = d.get("destructible")
	if dest is Dictionary:
		b.destructible = true
		var respawn := _num(dest, "respawn", 0.0, path, data)
		b.dest_respawn_ticks = Fixed.seconds_to_ticks(respawn) if respawn > 0.0 else 0
		b.dest_xp = int(_num(dest, "xp", 0.0, path, data))
		b.dest_bounty = _cost(dest.get("bounty", {}), path, data)
		b.dest_loot = str(dest.get("loot", ""))
		var sp: Variant = dest.get("spawner")
		if sp is Dictionary:
			b.spawner = {"unit": str(sp.get("unit", "")), "count": maxi(1, int(_num(sp, "count", 1.0, path, data))),
				"interval_ticks": Fixed.seconds_to_ticks(_num(sp, "interval", 20.0, path, data)),
				"max_alive": maxi(1, int(_num(sp, "max_alive", 1.0, path, data)))}
	var merc: Variant = d.get("mercenary")
	if merc is Dictionary:
		b.merc_radius = Fixed.from_float(_num(merc, "hire_radius", 8.0, path, data))
		var offers: Variant = merc.get("offers", [])
		if offers is Array:
			for o: Variant in offers:
				if not o is Dictionary or not o.has("unit"):
					data.errors.append("%s: mercenary offers need a unit" % path)
					continue
				b.merc_offers.append({"unit": str(o["unit"]), "cost": _cost(o.get("cost", {}), path, data),
					"stock": maxi(1, int(_num(o, "stock", 1.0, path, data))),
					"restock_ticks": Fixed.seconds_to_ticks(_num(o, "restock", 60.0, path, data))})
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
	m.description = str(d.get("description", ""))
	m.cost = _cost(d.get("cost", {}), path, data)
	if not d.has("time"):
		data.errors.append("%s: mutation '%s' needs 'time' (seconds)" % [path, id])
	m.ticks = Fixed.seconds_to_ticks(_num(d, "time", 1.0, path, data))
	m.tier = int(_num(d, "tier", 0.0, path, data))
	m.requires = _str_list(d.get("requires", []))
	m.requires_research = _str_list(d.get("requires_research", []))
	m.requires_base_tier = maxi(1, int(_num(d, "requires_base_tier", 1.0, path, data)))
	m.requires_hero_level = int(_num(d, "requires_hero_level", 0.0, path, data))
	m.time_of_day = str(d.get("time_of_day", ""))
	if not m.time_of_day in ["", "day", "night"]:
		data.errors.append("%s: time_of_day must be day or night" % path)
	m.keep_hp_pct = bool(d.get("keep_hp_pct", true))
	m.traits = _str_list(d.get("traits", []))
	m.experience = _exp(d.get("experience", null), path, data)
	m.consume_pct = clampi(int(_num(d, "consume_pct", 100.0, path, data)), 0, 100)
	m.rank = int(_num(d, "rank", 0.0, path, data))
	_inputs_outputs(m, d, path, data)
	data.mutations[id] = m


## inputs/outputs (fusion buildings); defaults: one from_unit in, one to_unit out.
static func _inputs_outputs(m: GameData.MutationDef, d: Dictionary, path: String, data: GameData) -> void:
	for v: Variant in (d.get("inputs", []) as Array):
		if v is Dictionary and v.has("match"):
			m.inputs.append({"match": str(v["match"]), "count": maxi(1, int(v.get("count", 1)))})
	for v: Variant in (d.get("outputs", []) as Array):
		if v is Dictionary and v.has("unit"):
			m.outputs.append({"unit": str(v["unit"]), "count": maxi(1, int(v.get("count", 1)))})
	if m.inputs.is_empty() and not m.from_unit.is_empty():
		m.inputs.append({"match": m.from_unit, "count": 1})
	if m.outputs.is_empty() and not m.to_unit.is_empty():
		m.outputs.append({"unit": m.to_unit, "count": 1})
	if m.to_unit.is_empty() and not m.outputs.is_empty():
		m.to_unit = m.outputs[0]["unit"]
	if m.input_count() < 1 or m.input_count() > 3:
		data.errors.append("%s: a mutation takes 1 to 3 units in all" % path)
	m.combine = _enum(d, "combine", "warrior", ["warrior", "max", "sum"], path, data)
	m.input_timeout = Fixed.seconds_to_ticks(_num(d, "input_timeout", 0.0, path, data))


## {"hits": 10, "kills": 1, "time_alive": 60 (s), ...} -> ExpReq, or null.
static func _exp(v: Variant, path: String, data: GameData) -> GameData.ExpReq:
	if not v is Dictionary:
		return null
	var r := GameData.ExpReq.new()
	r.hits = int(_num(v, "hits", 0.0, path, data))
	r.kills = int(_num(v, "kills", 0.0, path, data))
	r.battles = int(_num(v, "battles", 0.0, path, data))
	r.damage_dealt = int(_num(v, "damage_dealt", 0.0, path, data))
	r.damage_taken = int(_num(v, "damage_taken", 0.0, path, data))
	r.heals_done = int(_num(v, "heals_done", 0.0, path, data))
	# seconds_to_ticks never returns 0 (it floors at one tick), which made
	# every requirement also need "time alive"; 0 s means no requirement.
	var alive_s := _num(v, "time_alive", 0.0, path, data)
	r.time_alive = Fixed.seconds_to_ticks(alive_s) if alive_s > 0.0 else 0
	return null if r.is_zero() else r


## Flat stats in data units (hp, armor, damage, attack_speed percent, speed
## world units/s, hp_regen hp/s, scale percent) -> sim units.
static func _stats(v: Variant, path: String, data: GameData) -> GameData.StatBlock:
	var st := GameData.StatBlock.new()
	if not v is Dictionary:
		return st
	var d: Dictionary = v
	# Signed: an aspect may trade speed for armour (Metal is heavier).
	st.hp = int(_signed(d, "hp", path, data))
	st.armor = int(_signed(d, "armor", path, data))
	st.damage = int(_signed(d, "damage", path, data))
	st.attack_speed_pct = int(_signed(d, "attack_speed_pct", path, data))
	var spd := _signed(d, "speed", path, data)
	st.speed = Fixed.speed_per_tick(spd) if spd >= 0.0 else -Fixed.speed_per_tick(-spd)
	st.hp_regen_milli = _per_tick_milli(_signed(d, "hp_regen", path, data))
	st.scale_pct = int(_signed(d, "scale_pct", path, data))
	return st


static func _int_map(v: Variant) -> Dictionary:
	var out := {}
	if v is Dictionary:
		for k: Variant in v:
			out[str(k)] = int(v[k])
	return out


static func _add_evolution(category: String, d: Dictionary, id: String, path: String, data: GameData) -> void:
	var table: Dictionary = {"trait": data.traits, "aspect": data.aspects, "combo": data.combos,
		"set_bonus": data.set_bonuses, "super_form": data.super_forms}.get(category, {})
	if category != "element_matrix" and table.has(id):
		data.errors.append("%s: duplicate %s id '%s'" % [path, category, id])
		return
	match category:
		"trait":
			var t := GameData.TraitDef.new()
			t.id = id
			t.name = str(d.get("name", id))
			t.description = str(d.get("description", ""))
			t.icon = str(d.get("icon", ""))
			t.building = str(d.get("building", ""))
			t.max_rank = maxi(1, int(_num(d, "max_rank", 1.0, path, data)))
			t.cost = _cost(d.get("cost", {}), path, data)
			t.ticks = Fixed.seconds_to_ticks(_num(d, "time", 10.0, path, data))
			t.stats = _stats(d.get("stats", {}), path, data)
			t.abilities = _str_list(d.get("abilities", []))
			t.tags = _str_list(d.get("tags", []))
			t.experience = _exp(d.get("experience", null), path, data)
			data.traits[id] = t
		"aspect":
			var a := GameData.AspectDef.new()
			a.id = id
			a.name = str(d.get("name", id))
			a.adjective = str(d.get("adjective", a.name))
			a.description = str(d.get("description", ""))
			a.icon = str(d.get("icon", ""))
			a.color = str(d.get("color", "#ffffff"))
			a.material = str(d.get("material", ""))
			a.vfx = str(d.get("vfx", ""))
			a.buildings = _str_list(d.get("buildings", []))
			a.stats = _stats(d.get("stats", {}), path, data)
			a.abilities = _str_list(d.get("abilities", []))
			a.resist = _int_map(d.get("resist", {}))
			data.aspects[id] = a
		"combo":
			var c := GameData.ComboDef.new()
			c.id = id
			c.name = str(d.get("name", id))
			c.description = str(d.get("description", ""))
			c.icon = str(d.get("icon", ""))
			c.color = str(d.get("color", "#ffffff"))
			c.vfx = str(d.get("vfx", ""))
			c.aspects = _str_list(d.get("aspects", []))
			c.aspects.sort()
			c.stats = _stats(d.get("stats", {}), path, data)
			c.abilities = _str_list(d.get("abilities", []))
			c.takes = _int_map(d.get("takes", {}))
			c.deals = _int_map(d.get("deals", {}))
			data.combos[id] = c
		"set_bonus":
			var sb := GameData.SetBonusDef.new()
			sb.id = id
			sb.name = str(d.get("name", id))
			sb.description = str(d.get("description", ""))
			sb.icon = str(d.get("icon", ""))
			sb.faction = str(d.get("faction", ""))
			sb.species = _str_list(d.get("species", []))
			sb.distinct = int(_num(d, "distinct_buildings", 1.0, path, data))
			sb.form = str(d.get("form", ""))
			sb.stats = _stats(d.get("stats", {}), path, data)
			sb.abilities = _str_list(d.get("abilities", []))
			data.set_bonuses[id] = sb
		"super_form":
			var f := GameData.SuperFormDef.new()
			f.id = id
			f.name = str(d.get("name", id))
			f.description = str(d.get("description", ""))
			f.icon = str(d.get("icon", ""))
			f.faction = str(d.get("faction", ""))
			f.species = _str_list(d.get("species", []))
			f.building = str(d.get("building", ""))
			f.cost = _cost(d.get("cost", {}), path, data)
			f.ticks = Fixed.seconds_to_ticks(_num(d, "time", 30.0, path, data))
			f.cap = maxi(1, int(_num(d, "cap", 1.0, path, data)))
			f.unit = str(d.get("unit", ""))
			f.experience = _exp(d.get("experience", null), path, data)
			var req: Variant = d.get("requires", {})
			if req is Dictionary:
				f.all_buildings = bool(req.get("all_buildings", true))
				f.aspects = _str_list(req.get("aspects", []))
			var variants: Variant = d.get("variants", [])
			if variants is Array:
				for v: Variant in variants:
					if v is Dictionary and v.has("unit"):
						f.variants.append({"unit": str(v["unit"]), "aspect": str(v.get("aspect", "")),
							"last_building": _str_list(v.get("last_building", []))})
			data.super_forms[id] = f
		"element_matrix":
			var deals: Variant = d.get("deals", {})
			if deals is Dictionary:
				for k: Variant in deals:
					data.element_matrix[str(k)] = _int_map(deals[k])
			var hooks: Variant = d.get("hooks", [])
			if hooks is Array:
				for hv: Variant in hooks:
					if not hv is Dictionary:
						continue
					var h := GameData.ElementHookDef.new()
					h.id = str(hv.get("id", ""))
					h.attacker = str(hv.get("attacker", ""))
					h.target = str(hv.get("target", ""))
					h.cleanse = _str_list(hv.get("cleanse", []))
					h.lock = _str_list(hv.get("lock", []))
					h.lock_ticks = Fixed.seconds_to_ticks(_num(hv, "lock_time", 0.0, path, data))
					h.apply_ability = str(hv.get("apply_ability", ""))
					h.vfx = str(hv.get("vfx", ""))
					data.element_hooks.append(h)


## Infusions (one per building with traits) and ascensions (one per super
## form) as MutationDefs in data.evo_steps, so the World runs them like any
## other mutation.
static func _synthesise_steps(data: GameData) -> void:
	var by_building := {}
	var keys := data.traits.keys()
	keys.sort()
	for k: String in keys:
		var t: GameData.TraitDef = data.traits[k]
		if not data.buildings.has(t.building):
			data.errors.append("trait '%s': unknown building '%s'" % [t.id, t.building])
			continue
		if not by_building.has(t.building):
			var m := GameData.MutationDef.new()
			m.id = GameData.INFUSE_PREFIX + t.building
			m.from_unit = GameData.ANY_UNIT
			m.building = t.building
			m.to_unit = ""
			m.kind = GameData.MUTATION_INFUSE
			m.tier = (data.buildings[t.building] as GameData.BuildingDef).tier
			m.keep_hp_pct = true
			by_building[t.building] = m
			data.evo_steps[m.id] = m
		var inf: GameData.MutationDef = by_building[t.building]
		for r: String in t.cost:
			inf.cost[r] = int(inf.cost.get(r, 0)) + t.cost[r]
		inf.ticks = maxi(inf.ticks, t.ticks)
		for ab in t.abilities:
			if not data.abilities.has(ab):
				data.errors.append("trait '%s': unknown ability '%s'" % [t.id, ab])
	for f: GameData.SuperFormDef in data.super_forms.values():
		for u in f.units():
			if not data.units.has(u):
				data.errors.append("super form '%s': unknown unit '%s'" % [f.id, u])
		if not data.buildings.has(f.building):
			data.errors.append("super form '%s': unknown building '%s'" % [f.id, f.building])
			continue
		var m := GameData.MutationDef.new()
		m.id = GameData.ASCEND_PREFIX + f.id
		m.from_unit = GameData.ANY_UNIT
		m.building = f.building
		m.to_unit = f.unit
		m.cost = f.cost
		m.ticks = f.ticks
		m.kind = GameData.MUTATION_ASCEND
		m.super_form = f.id
		m.experience = f.experience
		m.tier = 4
		data.evo_steps[m.id] = m
	for table: Dictionary in [data.aspects, data.combos, data.set_bonuses]:
		for def: Variant in table.values():
			for ab: String in def.abilities:
				if not data.abilities.has(ab):
					data.errors.append("%s: unknown ability '%s'" % [def.id, ab])
	for c: GameData.ComboDef in data.combos.values():
		for a in c.aspects:
			if not data.aspects.has(a):
				data.errors.append("combo '%s': unknown aspect '%s'" % [c.id, a])
	for h in data.element_hooks:
		if not h.apply_ability.is_empty() and not data.abilities.has(h.apply_ability):
			data.errors.append("element hook '%s': unknown ability '%s'" % [h.id, h.apply_ability])


static func _add_faction(d: Dictionary, id: String, path: String, data: GameData) -> void:
	if data.factions.has(id):
		data.errors.append("%s: duplicate faction id '%s'" % [path, id])
		return
	var f := GameData.FactionDef.new()
	f.id = id
	f.name = str(d.get("name", id))
	f.worker = str(d.get("worker", ""))
	f.max_heroes = int(_num(d, "max_heroes", 1.0, path, data))
	f.cancel_rules = d.get("cancel_rules", {}) if d.get("cancel_rules") is Dictionary else {}
	var tiers: Variant = d.get("hero_tiers")
	if tiers is Array:
		f.hero_tiers.clear()
		for t: Variant in tiers:
			f.hero_tiers.append(int(t))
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
	LootDefs.validate_refs(data)
	for u: GameData.UnitDef in data.units.values():
		for ref: String in [u.pupa_into, u.pupa_cancel_to]:
			if not ref.is_empty() and not data.units.has(ref):
				data.errors.append("unit '%s': metamorphosis names unknown unit '%s'" % [u.id, ref])
	for m: GameData.MutationDef in data.mutations.values():
		# Fusions name their inputs instead of one from_unit.
		if not m.from_unit.is_empty() and not data.units.has(m.from_unit):
			data.errors.append("mutation '%s': unknown from_unit '%s'" % [m.id, m.from_unit])
		for o: Dictionary in m.outputs:
			if not data.units.has(o["unit"]):
				data.errors.append("mutation '%s': unknown output '%s'" % [m.id, o["unit"]])
		if not data.units.has(m.to_unit):
			data.errors.append("mutation '%s': unknown to_unit '%s'" % [m.id, m.to_unit])
		elif m.tier <= 0:
			m.tier = maxi(1, (data.units[m.to_unit] as GameData.UnitDef).tier)
		if not data.buildings.has(m.building):
			data.errors.append("mutation '%s': unknown building '%s'" % [m.id, m.building])
		for t in m.traits:
			if not data.traits.has(t):
				data.errors.append("mutation '%s': unknown trait '%s'" % [m.id, t])
	_synthesise_steps(data)
	for f: GameData.FactionDef in data.factions.values():
		if not f.worker.is_empty() and not data.units.has(f.worker):
			data.errors.append("faction '%s': unknown worker '%s'" % [f.id, f.worker])
		for b in f.start_buildings:
			if not data.buildings.has(b):
				data.errors.append("faction '%s': unknown start building '%s'" % [f.id, b])
		for entry in f.start_units:
			if not data.units.has(entry["id"]):
				data.errors.append("faction '%s': unknown start unit '%s'" % [f.id, entry["id"]])
	for b: GameData.BuildingDef in data.buildings.values():
		if not b.upgrades_to.is_empty():
			var nxt: GameData.BuildingDef = data.buildings.get(b.upgrades_to)
			if nxt == null:
				data.errors.append("building '%s': unknown upgrades_to '%s'" % [b.id, b.upgrades_to])
			elif nxt.half_extents != b.half_extents:
				data.errors.append("building '%s': upgrades_to '%s' needs the same footprint" % [b.id, nxt.id])
			else:
				nxt.upgrades_from = b.id
		if not b.spawner.is_empty() and not data.units.has(b.spawner["unit"]):
			data.errors.append("building '%s': unknown spawner unit '%s'" % [b.id, b.spawner["unit"]])
		for o: Dictionary in b.merc_offers:
			if not data.units.has(o["unit"]):
				data.errors.append("building '%s': unknown mercenary unit '%s'" % [b.id, o["unit"]])
	for u: GameData.UnitDef in data.units.values():
		if not u.death_ability.is_empty() and not data.abilities.has(u.death_ability):
			data.errors.append("unit '%s': unknown death_ability '%s'" % [u.id, u.death_ability])
		for ab in u.abilities:
			if not data.abilities.has(ab):
				data.errors.append("unit '%s': unknown ability '%s'" % [u.id, ab])
		var bz := str(u.zone.get("burn_zone", ""))
		if not bz.is_empty() and not data.burn_zones.has(bz):
			data.errors.append("unit '%s': unknown burn_zone '%s'" % [u.id, bz])
	for h: GameData.HeroDef in data.heroes.values():
		var all := h.abilities.duplicate()
		if not h.aura.is_empty():
			all.append(h.aura)
		for ab in all:
			if not data.abilities.has(ab):
				data.errors.append("hero '%s': unknown ability '%s'" % [h.id, ab])
		for f: Dictionary in h.forms:
			if f["level"] < 2 or f["level"] > h.max_level:
				data.errors.append("hero '%s': form '%s' level must be 2..max_level" % [h.id, f["id"]])
			for ab: String in f["abilities"]:
				if not data.abilities.has(ab):
					data.errors.append("hero '%s': form '%s' unknown ability '%s'" % [h.id, f["id"], ab])
		for u: Dictionary in h.unlocks:
			var refs: Array[String] = []
			refs.assign(u["options"])
			if not str(u["ability"]).is_empty():
				refs.append(u["ability"])
			for ab in refs:
				if not data.abilities.has(ab):
					data.errors.append("hero '%s': unlock at level %d unknown ability '%s'" % [h.id, u["level"], ab])
			if u["kind"] == "choice" and (u["options"] as Array).size() < 2:
				data.errors.append("hero '%s': choice at level %d needs two options" % [h.id, u["level"]])
		if h.xp_table.size() < h.max_level - 1:
			data.errors.append("hero '%s': xp.table needs %d entries (one per level above 1 up to max_level %d)" % [
				h.id, h.max_level - 1, h.max_level])
	for a: GameData.AbilityDef in data.abilities.values():
		for f in a.effects:
			if (f.type == "summon" or f.type == "spawn_eggs") and not data.units.has(f.unit):
				data.errors.append("ability '%s': unknown unit '%s'" % [a.id, f.unit])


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


static func _signed(d: Dictionary, key: String, path: String, data: GameData) -> float:
	var v: Variant = d.get(key, 0.0)
	if not (v is float or v is int):
		data.errors.append("%s: '%s' must be a number" % [path, key])
		return 0.0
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
