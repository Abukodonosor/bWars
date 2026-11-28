## The tech map legend: node states and line kinds, one row of swatches.
extends HBoxContainer

const NodeView = preload("node_view.gd")
const EdgeCanvas = preload("edge_canvas.gd")

const ITEMS := [
	["owned", "Owned"], ["making", "In production"], ["ready", "Available now"], ["locked", "Locked (hover: why)"],
]


func _ready() -> void:
	add_theme_constant_override("separation", 14)
	for it: Array in ITEMS:
		_item(NodeView.COLORS[it[0]], it[1], false)
	_item(EdgeCanvas.LINE, "Makes / builds (cost · time · needs)", true)
	_item(EdgeCanvas.REQ, "Requires (dashed)", true)
	_item(EdgeCanvas.PATH, "Path to the selected node", true)
	var hint := Label.new()
	hint.text = "Wheel: zoom   Middle drag: pan   Click: path"
	hint.add_theme_font_size_override("font_size", 12)
	hint.add_theme_color_override("font_color", Color("a8906a"))
	add_child(hint)


func _item(c: Color, text: String, line: bool) -> void:
	var sw := ColorRect.new()
	sw.color = c
	sw.custom_minimum_size = Vector2(22, 3) if line else Vector2(14, 14)
	sw.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	add_child(sw)
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 12)
	add_child(l)
