## Bold resource glyphs drawn in code, one colour language everywhere:
## food = green leaf and berry, minerals = blue crystal cluster, supply =
## gold bug head, time = clock. Shapes live on a 24x24 grid as polygons with
## a dark outline (offset once and cached), so a draw is a handful of
## polygon calls. texture() rasterises the same shapes to a cached
## ImageTexture for 3D billboards. Sizes in use: 14, 18, 24, 32 px.
@tool
extends RefCounted

const FOOD := Color("7ddc4a")
const MINERALS := Color("4fb3ff")
const SUPPLY := Color("ffcf5a")
const TIME := Color("f2dcae")
const OUTLINE := Color("120c06")
const RED := Color("ff4a3a")
const COLORS := {"food": FOOD, "minerals": MINERALS, "supply": SUPPLY, "time": TIME}
const KINDS := ["food", "minerals", "supply", "time"]
const SIZES := [14, 18, 24, 32]
## Outline width in grid units (about 1.8 px at 24 px).
const OUT := 1.8

## kind -> {"fills": [[poly, color]], "outlines": [poly]}
static var _shapes := {}
## "kind:px:mode" -> ImageTexture
static var _textures := {}


## The glyph as a Control (resource_icon.gd) sized px; mode "" | "short" | "off".
static func make(kind: String, px: int = 18, mode := "") -> Control:
	var icon: Control = load("res://scripts/ui/resource_icon.gd").new()
	icon.kind = kind
	icon.mode = mode
	icon.custom_minimum_size = Vector2(px, px)
	return icon


## The colour of `kind` after the mode tint (red when short, grey when off).
static func tint(c: Color, mode: String) -> Color:
	match mode:
		"short":
			return c.lerp(RED, 0.6)
		"off":
			var g := c.get_luminance() * 0.55
			return Color(g, g, g, c.a)
	return c


## Draws `kind` into `rect` on any CanvasItem (from its _draw).
static func draw(ci: CanvasItem, kind: String, rect: Rect2, mode := "") -> void:
	var sh := shape(kind)
	if sh.is_empty():
		return
	var s := minf(rect.size.x, rect.size.y) / 24.0
	if s <= 0.0:
		return
	var at := rect.position + (rect.size - Vector2(24, 24) * s) / 2.0
	ci.draw_set_transform(at, 0.0, Vector2(s, s))
	var out := OUTLINE if mode != "off" else Color(0.08, 0.08, 0.08)
	for p: PackedVector2Array in sh["outlines"]:
		ci.draw_colored_polygon(p, out)
		ci.draw_polyline(p + PackedVector2Array([p[0]]), out, 1.0 / s, true)
	for f: Array in sh["fills"]:
		ci.draw_colored_polygon(f[0], tint(f[1], mode))
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Cached texture of `kind` at px (for Sprite3D and TextureRects).
static func texture(kind: String, px: int = 32, mode := "") -> ImageTexture:
	var key := "%s:%d:%s" % [kind, px, mode]
	if _textures.has(key):
		return _textures[key]
	var sh := shape(kind)
	var img := Image.create(px, px, false, Image.FORMAT_RGBA8)
	var s := 24.0 / px
	var sub := 3 if px <= 48 else 2
	for y in px:
		for x in px:
			var acc := Color(0, 0, 0, 0)
			for sy in sub:
				for sx in sub:
					var p := Vector2(x + (sx + 0.5) / sub, y + (sy + 0.5) / sub) * s
					acc += _sample(sh, p, mode)
			acc /= float(sub * sub)
			if acc.a > 0.0:
				img.set_pixel(x, y, Color(acc.r / acc.a, acc.g / acc.a, acc.b / acc.a, acc.a))
	if px >= 48:
		img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	_textures[key] = tex
	return tex


## Premultiplied colour at grid point p: top fill, else outline, else clear.
static func _sample(sh: Dictionary, p: Vector2, mode: String) -> Color:
	var fills: Array = sh["fills"]
	for i in range(fills.size() - 1, -1, -1):
		if Geometry2D.is_point_in_polygon(p, fills[i][0]):
			var c := tint(fills[i][1], mode)
			return Color(c.r, c.g, c.b, 1.0)
	for o: PackedVector2Array in sh["outlines"]:
		if Geometry2D.is_point_in_polygon(p, o):
			return Color(OUTLINE.r, OUTLINE.g, OUTLINE.b, 1.0)
	return Color(0, 0, 0, 0)


static func shape(kind: String) -> Dictionary:
	if not _shapes.has(kind):
		var layers := _layers(kind)
		if layers.is_empty():
			return {}
		var fills: Array = []
		var outlines: Array = []
		for l: Array in layers:
			fills.append([l[0], l[1]])
			if l.size() > 2 and l[2]:
				for o in Geometry2D.offset_polygon(l[0], OUT, Geometry2D.JOIN_ROUND):
					outlines.append(o)
		_shapes[kind] = {"fills": fills, "outlines": outlines}
	return _shapes[kind]


## [polygon, colour, outlined?] bottom to top, on the 24x24 grid.
static func _layers(kind: String) -> Array:
	match kind:
		"food":
			var leaf := PackedVector2Array()
			for i in 18:
				var t := i / 18.0 * TAU
				var w := 5.6 * pow(absf(sin(t)), 0.8) * signf(sin(t))
				leaf.append(Vector2(10.5, 10.5) + Vector2(w, -cos(t) * 8.6).rotated(0.7))
			return [
				[_bar(Vector2(4.5, 20.5), Vector2(8.0, 16.5), 2.4), Color("4f9a2c"), true],
				[leaf, FOOD, true],
				[_bar(Vector2(6.8, 15.0), Vector2(14.6, 6.4), 1.4), Color("3d8a22")],
				[_circle(Vector2(8.6, 8.4), 1.7, 8), Color("d4f7b0")],
				[_circle(Vector2(17.0, 17.0), 4.6, 14), Color("b4ec4a"), true],
				[_circle(Vector2(15.6, 15.6), 1.4, 8), Color.WHITE],
			]
		"minerals":
			var side := MINERALS.darkened(0.22)
			return [
				[PackedVector2Array([Vector2(4, 10), Vector2(8, 12), Vector2(9, 21), Vector2(3.5, 21), Vector2(2, 14)]), side, true],
				[PackedVector2Array([Vector2(19.5, 8), Vector2(22, 13), Vector2(21, 21), Vector2(15, 21), Vector2(16, 12)]), side, true],
				[PackedVector2Array([Vector2(12, 2), Vector2(16.5, 8), Vector2(15.5, 21.5), Vector2(8.5, 21.5), Vector2(7.5, 8)]), MINERALS, true],
				[PackedVector2Array([Vector2(12, 2), Vector2(16.5, 8), Vector2(12, 10)]), Color("a8dcff")],
				[PackedVector2Array([Vector2(12, 10), Vector2(16.5, 8), Vector2(15.5, 21.5), Vector2(12, 21.5)]), MINERALS.darkened(0.12)],
				[_bar(Vector2(10.0, 9.5), Vector2(9.6, 17.5), 1.5), Color.WHITE],
				[_bar(Vector2(4.2, 13.0), Vector2(4.6, 17.0), 1.0), Color("dff2ff")],
			]
		"supply":
			var eye := Color("2a1a05")
			return [
				[_bar(Vector2(9.5, 9), Vector2(6, 3), 2.2), SUPPLY, true],
				[_bar(Vector2(14.5, 9), Vector2(18, 3), 2.2), SUPPLY, true],
				[_circle(Vector2(5.8, 2.8), 1.9, 8), SUPPLY, true],
				[_circle(Vector2(18.2, 2.8), 1.9, 8), SUPPLY, true],
				[_circle(Vector2(12, 14.5), 7.6, 18), SUPPLY, true],
				[_circle(Vector2(9.6, 10.6), 1.6, 8), Color("fff2c4")],
				[_circle(Vector2(9.0, 14.0), 2.0, 10), eye],
				[_circle(Vector2(15.0, 14.0), 2.0, 10), eye],
				[_circle(Vector2(8.4, 13.4), 0.7, 6), Color.WHITE],
				[_circle(Vector2(14.4, 13.4), 0.7, 6), Color.WHITE],
				[PackedVector2Array([Vector2(9.5, 18.2), Vector2(14.5, 18.2), Vector2(12, 20.6)]), eye],
			]
		"time":
			return [
				[_circle(Vector2(12, 12), 9.0, 20), TIME, true],
				[_circle(Vector2(12, 12), 6.6, 18), Color("2a2014")],
				[_bar(Vector2(12, 12), Vector2(12, 6.5), 1.8), TIME],
				[_bar(Vector2(12, 12), Vector2(15.5, 13.8), 1.8), TIME],
			]
	return []


static func _circle(c: Vector2, r: float, n: int) -> PackedVector2Array:
	var p := PackedVector2Array()
	for i in n:
		p.append(c + Vector2.from_angle(i * TAU / n) * r)
	return p


## A thick segment as a polygon (so it gets the outline too).
static func _bar(a: Vector2, b: Vector2, w: float) -> PackedVector2Array:
	var n := (b - a).normalized().orthogonal() * w / 2.0
	return PackedVector2Array([a + n, b + n, b - n, a - n])
