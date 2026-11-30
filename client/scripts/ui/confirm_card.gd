## A small centred yes / no card over the HUD for orders that cannot be
## undone (demolish, cancelling a site that costs the worker). Enter
## confirms, Esc or No closes it. One at a time: a new ask replaces it.
extends PanelContainer

const Style = preload("res://scripts/ui/menu_style.gd")

var _text: Label
var _yes: Button
var _on_yes := Callable()


## Shows the card on the HUD root (made on first use).
static func ask(hud: CanvasLayer, question: String, yes_text: String, on_yes: Callable) -> Control:
	var root: Node = hud.get_node("Root")
	var c: Control = root.get_node_or_null("ConfirmCard")
	if c == null:
		c = new()
		root.add_child(c)
	c.open(question, yes_text, on_yes)
	return c


func _init() -> void:
	name = "ConfirmCard"
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BOTH
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.07, 0.05, 0.03, 0.97)
	sb.border_color = Style.BORDER
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(16)
	add_theme_stylebox_override("panel", sb)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	add_child(box)
	_text = Style.text("", false, 18)
	_text.custom_minimum_size.x = 360
	_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_text)
	var row := Style.button_row(box)
	_yes = Style.button("Yes", func() -> void: confirm())
	_yes.name = "Yes"
	_yes.add_theme_color_override("font_color", Color("ff7a5a"))
	var no := Style.button("Cancel", func() -> void: visible = false)
	no.name = "No"
	for b: Button in [_yes, no]:
		# HUD rule (tools/check_cta.py): HUD buttons never take keyboard focus.
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(140, 42)
		row.add_child(b)


func open(question: String, yes_text: String, on_yes: Callable) -> void:
	_text.text = question
	_yes.text = yes_text
	_on_yes = on_yes
	visible = true


func confirm() -> void:
	visible = false
	if _on_yes.is_valid():
		_on_yes.call()


func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if not visible or k == null or not k.pressed or k.echo:
		return
	if k.keycode in [KEY_ENTER, KEY_KP_ENTER]:
		confirm()
		get_viewport().set_input_as_handled()
	elif k.keycode == KEY_ESCAPE:
		visible = false
		get_viewport().set_input_as_handled()
