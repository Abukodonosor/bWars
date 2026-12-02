## DataLoader layer 0 (base of the chain ending in sim/data_loader.gd):
## constants and the field helpers every loader layer uses.
extends RefCounted


## Effect types that hurt or hinder: no friendly fire on "any" (see _effect).
const HARMFUL_EFFECTS: Array[String] = ["damage", "dot", "stun", "root", "knockback", "barrage", "taunt", "attach", "plague", "aggro_pull"]
const Fixed = preload("res://sim/fixed.gd")
const GameData = preload("res://sim/game_data.gd")
const CollisionDef = preload("res://sim/collision_def.gd")
const LootDefs = preload("res://sim/loot_defs.gd")
const RepoPaths = preload("res://sim/repo_paths.gd")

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
