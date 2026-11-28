## Lobby look on top of the menu's chitin-and-gold theme: dark dropdowns and
## popups, framed team blocks, dim slot rows with a blue highlight for the
## selected row and a blue edge on the local player's row. One place for
## sizes so nothing clips at 1280x720.
extends RefCounted

const Style = preload("res://scripts/ui/menu_style.gd")

const FONT := 16
const SMALL := 14
const ROW_H := 36.0
const ROW_BG := Color(0.06, 0.045, 0.03, 0.9)
const ROW_DIM := Color(0.04, 0.03, 0.02, 0.6)
const SELECT_BG := Color("17406f")
const SELECT_EDGE := Color("5aa8ff")
const BLOCK_BG := Color(0.05, 0.038, 0.026, 0.95)
const DROP_BG := Color(0.09, 0.066, 0.04, 1.0)
## Team label colours (team 1..4) and their names on the block headers.
const TEAM_COLORS: Array[Color] = [Color("e0321f"), Color("1f5ee0"), Color("2fb52f"), Color("f2e21a")]
const TEAM_NAMES: Array[String] = ["RED", "BLUE", "GREEN", "YELLOW"]

static var _theme: Theme


static func theme() -> Theme:
	if _theme != null:
		return _theme
	_theme = Style.menu_theme().duplicate()
	for t in ["OptionButton", "Button", "LineEdit", "SpinBox", "CheckBox", "Label", "PopupMenu"]:
		_theme.set_font_size("font_size", t, FONT)
	_theme.set_stylebox("normal", "OptionButton", box(DROP_BG, Style.BORDER, 1, 4))
	_theme.set_stylebox("hover", "OptionButton", box(Color("2a1e10"), Style.GOLD, 1, 4))
	_theme.set_stylebox("pressed", "OptionButton", box(Color("2a1e10"), Style.GOLD, 1, 4))
	_theme.set_stylebox("disabled", "OptionButton", box(Color(0.05, 0.04, 0.03, 0.6), Color("3a2c18"), 1, 4))
	_theme.set_stylebox("focus", "OptionButton", box(Color(0, 0, 0, 0), Style.GOLD, 2, 4))
	_theme.set_color("font_color", "OptionButton", Style.TEXT)
	_theme.set_color("font_disabled_color", "OptionButton", Style.MUTED)
	_theme.set_stylebox("panel", "PopupMenu", box(Color(0.06, 0.044, 0.028, 0.98), Style.GOLD, 1, 6))
	_theme.set_stylebox("hover", "PopupMenu", box(SELECT_BG, SELECT_EDGE, 1, 4))
	_theme.set_color("font_color", "PopupMenu", Style.TEXT)
	_theme.set_color("font_hover_color", "PopupMenu", Color.WHITE)
	_theme.set_stylebox("panel", "PopupPanel", box(Color(0.06, 0.044, 0.028, 0.98), Style.GOLD, 2, 12))
	return _theme


static func box(bg: Color, border: Color, width: int, margin: float, radius := 4) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(width)
	sb.set_corner_radius_all(radius)
	sb.set_content_margin_all(margin)
	return sb


## A small gold small-caps label (block headers, info plate keys).
static func caps(t: String, c := Style.GOLD, size := SMALL) -> Label:
	var l := Label.new()
	l.text = t.to_upper()
	l.add_theme_color_override("font_color", c)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_constant_override("outline_size", 3)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	return l


## A framed block (team block, info plate, options, log); returns its VBox.
static func block(parent: Control, min_w := 0.0) -> VBoxContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", box(BLOCK_BG, Style.BORDER, 2, 8, 6))
	p.custom_minimum_size.x = min_w
	parent.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 3)
	p.add_child(v)
	return v


static func row_style(selected: bool, local: bool, active: bool) -> StyleBoxFlat:
	var bg := SELECT_BG if selected else (ROW_BG if active else ROW_DIM)
	var edge := SELECT_EDGE if selected or local else Color(0, 0, 0, 0)
	return box(bg, edge, 2 if selected or local else 0, 3)
