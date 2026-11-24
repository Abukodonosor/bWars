## Graphics options row (a plain Control) for the start/pause menu: quality
## choice (Auto/Low/Medium/High/Ultra) and the F10 overlay toggle, on ONE
## line so it fits the start menu's 900 px height budget. Changes
## apply immediately through the scene's Graphics node when there is one and
## are saved to user://settings.cfg either way.
##   var panel := preload("res://scripts/graphics_options.gd").new()
##   menu.add_child(panel)
extends HBoxContainer

const Settings := preload("res://scripts/render_settings.gd")
const LABELS := {"auto": "Auto (measure)", "low": "Low (integrated GPU)", "med": "Medium",
	"high": "High", "ultra": "Ultra"}

var _quality: OptionButton
var _overlay: CheckBox


func _ready() -> void:
	var s := Settings.load_settings()
	var title := Label.new()
	title.text = "Graphics"
	title.custom_minimum_size.x = 90
	add_child(title)
	_quality = OptionButton.new()
	for c in Settings.CHOICES:
		_quality.add_item(LABELS[c])
	_quality.selected = maxi(Settings.CHOICES.find(str(s.quality)), 0)
	_quality.item_selected.connect(func(i: int) -> void: _set_quality(Settings.CHOICES[i]))
	add_child(_quality)
	_overlay = CheckBox.new()
	_overlay.text = "FPS overlay (F10)"
	_overlay.button_pressed = bool(s.overlay)
	_overlay.toggled.connect(_set_overlay)
	add_child(_overlay)


func _set_quality(choice: String) -> void:
	var g := _graphics_node()
	if g != null:
		g.call("set_quality", choice)
		return
	var s := Settings.load_settings()
	s.quality = choice
	Settings.save_settings(s)


func _set_overlay(on: bool) -> void:
	var g := _graphics_node()
	if g != null and bool(g.get("_overlay").visible) != on:
		g.call("toggle_overlay")
		return
	var s := Settings.load_settings()
	s.overlay = on
	Settings.save_settings(s)


## The running scene's Graphics node (graphics_quality.gd), if any.
func _graphics_node() -> Node:
	for n in get_tree().get_nodes_in_group("graphics_quality"):
		return n
	return null
