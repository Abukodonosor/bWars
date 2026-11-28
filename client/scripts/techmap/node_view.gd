## One tech map node: the portrait (or icon), the name, and its state drawn
## on top: bright when owned (with a count), a pulse ring while in
## production, a green edge when buildable now, dim with a lock when locked.
## Hover shows the rich tooltip (tooltip_text.gd); click asks the map to
## light the path to it.
extends Control

signal picked(id: String)

const Badge = preload("res://scripts/ui/unit_class_badge.gd")
const SIZE := Vector2(104, 124)
const PIC := 76.0
const COLORS := {"owned": Color("6fdc6f"), "making": Color("5ab8ff"), "ready": Color("e8d36a"),
	"locked": Color(0.45, 0.42, 0.38), "static": Color("8a6a2a")}
const BG := Color(0.09, 0.07, 0.05, 0.95)
const PATH := Color("ffcf5a")
const TEXT := Color("f2dcae")

var id := ""
var node: Dictionary = {}
var state: Dictionary = {"state": "static"}
var on_path := false
var selected := false
var matched := true
var tooltip_body := ""
var _tex: Texture2D
var _name: Label


func setup(n: Dictionary, picture: Texture2D) -> void:
	id = n["id"]
	node = n
	_tex = picture
	custom_minimum_size = SIZE
	size = SIZE
	# PASS: wheel and middle drag reach the map under the node.
	mouse_filter = Control.MOUSE_FILTER_PASS
	tooltip_text = n["name"]
	_name = Label.new()
	_name.text = n["name"]
	_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_name.add_theme_font_size_override("font_size", 13)
	_name.add_theme_color_override("font_color", TEXT)
	_name.position = Vector2(2, PIC + 8)
	_name.size = Vector2(SIZE.x - 4, SIZE.y - PIC - 8)
	_name.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_name)


func set_picture(t: Texture2D) -> void:
	_tex = t
	queue_redraw()


func set_state(s: Dictionary, path: bool, sel: bool, match_ok: bool) -> void:
	state = s
	on_path = path
	selected = sel
	matched = match_ok
	var dim: bool = s["state"] == "locked" or not match_ok
	modulate = Color(1, 1, 1, 0.45 if dim and not path else 1.0)
	queue_redraw()


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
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
	var round_step: bool = node.get("kind", "") in ["step", "upgrade"]
	var box := Rect2(Vector2.ZERO, SIZE)
	draw_rect(box, BG)
	var pic := Rect2(Vector2((SIZE.x - PIC) / 2.0, 4), Vector2(PIC, PIC))
	if round_step:
		draw_circle(pic.get_center(), PIC / 2.0, Color(0.16, 0.12, 0.08))
	if _tex != null:
		draw_texture_rect(_tex, pic, false, Color(0.55, 0.55, 0.55) if st == "locked" else Color.WHITE)
	Badge.draw(self, pic, str(node.get("class", "")), 6.0, 3.0)
	var w := 3.0 if selected or on_path else 1.5
	draw_rect(box, PATH if on_path else col, false, w)
	if selected:
		draw_rect(box.grow(3), PATH, false, 1.5)
	match st:
		"locked":
			_lock(pic.position + Vector2(PIC - 18, 2))
		"owned":
			if int(state.get("count", 0)) > 0:
				_badge("x%d" % int(state["count"]), col)
		"making":
			draw_arc(pic.get_center(), PIC / 2.0 + 2, 0, TAU * 0.75, 24, col, 3.0)
			_badge("+%d" % int(state.get("making", 0)), col)
	if int(state.get("making", 0)) > 0 and st == "owned":
		draw_arc(pic.get_center(), PIC / 2.0 + 2, 0, TAU * 0.75, 24, COLORS["making"], 2.0)


func _badge(t: String, col: Color) -> void:
	var f := get_theme_default_font()
	var at := Vector2(SIZE.x - 30, 16)
	draw_rect(Rect2(at - Vector2(2, 13), Vector2(28, 16)), Color(0, 0, 0, 0.75))
	draw_string(f, at, t, HORIZONTAL_ALIGNMENT_LEFT, 26, 12, col)


## A small padlock: shackle arc over a body.
func _lock(at: Vector2) -> void:
	var c := Color("d8c8a0")
	draw_arc(at + Vector2(8, 8), 5, PI, TAU, 10, c, 2.0)
	draw_rect(Rect2(at + Vector2(2, 8), Vector2(12, 10)), c)
	draw_rect(Rect2(at + Vector2(7, 11), Vector2(2, 4)), Color(0.1, 0.08, 0.05))
