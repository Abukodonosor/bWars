## Main menu (the project's start scene): a procedural night forest floor
## with parallax and fireflies (main_menu_backdrop.gd, _particles.gd), the
## gold BUG WARS title (_title.gd), a breathing bug head (_bug.gd) and a
## stack of animated buttons (_button.gd): PLAY (match setup), Watch Demo,
## Sandbox, Race Tech Map, Options, Quit; a bottom bar (_bottom_bar.gd) with
## a rotating tip, credits and version, sound hooks (_audio.gd). No modes or mods. Each opens a full screen with Back /
## Esc. Every match goes through the MatchLauncher autoload, which owns the
## settings the match scene reads (scripts/match_launcher.gd).
##
## Launched with match flags (godot --path client -- --map=...), it starts
## the match straight away, once per process.
extends Control

const Launcher = preload("res://scripts/match_launcher.gd")
const EDITOR_SCENE := "res://editor/editor_main.tscn"
const Style = preload("res://scripts/ui/menu_style.gd")
const Backdrop = preload("res://scripts/ui/main_menu_backdrop.gd")
const Particles = preload("res://scripts/ui/main_menu_particles.gd")
const Title = preload("res://scripts/ui/main_menu_title.gd")
const Bug = preload("res://scripts/ui/main_menu_bug.gd")
const MainButton = preload("res://scripts/ui/main_menu_button.gd")
const MenuAudio = preload("res://scripts/ui/main_menu_audio.gd")
const BottomBar = preload("res://scripts/ui/main_menu_bottom_bar.gd")
const Choices = preload("res://scripts/ui/menu_choices.gd")
const MatchSetup = preload("res://scripts/ui/match_setup.gd")
const OptionsPanel = preload("res://scripts/ui/options_panel.gd")
const DisplaySettings = preload("res://scripts/ui/display_settings.gd")
const TechMapScreen = preload("res://scripts/techmap/techmap_screen.gd")

const MIN_WINDOW := Vector2i(1280, 720)
const CREDITS := "A game by Energma  ·  every pixel procedural"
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
var backdrop: Control
var _sel := 0
var particles: Node2D
var audio: Node
var tip_label: Label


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
	backdrop = Backdrop.new()
	add_child(backdrop)
	particles = Particles.new()
	add_child(particles)
	var fit_particles := func() -> void: particles.fit(Rect2(Vector2.ZERO, size))
	resized.connect(fit_particles)
	fit_particles.call_deferred()
	audio = MenuAudio.new()
	add_child(audio)
	home = Control.new()
	home.name = "Home"
	home.set_anchors_preset(Control.PRESET_FULL_RECT)
	home.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(home)
	var bug := Bug.new()
	bug.name = "Bug"
	bug.anchor_left = 0.5
	bug.anchor_top = 0.06
	bug.anchor_right = 0.97
	bug.anchor_bottom = 0.84
	home.add_child(bug)
	var col := _column()
	col.add_child(Title.new())
	var tag := Style.text("Every soldier was a worker once.", true, 20)
	tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tag.add_theme_color_override("font_color", Color("d8bf8a"))
	tag.add_theme_constant_override("outline_size", 4)
	tag.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	col.add_child(tag)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 10)
	col.add_child(gap)
	var stack := VBoxContainer.new()
	stack.name = "Buttons"
	stack.add_theme_constant_override("separation", 8)
	stack.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	col.add_child(stack)
	play_button = _add(stack, MainButton.make("PLAY", "play", open_play,
		"Pick map, faction and opponent, then START", true, audio))
	play_button.name = "Play"
	_add(stack, MainButton.make("Watch Demo", "demo", func() -> void: _launch(PackedStringArray(["--tour"])),
		"A guided, hands-off tour of the game (Esc skips)", false, audio))
	_add(stack, MainButton.make("Sandbox", "sandbox", start_arena,
		"An arena with every unit, hero and building on tap", false, audio))
	_add(stack, MainButton.make("Race Tech Map", "tree", open_tech_map,
		"Every race's tree: what you can get and how (pick the race and species)", false, audio))
	_add(stack, MainButton.make("Options", "options", open_options, "Graphics, game, audio and controls", false, audio))
	_add(stack, MainButton.make("Quit", "quit", func() -> void: get_tree().quit(), "", false, audio))
	_select(0)
	var bar := BottomBar.new()
	bar.credits = CREDITS
	bar.version = version_text()
	bar.editor_pressed.connect(func() -> void: get_tree().change_scene_to_file(EDITOR_SCENE))
	home.add_child(bar)
	tip_label = bar.tip_label
	_fade_in()
	audio.music()


## Left column, vertically centred by two expanding spacers (shrinks to
## nothing on a short window instead of pushing the title off).
func _column() -> VBoxContainer:
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side: String in ["left", "top", "right", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, {"left": 56, "top": 20, "right": 24, "bottom": 64}[side])
	home.add_child(margin)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(row)
	var outer := VBoxContainer.new()
	outer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	outer.custom_minimum_size.x = 540
	outer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	outer.size_flags_stretch_ratio = 0.9
	row.add_child(outer)
	var right := Control.new()
	right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(right)
	outer.add_child(_spacer())
	var col := VBoxContainer.new()
	col.name = "Column"
	col.add_theme_constant_override("separation", 6)
	outer.add_child(col)
	outer.add_child(_spacer())
	return col


static func _spacer() -> Control:
	var c := Control.new()
	c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


func _add(stack: VBoxContainer, b: Button) -> Button:
	stack.add_child(b)
	var i := _stack.size()
	b.mouse_entered.connect(func() -> void: _select(i))
	_stack.append(b)
	return b


## Keyboard navigation of the stack: Up / Down move the selection (wrap
## around), Enter or Space presses it; the mouse moves it too.
func _select(i: int) -> void:
	_sel = posmod(i, _stack.size())
	for k in _stack.size():
		_stack[k].set_selected(k == _sel)


func _unhandled_key_input(e: InputEvent) -> void:
	if home == null or not home.visible or current != null or not (e is InputEventKey) or not e.pressed:
		return
	match (e as InputEventKey).keycode:
		KEY_UP:
			_select(_sel - 1)
		KEY_DOWN, KEY_TAB:
			_select(_sel + 1)
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
			_stack[_sel].pressed.emit()
		_:
			return
	get_viewport().set_input_as_handled()


## Black veil fading out, then the buttons appear one after another.
func _fade_in() -> void:
	var veil := ColorRect.new()
	veil.name = "FadeIn"
	veil.color = Color.BLACK
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(veil)
	var tw := create_tween()
	tw.tween_property(veil, "color:a", 0.0, 1.1).set_trans(Tween.TRANS_SINE)
	tw.tween_callback(veil.queue_free)
	for i in _stack.size():
		_stack[i].modulate.a = 0.0
		var bt := create_tween()
		bt.tween_interval(0.35 + 0.08 * i)
		bt.tween_property(_stack[i], "modulate:a", 1.0, 0.45)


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
	if not _stack.is_empty():
		_select(0)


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
