## Match rules: the match setup's options (docs/OPTIONS.md), fixed for the
## whole match and part of the state hash, so a replay or lockstep peer with
## other options desyncs at once.
##
## The defaults are the classic game, the original Bug Wars match: fog of
## war on (Standard: shroud, explored areas remembered), no day/night, no raids, no loot, the faction start, destroy every
## building, the saved game speed. Match options override them.
extends RefCounted

const StateHash = preload("state_hash.gd")
const Tuning = preload("tuning.gd")

const FOG_MODES: Array[String] = ["normal", "explored", "off"]
const PRESSURE_LEVELS: Array[String] = ["off", "low", "normal", "high", "brutal"]
const SPEEDS: Array[String] = ["", "slow", "normal", "fast", "faster"]
## Win conditions (sim/win_conditions.gd); the last two are old names kept
## for saved options and the lobby (= base_loss_only, survive_n_minutes).
const WIN_KINDS: Array[String] = ["base_loss_or_all_buildings", "base_loss_only", "destroy_all_buildings",
	"survive_n_minutes", "destroy_main_base", "survive"]

## The classic game (canonical rules block, every field).
const DEFAULTS := {
	"game_speed": "",
	"fog": "normal",
	"day_night": false,
	"raids": "off",
	"heroes": true,
	"hero_max_level": 10,
	"hero_limit": 2,
	"loot": false,
	"start_resources_percent": 100,
	"win": "base_loss_or_all_buildings",
	"survive_minutes": 15,
	"baseless_seconds": 300,
	"allow_extra_main_bases": false,
	"allow_ally_attack": false,
	"tuning_preset": "classic",
	"tuning": {},
}

## "" = the player's saved speed (client only; the sim tick never changes).
var game_speed := ""
var fog := "normal"
var day_night := false
## Raid pressure (sim/raids.gd), one of PRESSURE_LEVELS.
var pressure := "off"
var heroes_allowed := true
var hero_max_level := 10
## Most heroes a player may own (stage 1: 2, the second needs base tier 2).
var hero_limit := 2
var loot := false
## Faction start resources, in percent.
var start_resources_pct := 100
## One of WIN_KINDS; survive_minutes is used by "survive".
var win := "base_loss_or_all_buildings"
var survive_minutes := 15
## Game seconds a player may stay without a main base (base_loss rules).
var baseless_seconds := 300
## A second T1 hall may be started while the player still has a main base.
var allow_extra_main_bases := false
## Force attack may target allies too (sim/force_attack.gd), not only your own.
var allow_ally_attack := false
## Tuning layer (sim/tuning.gd, docs/TUNING.md): a preset name and per-key
## overrides on top of it (sanitized multipliers).
var tuning_preset := "classic"
var tuning: Dictionary = {}

var _dict: Dictionary = {}


func _init() -> void:
	_set_from(DEFAULTS.duplicate(true))


## DEFAULTS with a (partial) rules block on top.
static func from_dict(block: Dictionary):
	var r = new()
	r.apply_overrides(block)
	return r


## Classic plus the match options (a partial rules block as JSON, the
## --rules launch flag). Bad JSON keeps Classic.
static func from_flag(json_text: String):
	var r = new()
	# JSON.parse (not parse_string): a bad --rules flag is user input, so it
	# falls back to Classic quietly instead of logging an engine error.
	var json := JSON.new()
	if not json_text.is_empty() and json.parse(json_text) == OK and json.data is Dictionary:
		r.apply_overrides(json.data)
	return r


func apply_overrides(patch: Dictionary) -> void:
	var d := _dict.duplicate(true)
	for k: String in patch:
		if DEFAULTS.has(k):
			d[k] = patch[k]
	_set_from(d)


## Canonical rules block (every field).
func to_dict() -> Dictionary:
	return _dict.duplicate(true)


## Fields that differ from `base` (what the options panel changed).
func diff_from(base) -> Dictionary:
	var out := {}
	var b: Dictionary = base.to_dict()
	for k: String in _dict:
		if not same(b.get(k), _dict[k]):
			out[k] = _dict[k]
	return out


## Equal values; JSON numbers are floats and UI numbers ints, so 5 == 5.0.
static func same(a: Variant, b: Variant) -> bool:
	if (a is int or a is float) and (b is int or b is float):
		return is_equal_approx(float(a), float(b))
	return typeof(a) == typeof(b) and a == b


func _set_from(d: Dictionary) -> void:
	game_speed = _pick(str(d["game_speed"]), SPEEDS, "")
	fog = _pick(str(d["fog"]), FOG_MODES, "normal")
	day_night = bool(d["day_night"])
	pressure = _pick(str(d["raids"]), PRESSURE_LEVELS, "normal")
	heroes_allowed = bool(d["heroes"])
	hero_max_level = clampi(int(d["hero_max_level"]), 1, 10)
	hero_limit = clampi(int(d["hero_limit"]), 0, 5)
	loot = bool(d["loot"])
	start_resources_pct = clampi(int(d["start_resources_percent"]), 0, 1000)
	win = _pick(str(d["win"]), WIN_KINDS, "base_loss_or_all_buildings")
	survive_minutes = clampi(int(d["survive_minutes"]), 1, 240)
	baseless_seconds = clampi(int(d["baseless_seconds"]), 0, 3600)
	allow_extra_main_bases = bool(d["allow_extra_main_bases"])
	allow_ally_attack = bool(d["allow_ally_attack"])
	tuning_preset = _preset_name(d["tuning_preset"])
	tuning = Tuning.sanitize(d["tuning"])
	d["tuning_preset"] = tuning_preset
	d["tuning"] = tuning
	d["game_speed"] = game_speed
	d["fog"] = fog
	d["raids"] = pressure
	d["win"] = win
	_dict = d


## A short lowercase id (built-in or data/tuning.json preset), else classic.
static func _preset_name(v: Variant) -> String:
	var n := str(v).to_lower()
	if n.is_empty() or n.length() > 32 or not n.is_valid_ascii_identifier():
		return "classic"
	return n


static func _pick(v: String, allowed: Array[String], fallback: String) -> String:
	return v if allowed.has(v) else fallback


# --- What the sim reads ---

func raids_enabled() -> bool:
	return pressure != "off"


## Day/night clock settings for World.configure_day_night: the data's
## settings unchanged (no data = no clock), or the clock off.
func day_night_settings(base: Dictionary) -> Dictionary:
	return base.duplicate() if day_night else {"enabled": false}


## A faction "start" block ({resources, buildings, units}) with the start
## resources scaled by start_resources_pct.
func start_block(start: Dictionary) -> Dictionary:
	var out := start.duplicate(true)
	if start_resources_pct != 100:
		var res := {}
		var src: Variant = start.get("resources", {})
		if src is Dictionary:
			for k: String in src:
				res[k] = int(src[k]) * start_resources_pct / 100
		out["resources"] = res
	return out


## "Destroy every enemy building", "Survive 15 minutes", ...
func win_text() -> String:
	var lost := "Keep a main base: %s without one loses" % _duration(baseless_seconds)
	match win:
		"base_loss_or_all_buildings":
			return lost + ", and so does losing every building"
		"base_loss_only", "destroy_main_base":
			return lost
		"survive_n_minutes", "survive":
			return "Survive %d minute%s" % [survive_minutes, "s" if survive_minutes != 1 else ""]
	return "Destroy every enemy building"


static func _duration(seconds: int) -> String:
	if seconds % 60 == 0 and seconds > 0:
		return "%d minute%s" % [seconds / 60, "s" if seconds != 60 else ""]
	return "%d seconds" % seconds


## Every tuning multiplier this match uses (file defaults, preset, overrides).
func tuning_values(file: Dictionary = {}) -> Dictionary:
	return Tuning.resolve(tuning_preset, tuning, file)


## Canonical JSON with sorted keys. Classic tuning is left out so matches
## without tuning hash exactly as before the tuning layer existed; any other
## tuning (preset or override) is part of the hash.
func hash_into(h: StateHash) -> void:
	var d := _dict
	if tuning_preset == "classic" and tuning.is_empty():
		d = _dict.duplicate()
		d.erase("tuning_preset")
		d.erase("tuning")
	h.add_str(JSON.stringify(d, "", true))
