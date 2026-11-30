## Beginner help switches in user://settings.cfg [hints], both OFF by
## default and opt-in in Options > Help: the small First minutes list (top
## left, never blocking) and the contextual hint toasts. Also which hints
## were already shown. Every call takes an optional file so tests use their own.
extends RefCounted

const Settings = preload("res://scripts/settings.gd")

const SECTION := "hints"


static func _path(file: String) -> String:
	return file if not file.is_empty() else Settings.path


static func get_value(key: String, fallback: Variant, file := "") -> Variant:
	var cfg := ConfigFile.new()
	cfg.load(_path(file))
	return cfg.get_value(SECTION, key, fallback)


static func set_value(key: String, v: Variant, file := "") -> void:
	var cfg := ConfigFile.new()
	cfg.load(_path(file))
	cfg.set_value(SECTION, key, v)
	cfg.save(_path(file))


static func checklist_on(file := "") -> bool:
	return get_value("checklist", false, file) == true


static func hints_on(file := "") -> bool:
	return get_value("toasts", false, file) == true


static func was_shown(hint_id: String, file := "") -> bool:
	return (get_value("shown", [], file) as Array).has(hint_id)


static func mark_shown(hint_id: String, file := "") -> void:
	var shown: Array = get_value("shown", [], file)
	if not shown.has(hint_id):
		shown.append(hint_id)
		set_value("shown", shown, file)


## Options > Help: the two opt-in switches.
static func add_tab(tabs: TabContainer, style) -> Control:
	var m := MarginContainer.new()
	m.name = "Help"
	m.add_theme_constant_override("margin_left", 8)
	tabs.add_child(m)
	var g: GridContainer = style.grid()
	g.add_theme_constant_override("v_separation", 12)
	m.add_child(g)
	for row: Array in [["checklist", "First minutes checklist", "A small list of opening goals at the top left that ticks itself"],
			["toasts", "Beginner hints", "Short tips as messages, each shown once (supply, idle workers, base upgrade...)"]]:
		var c := style.row(g, row[1], CheckButton.new(), row[2]) as CheckButton
		c.name = str(row[0]).capitalize()
		c.button_pressed = get_value(row[0], false) == true
		c.toggled.connect(func(on: bool) -> void: set_value(row[0], on))
	g.add_child(style.text("Keys: F12 in a match shows the ten keys to start with and every control.", true, 15))
	return m


## True for scripted test runs (scenario_driver.gd sets these).
static func scripted() -> bool:
	var game: GDScript = load("res://scripts/game.gd")
	return bool(game.get("force_demo")) or not (game.get("test_args") as PackedStringArray).is_empty()


## Beginner help belongs in real matches only (not sandbox, tour or tests).
static func allowed(game: Node) -> bool:
	return game.world != null and not game.world.sandbox and game.tour_player == null and not scripted()
