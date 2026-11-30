## The result banner of the end panel. VICTORY: gold title over a slowly
## turning sunburst with rising sparks. DEFEAT: muted red-grey title split
## by drawn cracks. DRAW / error: plain. Drawn in code (no assets) and
## animated only while visible.
extends Control

const Style = preload("res://scripts/ui/menu_style.gd")

const WIN := Color("ffcf5a")
const LOSE := Color("9a6a62")
const ERROR := Color("e8473a")
const RAYS := 18
const SPARKS := 40

## The banner text label (tests read `title.text`).
var title: Label
var result := ""
var _spin := 0.0
var _sparks: Array[Vector3] = []   # x, y, speed
var _rng := RandomNumberGenerator.new()


## Built in _init so it works before (or without) entering the tree.
func _init() -> void:
	custom_minimum_size = Vector2(560, 130)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	title = Style.title("", 76)
	title.set_anchors_preset(Control.PRESET_FULL_RECT)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.add_theme_constant_override("outline_size", 10)
	title.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	add_child(title)
	_rng.seed = 7


## kind: "victory" | "defeat" | "draw" | "error".
func set_result(kind: String, text: String) -> void:
	result = kind
	title.text = text
	title.add_theme_color_override("font_color", {"victory": WIN, "defeat": LOSE, "error": ERROR}.get(kind, Style.TEXT))
	_sparks.clear()
	if kind == "victory":
		for i in SPARKS:
			_sparks.append(Vector3(_rng.randf(), _rng.randf(), _rng.randf_range(0.08, 0.25)))
	queue_redraw()


func _process(delta: float) -> void:
	if not is_visible_in_tree() or result != "victory":
		return
	_spin += delta * 0.15
	for i in _sparks.size():
		var s := _sparks[i]
		s.y -= s.z * delta
		if s.y < 0.0:
			s = Vector3(_rng.randf(), 1.0, s.z)
		_sparks[i] = s
	queue_redraw()


func _draw() -> void:
	var c := size / 2.0
	match result:
		"victory":
			var r := size.length()
			for i in RAYS:
				var a := _spin + TAU * i / RAYS
				var w := TAU / RAYS * 0.28
				draw_colored_polygon(PackedVector2Array([c, c + Vector2.from_angle(a - w) * r,
					c + Vector2.from_angle(a + w) * r]), Color(1.0, 0.81, 0.35, 0.10))
			for s in _sparks:
				draw_circle(Vector2(s.x * size.x, s.y * size.y), 1.5 + s.z * 6.0, Color(1.0, 0.85, 0.4, 0.4 + s.y * 0.4))
		"defeat":
			draw_rect(Rect2(Vector2.ZERO, size), Color(0.18, 0.08, 0.07, 0.35))
			var crack := Color(0.05, 0.03, 0.03, 0.9)
			_crack(c + Vector2(-180, -50), [Vector2(40, 30), Vector2(25, 40), Vector2(55, 20)], crack)
			_crack(c + Vector2(90, -55), [Vector2(-20, 45), Vector2(30, 35), Vector2(-15, 40)], crack)
			_crack(c + Vector2(-20, 60), [Vector2(30, -25), Vector2(45, -10)], crack)


func _crack(from: Vector2, steps: Array, col: Color) -> void:
	var p := from
	for d: Vector2 in steps:
		draw_line(p, p + d, col, 3.0)
		draw_line(p + d, p + d + Vector2(d.y, -d.x) * 0.3, col, 1.5)
		p += d
