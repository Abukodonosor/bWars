## Context cursors drawn in code (no image assets): green arrow over own
## things, red sword to attack, pick to gather, hammer to build/help, move
## marker, crosshairs for targeting. Each is a 32x32 image built once.
extends RefCounted

const HoverInfo = preload("hover_info.gd")
const C = HoverInfo.Cursor

const GREEN := Color("4dff5e")
const RED := Color("ff4a3a")
const GOLD := Color("ffd34a")
const STEEL := Color("dfe6ee")
const WOOD := Color("9a6a3a")
const PURPLE := Color("c86bff")
const INK := Color(0.05, 0.03, 0.02)

static var _cache := {}


## [texture, hotspot] for a cursor state; [null, ZERO] means the OS arrow.
static func art(state: int) -> Array:
	if state == C.ARROW:
		return [null, Vector2.ZERO]
	if not _cache.has(state):
		_cache[state] = _build(state)
	return _cache[state]


static func _build(state: int) -> Array:
	var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var hot := Vector2.ZERO
	match state:
		C.FRIEND:
			_arrow(img, GREEN)
		C.ATTACK:
			# Sword pointing up-left: blade, crossguard, grip.
			_line(img, Vector2(3, 3), Vector2(20, 20), INK, 5)
			_line(img, Vector2(3, 3), Vector2(20, 20), STEEL, 3)
			_line(img, Vector2(16, 24), Vector2(24, 16), INK, 5)
			_line(img, Vector2(16, 24), Vector2(24, 16), RED, 3)
			_line(img, Vector2(21, 21), Vector2(28, 28), WOOD, 4)
		C.GATHER:
			_line(img, Vector2(24, 26), Vector2(8, 10), INK, 5)
			_line(img, Vector2(24, 26), Vector2(8, 10), WOOD, 3)
			_line(img, Vector2(2, 14), Vector2(14, 2), INK, 6)
			_line(img, Vector2(2, 14), Vector2(14, 2), GOLD, 4)
			hot = Vector2(4, 4)
		C.BUILD:
			_line(img, Vector2(24, 26), Vector2(10, 12), INK, 5)
			_line(img, Vector2(24, 26), Vector2(10, 12), WOOD, 3)
			_rect(img, Rect2i(3, 3, 14, 9), INK)
			_rect(img, Rect2i(4, 4, 12, 7), STEEL)
			hot = Vector2(6, 6)
		C.MOVE:
			_arrow(img, Color.WHITE)
			_ring(img, Vector2(22, 24), 6.0, GREEN)
		C.CROSSHAIR:
			_crosshair(img, GREEN)
			hot = Vector2(16, 16)
		C.ATTACK_CROSSHAIR:
			_crosshair(img, RED)
			hot = Vector2(16, 16)
		C.ABILITY:
			_crosshair(img, PURPLE)
			hot = Vector2(16, 16)
		C.FORCE_ATTACK:
			# Red crosshair with a broken gold chain link in the corner.
			_crosshair(img, RED)
			_ring(img, Vector2(23, 24), 4.0, GOLD, 2.0)
			_rect(img, Rect2i(22, 19, 3, 10), Color(0, 0, 0, 0))
			hot = Vector2(16, 16)
		C.FOLLOW:
			# Green arrow with two chain links trailing behind it.
			_arrow(img, GREEN)
			_ring(img, Vector2(19, 22), 3.5, GOLD, 2.0)
			_ring(img, Vector2(25, 27), 3.5, STEEL, 2.0)
	return [ImageTexture.create_from_image(img), hot]


static func _arrow(img: Image, color: Color) -> void:
	# Classic pointer: filled triangle with a dark rim, tip at (1, 1).
	for y in 22:
		for x in range(0, y / 2 + 2):
			var px := Vector2i(1 + x, 1 + y)
			img.set_pixelv(px, INK if x == 0 or x >= y / 2 + 1 or y == 21 else color)
	_line(img, Vector2(7, 16), Vector2(12, 26), INK, 4)
	_line(img, Vector2(7, 16), Vector2(12, 26), color, 2)


static func _crosshair(img: Image, color: Color) -> void:
	_ring(img, Vector2(16, 16), 10.0, INK, 3.0)
	_ring(img, Vector2(16, 16), 10.0, color, 1.6)
	for seg: Array in [[Vector2(16, 1), Vector2(16, 11)], [Vector2(16, 21), Vector2(16, 31)],
			[Vector2(1, 16), Vector2(11, 16)], [Vector2(21, 16), Vector2(31, 16)]]:
		_line(img, seg[0], seg[1], INK, 3)
		_line(img, seg[0], seg[1], color, 1)


static func _line(img: Image, a: Vector2, b: Vector2, color: Color, width: int) -> void:
	var steps := int(a.distance_to(b)) * 2 + 1
	var half := width / 2.0
	for i in steps + 1:
		var p := a.lerp(b, float(i) / steps)
		for dy in range(-int(half), int(half) + 1):
			for dx in range(-int(half), int(half) + 1):
				var q := Vector2i(int(p.x) + dx, int(p.y) + dy)
				if q.x >= 0 and q.y >= 0 and q.x < 32 and q.y < 32 and dx * dx + dy * dy <= half * half + 0.5:
					img.set_pixelv(q, color)


static func _ring(img: Image, c: Vector2, r: float, color: Color, width := 2.0) -> void:
	for y in 32:
		for x in 32:
			var d := Vector2(x, y).distance_to(c)
			if absf(d - r) <= width / 2.0:
				img.set_pixel(x, y, color)


static func _rect(img: Image, r: Rect2i, color: Color) -> void:
	img.fill_rect(r, color)
