## Marks stamped onto minimap images (editor/map/minimap.gd terrain_image,
## used by the editor and the game's minimap, and the lobby preview
## client/scripts/ui/map_preview.gd): frames as thin soft lines (ridges dark,
## tracks and slopes pale; zones and labels draw none), blocking props (giant
## rocks, mushroom stems) as dark dots and expansion sites as small pale rings.
extends RefCounted

const Styles = preload("res://scripts/terrain_frames/frame_styles.gd")

const ROCK := Color("#26231f")
const SITE := Color("#f2e6b8")
const MAIN := Color("#ffd34a")


## `doodads` and `sites` are map object lists; positions in world units.
static func stamp(img: Image, cell_size: float, doodads: Array, sites: Array, frames: Array = []) -> void:
	for f: Variant in frames:
		if f is Dictionary and Styles.MINIMAP.has(str(f.get("type", ""))):
			_line(img, f, cell_size, Styles.MINIMAP[str(f["type"])])
	for d: Variant in doodads:
		if d is Dictionary and bool(d.get("blocking", false)):
			var r := maxf(0.6, float(d.get("radius", 0.8 * float(d.get("scale", 1.0)))) / cell_size)
			_disc(img, float(d.get("x", 0)) / cell_size, float(d.get("y", 0)) / cell_size, r, ROCK)
	for s: Variant in sites:
		if s is Dictionary:
			_ring(img, float(s.get("x", 0)) / cell_size, float(s.get("y", 0)) / cell_size,
				maxf(2.0, float(s.get("radius", 6.0)) / cell_size), MAIN if s.has("player") else SITE)


static func _disc(img: Image, cx: float, cy: float, r: float, c: Color) -> void:
	for y in range(int(cy - r), int(cy + r) + 1):
		for x in range(int(cx - r), int(cx + r) + 1):
			if x >= 0 and y >= 0 and x < img.get_width() and y < img.get_height() \
					and Vector2(x + 0.5 - cx, y + 0.5 - cy).length() <= r + 0.25:
				img.set_pixel(x, y, c)


static func _ring(img: Image, cx: float, cy: float, r: float, c: Color) -> void:
	for i in 24:
		var a := TAU * i / 24.0
		var x := int(cx + cos(a) * r)
		var y := int(cy + sin(a) * r)
		if x >= 0 and y >= 0 and x < img.get_width() and y < img.get_height():
			img.set_pixel(x, y, c)


## Half-strength blend along the polyline, one sample per half cell.
static func _line(img: Image, f: Dictionary, cell_size: float, c: Color) -> void:
	var pts: Array = f.get("points", [])
	if bool(f.get("closed", false)) and pts.size() > 2:
		pts = pts + [pts[0]]
	for i in pts.size() - 1:
		var a := Vector2(float(pts[i][0]), float(pts[i][1])) / cell_size
		var b := Vector2(float(pts[i + 1][0]), float(pts[i + 1][1])) / cell_size
		var n := maxi(1, int(a.distance_to(b) * 2.0))
		for k in n + 1:
			var p := a.lerp(b, float(k) / n)
			var x := int(p.x)
			var y := int(p.y)
			if x >= 0 and y >= 0 and x < img.get_width() and y < img.get_height():
				img.set_pixel(x, y, img.get_pixel(x, y).lerp(c, 0.45))
