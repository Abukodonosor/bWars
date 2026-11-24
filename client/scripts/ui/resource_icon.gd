## Small drawn resource glyphs for the top bar (food leaf, mineral crystal,
## supply larva), so the bar reads before icon art exists.
@tool
extends Control

@export_enum("food", "minerals", "supply", "time") var kind := "food":
	set(v):
		kind = v
		queue_redraw()


func _ready() -> void:
	custom_minimum_size = Vector2(22, 22)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var c := size / 2.0
	match kind:
		"food":
			var leaf := PackedVector2Array()
			for i in 13:
				var t := i / 12.0 * TAU
				leaf.append(c + Vector2(sin(t) * 6.0, -cos(t) * 10.0).rotated(0.6))
			draw_colored_polygon(leaf, Color("74d64e"))
			draw_line(c + Vector2(-5, 7), c + Vector2(5, -7), Color("2f6b1e"), 1.5, true)
		"minerals":
			draw_colored_polygon(PackedVector2Array([c + Vector2(0, -10), c + Vector2(8, -2), c + Vector2(0, 10), c + Vector2(-8, -2)]), Color("5cb8ff"))
			draw_colored_polygon(PackedVector2Array([c + Vector2(0, -10), c + Vector2(8, -2), c + Vector2(0, 0)]), Color("bfe6ff"))
		"supply":
			for i in 3:
				draw_circle(c + Vector2(-6 + i * 6, 2 - abs(i - 1) * 2), 4.2 - abs(i - 1) * 0.6, Color("e8a33a").darkened(i * 0.12))
			draw_circle(c + Vector2(7, 1), 1.0, Color.BLACK)
		"time":
			draw_arc(c, 8.0, 0, TAU, 24, Color("f2dcae"), 2.0, true)
			draw_line(c, c + Vector2(0, -6), Color("f2dcae"), 2.0)
			draw_line(c, c + Vector2(4, 2), Color("f2dcae"), 2.0)
