## Main menu (the project's start scene): a centred column with the title,
## a big PLAY button (Classic Strategy, the real game, every system on) and
## rows of secondary buttons: Custom Games, Demo / Sandbox, Watch demo, Mods,
## Options, Help, Map editor, Quit. Modes and mods are opt-in only. Each opens a full screen with Back / Esc.
## START in match setup hands launch flags to the match scene (game.gd), so
## a menu start and a command-line or editor start run the same code.
##
## Launched with match flags (godot --path client -- --map=...), it skips
## itself and starts the match straight away.
extends Control

const GAME_SCENE := "res://scenes/main.tscn"
const EDITOR_SCENE := "res://editor/editor_main.tscn"
const GameScript = preload("res://scripts/game.gd")
const Style = preload("res://scripts/ui/menu_style.gd")
const Choices = preload("res://scripts/ui/menu_choices.gd")
const MatchOptions = preload("res://scripts/ui/match_options.gd")
const MatchSetup = preload("res://scripts/ui/match_setup.gd")
const CustomGames = preload("res://scripts/ui/custom_games.gd")
const OptionsPanel = preload("res://scripts/ui/options_panel.gd")
const ModsScreen = preload("res://scripts/ui/mods_screen.gd")
const HelpPanel = preload("res://scripts/ui/help_panel.gd")

## What the menus offer (menu_choices.gd): maps, factions, species, modes.
var choices: Dictionary = {}
var play_button: Button
var home: Control
## The open sub-screen (setup, custom games, options, mods, help) or null.
var current: Control


func _ready() -> void:
	# A match confines the pointer to the window; menus never do.
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var args := OS.get_cmdline_user_args()
	if Array(args).any(func(a: String) -> bool: return a.begins_with("--map") or a in ["--demo", "--arena", "--tour"]):
		GameScript.launch_args = args
		get_tree().change_scene_to_file.call_deferred(GAME_SCENE)
		return
	reload_choices()
	_build_home()


func reload_choices() -> void:
	choices = Choices.load_all()
	for e: String in choices["errors"]:
		push_warning("mods: %s" % e)


func _build_home() -> void:
	home = Control.new()
	home.name = "Home"
	add_child(home)
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var col := Style.screen(home, 900.0)
	col.add_child(Style.title("BUG WARS"))
	col.add_child(Style.text("Every soldier was a worker once.", true))
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 24)
	col.add_child(gap)
	play_button = Style.button("PLAY", open_play, true,
		"Classic Strategy: the normal game against the bot")
	play_button.name = "Play"
	col.add_child(play_button)
	var sub := Style.text("Classic Strategy vs a bot. Change any option in match setup.", true, 16)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(sub)
	var row1 := Style.button_row(col)
	row1.add_child(Style.button("Custom Games", open_custom, false, "Combat Sim, Survival, Arena Duel, Gauntlet, mods"))
	row1.add_child(Style.button("Demo / Sandbox", start_arena, false, "An arena with every unit, hero and building on tap"))
	row1.add_child(Style.button("Watch demo", func() -> void: _launch(PackedStringArray(["--tour"])), false,
		"A guided, hands-off tour of the game (Esc skips)"))
	row1.add_child(Style.button("Mods", open_mods))
	var row2 := Style.button_row(col)
	row2.add_child(Style.button("Options", open_options))
	row2.add_child(Style.button("Help", open_help, false, "Controls and keys (F12 in a match)"))
	row2.add_child(Style.button("Map editor", func() -> void: get_tree().change_scene_to_file(EDITOR_SCENE)))
	row2.add_child(Style.button("Quit", func() -> void: get_tree().quit()))
	play_button.grab_focus.call_deferred()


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
	play_button.grab_focus.call_deferred()


func open_play(mode_id: String = MatchOptions.PRIMARY) -> void:
	var s := MatchSetup.new()
	_open(s)
	s.setup(choices, mode_id)
	s.start_requested.connect(_launch)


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


func open_help() -> void:
	var h := Control.new()
	h.name = "Help"
	h.add_user_signal("back_requested")
	var col := Style.screen(h, 900.0)
	col.add_child(Style.title("Help", 48))
	var box := Style.panel(col, 800.0)
	var t := RichTextLabel.new()
	t.bbcode_enabled = true
	t.text = HelpPanel.controls_bbcode()
	t.custom_minimum_size = Vector2(760, 420)
	box.add_child(t)
	var back := Style.button("Back", close_screen)
	Style.button_row(col).add_child(back)
	_open(h)
	back.grab_focus.call_deferred()


func _launch(args: PackedStringArray) -> void:
	GameScript.launch_args = args
	get_tree().change_scene_to_file(GAME_SCENE)


## Demo / Sandbox: the demo arena, red ants vs spiders (docs/DEMO.md).
func start_arena() -> void:
	_launch(PackedStringArray(["--arena", "--you=red_ants", "--ai=spiders"]))


func _unhandled_input(event: InputEvent) -> void:
	if current != null and event is InputEventKey and event.pressed and not event.echo \
			and event.keycode == KEY_ESCAPE and current.name == "Help":
		close_screen()
		get_viewport().set_input_as_handled()
