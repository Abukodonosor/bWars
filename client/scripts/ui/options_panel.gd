## Options: tabs Graphics (quality, render scale, vsync, window mode,
## resolution), Game (edge scrolling and its speed, mouse confinement,
## default game speed, tooltips, language), Audio (master, music, effects),
## Tuning (gameplay multipliers, tuning_tab.gd), Help (opt-in beginner
## help, beginner_settings.gd) and Controls (the hotkey table, read only). Game settings save as they
## change; Graphics and Audio save and take effect on Apply (audio previews
## live). Everything lives in user://settings.cfg, each owner rewriting only
## its own section.
extends Control

const Style = preload("res://scripts/ui/menu_style.gd")
const Settings = preload("res://scripts/settings.gd")
const RenderSettings = preload("res://scripts/render_settings.gd")
const DisplaySettings = preload("res://scripts/ui/display_settings.gd")
const GameSpeed = preload("res://sim/game_speed.gd")
const HelpPanel = preload("res://scripts/ui/help_panel.gd")

signal back_requested

## Languages with game text; only English ships so far ([game] language).
const LANGUAGES: Array[String] = ["en"]
const LANGUAGE_NAMES: Array[String] = ["English"]
const QUALITY_LABELS := {"auto": "Auto", "low": "Low", "med": "Medium", "high": "High", "ultra": "Ultra"}

var settings: RefCounted
## Pending Graphics / Audio values (DisplaySettings dict + "quality").
var pending := {}
var tabs: TabContainer
var edge_check: CheckButton
var edge_speed_slider: HSlider
var confine_check: CheckButton
var quality_pick: OptionButton
var speed_pick: OptionButton
var language_pick: OptionButton
var apply_button: Button


static func load_language(file: String = "") -> String:
	var cfg := ConfigFile.new()
	cfg.load(file if not file.is_empty() else Settings.path)
	var l := str(cfg.get_value("game", "language", "en"))
	return l if LANGUAGES.has(l) else "en"


static func save_language(lang: String, file: String = "") -> Error:
	var f := file if not file.is_empty() else Settings.path
	var cfg := ConfigFile.new()
	cfg.load(f)
	cfg.set_value("game", "language", lang if LANGUAGES.has(lang) else "en")
	return cfg.save(f)


func setup() -> void:
	name = "Options"
	settings = Settings.load_settings()
	pending = DisplaySettings.load_all()
	pending["quality"] = str(RenderSettings.load_settings()["quality"])
	var col := Style.screen(self, 900.0)
	col.add_child(Style.title("Options", 48))
	tabs = TabContainer.new()
	tabs.name = "Tabs"
	tabs.custom_minimum_size = Vector2(880, 450)
	col.add_child(tabs)
	_graphics_tab(_tab("Graphics"))
	_game_tab(_tab("Game"))
	_audio_tab(_tab("Audio"))
	preload("res://scripts/ui/tuning_tab.gd").add_to(tabs)
	preload("res://scripts/ui/beginner/beginner_settings.gd").add_tab(tabs, Style)
	_controls_tab()
	var bar := HBoxContainer.new()
	bar.add_child(Style.button("Back", func() -> void:
		DisplaySettings.apply_audio(DisplaySettings.load_all())   # drop an un-applied preview
		back_requested.emit()))
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(gap)
	var note := Style.text("Graphics and audio take effect on Apply.", true, 15)
	note.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	note.autowrap_mode = TextServer.AUTOWRAP_OFF
	bar.add_child(note)
	apply_button = Style.button("Apply", apply)
	bar.add_child(apply_button)
	col.add_child(bar)
	quality_pick.grab_focus.call_deferred()


func show_tab(title: String) -> void:
	for i in tabs.get_tab_count():
		if tabs.get_tab_title(i) == title:
			tabs.current_tab = i


func _tab(title: String) -> GridContainer:
	var m := MarginContainer.new()
	m.name = title
	m.add_theme_constant_override("margin_left", 8)
	m.add_theme_constant_override("margin_right", 8)
	tabs.add_child(m)
	var g := Style.grid()
	g.add_theme_constant_override("v_separation", 12)
	m.add_child(g)
	return g


func _pick(g: GridContainer, label: String, ids: Array, labels: Array, current: Variant, key: String, tip := "") -> OptionButton:
	var o := Style.row(g, label, Style.options(ids, labels), tip) as OptionButton
	o.select(maxi(0, ids.find(current)))
	o.item_selected.connect(func(i: int) -> void: pending[key] = ids[i])
	return o


func _graphics_tab(g: GridContainer) -> void:
	var q: Array = Array(RenderSettings.CHOICES)
	quality_pick = _pick(g, "Quality", q, q.map(func(c: String) -> String: return QUALITY_LABELS.get(c, c)),
		pending["quality"], "quality", "Auto picks a level for your GPU and adjusts it to keep 60 fps.")
	var scales: Array = Array(DisplaySettings.SCALES)
	_pick(g, "Render scale", scales, scales.map(func(s: float) -> String:
		return "From quality" if s <= 0.0 else "%d%%" % roundi(s * 100.0)), pending["render_scale"], "render_scale",
		"3D resolution as a share of the window; lower is faster.")
	var vs := Style.row(g, "VSync", CheckButton.new()) as CheckButton
	vs.button_pressed = bool(pending["vsync"])
	vs.toggled.connect(func(on: bool) -> void: pending["vsync"] = on)
	var modes: Array = Array(DisplaySettings.WINDOW_MODES)
	_pick(g, "Window mode", modes, Array(DisplaySettings.WINDOW_MODE_LABELS), pending["window_mode"], "window_mode",
		"Borderless fullscreen fills the monitor; windowed fits inside it.")
	var res: Array = Array(DisplaySettings.RESOLUTIONS)
	_pick(g, "Resolution", res, res.map(func(r: String) -> String: return "Fit screen" if r == "fit" else r.replace("x", " × ")),
		pending["resolution"], "resolution", "Window size in windowed mode.")


func _game_tab(g: GridContainer) -> void:
	edge_check = Style.row(g, "Edge scrolling", CheckButton.new(), "Move the mouse to a screen edge to scroll") as CheckButton
	edge_check.name = "EdgeScroll"
	edge_check.button_pressed = settings.edge_scroll
	edge_check.toggled.connect(func(on: bool) -> void:
		settings.edge_scroll = on
		edge_speed_slider.editable = on
		settings.save())
	edge_speed_slider = Style.row(g, "Edge scroll speed", HSlider.new()) as HSlider
	edge_speed_slider.name = "EdgeSpeed"
	edge_speed_slider.min_value = Settings.SPEED_MIN
	edge_speed_slider.max_value = Settings.SPEED_MAX
	edge_speed_slider.step = 0.05
	edge_speed_slider.value = settings.edge_speed
	edge_speed_slider.editable = settings.edge_scroll
	edge_speed_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	edge_speed_slider.value_changed.connect(func(v: float) -> void:
		settings.edge_speed = v
		settings.save())
	confine_check = Style.row(g, "Keep the mouse in the window", CheckButton.new(),
		"During a match the pointer cannot leave the window") as CheckButton
	confine_check.name = "ConfineMouse"
	confine_check.button_pressed = settings.confine_mouse
	confine_check.toggled.connect(func(on: bool) -> void:
		settings.confine_mouse = on
		settings.save())
	speed_pick = Style.row(g, "Game speed", Style.options(GameSpeed.NAMES,
		GameSpeed.NAMES.map(func(n: String) -> String: return n.capitalize())), "Default pace of a match") as OptionButton
	speed_pick.select(Settings.load_speed())
	speed_pick.item_selected.connect(func(i: int) -> void: Settings.save_speed(i))
	var tips := Style.row(g, "Tooltips", CheckButton.new(), "Show hover tooltips") as CheckButton
	tips.name = "Tooltips"
	tips.button_pressed = bool(pending["tooltips"])
	tips.toggled.connect(func(on: bool) -> void:
		pending["tooltips"] = on
		var s := DisplaySettings.load_all()
		s["tooltips"] = on
		DisplaySettings.save_all(s)
		ProjectSettings.set_setting("gui/timers/tooltip_delay_sec", 0.5 if on else 3600.0))
	language_pick = Style.row(g, "Language", Style.options(LANGUAGES, LANGUAGE_NAMES)) as OptionButton
	language_pick.select(maxi(0, LANGUAGES.find(load_language())))
	language_pick.item_selected.connect(func(i: int) -> void: save_language(LANGUAGES[i]))


func _audio_tab(g: GridContainer) -> void:
	for bus in DisplaySettings.BUSES:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		var s := HSlider.new()
		s.name = bus + "Volume"
		s.min_value = 0
		s.max_value = 100
		s.step = 1
		s.value = float(pending[bus])
		s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(s)
		var v := Style.text("%d%%" % int(s.value), true, 16)
		v.custom_minimum_size.x = 56
		row.add_child(v)
		s.value_changed.connect(func(x: float) -> void:
			pending[bus] = int(x)
			v.text = "%d%%" % int(x)
			DisplaySettings.apply_audio(pending))
		Style.row(g, bus, row)


func _controls_tab() -> void:
	var t := RichTextLabel.new()
	t.name = "Controls"
	t.bbcode_enabled = true
	t.text = HelpPanel.controls_bbcode()
	t.add_theme_font_size_override("normal_font_size", 16)
	t.add_theme_font_size_override("bold_font_size", 16)
	tabs.add_child(t)


## Saves Graphics and Audio and applies them now.
func apply() -> void:
	var r := RenderSettings.load_settings()
	r["quality"] = pending["quality"]
	RenderSettings.save_settings(r)
	DisplaySettings.save_all(pending)
	if is_inside_tree():
		DisplaySettings.apply(get_window(), pending)


func _unhandled_input(event: InputEvent) -> void:
	if visible and Style.is_back(event):
		back_requested.emit()
		get_viewport().set_input_as_handled()
