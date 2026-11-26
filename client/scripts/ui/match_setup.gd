## Match setup (PLAY, or a custom game): a centred two-column card. Left:
## the map list with a drawn minimap (map_picker.gd). Right: your faction
## (side_picker.gd), the opponent (opponent_setup.gd) and the "Game options"
## foldout (match_options_panel.gd, an overlay). Back sits bottom-left and
## a big START bottom-centre; everything fits 1280x720 without scrolling.
##
## Every widget writes into one MatchSettings (match_settings.gd); START
## emits it and the main menu hands it to the MatchLauncher autoload. The
## last setup is remembered in user://settings.cfg [match] setup.
extends Control

const Style = preload("res://scripts/ui/menu_style.gd")
const Choices = preload("res://scripts/ui/menu_choices.gd")
const MatchOptions = preload("res://scripts/ui/match_options.gd")
const MatchSettings = preload("res://scripts/ui/match_settings.gd")
const Settings = preload("res://scripts/settings.gd")
const OptionsPanel = preload("res://scripts/ui/match_options_panel.gd")
const OpponentSetup = preload("res://scripts/ui/opponent_setup.gd")
const MapPicker = preload("res://scripts/ui/map_picker.gd")
const SidePicker = preload("res://scripts/ui/side_picker.gd")
const Rules = preload("res://sim/rules.gd")

signal settings_ready(settings: RefCounted)
signal back_requested

var choices: Dictionary = {}
var sides: Array[Dictionary] = []
var map_picker: MapPicker
var side_picker: SidePicker
var opponent: OpponentSetup
var options: OptionsPanel
var options_summary: Label
var start_button: Button


func setup(menu_choices: Dictionary, mode_id: String = MatchOptions.PRIMARY) -> void:
	choices = menu_choices
	name = "MatchSetup"
	sides = Choices.sides(choices)
	var last := load_last()
	var col := Style.screen(self, 1180.0)
	col.add_child(Style.title("Match setup", 48))
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 18)
	col.add_child(cols)
	map_picker = MapPicker.new()
	Style.panel(cols, 430.0).add_child(map_picker)
	var right := Style.panel(cols, 620.0)
	right.add_theme_constant_override("separation", 14)
	side_picker = SidePicker.new()
	right.add_child(side_picker)
	side_picker.setup(sides, str(last.get("you", "red_ants")))
	opponent = OpponentSetup.new()
	right.add_child(opponent)
	opponent.setup(sides, str(last.get("ai", "spiders")))
	_restore_opponent(last)
	right.add_child(_options_row())
	options = OptionsPanel.new()
	var saved := MatchOptions.load_saved()
	options.setup(choices["modes"], mode_id, saved["values"] if saved["mode"] == mode_id else {})
	options.changed.connect(_refilter)
	col.add_child(_bottom_bar())
	add_child(options)
	_refilter(str(last.get("map_id", "")))
	start_button.grab_focus.call_deferred()


func _options_row() -> Control:
	var box := VBoxContainer.new()
	box.add_child(Style.heading("Game options"))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	box.add_child(row)
	var open := Style.button("Change...", func() -> void: options.open(), false,
		"Speed, fog, day and night, raids, heroes, loot, starting resources, win condition")
	open.name = "ToggleOptions"
	row.add_child(open)
	options_summary = Style.text("", true, 15)
	options_summary.name = "OptionsSummary"
	options_summary.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	options_summary.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(options_summary)
	return box


## Back bottom-left, START centred.
func _bottom_bar() -> Control:
	var bar := HBoxContainer.new()
	bar.name = "Bottom"
	var back := Style.button("Back", func() -> void: back_requested.emit())
	bar.add_child(back)
	var l := Control.new()
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(l)
	start_button = Style.button("START", start, true, "Start the match (Enter)")
	start_button.name = "Start"
	bar.add_child(start_button)
	var r := Control.new()
	r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(r)
	var pad := Control.new()
	pad.custom_minimum_size = back.custom_minimum_size
	bar.add_child(pad)
	return bar


func _restore_opponent(last: Dictionary) -> void:
	opponent.opponent_pick.select(maxi(0, OpponentSetup.OPPONENTS.find(str(last.get("opponent", "bot")))))
	var d := opponent.difficulty_ids.find(str(last.get("difficulty", OpponentSetup.DEFAULT_DIFFICULTY)))
	if d >= 0:
		opponent.difficulty_pick.select(d)
	var p := opponent.personality_ids.find(str(last.get("personality", "")))
	if p >= 0:
		opponent.personality_pick.select(p)
	opponent._changed()


## Maps and sides the current rules allow.
func _refilter(prefer_map: String = "") -> void:
	var rules = Rules.from_mode(options.mode, options.overrides())
	map_picker.set_maps(MatchOptions.filter_maps(choices["maps"], rules), prefer_map)
	var allowed: Array = MatchOptions.filter_sides(sides, rules).map(func(s: Dictionary) -> String: return s["value"])
	side_picker.set_allowed(allowed)
	options_summary.text = options.summary()
	start_button.disabled = map_picker.selected().is_empty() or sides.is_empty()


## The one settings object every widget feeds.
func settings() -> RefCounted:
	var s := MatchSettings.new()
	var m := map_picker.selected()
	s.map_path = str(m.get("path", ""))
	s.map_name = str(m.get("label", ""))
	s.you = side_picker.value()
	s.ai = opponent.enemy()
	s.opponent = opponent.opponent()
	s.difficulty = opponent.difficulty()
	s.personality = opponent.personality()
	s.mode_id = options.mode_id()
	s.options = options.changed_values()
	return s


## The flags START passes to the match (game.gd documents them).
func match_args() -> PackedStringArray:
	return settings().to_args(choices["modes"])


func start() -> void:
	if start_button.disabled:
		return
	var s := settings()
	MatchOptions.save(s.mode_id, s.options)
	save_last(s, str(map_picker.selected().get("id", "")))
	settings_ready.emit(s)


static func load_last() -> Dictionary:
	var cfg := ConfigFile.new()
	cfg.load(Settings.path)
	var v: Variant = cfg.get_value(MatchOptions.SECTION, "setup", {})
	return v if v is Dictionary else {}


static func save_last(s: RefCounted, map_id: String) -> void:
	var cfg := ConfigFile.new()
	cfg.load(Settings.path)
	var d: Dictionary = s.to_dict()
	d["map_id"] = map_id
	cfg.set_value(MatchOptions.SECTION, "setup", d)
	cfg.save(Settings.path)


func _unhandled_input(event: InputEvent) -> void:
	if not visible or options.visible or not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.keycode == KEY_ESCAPE:
		back_requested.emit()
		get_viewport().set_input_as_handled()
	elif event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER:
		start()
		get_viewport().set_input_as_handled()
