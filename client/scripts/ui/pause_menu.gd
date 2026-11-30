## In-match pause menu (Esc): dims the game, pauses the tree and offers
## Resume, Options, Help (the F12 panel), Restart, Quit to menu and Quit
## game. Runs while paused (PROCESS_MODE_ALWAYS); Esc again resumes.
## game.gd opens it when Esc has nothing else to cancel.
extends Control

const Style = preload("res://scripts/ui/menu_style.gd")
const OptionsPanel = preload("res://scripts/ui/options_panel.gd")
const Launcher = preload("res://scripts/match_launcher.gd")
const PauseConfirm = preload("res://scripts/ui/pause_confirm.gd")

## Emitted on open and close, so the game can free or confine the mouse.
signal toggled(open: bool)
## Help asks the game to open its F12 panel (after this menu closes).
signal help_requested
## Surrender was confirmed (match_end.gd ends the match as a defeat).
signal surrender_requested

var _box: VBoxContainer
var _resume: Button
var _options: Control
var _was_paused := false
var _confirm: Control


func _ready() -> void:
	name = "PauseMenu"
	process_mode = Node.PROCESS_MODE_ALWAYS
	theme = Style.menu_theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.65)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var holder := VBoxContainer.new()
	center.add_child(holder)
	_box = Style.panel(holder, 380.0)
	_box.add_theme_constant_override("separation", 10)
	_box.add_child(Style.title("Paused", 44))
	_resume = _item("Resume", close)
	_item("Options", _open_options)
	_item("Help", func() -> void:
		close()
		help_requested.emit())
	_item("Restart", func() -> void: _leave(Launcher.GAME_SCENE))
	_item("Surrender", func() -> void: _confirm.visible = true)
	_confirm = PauseConfirm.build(_box, "Surrender this match? It counts as a defeat.", "Surrender",
		func() -> void:
			close()
			surrender_requested.emit())
	_item("Quit to menu", func() -> void: _leave(Launcher.MENU_SCENE))
	_item("Quit game", func() -> void: get_tree().quit())


func _item(t: String, on_press: Callable) -> Button:
	var b := Style.button(t, on_press)
	# HUD rule (tools/check_cta.py): HUD buttons never take keyboard focus.
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(320, 48)
	_box.add_child(b)
	return b


func is_open() -> bool:
	return visible


func open() -> void:
	if visible:
		return
	_was_paused = get_tree().paused
	get_tree().paused = true
	visible = true
	toggled.emit(true)


func close() -> void:
	if not visible:
		return
	_close_options()
	_confirm.visible = false
	visible = false
	get_tree().paused = _was_paused
	toggled.emit(false)


func _open_options() -> void:
	_options = OptionsPanel.new()
	add_child(_options)
	_options.setup()
	_options.back_requested.connect(_close_options)


func _close_options() -> void:
	if _options != null:
		_options.queue_free()
		_options = null


## Restart (same MatchLauncher settings) or back to the menu.
func _leave(scene: String) -> void:
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().change_scene_to_file(scene)


func _unhandled_input(event: InputEvent) -> void:
	if visible and _options == null and Style.is_back(event):
		close()
		get_viewport().set_input_as_handled()
