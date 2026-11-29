## A resource glyph as a Control (food leaf, mineral crystal, supply bug
## head, time clock). The shapes and colours live in res_glyphs.gd so the
## top bar, tooltips, cost rows and panels all draw the same icon.
@tool
extends Control

const ResGlyphs = preload("res_glyphs.gd")

@export_enum("food", "minerals", "supply", "time") var kind := "food":
	set(v):
		kind = v
		queue_redraw()
## "" normal, "short" red tint (cannot afford), "off" greyed.
var mode := "":
	set(v):
		if v != mode:
			mode = v
			queue_redraw()


func _ready() -> void:
	if custom_minimum_size == Vector2.ZERO:
		custom_minimum_size = Vector2(24, 24)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	ResGlyphs.draw(self, kind, Rect2(Vector2.ZERO, size), mode)
