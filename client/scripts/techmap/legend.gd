## The tech map legend, collapsible (the Legend button or L): node states,
## lane colours, unit class badges and line kinds in a wrapping row, so it
## fits a 1280x720 window.
extends VBoxContainer

const NodeView = preload("node_view.gd")
const EdgeCanvas = preload("edge_canvas.gd")
const Lanes = preload("lanes.gd")

const STATES := [["owned", "Owned"], ["making", "In production"], ["ready", "Available now"],
	["locked", "Locked (hover: why)"]]
const HINT := "Wheel / + -: zoom   Middle drag / arrows: pan   Home: fit   Click: path   Arrow on a node: fold   Ctrl+F: search"

var _body: HFlowContainer
var _toggle: Button


func _ready() -> void:
	add_theme_constant_override("separation", 4)
	var top := HBoxContainer.new()
	add_child(top)
	_toggle = Button.new()
	_toggle.flat = true
	_toggle.focus_mode = Control.FOCUS_NONE
	_toggle.add_theme_font_size_override("font_size", 14)
	_toggle.pressed.connect(toggle)
	top.add_child(_toggle)
	var hint := Label.new()
	hint.text = HINT
	hint.clip_text = true
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint.add_theme_font_size_override("font_size", 13)
	hint.add_theme_color_override("font_color", Color("c8b088"))
	top.add_child(hint)
	_body = HFlowContainer.new()
	_body.add_theme_constant_override("h_separation", 12)
	_body.add_theme_constant_override("v_separation", 4)
	add_child(_body)
	for it: Array in STATES:
		_item(_swatch(NodeView.COLORS[it[0]], false), it[1])
	for l: String in Lanes.ORDER:
		_item(_swatch(Lanes.COLORS[l], false), Lanes.TITLES[l])
	for c: String in ["melee", "ranged", "magic"]:
		_item(_badge(c), c.capitalize())
	_item(_swatch(EdgeCanvas.LINE, true), "Makes / builds")
	_item(_swatch(EdgeCanvas.REQ, true), "Requires (dashed)")
	_item(_swatch(EdgeCanvas.PATH, true), "Path to the selected node")
	_sync()


func toggle() -> void:
	_body.visible = not _body.visible
	_sync()


func _sync() -> void:
	_toggle.text = ("Legend ▾" if _body.visible else "Legend ▸")


func _swatch(c: Color, line: bool) -> Control:
	var sw := ColorRect.new()
	sw.color = c
	sw.custom_minimum_size = Vector2(22, 3) if line else Vector2(14, 14)
	sw.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return sw


func _badge(cls: String) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(16, 16)
	c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	c.draw.connect(func() -> void: Lanes.draw_badge(c, Vector2(8, 8), cls))
	return c


func _item(sw: Control, text: String) -> void:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 5)
	h.add_child(sw)
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 13)
	l.add_theme_color_override("font_color", Color("f2dcae"))
	h.add_child(l)
	_body.add_child(h)
