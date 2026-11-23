## Small builders for the editor's recurring UI pieces, so every panel has the
## same section headers, row spacing and button style.
extends RefCounted

const ETheme = preload("editor_theme.gd")
const Icons = preload("icons.gd")


## A dock section: caps header with a hairline, then a content box.
static func section(parent: Control, title: String) -> VBoxContainer:
	var wrap := VBoxContainer.new()
	wrap.add_theme_constant_override("separation", 6)
	var head := HBoxContainer.new()
	var l := Label.new()
	l.text = title.to_upper()
	l.add_theme_font_size_override("font_size", 11)
	l.add_theme_color_override("font_color", ETheme.TEXT_DIM)
	head.add_child(l)
	var line := HSeparator.new()
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(line)
	wrap.add_child(head)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 6)
	wrap.add_child(body)
	parent.add_child(wrap)
	return body


static func icon_button(icon: String, tip: String, toggle: bool = false, text: String = "") -> Button:
	var b := Button.new()
	b.icon = Icons.get_icon(icon, 18)
	b.tooltip_text = tip
	b.toggle_mode = toggle
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.expand_icon = false
	if text.is_empty():
		b.custom_minimum_size = Vector2(34, 32)
	return b


## Accent-filled call-to-action button (Play, Save).
static func primary_button(text: String, icon: String, tip: String, color: Color = ETheme.ACCENT) -> Button:
	var b := Button.new()
	b.text = text
	b.icon = Icons.get_icon(icon, 16, Color("#1b1d21"))
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_NONE
	var n := ETheme.box(color, 4, color.darkened(0.2), 1, 12, 5)
	var h := ETheme.box(color.lightened(0.12), 4, color.lightened(0.3), 1, 12, 5)
	var p := ETheme.box(color.darkened(0.15), 4, color.darkened(0.3), 1, 12, 5)
	b.add_theme_stylebox_override("normal", n)
	b.add_theme_stylebox_override("hover", h)
	b.add_theme_stylebox_override("pressed", p)
	b.add_theme_stylebox_override("hover_pressed", p)
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(c, Color("#1b1d21"))
	return b


## Label + control on one row, label column fixed so forms line up.
static func row(parent: Control, label: String, control: Control, tip: String = "", label_w: float = 92.0) -> HBoxContainer:
	var h := HBoxContainer.new()
	var l := Label.new()
	l.text = label
	l.custom_minimum_size.x = label_w
	l.add_theme_color_override("font_color", ETheme.TEXT_DIM)
	l.clip_text = true
	l.tooltip_text = tip
	l.mouse_filter = Control.MOUSE_FILTER_PASS
	h.add_child(l)
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if not tip.is_empty() and control.tooltip_text.is_empty():
		control.tooltip_text = tip
	h.add_child(control)
	parent.add_child(h)
	return h


static func dim_label(text: String, size: int = 12) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_color_override("font_color", ETheme.TEXT_DIM)
	l.add_theme_font_size_override("font_size", size)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


static func spin(min_v: float, max_v: float, step: float, value: float, suffix: String = "") -> SpinBox:
	var s := SpinBox.new()
	s.min_value = min_v
	s.max_value = max_v
	s.step = step
	s.value = value
	s.suffix = suffix
	s.select_all_on_focus = true
	s.custom_minimum_size.x = 80
	return s


## Slider with a live value readout to its right.
static func slider(parent: Control, label: String, min_v: float, max_v: float, step: float, value: float,
		fmt: Callable, tip: String = "") -> HSlider:
	var h := HBoxContainer.new()
	var l := Label.new()
	l.text = label
	l.custom_minimum_size.x = 70
	l.add_theme_color_override("font_color", ETheme.TEXT_DIM)
	h.add_child(l)
	var s := HSlider.new()
	s.min_value = min_v
	s.max_value = max_v
	s.step = step
	s.value = value
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.tooltip_text = tip
	s.focus_mode = Control.FOCUS_NONE
	h.add_child(s)
	var v := Label.new()
	v.custom_minimum_size.x = 44
	v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	v.text = fmt.call(value)
	h.add_child(v)
	s.value_changed.connect(func(x: float) -> void: v.text = fmt.call(x))
	parent.add_child(h)
	return s


## Panel background for docks.
static func dock(min_w: float) -> PanelContainer:
	var p := PanelContainer.new()
	p.custom_minimum_size.x = min_w
	p.add_theme_stylebox_override("panel", ETheme.box(ETheme.PANEL, 0, ETheme.BORDER, 0, 10, 10))
	return p


static func option(items: Array, selected: int = 0) -> OptionButton:
	var o := OptionButton.new()
	for it: Variant in items:
		o.add_item(str(it))
	if o.item_count > 0:
		o.select(clampi(selected, 0, o.item_count - 1))
	o.fit_to_longest_item = false
	o.clip_text = true
	return o
