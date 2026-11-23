## Toolbar icons drawn in code (supersampled vector shapes), so the editor
## needs no image assets and every icon matches the theme's colour.
extends RefCounted

const SS := 4  # samples per pixel axis

static var _cache: Dictionary = {}


static func get_icon(icon_name: String, size: int = 18, color: Color = Color("#d9dce1")) -> Texture2D:
	var key := "%s/%d/%s" % [icon_name, size, color.to_html()]
	if _cache.has(key):
		return _cache[key]
	var tex := ImageTexture.create_from_image(_render(_shapes(icon_name), size, color))
	_cache[key] = tex
	return tex


static func dot(size: int, color: Color) -> Texture2D:
	return get_icon("dot", size, color)


## A filled swatch with a thin outline, for terrain and player colours.
static func swatch(size: int, color: Color) -> Texture2D:
	var key := "swatch/%d/%s" % [size, color.to_html()]
	if _cache.has(key):
		return _cache[key]
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in size:
		for x in size:
			var edge := x == 0 or y == 0 or x == size - 1 or y == size - 1
			img.set_pixel(x, y, color.darkened(0.45) if edge else color)
	var tex := ImageTexture.create_from_image(img)
	_cache[key] = tex
	return tex


static func _render(shapes: Array, size: int, color: Color) -> Image:
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var n := size * SS
	for py in size:
		for px in size:
			var hits := 0
			for sy in SS:
				for sx in SS:
					var p := Vector2((px * SS + sx + 0.5) / n, (py * SS + sy + 0.5) / n)
					if _inside(shapes, p):
						hits += 1
			img.set_pixel(px, py, Color(color, color.a * hits / float(SS * SS)))
	return img


static func _inside(shapes: Array, p: Vector2) -> bool:
	var hit := false
	for s: Dictionary in shapes:
		var inside := false
		if s.has("poly"):
			inside = Geometry2D.is_point_in_polygon(p, s["poly"])
		elif s.has("line"):
			var pts: PackedVector2Array = s["line"]
			for i in pts.size() - 1:
				if p.distance_to(Geometry2D.get_closest_point_to_segment(p, pts[i], pts[i + 1])) <= s["w"] / 2.0:
					inside = true
					break
		elif s.has("circle"):
			var d := p.distance_to(s["circle"])
			inside = d <= s["r"] if s.get("w", 0.0) == 0.0 else absf(d - s["r"]) <= s["w"] / 2.0
		elif s.has("rect"):
			var r: Rect2 = s["rect"]
			if s.get("w", 0.0) == 0.0:
				inside = r.has_point(p)
			else:
				var w: float = s["w"] / 2.0
				inside = r.grow(w).has_point(p) and not r.grow(-w).has_point(p)
		if s.get("cut", false):
			if inside:
				hit = false
		elif inside:
			hit = true
	return hit


static func _arc(c: Vector2, r: float, a0: float, a1: float, steps: int = 14) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in steps + 1:
		var a := deg_to_rad(lerpf(a0, a1, float(i) / steps))
		pts.append(c + Vector2(cos(a), sin(a)) * r)
	return pts


static func _p(arr: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in range(0, arr.size(), 2):
		out.append(Vector2(arr[i], arr[i + 1]))
	return out


static func _shapes(icon_name: String) -> Array:
	const W := 0.11
	match icon_name:
		"dot":
			return [{"circle": Vector2(0.5, 0.5), "r": 0.45}]
		"play":
			return [{"poly": _p([0.28, 0.16, 0.84, 0.5, 0.28, 0.84])}]
		"stop":
			return [{"rect": Rect2(0.22, 0.22, 0.56, 0.56)}]
		"save":
			return [{"rect": Rect2(0.16, 0.16, 0.68, 0.68), "w": W},
				{"rect": Rect2(0.32, 0.16, 0.34, 0.22)},
				{"rect": Rect2(0.3, 0.56, 0.4, 0.28), "w": 0.08}]
		"open":
			return [{"line": _p([0.12, 0.8, 0.12, 0.22, 0.4, 0.22, 0.48, 0.32, 0.86, 0.32, 0.86, 0.8, 0.12, 0.8]), "w": W}]
		"new":
			return [{"line": _p([0.24, 0.12, 0.6, 0.12, 0.78, 0.3, 0.78, 0.88, 0.24, 0.88, 0.24, 0.12]), "w": W},
				{"line": _p([0.58, 0.12, 0.58, 0.32, 0.78, 0.32]), "w": 0.08}]
		"undo":
			return [{"line": _arc(Vector2(0.52, 0.56), 0.27, 200, 400), "w": W},
				{"poly": _p([0.1, 0.42, 0.38, 0.42, 0.22, 0.66])}]
		"redo":
			return [{"line": _arc(Vector2(0.48, 0.56), 0.27, 140, -60), "w": W},
				{"poly": _p([0.9, 0.42, 0.62, 0.42, 0.78, 0.66])}]
		"raise":
			return [{"poly": _p([0.5, 0.1, 0.84, 0.48, 0.62, 0.48, 0.62, 0.68, 0.38, 0.68, 0.38, 0.48, 0.16, 0.48])},
				{"rect": Rect2(0.12, 0.78, 0.76, 0.1)}]
		"lower":
			return [{"poly": _p([0.5, 0.7, 0.84, 0.32, 0.62, 0.32, 0.62, 0.1, 0.38, 0.1, 0.38, 0.32, 0.16, 0.32])},
				{"rect": Rect2(0.12, 0.78, 0.76, 0.1)}]
		"smooth":
			var pts := PackedVector2Array()
			for i in 21:
				var x := 0.1 + 0.8 * i / 20.0
				pts.append(Vector2(x, 0.5 + 0.16 * sin(x * TAU * 1.25)))
			return [{"line": pts, "w": W}, {"rect": Rect2(0.12, 0.8, 0.76, 0.08)}]
		"flatten":
			return [{"poly": _p([0.1, 0.82, 0.28, 0.4, 0.72, 0.4, 0.9, 0.82])},
				{"rect": Rect2(0.22, 0.22, 0.56, 0.08)}]
		"noise":
			return [{"line": _p([0.1, 0.7, 0.24, 0.36, 0.36, 0.6, 0.5, 0.2, 0.62, 0.56, 0.76, 0.34, 0.9, 0.66]), "w": W},
				{"rect": Rect2(0.12, 0.82, 0.76, 0.08)}]
		"paint":
			return [{"circle": Vector2(0.34, 0.68), "r": 0.2},
				{"line": _p([0.46, 0.54, 0.84, 0.14]), "w": 0.13}]
		"select":
			return [{"poly": _p([0.22, 0.1, 0.78, 0.56, 0.52, 0.58, 0.66, 0.86, 0.54, 0.9, 0.42, 0.62, 0.22, 0.8])}]
		"add":
			return [{"rect": Rect2(0.44, 0.16, 0.12, 0.68)}, {"rect": Rect2(0.16, 0.44, 0.68, 0.12)}]
		"duplicate":
			return [{"rect": Rect2(0.14, 0.14, 0.48, 0.48), "w": W}, {"rect": Rect2(0.38, 0.38, 0.48, 0.48)},
				{"rect": Rect2(0.46, 0.46, 0.32, 0.32), "cut": true}]
		"delete":
			return [{"line": _p([0.18, 0.26, 0.82, 0.26]), "w": W}, {"line": _p([0.38, 0.26, 0.4, 0.14, 0.6, 0.14, 0.62, 0.26]), "w": 0.08},
				{"line": _p([0.26, 0.3, 0.32, 0.86, 0.68, 0.86, 0.74, 0.3]), "w": W},
				{"line": _p([0.44, 0.4, 0.44, 0.74]), "w": 0.07}, {"line": _p([0.56, 0.4, 0.56, 0.74]), "w": 0.07}]
		"close":
			return [{"line": _p([0.24, 0.24, 0.76, 0.76]), "w": W}, {"line": _p([0.76, 0.24, 0.24, 0.76]), "w": W}]
		"grid":
			return [{"rect": Rect2(0.14, 0.14, 0.72, 0.72), "w": 0.08}, {"line": _p([0.38, 0.14, 0.38, 0.86]), "w": 0.07},
				{"line": _p([0.62, 0.14, 0.62, 0.86]), "w": 0.07}, {"line": _p([0.14, 0.38, 0.86, 0.38]), "w": 0.07},
				{"line": _p([0.14, 0.62, 0.86, 0.62]), "w": 0.07}]
		"check":
			return [{"line": _p([0.16, 0.52, 0.4, 0.76, 0.86, 0.26]), "w": 0.14}]
		"warning":
			return [{"poly": _p([0.5, 0.1, 0.92, 0.86, 0.08, 0.86])},
				{"rect": Rect2(0.455, 0.36, 0.09, 0.26), "cut": true}, {"circle": Vector2(0.5, 0.73), "r": 0.055, "cut": true}]
		"error":
			return [{"circle": Vector2(0.5, 0.5), "r": 0.42},
				{"line": _p([0.34, 0.34, 0.66, 0.66]), "w": 0.11, "cut": true}, {"line": _p([0.66, 0.34, 0.34, 0.66]), "w": 0.11, "cut": true}]
		"unit":
			return [{"circle": Vector2(0.5, 0.26), "r": 0.13}, {"circle": Vector2(0.5, 0.5), "r": 0.11},
				{"circle": Vector2(0.5, 0.76), "r": 0.17}, {"line": _p([0.2, 0.36, 0.8, 0.64]), "w": 0.06},
				{"line": _p([0.8, 0.36, 0.2, 0.64]), "w": 0.06}]
		"building":
			return [{"poly": _p([0.1, 0.48, 0.5, 0.14, 0.9, 0.48, 0.8, 0.48, 0.8, 0.86, 0.2, 0.86, 0.2, 0.48])},
				{"rect": Rect2(0.42, 0.6, 0.16, 0.26), "cut": true}]
		"resource":
			return [{"poly": _p([0.5, 0.1, 0.82, 0.42, 0.5, 0.9, 0.18, 0.42])},
				{"line": _p([0.18, 0.42, 0.82, 0.42]), "w": 0.06, "cut": true}]
		"camp":
			return [{"circle": Vector2(0.5, 0.5), "r": 0.36, "w": 0.08}, {"circle": Vector2(0.5, 0.36), "r": 0.1},
				{"circle": Vector2(0.36, 0.6), "r": 0.1}, {"circle": Vector2(0.64, 0.6), "r": 0.1}]
		"tunnel":
			return [{"circle": Vector2(0.24, 0.7), "r": 0.16}, {"circle": Vector2(0.76, 0.3), "r": 0.16},
				{"line": _arc(Vector2(0.5, 0.86), 0.42, 205, 330), "w": 0.07}]
		"doodad":
			return [{"circle": Vector2(0.5, 0.36), "r": 0.24}, {"rect": Rect2(0.45, 0.5, 0.1, 0.38)},
				{"poly": _p([0.5, 0.74, 0.2, 0.6, 0.26, 0.76])}]
		"start":
			return [{"rect": Rect2(0.22, 0.1, 0.09, 0.8)}, {"poly": _p([0.31, 0.12, 0.84, 0.3, 0.31, 0.5])}]
		"region":
			return [{"line": _p([0.14, 0.14, 0.4, 0.14]), "w": 0.09}, {"line": _p([0.6, 0.14, 0.86, 0.14, 0.86, 0.4]), "w": 0.09},
				{"line": _p([0.86, 0.6, 0.86, 0.86, 0.6, 0.86]), "w": 0.09}, {"line": _p([0.4, 0.86, 0.14, 0.86, 0.14, 0.6]), "w": 0.09},
				{"line": _p([0.14, 0.4, 0.14, 0.14]), "w": 0.09}]
		"map":
			return [{"line": _p([0.1, 0.24, 0.36, 0.14, 0.64, 0.26, 0.9, 0.16, 0.9, 0.76, 0.64, 0.86, 0.36, 0.74, 0.1, 0.84, 0.1, 0.24]), "w": 0.09},
				{"line": _p([0.36, 0.14, 0.36, 0.74]), "w": 0.07}, {"line": _p([0.64, 0.26, 0.64, 0.86]), "w": 0.07}]
		"table":
			return [{"rect": Rect2(0.12, 0.16, 0.76, 0.68), "w": 0.09}, {"rect": Rect2(0.12, 0.16, 0.76, 0.18)},
				{"line": _p([0.12, 0.58, 0.88, 0.58]), "w": 0.07}, {"line": _p([0.42, 0.34, 0.42, 0.84]), "w": 0.07}]
		"graph":
			return [{"rect": Rect2(0.08, 0.38, 0.24, 0.24)}, {"rect": Rect2(0.68, 0.12, 0.24, 0.24)},
				{"rect": Rect2(0.68, 0.64, 0.24, 0.24)}, {"line": _p([0.32, 0.5, 0.5, 0.5, 0.5, 0.24, 0.68, 0.24]), "w": 0.07},
				{"line": _p([0.5, 0.5, 0.5, 0.76, 0.68, 0.76]), "w": 0.07}]
		"layout":
			return [{"rect": Rect2(0.1, 0.1, 0.3, 0.3)}, {"rect": Rect2(0.6, 0.1, 0.3, 0.3)},
				{"rect": Rect2(0.1, 0.6, 0.3, 0.3)}, {"rect": Rect2(0.6, 0.6, 0.3, 0.3)}]
		"search":
			return [{"circle": Vector2(0.42, 0.42), "r": 0.24, "w": W}, {"line": _p([0.6, 0.6, 0.86, 0.86]), "w": 0.13}]
		"eye":
			return [{"line": _arc(Vector2(0.5, 0.86), 0.5, 215, 325), "w": 0.08}, {"line": _arc(Vector2(0.5, 0.14), 0.5, 35, 145), "w": 0.08},
				{"circle": Vector2(0.5, 0.5), "r": 0.13}]
		"frame":
			return [{"line": _p([0.12, 0.34, 0.12, 0.12, 0.34, 0.12]), "w": W}, {"line": _p([0.66, 0.12, 0.88, 0.12, 0.88, 0.34]), "w": W},
				{"line": _p([0.88, 0.66, 0.88, 0.88, 0.66, 0.88]), "w": W}, {"line": _p([0.34, 0.88, 0.12, 0.88, 0.12, 0.66]), "w": W},
				{"circle": Vector2(0.5, 0.5), "r": 0.1}]
		"link":
			return [{"rect": Rect2(0.1, 0.38, 0.4, 0.24), "w": 0.09}, {"rect": Rect2(0.5, 0.38, 0.4, 0.24), "w": 0.09},
				{"line": _p([0.36, 0.5, 0.64, 0.5]), "w": 0.09}]
		"history":
			return [{"circle": Vector2(0.52, 0.52), "r": 0.34, "w": W}, {"line": _p([0.52, 0.3, 0.52, 0.54, 0.68, 0.64]), "w": 0.09}]
	return [{"circle": Vector2(0.5, 0.5), "r": 0.3, "w": W}]
