## Victory / Defeat overlay: dims the game and shows the result with the
## match stats (time, enemies killed, units lost, buildings built and razed,
## resources gathered). Play Again restarts with the same MatchLauncher
## settings, Menu returns to the start screen, Keep watching closes it (the
## sim stays stopped).
extends Control

const Style = preload("res://scripts/ui/menu_style.gd")

signal keep_watching
signal main_menu
signal play_again

const WIN := Color("ffcf5a")
const LOSE := Color("e8473a")
## [stats key, label] in display order.
const ROWS := [["time", "Match time"], ["killed", "Enemies killed"], ["lost", "Units lost"],
	["built", "Buildings built"], ["razed", "Buildings razed"], ["gathered", "Resources gathered"]]

var _title: Label
var _subtitle: Label
var _grid: GridContainer
var _play_again: Button


func _ready() -> void:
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
	var box := Style.panel(holder, 560.0)
	box.add_theme_constant_override("separation", 14)
	_title = Style.title("", 72)
	box.add_child(_title)
	_subtitle = Style.text("", true, 18)
	_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_subtitle)
	_grid = Style.grid()
	_grid.name = "Stats"
	_grid.add_theme_constant_override("h_separation", 40)
	var gc := CenterContainer.new()
	gc.add_child(_grid)
	box.add_child(gc)
	var buttons := Style.button_row(box)
	_play_again = Style.button("Play Again", func() -> void: play_again.emit(), true)
	_play_again.name = "PlayAgain"
	# HUD rule (tools/check_cta.py): no HUD button takes keyboard focus, so
	# Space / Enter in the match can never press one by accident.
	_play_again.focus_mode = Control.FOCUS_NONE
	_play_again.custom_minimum_size = Vector2(220, 56)
	buttons.add_child(_play_again)
	var menu := Style.button("Menu", func() -> void: main_menu.emit())
	menu.name = "MainMenu"
	menu.focus_mode = Control.FOCUS_NONE
	buttons.add_child(menu)
	var row2 := Style.button_row(box)
	var watch := Style.button("Keep watching", func() -> void:
		visible = false
		keep_watching.emit())
	watch.name = "KeepWatching"
	watch.focus_mode = Control.FOCUS_NONE
	watch.custom_minimum_size = Vector2(180, 40)
	row2.add_child(watch)


## result: "victory" | "defeat" | "draw"; stats: {time, killed, lost, razed, built, gathered}.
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
			_title.add_theme_color_override("font_color", Style.TEXT)
			_subtitle.text = "No colony survived."
	for c in _grid.get_children():
		_grid.remove_child(c)
		c.queue_free()
	for r: Array in ROWS:
		var v := int(stats.get(r[0], 0))
		var value := "%02d:%02d" % [v / 60, v % 60] if r[0] == "time" else str(v)
		var k := Style.text(r[1], true, 18)
		k.autowrap_mode = TextServer.AUTOWRAP_OFF
		_grid.add_child(k)
		var l := Style.text(value, false, 20)
		l.autowrap_mode = TextServer.AUTOWRAP_OFF
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		l.add_theme_color_override("font_color", Style.GOLD)
		_grid.add_child(l)
	visible = true
