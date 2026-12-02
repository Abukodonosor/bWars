## Shared menu building blocks in the HUD's dark chitin and gold. Every
## screen is a full-rect Control with a centred, width-capped column; sizes
## are minimums only (no fixed positions), so layouts follow the window.
## Designed for 1280x720 logical pixels and up (the project stretches
## canvas items from 1600x900 with aspect keep).
extends RefCounted

const THEME := "res://scenes/ui/chitin_theme.tres"
const GOLD := Color("ffcf5a")
const AMBER := Color("e8a33a")
const TEXT := Color("f2dcae")
const MUTED := Color("a8906a")
const BG := Color("120d08")
const PANEL_BG := Color(0.07, 0.052, 0.033, 0.94)
const BORDER := Color("8a6a2a")
const TITLE_SIZE := 72
const HEADING_SIZE := 24
const BODY_SIZE := 18
const BUTTON_SIZE := 22
const PRIMARY_SIZE := 30

static var _theme: Theme


## The chitin theme with menu-sized fonts and a gold focus ring.
static func menu_theme() -> Theme:
	if _theme != null:
		return _theme
	_theme = (load(THEME) as Theme).duplicate()
	_theme.default_font_size = BODY_SIZE
	_theme.set_stylebox("focus", "Button", _box(Color(0, 0, 0, 0), GOLD, 2, 0))
	_theme.set_font_size("font_size", "MutedLabel", 16)
	_theme.set_font_size("font_size", "TooltipLabel", 16)
	for t in ["OptionButton", "CheckButton", "SpinBox", "LineEdit", "ItemList", "TabContainer", "PopupMenu"]:
		_theme.set_font_size("font_size", t, BODY_SIZE)
	_theme.set_stylebox("panel", "ItemList", _box(Color(0.05, 0.037, 0.024, 0.95), Color("5a4320"), 1, 8))
	_theme.set_stylebox("focus", "ItemList", _box(Color(0, 0, 0, 0), AMBER, 1, 8))
	_theme.set_stylebox("selected", "ItemList", _box(Color("3a2a14"), GOLD, 1, 4))
	_theme.set_stylebox("selected_focus", "ItemList", _box(Color("4a3518"), GOLD, 1, 4))
	_theme.set_color("font_color", "ItemList", TEXT)
	_theme.set_color("font_selected_color", "ItemList", GOLD)
	_theme.set_constant("v_separation", "ItemList", 6)
	_theme.set_stylebox("panel", "TabContainer", _box(PANEL_BG, BORDER, 2, 16))
	_theme.set_color("font_selected_color", "TabContainer", GOLD)
	_theme.set_color("font_unselected_color", "TabContainer", MUTED)
	return _theme


static func _box(bg: Color, border: Color, width: int, margin: float, radius: int = 6) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(width)
	sb.set_corner_radius_all(radius)
	sb.set_content_margin_all(margin)
	return sb


## Makes `owner` a full-rect screen; returns its centred column. `bg`:
## false leaves the backdrop to the caller (the main menu's forest).
static func screen(owner: Control, max_width: float = 1100.0, bg := true) -> VBoxContainer:
	owner.theme = menu_theme()
	owner.set_anchors_preset(Control.PRESET_FULL_RECT)
	owner.mouse_filter = Control.MOUSE_FILTER_STOP
	if bg:
		var back := preload("res://scripts/ui/menu_background.gd").new()
		back.fireflies = 18
		owner.add_child(back)
	var margin := MarginContainer.new()
	margin.name = "Margin"
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 32 if side == "top" else 24)
	owner.add_child(margin)
	# Vertical centring by two expanding spacers (not a CenterContainer): when
	# the content is taller than the window the spacers shrink to zero and
	# the title stays inside the top margin instead of being pushed off.
	var outer := VBoxContainer.new()
	outer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	outer.add_theme_constant_override("separation", 0)
	margin.add_child(outer)
	outer.add_child(_spacer())
	var col := VBoxContainer.new()
	col.name = "Column"
	col.add_theme_constant_override("separation", 14)
	col.custom_minimum_size.x = minf(max_width, 1200.0)
	col.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	outer.add_child(col)
	outer.add_child(_spacer())
	return col


static func _spacer() -> Control:
	var c := Control.new()
	c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


static func title(text_: String, size: int = TITLE_SIZE) -> Label:
	var l := Label.new()
	l.text = text_
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", GOLD)
	l.add_theme_constant_override("outline_size", maxi(4, size / 8))
	l.add_theme_color_override("font_outline_color", Color(0.05, 0.03, 0.0))
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
	l.add_theme_constant_override("shadow_offset_y", 4)
	return l


static func text(t: String, muted := false, size: int = BODY_SIZE) -> Label:
	var l := Label.new()
	l.text = t
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", MUTED if muted else TEXT)
	return l


static func heading(t: String) -> Label:
	var l := text(t, false, HEADING_SIZE)
	l.add_theme_color_override("font_color", GOLD)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	return l


static func button(t: String, on_press: Callable, primary := false, tip := "") -> Button:
	var b := Button.new()
	b.name = t.replace(" ", "").replace("/", "")
	b.text = t
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_ALL
	b.add_theme_font_size_override("font_size", PRIMARY_SIZE if primary else BUTTON_SIZE)
	b.custom_minimum_size = Vector2(320, 64) if primary else Vector2(180, 46)
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	if primary:
		b.add_theme_stylebox_override("normal", _box(Color("3a2a12"), GOLD, 2, 10, 8))
		b.add_theme_stylebox_override("hover", _box(Color("5a4018"), Color("fff0b0"), 3, 10, 8))
		b.add_theme_stylebox_override("pressed", _box(Color("6a4a1a"), GOLD, 3, 10, 8))
		b.add_theme_color_override("font_color", GOLD)
	b.pressed.connect(on_press)
	return b


## Gold-bordered panel; returns the inner VBox to fill.
static func panel(parent: Control, min_width: float = 0.0) -> VBoxContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _box(PANEL_BG, BORDER, 2, 16, 8))
	p.custom_minimum_size.x = min_width
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(p)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	p.add_child(box)
	return box


## A label + control row in a two-column grid.
static func row(grid_: GridContainer, label: String, c: Control, tip := "") -> Control:
	var l := text(label)
	l.tooltip_text = tip
	l.mouse_filter = Control.MOUSE_FILTER_PASS
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	grid_.add_child(l)
	c.tooltip_text = tip
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.custom_minimum_size.x = maxf(c.custom_minimum_size.x, 180.0)
	grid_.add_child(c)
	return c


static func grid(columns: int = 2) -> GridContainer:
	var g := GridContainer.new()
	g.columns = columns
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


## A small solid colour square (faction swatches).
static func swatch(c: Color, side: float = 18.0) -> ColorRect:
	var r := ColorRect.new()
	r.color = c
	r.custom_minimum_size = Vector2(side, side)
	r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


## Esc / ui_cancel test shared by the screens' _unhandled_input.
static func is_back(event: InputEvent) -> bool:
	return event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE
