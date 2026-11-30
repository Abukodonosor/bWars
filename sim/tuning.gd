## Tuning layer: named multipliers on top of the loaded data (docs/TUNING.md).
##
## A match setting (Rules "tuning_preset" + "tuning", so part of the state
## hash): World.set_rules swaps World.data for a tuned COPY of the loaded
## definitions (sim/tuning_apply.gd). Data files are never rewritten and the
## loaded GameData is never touched, so other worlds sharing it are safe.
## Multipliers are kept as integer milli (1.0 = 1000) and every scaled value is
## integer math, so a tuned match is deterministic on every platform.
##
## Effective values = data/tuning.json defaults, then the preset, then the
## match's own overrides. All 1.0 = the data as shipped (Classic).
extends RefCounted

## Every multiplier, in UI order. Two are client only (the sim stores and
## hashes them but never reads them): unit_scale_visual and game_speed.
const KEYS: Array[String] = [
	"move_speed", "worker_speed", "flyer_speed", "projectile_speed",
	"unit_hp", "building_hp", "unit_damage", "ability_damage", "healing", "attack_speed",
	"build_time", "mutation_time", "training_time",
	"gather_rate", "resource_amounts", "income", "supply_cap",
	"hero_xp", "hero_damage", "vision_range", "unit_scale_visual", "game_speed",
]
const CLIENT_ONLY: Array[String] = ["unit_scale_visual", "game_speed"]
## Bounds for any multiplier (external input: lobby, --tuning file).
const MIN_MULT := 0.1
const MAX_MULT := 10.0
const MILLI := 1000

## Built-in presets (data/tuning.json may add or redefine them).
const PRESETS := {
	"classic": {},
	"faster": {"move_speed": 1.3, "worker_speed": 1.3, "flyer_speed": 1.3, "build_time": 0.8},
	"brutal": {"unit_damage": 1.3, "ability_damage": 1.3, "hero_damage": 1.3, "unit_hp": 0.8, "building_hp": 0.8},
	"epic": {"unit_hp": 1.5, "building_hp": 1.5, "resource_amounts": 1.5},
}
const PRESET_NAMES: Array[String] = ["classic", "faster", "brutal", "epic"]
const FILE := "tuning.json"

static var _file_cache: Dictionary = {}


## Every key at 1.0.
static func defaults() -> Dictionary:
	var out := {}
	for k in KEYS:
		out[k] = 1.0
	return out


## Bounded copy of a (partial) multiplier block: unknown keys and non-numbers
## dropped, values clamped and rounded to 0.001 (what the sim uses).
static func sanitize(block: Variant) -> Dictionary:
	var out := {}
	if not block is Dictionary:
		return out
	for k: String in KEYS:
		var v: Variant = (block as Dictionary).get(k)
		if (v is int or v is float) and not is_nan(float(v)):
			out[k] = roundi(clampf(float(v), MIN_MULT, MAX_MULT) * MILLI) / float(MILLI)
	return out


## data/tuning.json ({"defaults": {...}, "presets": {name: {...}}}), cached
## per data dir. Missing or bad file = built-ins only.
static func load_file(data_dir: String) -> Dictionary:
	if _file_cache.has(data_dir):
		return _file_cache[data_dir]
	var out := {"defaults": {}, "presets": {}}
	var path := data_dir.path_join(FILE)
	if FileAccess.file_exists(path):
		var json := JSON.new()
		if json.parse(FileAccess.get_file_as_string(path)) == OK and json.data is Dictionary:
			out["defaults"] = sanitize(json.data.get("defaults", {}))
			var p: Variant = json.data.get("presets", {})
			if p is Dictionary:
				for name: String in p:
					out["presets"][name] = sanitize(p[name])
	_file_cache[data_dir] = out
	return out


## Preset names: built-ins first, then extra ones from data/tuning.json.
static func preset_names(file: Dictionary = {}) -> Array[String]:
	var out: Array[String] = PRESET_NAMES.duplicate()
	var extra: Array = (file.get("presets", {}) as Dictionary).keys()
	extra.sort()
	for n: String in extra:
		if not out.has(n):
			out.append(n)
	return out


## One preset's multipliers (partial block; {} for unknown names).
static func preset(name: String, file: Dictionary = {}) -> Dictionary:
	var fp: Dictionary = file.get("presets", {})
	if fp.has(name):
		return (fp[name] as Dictionary).duplicate()
	return sanitize(PRESETS.get(name, {}))


## Every key: file defaults, then the preset, then overrides.
static func resolve(preset_name: String, overrides: Dictionary, file: Dictionary = {}) -> Dictionary:
	var out := defaults()
	out.merge(file.get("defaults", {}), true)
	out.merge(preset(preset_name, file), true)
	out.merge(sanitize(overrides), true)
	return out


## Integer milli per key (what tuning_apply.gd and the sim read).
static func to_milli(values: Dictionary) -> Dictionary:
	var out := {}
	for k: String in KEYS:
		out[k] = roundi(float(values.get(k, 1.0)) * MILLI)
	return out


## True when nothing the sim reads differs from 1.0.
static func is_identity(milli: Dictionary) -> bool:
	for k: String in KEYS:
		if not CLIENT_ONLY.has(k) and int(milli.get(k, MILLI)) != MILLI:
			return false
	return true


## `v` scaled by a milli multiplier, rounded half up (toward zero for
## negatives is never needed: callers pass non-negative values).
static func mul(v: int, milli: int) -> int:
	if milli == MILLI or v == 0:
		return v
	return (v * milli + MILLI / 2) / MILLI


## `v` divided by a milli multiplier (rates as ticks: faster = fewer ticks), at least 1.
static func div(v: int, milli: int) -> int:
	if milli == MILLI or v <= 0:
		return v
	return maxi(1, (v * MILLI + milli / 2) / milli)


## Rules patch for the --tuning=path.json launch flag. The file is either a
## multiplier block ({"unit_hp": 1.5}) or {"preset": "epic", "tuning": {...}}.
## Bad JSON or a missing file = {} (Classic), like a bad --rules flag.
static func rules_patch_from_file(path: String) -> Dictionary:
	if path.is_empty() or not FileAccess.file_exists(path):
		return {}
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK or not json.data is Dictionary:
		return {}
	var d: Dictionary = json.data
	var out := {}
	if d.has("preset"):
		out["tuning_preset"] = str(d["preset"])
	out["tuning"] = sanitize(d.get("tuning", d))
	return out
