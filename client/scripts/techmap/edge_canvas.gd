## Draws the tech map's edges under the node views: flow arrows as curves
## with their label (cost, time, inputs), requirements as dashed dependency
## lines. Edges on the selected path are gold and always labelled; the rest
## are labelled only when zoomed in enough to read them.
extends Control

const LINE := Color(0.72, 0.62, 0.45, 0.55)
const REQ := Color(0.6, 0.6, 0.72, 0.5)
const PATH := Color("ffcf5a")
const LABEL := Color("e6d2a8")
const DIM := 0.25
const LABEL_ZOOM := 0.8

var edges: Array = []
## id -> Rect2 of the node view in content space.
var rects: Dictionary = {}
var path: Array = []
var zoom := 1.0
## Ids hidden by the search filter (their edges fade).
var faded: Dictionary = {}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var font := get_theme_default_font()
	for e: Dictionary in edges:
		if not rects.has(e["from"]) or not rects.has(e["to"]):
			continue
		var a: Rect2 = rects[e["from"]]
		var b: Rect2 = rects[e["to"]]
		var on := path.has(e["from"]) and path.has(e["to"])
		var req: bool = e["kind"] == "requires"
		var col := PATH if on else (REQ if req else LINE)
		if faded.has(e["from"]) or faded.has(e["to"]):
			col.a *= DIM
		var pts := _curve(a, b)
		if req:
			_dashed(pts, col, 2.0 if on else 1.2)
		else:
			draw_polyline(pts, col, 2.5 if on else 1.4, true)
			_arrow(pts[pts.size() - 1], pts[pts.size() - 2], col)
		if on and not req or zoom >= LABEL_ZOOM and not req:
			_label(font, e, pts, on)


## Right edge of `a` to left edge of `b` (backwards or same column: arcs under).
static func _curve(a: Rect2, b: Rect2) -> PackedVector2Array:
	var p0 := Vector2(a.end.x, a.get_center().y)
	var p3 := Vector2(b.position.x, b.get_center().y)
	var bend := maxf(40.0, absf(p3.x - p0.x) * 0.45)
	var c1 := p0 + Vector2(bend, 0)
	var c2 := p3 - Vector2(bend, 0)
	if p3.x <= p0.x + 8:
		p0 = Vector2(a.get_center().x, a.end.y)
		p3 = Vector2(b.get_center().x, b.position.y if b.position.y > a.end.y else b.end.y)
		c1 = p0 + Vector2(60, 40)
		c2 = p3 + Vector2(60, 40 if p3.y > p0.y else -40)
	var out := PackedVector2Array()
	for i in 17:
		var t := i / 16.0
		var u := 1.0 - t
		out.append(u * u * u * p0 + 3 * u * u * t * c1 + 3 * u * t * t * c2 + t * t * t * p3)
	return out


func _arrow(tip: Vector2, before: Vector2, col: Color) -> void:
	var d := (tip - before).normalized()
	var side := Vector2(-d.y, d.x) * 5.0
	draw_colored_polygon(PackedVector2Array([tip, tip - d * 10 + side, tip - d * 10 - side]), col)


func _dashed(pts: PackedVector2Array, col: Color, w: float) -> void:
	for i in range(0, pts.size() - 1, 2):
		draw_line(pts[i], pts[i + 1], col, w, true)


func _label(font: Font, e: Dictionary, pts: PackedVector2Array, on: bool) -> void:
	var text: String = e["label"]
	if text.is_empty():
		return
	# Many build and input arrows leave the worker: label them near the target.
	var at: Vector2 = pts[13] if e["kind"] in ["build", "input"] else pts[8]
	var fs := 11
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var box := Rect2(at - Vector2(w / 2.0 + 3, 12), Vector2(w + 6, 15))
	draw_rect(box, Color(0.05, 0.04, 0.03, 0.85))
	draw_string(font, box.position + Vector2(3, 12), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, PATH if on else LABEL)
