## Match options logic (no Controls): the toggles of the match setup's
## Options panel as {id: value}, turned into launch flags over Classic
## (sim/rules.gd, docs/OPTIONS.md). MatchSettings.options holds these values.
## Tested headless in client/tests/test_match_options.gd.
extends RefCounted

const Rules = preload("res://sim/rules.gd")
const Settings = preload("res://scripts/settings.gd")
const TuningView = preload("res://scripts/tuning_view.gd")

const SECTION := "match"

## [id, label, kind, choices or [min, max, step], tooltip, rules key]
const OPTIONS := [
	["speed", "Game speed", "enum", ["", "slow", "normal", "fast", "faster"], "Default = your saved speed.", "game_speed"],
	["day_night", "Day and night", "bool", [], "Bugs fight differently by day and by night.", "day_night"],
	["raids", "Raids and neutral pressure", "enum", ["off", "low", "normal", "high"], "Neutral bugs raid your bases.", "raids"],
	["heroes", "Heroes", "bool", [], "Hero leaders with levels and abilities.", "heroes"],
	["hero_level", "Hero max level", "int", [1, 10, 1], "", "hero_max_level"],
	["loot", "Loot pickups", "bool", [], "Creeps drop pickups.", "loot"],
	["resources", "Starting resources (%)", "int", [25, 400, 25], "Of the faction's normal start.", "start_resources_percent"],
	["win", "Win condition", "enum", ["destroy_all_buildings", "destroy_main_base", "survive"], "", "win"],
	["survive_minutes", "Survive (minutes)", "int", [5, 60, 5], "Used by the Survive win condition.", "survive_minutes"],
	["tuning", "Tuning preset", "enum", TuningView.PRESET_NAMES, "Classic as designed, Faster, Brutal or Epic "
		+ "(Options > Tuning fine-tunes on top).", "tuning_preset"],
]
## Values of rules keys a Rules without them (older sim) still needs.
const FALLBACK := {"tuning_preset": "classic"}
const LABELS := {"": "Default", "normal": "Normal", "explored": "Explored only", "off": "Off", "low": "Low",
	"high": "High", "slow": "Slow", "fast": "Fast", "faster": "Faster",
	"destroy_all_buildings": "Destroy all buildings", "destroy_main_base": "Destroy the main base",
	"survive": "Survive N minutes", "classic": "Classic", "brutal": "Brutal", "epic": "Epic"}


static func option(id: String) -> Array:
	for o: Array in OPTIONS:
		if o[0] == id:
			return o
	return []


static func label_of(value: String) -> String:
	return LABELS.get(value, value.capitalize())


## Option values of Classic (the original game).
static func defaults() -> Dictionary:
	var d: Dictionary = Rules.new().to_dict()
	var out := {}
	for o: Array in OPTIONS:
		out[o[0]] = d.get(o[5], FALLBACK.get(o[5]))
	return out


## The partial rules block for `values`: only what differs from Classic.
static func to_rules(values: Dictionary) -> Dictionary:
	var base := defaults()
	var out := {}
	for o: Array in OPTIONS:
		var id: String = o[0]
		if values.has(id) and not Rules.same(base[id], values[id]):
			out[o[5]] = values[id]
	return out


## Launch flags for game.gd: --fog always (fog of war is always on in a
## normal game, user decision; not a match option), --rules when an option differs, --speed when one is picked.
static func flags(values: Dictionary) -> PackedStringArray:
	var patch := to_rules(values)
	var tuned := TuningView.rules_patch("", TuningView.load_overrides())
	if tuned.has("tuning"):
		patch["tuning"] = tuned["tuning"]
	var r = Rules.new()
	r.apply_overrides(patch)
	var out := PackedStringArray(["--fog=%s" % r.fog])
	if not patch.is_empty():
		out.append("--rules=%s" % JSON.stringify(patch, "", true))
	if not r.game_speed.is_empty():
		out.append("--speed=%s" % r.game_speed)
	return out


## Saved [match] values (only those that differ from Classic).
static func load_saved(file: String = "") -> Dictionary:
	var cfg := ConfigFile.new()
	cfg.load(file if not file.is_empty() else Settings.path)
	var v: Variant = cfg.get_value(SECTION, "values", {})
	return v if v is Dictionary else {}


static func save(values: Dictionary, file: String = "") -> Error:
	var f := file if not file.is_empty() else Settings.path
	var cfg := ConfigFile.new()
	cfg.load(f)
	var keep := {}
	var base := defaults()
	for k: String in values:
		if base.has(k) and not Rules.same(base[k], values[k]):
			keep[k] = values[k]
	cfg.set_value(SECTION, "values", keep)
	return cfg.save(f)
