## Client side of the tuning layer (Agent BC's sim/tuning.gd, docs/TUNING.md):
## the multiplier keys, presets, slider ranges and labels for the Options
## tab, the lobby preset and the F6 panel. Reads sim/tuning.gd when it is
## there and falls back to a copy of its names until that merges.
##
## Contract with the sim (Rules fields): "tuning_preset" (classic | faster |
## brutal | epic | a data preset) and "tuning" ({key: multiplier}, applied
## over the preset). The Options tab saves only keys that differ from 1.0 in
## user://settings.cfg [tuning] overrides, so a lobby preset still shows
## through for every key the player did not touch.
extends RefCounted

const Settings = preload("res://scripts/settings.gd")
const SimContract = preload("res://scripts/sim_contract.gd")

const SIM_TUNING := "res://sim/tuning.gd"
const SECTION := "tuning"
const FALLBACK_KEYS: Array[String] = [
	"move_speed", "worker_speed", "flyer_speed", "projectile_speed",
	"unit_hp", "building_hp", "unit_damage", "ability_damage", "healing", "attack_speed",
	"build_time", "mutation_time", "training_time",
	"gather_rate", "resource_amounts", "income", "supply_cap",
	"hero_xp", "hero_damage", "vision_range", "unit_scale_visual", "game_speed"]
const FALLBACK_PRESETS := {
	"classic": {},
	"faster": {"move_speed": 1.3, "worker_speed": 1.3, "flyer_speed": 1.3, "build_time": 0.8},
	"brutal": {"unit_damage": 1.3, "ability_damage": 1.3, "hero_damage": 1.3, "unit_hp": 0.8, "building_hp": 0.8},
	"epic": {"unit_hp": 1.5, "building_hp": 1.5, "resource_amounts": 1.5}}
const PRESET_NAMES: Array[String] = ["classic", "faster", "brutal", "epic"]
const PRESET_TIPS := {"classic": "The game as designed: every multiplier at 1.0",
	"faster": "Quicker units and building: shorter matches",
	"brutal": "Harder hits, softer bodies: fights end fast",
	"epic": "Tougher units and buildings, richer resources: long matches"}
## Slider bounds (the sim accepts 0.1 .. 10; the UI keeps a sane range).
const MIN := 0.25
const MAX := 3.0
const STEP := 0.05
## [group, keys]: the Options tab and the F6 panel show them in this order.
const GROUPS := [["Speed", ["move_speed", "worker_speed", "flyer_speed", "projectile_speed", "attack_speed"]],
	["Combat", ["unit_hp", "building_hp", "unit_damage", "ability_damage", "healing", "hero_damage"]],
	["Time", ["build_time", "mutation_time", "training_time"]],
	["Economy", ["gather_rate", "resource_amounts", "income", "supply_cap"]],
	["Other", ["hero_xp", "vision_range", "unit_scale_visual", "game_speed"]]]
const LABELS := {"move_speed": "Unit speed", "worker_speed": "Worker speed", "flyer_speed": "Flyer speed",
	"projectile_speed": "Projectile speed", "unit_hp": "Unit health", "building_hp": "Building health",
	"unit_damage": "Unit damage", "ability_damage": "Ability damage", "healing": "Healing",
	"attack_speed": "Attack speed", "build_time": "Build time", "mutation_time": "Mutation time",
	"training_time": "Training time", "gather_rate": "Gather rate", "resource_amounts": "Resource amounts",
	"income": "Income", "supply_cap": "Supply cap", "hero_xp": "Hero XP", "hero_damage": "Hero damage",
	"vision_range": "Vision range", "unit_scale_visual": "Unit size (visual)", "game_speed": "Game speed"}


static func _sim() -> Script:
	return load(SIM_TUNING) if ResourceLoader.exists(SIM_TUNING) else null


## True once BC's tuning layer is in the sim (matches then honour the values).
static func sim_has_tuning() -> bool:
	return _sim() != null


static func keys() -> Array[String]:
	var s := _sim()
	if s != null and s.get_script_constant_map().has("KEYS"):
		var out: Array[String] = []
		out.assign(s.get_script_constant_map()["KEYS"])
		return out
	return FALLBACK_KEYS.duplicate()


static func label(key: String) -> String:
	return LABELS.get(key, key.capitalize())


## A preset's partial multiplier block ({} for classic and unknown names).
static func preset(name: String) -> Dictionary:
	var s := _sim()
	if s != null and SimContract.has_func("preset", s):
		return s.call("preset", name)
	return (FALLBACK_PRESETS.get(name, {}) as Dictionary).duplicate()


## Every key at its value for `preset_name` + `overrides`.
static func resolve(preset_name: String, overrides: Dictionary) -> Dictionary:
	var out := {}
	for k in keys():
		out[k] = 1.0
	out.merge(preset(preset_name), true)
	out.merge(sanitize(overrides), true)
	return out


## Known keys only, clamped to the slider range, rounded to the step.
static func sanitize(block: Variant) -> Dictionary:
	var out := {}
	if not block is Dictionary:
		return out
	for k in keys():
		var v: Variant = (block as Dictionary).get(k)
		if (v is int or v is float) and not is_nan(float(v)):
			out[k] = snappedf(clampf(float(v), MIN, MAX), 0.01)
	return out


## Only the keys that differ from 1.0 (what the Options tab saves).
static func non_default(values: Dictionary) -> Dictionary:
	var out := {}
	for k: String in sanitize(values):
		if not is_equal_approx(float(values[k]), 1.0):
			out[k] = snappedf(float(values[k]), 0.01)
	return out


static func load_overrides(file: String = "") -> Dictionary:
	var cfg := ConfigFile.new()
	cfg.load(file if not file.is_empty() else Settings.path)
	return sanitize(cfg.get_value(SECTION, "overrides", {}))


static func save_overrides(values: Dictionary, file: String = "") -> Error:
	var f := file if not file.is_empty() else Settings.path
	var cfg := ConfigFile.new()
	cfg.load(f)
	cfg.set_value(SECTION, "overrides", non_default(values))
	return cfg.save(f)


## The --rules fields for a match: {} when nothing is tuned.
static func rules_patch(preset_name: String, overrides: Dictionary) -> Dictionary:
	var out := {}
	if not preset_name.is_empty() and preset_name != "classic":
		out["tuning_preset"] = preset_name
	var o := non_default(overrides)
	if not o.is_empty():
		out["tuning"] = o
	return out
