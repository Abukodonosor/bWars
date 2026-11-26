## Main menu (the project's start scene): the BUG WARS title over the forest
## backdrop and a centred stack: PLAY (match setup), Custom Games, Watch
## Demo, Sandbox, Mods, Options, Quit. Each opens a full screen with Back /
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
const MatchOptions = preload("res://scripts/ui/match_options.gd")
const MatchSetup = preload("res://scripts/ui/match_setup.gd")
const CustomGames = preload("res://scripts/ui/custom_games.gd")
const OptionsPanel = preload("res://scripts/ui/options_panel.gd")
const ModsScreen = preload("res://scripts/ui/mods_screen.gd")
const DisplaySettings = preload("res://scripts/ui/display_settings.gd")

const MIN_WINDOW := Vector2i(1280, 720)

## What the menus offer (menu_choices.gd): maps, factions, species, modes.
var choices: Dictionary = {}
var play_button: Button
var home: Control
## The open sub-screen (setup, custom games, options, mods) or null.
var current: Control
var _stack: Array[Button] = []


func _ready() -> void:
	# A match confines the pointer to the window; menus never do.
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if Launcher.boot_args_pending():
		get_tree().change_scene_to_file.call_deferred(Launcher.GAME_SCENE)
		return
	if is_inside_tree() and DisplayServer.get_name() != "headless":
		get_window().min_size = MIN_WINDOW
		DisplaySettings.apply(get_window())
	reload_choices()
	_build_home()


func reload_choices() -> void:
	choices = Choices.load_all()
	for e: String in choices["errors"]:
		push_warning("mods: %s" % e)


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
	play_button = _add(col, Style.button("PLAY", func() -> void: open_play(), true,
		"Classic Strategy against the bot: pick map, faction and opponent"))
	play_button.name = "Play"
	_add(col, Style.button("Custom Games", open_custom, false, "Combat Sim, Survival, Arena Duel, Gauntlet, mods' modes"))
	_add(col, Style.button("Watch Demo", func() -> void: _launch(PackedStringArray(["--tour"])), false,
		"A guided, hands-off tour of the game (Esc skips)"))
	_add(col, Style.button("Sandbox", start_arena, false, "An arena with every unit, hero and building on tap"))
	_add(col, Style.button("Mods", open_mods, false, "Enable mods and set their load order"))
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


func open_play(mode_id: String = MatchOptions.PRIMARY) -> void:
	var s := MatchSetup.new()
	_open(s)
	s.setup(choices, mode_id)
	s.settings_ready.connect(func(ms: RefCounted) -> void:
		Launcher.set_settings(ms, choices["modes"])
		_go())


func open_custom() -> void:
	var c := CustomGames.new()
	_open(c)
	c.setup(choices["modes"])
	c.play_requested.connect(func(id: String) -> void: open_play(id))


func open_options() -> void:
	var o := OptionsPanel.new()
	_open(o)
	o.setup()


func open_mods() -> void:
	var m := ModsScreen.new()
	_open(m)
	m.setup()
	m.closed.connect(func(changed: bool) -> void:
		current = null
		if changed:
			reload_choices()
		close_screen())


## Raw flags (Watch Demo, Sandbox, tests).
func _launch(args: PackedStringArray) -> void:
	Launcher.set_args(args)
	_go()


func _go() -> void:
	get_tree().change_scene_to_file(Launcher.GAME_SCENE)


## Sandbox: the demo arena, red ants vs spiders (docs/DEMO.md).
func start_arena() -> void:
	_launch(PackedStringArray(["--arena", "--you=red_ants", "--ai=spiders"]))
