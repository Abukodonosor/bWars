## Shared menu building blocks: WC3-like dark chitin and gold. Every screen
## is a full-rect Control holding a centred column, so layouts follow the
## window at any resolution (no fixed positions, only minimum sizes).
extends RefCounted

const THEME := "res://scenes/ui/chitin_theme.tres"
const GOLD := Color("ffcf5a")
const BG := Color("120d08")
const PANEL_BG := Color(0.09, 0.065, 0.04, 0.96)
const BORDER := Color("8a6a2a")
## Base font sizes (the project stretches canvas items from 1600x900).
const TITLE_SIZE := 64
const HEADING_SIZE := 26
const BODY_SIZE := 18
const BUTTON_SIZE := 20
const PRIMARY_SIZE := 30


## Full-rect screen with background and a centred, width-capped column.
static func screen(owner: Control, max_width: float = 1100.0) -> VBoxContainer:
	owner.theme = load(THEME)
	owner.set_anchors_preset(Control.PRESET_FULL_RECT)
	owner.mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := ColorRect.new()
	bg.color = BG
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	owner.add_child(bg)
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 24)
	owner.add_child(margin)
	var center := CenterContainer.new()
	margin.add_child(center)
	var col := VBoxContainer.new()
	col.name = "Column"
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 14)
	col.custom_minimum_size.x = minf(max_width, 600.0)
	center.add_child(col)
	return col


static func title(text: String, size: int = TITLE_SIZE) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", GOLD)
	l.add_theme_constant_override("outline_size", 8)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	return l


static func text(t: String, muted := false, size: int = BODY_SIZE) -> Label:
	var l := Label.new()
	l.text = t
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", size)
	if muted:
		l.theme_type_variation = &"MutedLabel"
	return l


static func button(t: String, on_press: Callable, primary := false, tip := "") -> Button:
	var b := Button.new()
	b.name = t.replace(" ", "").replace("/", "")
	b.text = t
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_ALL
	b.add_theme_font_size_override("font_size", PRIMARY_SIZE if primary else BUTTON_SIZE)
	b.custom_minimum_size = Vector2(360, 72) if primary else Vector2(220, 48)
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.pressed.connect(on_press)
	return b


## Gold-bordered panel; returns the inner VBox to fill.
static func panel(parent: Control, min_width: float = 0.0) -> VBoxContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = PANEL_BG
	sb.border_color = BORDER
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(16)
	p.add_theme_stylebox_override("panel", sb)
	p.custom_minimum_size.x = min_width
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(p)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	p.add_child(box)
	return box


## A label + control row in a two-column grid.
static func row(grid: GridContainer, label: String, c: Control, tip := "") -> Control:
	var l := text(label)
	l.tooltip_text = tip
	l.mouse_filter = Control.MOUSE_FILTER_PASS
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	grid.add_child(l)
	c.tooltip_text = tip
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.custom_minimum_size.x = maxf(c.custom_minimum_size.x, 200.0)
	grid.add_child(c)
	return c


static func grid() -> GridContainer:
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 14)
	g.add_theme_constant_override("v_separation", 8)
	g.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return g


static func options(items: Array, labels: Array = []) -> OptionButton:
	var o := OptionButton.new()
	for i in items.size():
		o.add_item(str(labels[i]) if i < labels.size() else str(items[i]))
	return o


## Centred row of buttons.
static func button_row(parent: Control) -> HBoxContainer:
	var r := HBoxContainer.new()
	r.alignment = BoxContainer.ALIGNMENT_CENTER
	r.add_theme_constant_override("separation", 14)
	parent.add_child(r)
	return r
