## Victory / Defeat overlay: dims the game and shows the result with match
## stats. "Keep watching" closes it (the sim stays stopped), "Quit" exits.
extends Control

signal keep_watching
signal main_menu

const WIN := Color("ffcf5a")
const LOSE := Color("e8473a")

var _title: Label
var _subtitle: Label
var _stats: Label


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := PanelContainer.new()
	panel.theme_type_variation = &"HudFrame"
	panel.custom_minimum_size = Vector2(520, 0)
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	panel.add_child(box)
	_title = Label.new()
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_font_size_override("font_size", 64)
	_title.add_theme_constant_override("outline_size", 8)
	_title.add_theme_color_override("font_outline_color", Color.BLACK)
	box.add_child(_title)
	_subtitle = Label.new()
	_subtitle.theme_type_variation = &"MutedLabel"
	_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_subtitle.add_theme_font_size_override("font_size", 16)
	box.add_child(_subtitle)
	_stats = Label.new()
	_stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_stats.add_theme_font_size_override("font_size", 17)
	box.add_child(_stats)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 16)
	box.add_child(buttons)
	var watch := Button.new()
	watch.focus_mode = Control.FOCUS_NONE
	watch.name = "KeepWatching"
	watch.text = "  Keep watching  "
	watch.pressed.connect(func() -> void:
		visible = false
		keep_watching.emit())
	buttons.add_child(watch)
	var menu := Button.new()
	menu.focus_mode = Control.FOCUS_NONE
	menu.name = "MainMenu"
	menu.text = "  Main menu  "
	menu.pressed.connect(func() -> void: main_menu.emit())
	buttons.add_child(menu)
	var quit := Button.new()
	quit.focus_mode = Control.FOCUS_NONE
	quit.name = "Quit"
	quit.text = "  Quit  "
	quit.pressed.connect(func() -> void: get_tree().quit())
	buttons.add_child(quit)


## result: "victory" | "defeat" | "draw"; stats: {"time", "killed", "lost", "razed"}.
func show_result(result: String, stats: Dictionary) -> void:
	match result:
		"victory":
			_title.text = "VICTORY"
			_title.add_theme_color_override("font_color", WIN)
			_subtitle.text = "The enemy colony has fallen."
		"defeat":
			_title.text = "DEFEAT"
			_title.add_theme_color_override("font_color", LOSE)
			_subtitle.text = "Your colony has been destroyed."
		_:
			_title.text = "DRAW"
			_title.add_theme_color_override("font_color", Color("f2dcae"))
			_subtitle.text = "No colony survived."
	var secs: int = stats.get("time", 0)
	_stats.text = "Match time %02d:%02d\nEnemies killed %d     Units lost %d     Buildings razed %d" % [
		secs / 60, secs % 60, stats.get("killed", 0), stats.get("lost", 0), stats.get("razed", 0)]
	visible = true
