class_name StatIcon
extends Control
## Small drawn icons for the unit stat column: sword = damage, bow = range,
## boots = speed, shield = armor, bolt = DPS, cross = regen, orb = magic.
## Drawn in code on a 24x24 grid and scaled, like resource_icon.gd, so there
## are no image files to ship.

var kind := "":
	set(value):
		kind = value
		queue_redraw()


func _init(k: String = "", px: float = 18.0) -> void:
	kind = k
	custom_minimum_size = Vector2(px, px)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var s := minf(size.x, size.y) / 24.0
	if s <= 0.0:
		return
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(s, s))
	match kind:
		"damage":
			draw_line(Vector2(20, 4), Vector2(11, 13), Color("dfe6ee"), 3.2)
			draw_line(Vector2(8.5, 11.5), Vector2(12.5, 15.5), Color("e8a33a"), 2.6)
			draw_line(Vector2(10.5, 13.5), Vector2(6, 18), Color("8a5a2b"), 2.6)
			draw_circle(Vector2(5, 19), 1.8, Color("e8a33a"))
		"range":
			draw_arc(Vector2(12, 12), 9.0, PI * 0.62, PI * 1.38, 16, Color("a0692f"), 2.6, true)
			draw_line(Vector2(8.7, 3.6), Vector2(8.7, 20.4), Color("e8dcc0"), 1.0)
			draw_line(Vector2(5, 12), Vector2(21, 12), Color("d9d2c0"), 1.8)
			draw_colored_polygon(PackedVector2Array([Vector2(23, 12), Vector2(18.5, 9.2), Vector2(18.5, 14.8)]), Color("dfe6ee"))
			draw_line(Vector2(5, 12), Vector2(3, 10), Color("c9553a"), 1.4)
			draw_line(Vector2(5, 12), Vector2(3, 14), Color("c9553a"), 1.4)
		"speed":
			draw_colored_polygon(PackedVector2Array([Vector2(8, 3), Vector2(15, 3), Vector2(15, 14), Vector2(21, 17),
				Vector2(21, 21), Vector2(6, 21), Vector2(6, 15), Vector2(8, 15)]), Color("b98a4e"))
			draw_rect(Rect2(8, 3, 7, 3), Color("e0c58f"))
			draw_line(Vector2(1, 9), Vector2(5, 9), Color("f2dcae"), 1.4)
			draw_line(Vector2(0, 13), Vector2(4, 13), Color("f2dcae"), 1.4)
		"dps":
			draw_colored_polygon(PackedVector2Array([Vector2(14, 2), Vector2(6, 13), Vector2(11, 13), Vector2(9, 22),
				Vector2(18, 10), Vector2(12.5, 10)]), Color("ffd24a"))
		"armor":
			draw_colored_polygon(PackedVector2Array([Vector2(12, 2), Vector2(20, 5), Vector2(20, 12), Vector2(12, 22),
				Vector2(4, 12), Vector2(4, 5)]), Color("8fa3b8"))
			draw_colored_polygon(PackedVector2Array([Vector2(12, 5), Vector2(17, 7), Vector2(17, 12), Vector2(12, 18),
				Vector2(7, 12), Vector2(7, 7)]), Color("b9c9d9"))
		"regen":
			draw_rect(Rect2(10, 4, 4, 16), Color("6fd06f"))
			draw_rect(Rect2(4, 10, 16, 4), Color("6fd06f"))
		"supply":
			for i in 3:
				draw_circle(Vector2(6 + i * 6, 14 - absf(i - 1) * 2), 4.2 - absf(i - 1) * 0.6, Color("e8a33a").darkened(i * 0.12))
		"magic":
			draw_circle(Vector2(12, 12), 9.0, Color("1f3f8f"))
			draw_circle(Vector2(12, 12), 7.5, Color("3a6fd8"))
			draw_colored_polygon(PackedVector2Array([Vector2(12, 3), Vector2(13.6, 10.4), Vector2(21, 12), Vector2(13.6, 13.6),
				Vector2(12, 21), Vector2(10.4, 13.6), Vector2(3, 12), Vector2(10.4, 10.4)]), Color("bfe0ff"))
			draw_circle(Vector2(12, 12), 2.2, Color("ffffff"))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
