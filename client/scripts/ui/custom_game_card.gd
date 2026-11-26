## One Custom Games card: a focusable toggle with the mode's icon, name, a
## two-line description, tags and its own Play button. Clicking or focusing
## the card selects it (details panel); Play, Enter or a double click plays.
extends Button

const Style = preload("res://scripts/ui/menu_style.gd")

signal picked(mode_id: String)
signal play(mode_id: String)

var mode_id := ""


func setup(m: Dictionary, icon_tex: Texture2D, tag_list: Array[String]) -> void:
	mode_id = str(m["id"])
	name = "Card_" + mode_id
	toggle_mode = true
	focus_mode = Control.FOCUS_ALL
	custom_minimum_size = Vector2(330, 140)
	tooltip_text = str(m.get("tooltip", ""))
	pressed.connect(func() -> void: picked.emit(mode_id))
	focus_entered.connect(func() -> void: picked.emit(mode_id))
	gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.double_click:
			play.emit(mode_id))
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 10)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 4)
	add_child(box)
	var head := HBoxContainer.new()
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_theme_constant_override("separation", 10)
	box.add_child(head)
	var icon := TextureRect.new()
	icon.texture = icon_tex
	icon.custom_minimum_size = Vector2(40, 40)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(icon)
	var n := Style.text(str(m.get("name", mode_id)), false, 21)
	n.autowrap_mode = TextServer.AUTOWRAP_OFF
	n.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	n.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	n.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(n)
	var go := Button.new()
	go.name = "Play"
	go.text = "Play"
	go.focus_mode = Control.FOCUS_NONE
	go.custom_minimum_size = Vector2(76, 36)
	go.pressed.connect(func() -> void: play.emit(mode_id))
	head.add_child(go)
	var d := Style.text(str(m.get("tooltip", m.get("description", ""))), true, 15)
	d.max_lines_visible = 2
	d.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	d.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(d)
	var t := Style.text("  ·  ".join(tag_list), false, 14)
	t.add_theme_color_override("font_color", Style.AMBER)
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(t)


func set_selected(on: bool) -> void:
	set_pressed_no_signal(on)


func _gui_input(event: InputEvent) -> void:
	if has_focus() and event is InputEventKey and event.pressed and not event.echo \
			and (event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER):
		play.emit(mode_id)
		accept_event()
