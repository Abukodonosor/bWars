## Marks stamped onto minimap images (editor/map/minimap.gd terrain_image,
## used by the editor and the game's minimap, and the lobby preview
## client/scripts/ui/map_preview.gd): blocking props (giant rocks, mushroom
## stems) as dark dots and expansion sites as small pale rings.
extends RefCounted

const ROCK := Color("#26231f")
const SITE := Color("#f2e6b8")
const MAIN := Color("#ffd34a")


## `doodads` and `sites` are map object lists; positions in world units.
static func stamp(img: Image, cell_size: float, doodads: Array, sites: Array) -> void:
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
