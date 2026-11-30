## Beginner help state in user://settings.cfg [hints]: the First minutes
## checklist mode (auto = only in the player's first match, on, off), how
## many matches were started, the contextual hints already shown, and
## whether the Controls card was seen. Every call takes an optional file so
## tests use their own.
extends RefCounted

const Settings = preload("res://scripts/settings.gd")

const SECTION := "hints"
const MODES: Array[String] = ["auto", "on", "off"]
const MODE_LABELS: Array[String] = ["First match only", "Always", "Off"]


static func _cfg(file: String) -> ConfigFile:
	var cfg := ConfigFile.new()
	cfg.load(_path(file))
	return cfg


static func _path(file: String) -> String:
	return file if not file.is_empty() else Settings.path


static func get_value(key: String, fallback: Variant, file := "") -> Variant:
	return _cfg(file).get_value(SECTION, key, fallback)


static func set_value(key: String, v: Variant, file := "") -> void:
	var cfg := _cfg(file)
	cfg.set_value(SECTION, key, v)
	cfg.save(_path(file))


static func checklist_mode(file := "") -> String:
	var m := str(get_value("checklist", "auto", file))
	return m if MODES.has(m) else "auto"


## True when the checklist shows in a match that is the player's n-th
## (matches_played before this one).
static func checklist_on(file := "") -> bool:
	match checklist_mode(file):
		"on":
			return true
		"off":
			return false
	return int(get_value("matches_played", 0, file)) == 0


static func count_match(file := "") -> void:
	set_value("matches_played", int(get_value("matches_played", 0, file)) + 1, file)


static func was_shown(hint_id: String, file := "") -> bool:
	return (get_value("shown", [], file) as Array).has(hint_id)


static func mark_shown(hint_id: String, file := "") -> void:
	var shown: Array = get_value("shown", [], file)
	if not shown.has(hint_id):
		shown.append(hint_id)
		set_value("shown", shown, file)


## Options > Game: the checklist row (picker over MODES).
static func option_row(grid: GridContainer, style) -> OptionButton:
	var o := style.row(grid, "First minutes checklist", style.options(MODES, MODE_LABELS),
		"Opening goals with ticks and a gold ring on the button to press") as OptionButton
	o.name = "Checklist"
	o.select(MODES.find(checklist_mode()))
	o.item_selected.connect(func(i: int) -> void: set_value("checklist", MODES[i]))
	return o


## True for scripted test runs (scenario_driver.gd sets these): beginner
## popups would cover what the test clicks and count fake matches.
static func scripted() -> bool:
	var game: GDScript = load("res://scripts/game.gd")
	return bool(game.get("force_demo")) or not (game.get("test_args") as PackedStringArray).is_empty()


## Beginner help belongs in real matches only (not sandbox, tour or tests).
static func allowed(game: Node) -> bool:
	return game.world != null and not game.world.sandbox and game.tour_player == null and not scripted()
