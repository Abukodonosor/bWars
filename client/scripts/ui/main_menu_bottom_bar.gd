## The main menu's bottom row: Map editor link left, a rotating gameplay tip
## in the middle (main_menu_tips.gd, a soft fade every few seconds) and
## credits over the version right. One row with an ellipsised tip, so
## nothing overlaps at 1280x720.
extends HBoxContainer

signal editor_pressed

const Style = preload("res://scripts/ui/menu_style.gd")
const Tips = preload("res://scripts/ui/main_menu_tips.gd")
const TIP_SECONDS := 14.0

var credits := ""
var version := ""
var tip_label: Label
var _rng := RandomNumberGenerator.new()
var _tip := -1


func _init() -> void:
	name = "BottomBar"
	tip_label = Style.text("", false, 16)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE, Control.PRESET_MODE_MINSIZE, 12)
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_theme_constant_override("separation", 16)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ed := Button.new()
	ed.name = "MapEditor"
	ed.text = "Map editor"
	ed.flat = true
	ed.focus_mode = Control.FOCUS_NONE
	ed.add_theme_font_size_override("font_size", 15)
	ed.pressed.connect(func() -> void: editor_pressed.emit())
	add_child(ed)
	tip_label.name = "Tip"
	tip_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	tip_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	tip_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tip_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tip_label.custom_minimum_size.x = 120
	tip_label.mouse_filter = Control.MOUSE_FILTER_PASS
	tip_label.add_theme_color_override("font_color", Color("e8d2a0"))
	add_child(tip_label)
	var info := VBoxContainer.new()
	info.add_theme_constant_override("separation", 0)
	add_child(info)
	for t: String in [credits, version]:
		var l := Style.text(t, true, 14)
		l.autowrap_mode = TextServer.AUTOWRAP_OFF
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		info.add_child(l)
	_rng.randomize()
	_next_tip()
	var timer := Timer.new()
	timer.wait_time = TIP_SECONDS
	timer.autostart = true
	timer.timeout.connect(_rotate_tip)
	add_child(timer)


func _next_tip() -> void:
	var t := Tips.next(_rng, _tip)
	_tip = t["index"]
	tip_label.text = t["text"]
	tip_label.tooltip_text = t["text"]


func _rotate_tip() -> void:
	var tw := create_tween()
	tw.tween_property(tip_label, "modulate:a", 0.0, 0.4)
	tw.tween_callback(_next_tip)
	tw.tween_property(tip_label, "modulate:a", 1.0, 0.6)
