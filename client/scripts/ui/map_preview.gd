## Minimap thumbnails drawn from a map JSON (no rendering): terrain colours
## per cell, shaded by height, resource fields as dots and the start
## locations as player-coloured squares. Cached per path.
extends RefCounted

const Marks = preload("res://editor/map/minimap_marks.gd")

const PLAYER_COLORS: Array[Color] = [Color("e8473a"), Color("4a8ee8"), Color("4ac46a"), Color("e8c84a")]
const FOOD := Color("9be05a")
const MINERALS := Color("7fd8ff")

static var _cache := {}


static func texture(path: String) -> Texture2D:
	if _cache.has(path):
		return _cache[path]
	var j: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	var tex: Texture2D = null
	if j is Dictionary:
		tex = ImageTexture.create_from_image(image(j))
	_cache[path] = tex
	return tex


static func image(m: Dictionary) -> Image:
	var w := maxi(1, int(m.get("width", 64)))
	var h := maxi(1, int(m.get("height", 64)))
	var cell := float(m.get("cell_size", 2.0))
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color("2a2414"))
	var types: Array = m.get("terrain_types", [])
	var colors: Array[Color] = []
	for t: Variant in types:
		var c := str((t as Dictionary).get("color", "#556b2f")) if t is Dictionary else "#556b2f"
		colors.append(Color.html(c) if Color.html_is_valid(c) else Color("556b2f"))
	var rows: Array = m.get("terrain", [])
	var heights: Array = m.get("heights", [])
	for y in mini(h, rows.size()):
		var row := str(rows[y])
		for x in mini(w, row.length()):
			var i := row.unicode_at(x) - 48
			var c: Color = colors[i] if i >= 0 and i < colors.size() else Color("556b2f")
			img.set_pixel(x, y, _shade(c, heights, x, y))
	Marks.stamp(img, cell, m.get("doodads", []), m.get("expansion_sites", []))
	for r: Variant in m.get("resources", []):
		if r is Dictionary:
			var col := FOOD if str(r.get("resource", "")) == "food" else MINERALS
			_dot(img, float(r.get("x", 0)) / cell, float(r.get("y", 0)) / cell, 1, col)
	for s: Variant in m.get("start_locations", []):
		if s is Dictionary:
			var p := int(s.get("player", 0))
			_dot(img, float(s.get("x", 0)) / cell, float(s.get("y", 0)) / cell, 2,
				PLAYER_COLORS[p % PLAYER_COLORS.size()])
	return img


## Lighter on high ground, darker in hollows.
static func _shade(c: Color, heights: Array, x: int, y: int) -> Color:
	if y >= heights.size() or not heights[y] is Array or x >= (heights[y] as Array).size():
		return c
	var v := clampf((float(heights[y][x]) - 10.0) / 20.0, -0.4, 0.4)
	return c.lightened(v) if v > 0.0 else c.darkened(-v)


static func _dot(img: Image, cx: float, cy: float, r: int, c: Color) -> void:
	for dy in range(-r, r + 1):
		for dx in range(-r, r + 1):
			var x := int(cx) + dx
			var y := int(cy) + dy
			if x >= 0 and y >= 0 and x < img.get_width() and y < img.get_height():
				img.set_pixel(x, y, c)
