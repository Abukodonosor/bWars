## The one node frame of the tech map and the Evolve panel: a dark chitin
## card with rounded corners, a role-coloured header strip, a state-coloured
## border (gold when selected or on the path) and a soft glow when ready or
## hovered. Static drawing helpers, used from any _draw().
##
##   NodeFrame.draw(self, Rect2(Vector2.ZERO, size), role_col, state_col, {"hover": true})
extends RefCounted

const BG := Color(0.085, 0.064, 0.042, 0.97)
const BG_DIM := Color(0.065, 0.062, 0.058, 0.9)
const GOLD := Color("ffcf5a")
const STRIP := 5.0
const RADIUS := 7


## `flags`: "dim", "hover", "selected", "path", "glow" (bools).
static func draw(ci: CanvasItem, box: Rect2, role_col: Color, state_col: Color, flags: Dictionary = {}) -> void:
	var dim: bool = flags.get("dim", false)
	var hot: bool = flags.get("selected", false) or flags.get("path", false)
	var sb := StyleBoxFlat.new()
	sb.bg_color = BG_DIM if dim else BG
	sb.border_color = GOLD if hot else state_col
	sb.set_border_width_all(3 if hot else (2 if flags.get("hover", false) else 1))
	sb.set_corner_radius_all(RADIUS)
	sb.anti_aliasing = true
	if flags.get("glow", false) or flags.get("hover", false) or hot:
		sb.shadow_color = Color(GOLD if hot else state_col, 0.45 if flags.get("hover", false) else 0.3)
		sb.shadow_size = 7
	ci.draw_style_box(sb, box)
	var strip := StyleBoxFlat.new()
	strip.bg_color = Color(role_col, 0.45 if dim else 0.95)
	strip.corner_radius_top_left = RADIUS
	strip.corner_radius_top_right = RADIUS
	strip.anti_aliasing = true
	ci.draw_style_box(strip, Rect2(box.position + Vector2(1, 1), Vector2(box.size.x - 2, STRIP)))
	if flags.get("selected", false):
		var ring := StyleBoxFlat.new()
		ring.draw_center = false
		ring.border_color = Color(GOLD, 0.6)
		ring.set_border_width_all(1)
		ring.set_corner_radius_all(RADIUS + 3)
		ci.draw_style_box(ring, box.grow(4))


## The tech map's line style for tree links: rounded orthogonal elbow.
static func elbow(a: Vector2, b: Vector2, vertical := true) -> PackedVector2Array:
	var pts := PackedVector2Array()
	if vertical:
		var mid := (a.y + b.y) / 2.0
		pts = PackedVector2Array([a, Vector2(a.x, mid), Vector2(b.x, mid), b])
	else:
		var mx := (a.x + b.x) / 2.0
		pts = PackedVector2Array([a, Vector2(mx, a.y), Vector2(mx, b.y), b])
	var out := PackedVector2Array([pts[0]])
	for i in range(1, pts.size() - 1):
		var c := pts[i]
		var r := minf(8.0, minf(c.distance_to(pts[i - 1]), c.distance_to(pts[i + 1])) / 2.0)
		if r < 0.5:
			out.append(c)
			continue
		var s := c + (pts[i - 1] - c).normalized() * r
		var e := c + (pts[i + 1] - c).normalized() * r
		for k in 5:
			var t := k / 4.0
			out.append(s.lerp(c, t).lerp(c.lerp(e, t), t))
	out.append(pts[pts.size() - 1])
	return out


## Arrowhead at `tip` coming from `before`.
static func arrow(ci: CanvasItem, tip: Vector2, before: Vector2, col: Color, s: float = 5.5) -> void:
	var d := (tip - before).normalized()
	var side := Vector2(-d.y, d.x) * s * 0.6
	ci.draw_colored_polygon(PackedVector2Array([tip, tip - d * s * 1.6 + side, tip - d * s * 1.6 - side]), col)
