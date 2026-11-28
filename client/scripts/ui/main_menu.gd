## Main menu (the project's start scene): the BUG WARS title over the forest
## backdrop and a centred stack: PLAY (match setup), Watch Demo, Sandbox,
## Race Tech Map, Options, Quit. No modes or mods. Each opens a full screen with Back /
## Esc. Every match goes through the MatchLauncher autoload, which owns the
## settings the match scene reads (scripts/match_launcher.gd).
##
## Launched with match flags (godot --path client -- --map=...), it starts
## the match straight away, once per process.
extends Control

const Launcher = preload("res://scripts/match_launcher.gd")
const EDITOR_SCENE := "res://editor/editor_main.tscn"
const Style = preload("res://scripts/ui/menu_style.gd")
const Background = preload("res://scripts/ui/menu_background.gd")
const Choices = preload("res://scripts/ui/menu_choices.gd")
const MatchSetup = preload("res://scripts/ui/match_setup.gd")
const OptionsPanel = preload("res://scripts/ui/options_panel.gd")
const DisplaySettings = preload("res://scripts/ui/display_settings.gd")
const TechMapScreen = preload("res://scripts/techmap/techmap_screen.gd")

const MIN_WINDOW := Vector2i(1280, 720)
## The lobby screen PLAY prefers (feat/lobby); loaded by path so this file
## parses before it merges.
const LOBBY_SCREEN := "res://scripts/ui/lobby/lobby_screen.gd"

## What the menus offer (menu_choices.gd): maps, factions, species.
var choices: Dictionary = {}
var play_button: Button
var home: Control
## The open sub-screen (match setup, options) or null.
var current: Control
var _stack: Array[Button] = []


func _ready() -> void:
	# A match confines the pointer to the window; menus never do.
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	# Window first, also for a direct match launch: it must fit the monitor.
	if is_inside_tree() and DisplayServer.get_name() != "headless":
		# Never a minimum larger than a small laptop screen allows.
		var fit := DisplaySettings.windowed_size("fit", DisplayServer.screen_get_usable_rect(get_window().current_screen).size)
		get_window().min_size = Vector2i(mini(MIN_WINDOW.x, fit.x), mini(MIN_WINDOW.y, fit.y))
		DisplaySettings.apply(get_window())
	if Launcher.boot_args_pending():
		get_tree().change_scene_to_file.call_deferred(Launcher.GAME_SCENE)
		return
	reload_choices()
	_build_home()


func reload_choices() -> void:
	choices = Choices.load_all()
	for e: String in choices["errors"]:
		push_warning("menu data: %s" % e)


func _build_home() -> void:
	theme = Style.menu_theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(Background.new())
	home = Control.new()
	home.name = "Home"
	add_child(home)
	var col := Style.screen(home, 560.0, false)
	home.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_theme_constant_override("separation", 10)
	col.add_child(Style.title("BUG WARS", 96))
	var tag := Style.text("Every soldier was a worker once.", true, 20)
	tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(tag)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 18)
	col.add_child(gap)
	play_button = _add(col, Style.button("PLAY", open_play, true,
		"Pick map, faction and opponent, then START"))
	play_button.name = "Play"
	_add(col, Style.button("Watch Demo", func() -> void: _launch(PackedStringArray(["--tour"])), false,
		"A guided, hands-off tour of the game (Esc skips)"))
	_add(col, Style.button("Sandbox", start_arena, false, "An arena with every unit, hero and building on tap"))
	_add(col, Style.button("Race Tech Map", open_tech_map, false,
		"Every race's tree: what you can get and how (pick the race and species)"))
	_add(col, Style.button("Options", open_options, false, "Graphics, game, audio and controls"))
	_add(col, Style.button("Quit", func() -> void: get_tree().quit()))
	_link_focus()
	_corner_labels()
	play_button.grab_focus.call_deferred()


func _add(col: VBoxContainer, b: Button) -> Button:
	if b.text != "PLAY":
		b.custom_minimum_size = Vector2(320, 50)
	col.add_child(b)
	_stack.append(b)
	return b


## Up / Down wrap around the stack.
func _link_focus() -> void:
	for i in _stack.size():
		var b := _stack[i]
		b.focus_neighbor_top = b.get_path_to(_stack[(i - 1 + _stack.size()) % _stack.size()])
		b.focus_neighbor_bottom = b.get_path_to(_stack[(i + 1) % _stack.size()])
		b.focus_neighbor_left = NodePath(".")
		b.focus_neighbor_right = NodePath(".")


## Version bottom-right, map editor link bottom-left.
func _corner_labels() -> void:
	var v := Style.text(version_text(), true, 15)
	v.autowrap_mode = TextServer.AUTOWRAP_OFF
	v.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 16)
	v.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	v.grow_vertical = Control.GROW_DIRECTION_BEGIN
	home.add_child(v)
	var ed := Button.new()
	ed.name = "MapEditor"
	ed.text = "Map editor"
	ed.flat = true
	ed.add_theme_font_size_override("font_size", 15)
	ed.pressed.connect(func() -> void: get_tree().change_scene_to_file(EDITOR_SCENE))
	ed.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 12)
	ed.grow_vertical = Control.GROW_DIRECTION_BEGIN
	home.add_child(ed)


static func version_text() -> String:
	var v := str(ProjectSettings.get_setting("application/config/version", ""))
	return ("v" + v if not v.is_empty() else "dev build") + "  ·  Godot " + Engine.get_version_info()["string"]


func _open(screen: Control) -> void:
	close_screen()
	home.visible = false
	current = screen
	add_child(screen)
	if screen.has_signal("back_requested"):
		screen.back_requested.connect(close_screen)


func close_screen() -> void:
	if current != null:
		current.queue_free()
		current = null
	home.visible = true
	if play_button != null:
		play_button.grab_focus.call_deferred()


## PLAY: Agent AJ's Warcraft-style lobby (feat/lobby) once it exists, else
## the built-in match setup. Both follow one contract: a Control with
## setup(choices), signal settings_ready(MatchSettings) and back_requested.
func open_play() -> void:
	var s: Control = load(LOBBY_SCREEN).new() if ResourceLoader.exists(LOBBY_SCREEN) else MatchSetup.new()
	_open(s)
	s.setup(choices)
	s.settings_ready.connect(func(ms: RefCounted) -> void:
		Launcher.set_settings(ms)
		_go())


func open_tech_map() -> void:
	_open(TechMapScreen.new())


func open_options() -> void:
	var o := OptionsPanel.new()
	_open(o)
	o.setup()


## Raw flags (Watch Demo, Sandbox, tests).
func _launch(args: PackedStringArray) -> void:
	Launcher.set_args(args)
	_go()


func _go() -> void:
	get_tree().change_scene_to_file(Launcher.GAME_SCENE)


## Sandbox: the demo arena, red ants vs spiders (docs/DEMO.md).
func start_arena() -> void:
	_launch(PackedStringArray(["--arena", "--you=red_ants", "--ai=spiders"]))
