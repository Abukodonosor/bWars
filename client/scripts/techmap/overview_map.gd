## The tech map's mini overview in a corner: every visible node as a small
## block in its lane colour, the path in gold and the visible part of the
## map as a frame. Click or drag on it to move the view there.
extends Control

signal jump(content_point: Vector2)

const BG := Color(0.04, 0.03, 0.02, 0.88)
const FRAME := Color("ffcf5a")

var content_size := Vector2.ONE
## [{"rect": Rect2, "color": Color, "path": bool}] in content space.
var blocks: Array = []
## Visible content rect (content space).
var view := Rect2()
var _drag := false


func _ready() -> void:
	custom_minimum_size = Vector2(230, 130)
	size = custom_minimum_size
	mouse_filter = Control.MOUSE_FILTER_STOP
	tooltip_text = "Overview: click or drag to move the view"


func _scale() -> float:
	return minf((size.x - 8) / maxf(content_size.x, 1.0), (size.y - 8) / maxf(content_size.y, 1.0))


func _origin() -> Vector2:
	return (size - content_size * _scale()) / 2.0


func _draw() -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = BG
	sb.border_color = Color("8a6a2a")
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(6)
	draw_style_box(sb, Rect2(Vector2.ZERO, size))
	var k := _scale()
	var o := _origin()
	for b: Dictionary in blocks:
		var r: Rect2 = b["rect"]
		draw_rect(Rect2(o + r.position * k, (r.size * k).max(Vector2(2, 2))), FRAME if b["path"] else b["color"])
	var v := Rect2(o + view.position * k, view.size * k).intersection(Rect2(Vector2.ZERO, size))
	if v.size.x > 0 and v.size.y > 0:
		draw_rect(v, Color(FRAME, 0.12))
		draw_rect(v, FRAME, false, 1.5)


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		_drag = e.pressed
		if e.pressed:
			jump.emit((e.position - _origin()) / _scale())
		accept_event()
	elif e is InputEventMouseMotion and _drag:
		jump.emit((e.position - _origin()) / _scale())
		accept_event()
