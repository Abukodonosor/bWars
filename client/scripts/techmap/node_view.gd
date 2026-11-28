## One tech map node, all the same size: the shared frame (node_frame.gd)
## with a lane / band coloured strip, the portrait (or icon), the name in a
## high-contrast label, the unit class badge (lanes.gd) and its live state:
## bright when owned (with a count), a pulse ring while in production, a
## green edge when buildable now, dim with a lock when locked. Nodes with
## children carry a fold arrow on their right edge. Hover shows the rich
## tooltip (tooltip_text.gd); click asks the map to light the path to it.
extends Control

signal picked(id: String)
signal fold_toggled(id: String)
signal hovered(id: String, on: bool)

const NodeFrame = preload("node_frame.gd")
const Lanes = preload("lanes.gd")

const SIZE := Vector2(124, 104)
const PIC := 58.0
const COLORS := {"owned": Color("6fdc6f"), "making": Color("5ab8ff"), "ready": Color("e8d36a"),
	"locked": Color(0.45, 0.42, 0.38), "static": Color("8a6a2a")}
const TEXT := Color("fff1d2")
const FOLD := Rect2(SIZE.x - 18, SIZE.y / 2.0 - 12, 18, 24)

var id := ""
var node: Dictionary = {}
var state: Dictionary = {"state": "static"}
var on_path := false
var selected := false
var matched := true
## Something is selected and this node is not on its path.
var dimmed := false
var tooltip_body := ""
var role_color := Color("8a6a2a")
var unit_class := ""
## Has children to fold; `folded` when they are hidden.
var foldable := false
var folded := false
var _tex: Texture2D
var _name: Label
var _hover := false


func setup(n: Dictionary, picture: Texture2D, lane := "", cls := "") -> void:
	id = n["id"]
	node = n
	_tex = picture
	role_color = Lanes.frame_color(n, lane)
	unit_class = cls
	custom_minimum_size = SIZE
	size = SIZE
	# PASS: wheel and middle drag reach the map under the node.
	mouse_filter = Control.MOUSE_FILTER_PASS
	tooltip_text = n["name"]
	_name = Label.new()
	_name.text = n["name"]
	_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_name.max_lines_visible = 2
	_name.add_theme_font_size_override("font_size", 13)
	_name.add_theme_color_override("font_color", TEXT)
	_name.add_theme_constant_override("outline_size", 4)
	_name.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_name.add_theme_constant_override("line_spacing", -2)
	_name.position = Vector2(6, PIC + 10)
	_name.size = Vector2(SIZE.x - 12, SIZE.y - PIC - 12)
	_name.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_name)
	mouse_entered.connect(func() -> void: _set_hover(true))
	mouse_exited.connect(func() -> void: _set_hover(false))


func _set_hover(on: bool) -> void:
	_hover = on
	hovered.emit(id, on)
	queue_redraw()


func set_picture(t: Texture2D) -> void:
	_tex = t
	queue_redraw()


func set_state(s: Dictionary, path: bool, sel: bool, match_ok: bool, dim_out := false) -> void:
	state = s
	on_path = path
	selected = sel
	matched = match_ok
	dimmed = dim_out
	var low: bool = (s["state"] == "locked" or not match_ok or dim_out) and not path
	modulate = Color(1, 1, 1, 0.32 if dim_out and not path else (0.5 if low else 1.0))
	queue_redraw()


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		if foldable and FOLD.grow(4).has_point(e.position):
			fold_toggled.emit(id)
		else:
			picked.emit(id)
		accept_event()


func _make_custom_tooltip(_for_text: String) -> Object:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = true
	r.custom_minimum_size = Vector2(320, 0)
	r.text = tooltip_body
	return r


func _draw() -> void:
	var st: String = state.get("state", "static")
	var col: Color = COLORS.get(st, COLORS["static"])
	var box := Rect2(Vector2.ZERO, SIZE)
	NodeFrame.draw(self, box, role_color, col, {"dim": st == "locked", "hover": _hover,
		"selected": selected, "path": on_path, "glow": st == "ready"})
	var pic := Rect2(Vector2((SIZE.x - PIC) / 2.0, 9), Vector2(PIC, PIC))
	if node.get("kind", "") in ["step", "upgrade"]:
		draw_circle(pic.get_center(), PIC / 2.0, Color(0.16, 0.12, 0.08))
		draw_arc(pic.get_center(), PIC / 2.0, 0, TAU, 32, Color(role_color, 0.6), 1.5, true)
	if _tex != null:
		draw_texture_rect(_tex, pic, false, Color(0.55, 0.55, 0.55) if st == "locked" else Color.WHITE)
	Lanes.draw_badge(self, Vector2(13, 18), unit_class)
	match st:
		"locked":
			_lock(pic.position + Vector2(PIC - 12, 0))
		"owned":
			if int(state.get("count", 0)) > 0:
				_badge("x%d" % int(state["count"]), col)
		"making":
			draw_arc(pic.get_center(), PIC / 2.0 + 2, 0, TAU * 0.75, 24, col, 3.0)
			_badge("+%d" % int(state.get("making", 0)), col)
	if int(state.get("making", 0)) > 0 and st == "owned":
		draw_arc(pic.get_center(), PIC / 2.0 + 2, 0, TAU * 0.75, 24, COLORS["making"], 2.0)
	if foldable:
		_fold_arrow()


## A chevron on the right edge: points right when folded (click: expand).
func _fold_arrow() -> void:
	var c := FOLD.get_center()
	draw_rect(FOLD, Color(0, 0, 0, 0.55))
	var s := 5.0
	var pts := PackedVector2Array([c + Vector2(-s * 0.5, -s), c + Vector2(s * 0.5, 0), c + Vector2(-s * 0.5, s)]) \
		if folded else PackedVector2Array([c + Vector2(-s, -s * 0.5), c + Vector2(0, s * 0.5), c + Vector2(s, -s * 0.5)])
	draw_polyline(pts, NodeFrame.GOLD, 2.0, true)


func _badge(t: String, col: Color) -> void:
	var f := get_theme_default_font()
	var at := Vector2(SIZE.x - 34, 22)
	draw_rect(Rect2(at - Vector2(2, 13), Vector2(30, 17)), Color(0, 0, 0, 0.8))
	draw_string(f, at, t, HORIZONTAL_ALIGNMENT_LEFT, 28, 13, col)


## A small padlock: shackle arc over a body.
func _lock(at: Vector2) -> void:
	var c := Color("e8d8b0")
	draw_arc(at + Vector2(8, 8), 5, PI, TAU, 10, c, 2.0)
	draw_rect(Rect2(at + Vector2(2, 8), Vector2(12, 10)), c)
	draw_rect(Rect2(at + Vector2(7, 11), Vector2(2, 4)), Color(0.1, 0.08, 0.05))
