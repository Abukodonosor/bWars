## Marks stamped onto minimap images (editor/map/minimap.gd terrain_image,
## used by the editor and the game's minimap, and the lobby preview
## client/scripts/ui/map_preview.gd): frames as thin soft lines (ridges dark,
## tracks and slopes pale; zones and labels draw none), blocking props as dark
## blobs (big prop kit: mushroom caps as wide soft blobs, rocks with a pale
## outline, long props as their footprint circles, so lanes read at a glance)
## and expansion sites as small pale rings.
extends RefCounted

const Styles = preload("res://scripts/terrain_frames/frame_styles.gd")
const PropTable = preload("res://scripts/props/prop_table.gd")

const ROCK := Color("#26231f")
const CAP := Color("#3a2a24")
const OUTLINE := Color("#6b645a")
const SITE := Color("#f2e6b8")
const MAIN := Color("#ffd34a")


## `doodads` and `sites` are map object lists; positions in world units.
static func stamp(img: Image, cell_size: float, doodads: Array, sites: Array, frames: Array = []) -> void:
	for f: Variant in frames:
		if f is Dictionary and Styles.MINIMAP.has(str(f.get("type", ""))):
			_line(img, f, cell_size, Styles.MINIMAP[str(f["type"])])
	for layer in 2:
		for d: Variant in doodads:
			if d is Dictionary and bool(d.get("blocking", false)):
				_prop(img, d, cell_size, layer)
	for s: Variant in sites:
		if s is Dictionary:
			_ring(img, float(s.get("x", 0)) / cell_size, float(s.get("y", 0)) / cell_size,
				maxf(2.0, float(s.get("radius", 6.0)) / cell_size), MAIN if s.has("player") else SITE)


## One blocking prop: layer 0 its canopy blob (caps wider than the stem) or
## a pale rock outline, layer 1 its footprint.
static func _prop(img: Image, d: Dictionary, cell_size: float, layer: int) -> void:
	var e: Variant = PropTable.entry(str(d.get("doodad", "")))
	var s := float(d.get("scale", 1.0))
	var x := float(d.get("x", 0)) / cell_size
	var y := float(d.get("y", 0)) / cell_size
	var r := maxf(0.6, float(d.get("radius", 0.8 * s)) / cell_size)
	var foot: Variant = d.get("footprint")
	var blob := float(e.get("blob", 0.0)) * s / cell_size if e is Dictionary else 0.0
	if layer == 0:
		if blob > r * 1.2:
			_disc(img, x, y, blob, CAP, 0.75)
		elif blob > 0.0 and not foot is Array:
			_disc(img, x, y, r + 0.7, OUTLINE, 0.6)
		return
	if foot is Array and not (foot as Array).is_empty():
		for c: Variant in foot:
			_disc(img, float(c[0]) / cell_size, float(c[1]) / cell_size, maxf(0.6, float(c[2]) / cell_size), ROCK)
	else:
		_disc(img, x, y, r, ROCK)


static func _disc(img: Image, cx: float, cy: float, r: float, c: Color, mix := 1.0) -> void:
	for y in range(int(cy - r), int(cy + r) + 1):
		for x in range(int(cx - r), int(cx + r) + 1):
			if x >= 0 and y >= 0 and x < img.get_width() and y < img.get_height() \
					and Vector2(x + 0.5 - cx, y + 0.5 - cy).length() <= r + 0.25:
				img.set_pixel(x, y, c if mix >= 1.0 else img.get_pixel(x, y).lerp(c, mix))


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
