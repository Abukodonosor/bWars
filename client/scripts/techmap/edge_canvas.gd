## Draws everything under the tech map's node views: the subtle swim-lane
## bands of the building columns, the column titles, then the routed edges
## (edge_router.gd). Flow edges are solid with an arrowhead, requirements
## dashed. Labels sit on a small pill at mid-edge and only show for the
## hovered node's edges and the selected path, so the map stays clean; a
## label that would overlap one already drawn moves aside or is skipped.
extends Control

const LINE := Color(0.78, 0.66, 0.46, 0.6)
const REQ := Color(0.62, 0.64, 0.78, 0.5)
const HOVER := Color(0.98, 0.88, 0.66, 0.95)
const PATH := Color("ffcf5a")
const LABEL := Color("f6e6c4")
const PILL := Color(0.05, 0.035, 0.02, 0.92)
const DIM := 0.18
const TITLE := Color("e8c878")

var edges: Array = []
## Edge index -> {"pts", "mid"} from edge_router.gd.
var routes: Array = []
var path: Array = []
var hover := ""
var zoom := 1.0
## Ids hidden by the search filter (their edges fade).
var faded: Dictionary = {}
## Ids collapsed away (their edges are not drawn).
var folded_away: Dictionary = {}
## [{"rect": Rect2, "title", "color": Color}] lane bands, content space.
var bands: Array = []
## [{"at": Vector2, "text"}] column titles.
var titles: Array = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var font := get_theme_default_font()
	_draw_bands(font)
	var focus_on := not path.is_empty()
	var later: Array = []
	for i in edges.size():
		var e: Dictionary = edges[i]
		if i >= routes.size() or routes[i].is_empty() or folded_away.has(e["from"]) or folded_away.has(e["to"]):
			continue
		var on: bool = path.has(e["from"]) and path.has(e["to"])
		var hot: bool = not hover.is_empty() and (e["from"] == hover or e["to"] == hover)
		if on or hot:
			later.append([i, on, hot])
			continue
		var col := REQ if e["kind"] == "requires" else LINE
		if focus_on or faded.has(e["from"]) or faded.has(e["to"]):
			col.a *= DIM
		_edge(e, routes[i]["pts"], col, 1.3)
	# Highlighted edges last, so they read on top of the bundle.
	var placed: Array[Rect2] = []
	for l: Array in later:
		var e: Dictionary = edges[l[0]]
		_edge(e, routes[l[0]]["pts"], PATH if l[1] else HOVER, 2.6)
	for l: Array in later:
		_label(font, edges[l[0]], routes[l[0]]["mid"], l[1], placed)


func _edge(e: Dictionary, pts: PackedVector2Array, col: Color, w: float) -> void:
	if e["kind"] == "requires":
		_dashed(pts, col, w * 0.9)
	else:
		draw_polyline(pts, col, w, true)
	_arrow(pts[pts.size() - 1], pts[pts.size() - 2], col, w)


func _draw_bands(font: Font) -> void:
	for i in bands.size():
		var b: Dictionary = bands[i]
		var r: Rect2 = b["rect"]
		var c: Color = b["color"]
		draw_rect(r, Color(c, 0.07 if i % 2 == 0 else 0.11))
		draw_rect(Rect2(r.position, Vector2(4, r.size.y)), Color(c, 0.7))
		# Vertical title in the band's left margin, reading upward, clear of the nodes.
		draw_set_transform(Vector2(r.position.x + 18, r.end.y - 8), -PI / 2.0)
		draw_string(font, Vector2.ZERO, str(b["short"]).to_upper(), HORIZONTAL_ALIGNMENT_LEFT,
			r.size.y - 16, 12, Color(c.lightened(0.35), 0.95))
		draw_set_transform(Vector2.ZERO, 0.0)
	for t: Dictionary in titles:
		draw_string(font, t["at"], t["text"], HORIZONTAL_ALIGNMENT_CENTER, 180, 16, TITLE)


func _arrow(tip: Vector2, before: Vector2, col: Color, w: float) -> void:
	var d := (tip - before).normalized()
	var s := 3.5 + w
	var side := Vector2(-d.y, d.x) * s * 0.6
	draw_colored_polygon(PackedVector2Array([tip, tip - d * s * 1.6 + side, tip - d * s * 1.6 - side]), col)


## Dashes of fixed length along the polyline, whatever its point spacing.
func _dashed(pts: PackedVector2Array, col: Color, w: float) -> void:
	var on := true
	var left := 7.0
	for i in pts.size() - 1:
		var a := pts[i]
		var b := pts[i + 1]
		var seg := a.distance_to(b)
		var t := 0.0
		while t < seg:
			var step := minf(left, seg - t)
			if on:
				draw_line(a.lerp(b, t / seg), a.lerp(b, (t + step) / seg), col, w, true)
			t += step
			left -= step
			if left <= 0.0:
				on = not on
				left = 7.0 if on else 5.0


func _label(font: Font, e: Dictionary, at: Vector2, on: bool, placed: Array[Rect2]) -> void:
	var text: String = e["label"]
	if text.is_empty():
		return
	var fs := 12
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var base := Rect2(at - Vector2(w / 2.0 + 7, 10), Vector2(w + 14, 19))
	var box := Rect2()
	for dy: float in [0.0, 21.0, -21.0, 42.0, -42.0, INF]:
		if is_inf(dy):
			return
		box = Rect2(base.position + Vector2(0, dy), base.size)
		if not placed.any(func(p: Rect2) -> bool: return p.intersects(box)):
			break
	placed.append(box)
	var sb := StyleBoxFlat.new()
	sb.bg_color = PILL
	sb.border_color = PATH if on else HOVER
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(9)
	draw_style_box(sb, box)
	draw_string(font, box.position + Vector2(7, 14), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, PATH if on else LABEL)
