## Main menu Options: graphics quality, default game speed, edge scrolling
## and its speed, mouse confinement, default fog of war and language. Every
## change is saved to user://settings.cfg at once (each owner rewrites only
## its own section).
extends Control

const Style = preload("res://scripts/ui/menu_style.gd")
const Settings = preload("res://scripts/settings.gd")
const RenderSettings = preload("res://scripts/render_settings.gd")
const GameSpeed = preload("res://sim/game_speed.gd")
const FogSettings = preload("res://scripts/fog/fog_settings.gd")

signal back_requested

## Languages with game text; only English ships so far ([game] language).
const LANGUAGES: Array[String] = ["en"]
const LANGUAGE_NAMES: Array[String] = ["English"]

var settings: RefCounted
var edge_check: CheckButton
var edge_speed_slider: HSlider
var confine_check: CheckButton
var quality_pick: OptionButton
var speed_pick: OptionButton
var fog_pick: OptionButton
var language_pick: OptionButton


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
	var col := Style.screen(self, 760.0)
	col.add_child(Style.title("Options", 48))
	var box := Style.panel(col, 640.0)
	var g := Style.grid()
	box.add_child(g)
	var gfx := RenderSettings.load_settings()
	quality_pick = Style.row(g, "Graphics quality", Style.options(RenderSettings.CHOICES,
		RenderSettings.CHOICES.map(func(c: String) -> String: return c.capitalize())),
		"Auto picks a level for your GPU and adjusts it to keep 60 fps.") as OptionButton
	quality_pick.select(maxi(0, RenderSettings.CHOICES.find(str(gfx["quality"]))))
	quality_pick.item_selected.connect(func(i: int) -> void:
		var s := RenderSettings.load_settings()
		s["quality"] = RenderSettings.CHOICES[i]
		RenderSettings.save_settings(s))
	speed_pick = Style.row(g, "Game speed", Style.options(GameSpeed.NAMES,
		GameSpeed.NAMES.map(func(n: String) -> String: return n.capitalize()))) as OptionButton
	speed_pick.select(Settings.load_speed())
	speed_pick.item_selected.connect(func(i: int) -> void: Settings.save_speed(i))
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
	var fog := FogSettings.load_fog()
	fog_pick = Style.row(g, "Default fog of war", Style.options(FogSettings.MODES, FogSettings.MODE_LABELS),
		"Starting value of the Fog of war option in match setup") as OptionButton
	fog_pick.select(maxi(0, FogSettings.MODES.find(fog.mode)))
	fog_pick.item_selected.connect(func(i: int) -> void:
		var f := FogSettings.load_fog()
		f.mode = FogSettings.MODES[i]
		f.save())
	language_pick = Style.row(g, "Language", Style.options(LANGUAGES, LANGUAGE_NAMES)) as OptionButton
	language_pick.select(maxi(0, LANGUAGES.find(load_language())))
	language_pick.item_selected.connect(func(i: int) -> void: save_language(LANGUAGES[i]))
	var buttons := Style.button_row(col)
	var back := Style.button("Back", func() -> void: back_requested.emit())
	buttons.add_child(back)
	quality_pick.grab_focus.call_deferred()


func _unhandled_input(event: InputEvent) -> void:
	if visible and event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		back_requested.emit()
		get_viewport().set_input_as_handled()
