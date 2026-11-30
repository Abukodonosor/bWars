## One buff / debuff on the dashboard: its icon (icon_library buff ids),
## a green rim for help and red for harm, and the seconds left in the
## corner ("∞" while a toggle holds it), and a dark sweep for the time
## already gone. Reused: show_buff() rewrites data and redraws only when
## something it shows changed.
extends Control

const IconLibrary = preload("icon_library.gd")

const SIDE := 24.0
const GOOD := Color("4fd64a")
const BAD := Color("e8473a")

var texture: Texture2D
var harmful := false
var seconds := -1
## Fraction of the effect still to run (0..1; 1 for a toggle).
var left := 1.0
var _key := ""
var _total := 0
var _shown := []


func _init() -> void:
	custom_minimum_size = Vector2(SIDE, SIDE)
	mouse_filter = Control.MOUSE_FILTER_PASS


## b: an ability_state Buff; a: its AbilityDef (or null).
func show_buff(b, a, tick_rate: int) -> void:
	# The longest time left seen for this effect is its full duration (a
	# refresh restarts it); the sweep shows the part already gone.
	if b.key != _key:
		_key = b.key
		_total = b.ticks_left
	_total = maxi(_total, b.ticks_left)
	var frac := 1.0 if b.ticks_left < 0 or _total <= 0 else float(b.ticks_left) / _total
	var secs := -1 if b.ticks_left < 0 else ceili(float(b.ticks_left) / tick_rate)
	var now := [b.key, b.type, b.stat, b.mul_delta, b.add_milli, secs, snappedf(frac, 0.02)]
	if now == _shown:
		return
	_shown = now
	left = frac
	var delta: int = b.mul_delta + b.add_milli
	texture = IconLibrary.icon(IconLibrary.buff_icon_id(b.type, b.stat, delta, b.ability_id), "buffs")
	harmful = b.type in ["dot", "stun", "root"] or b.mul_delta < 0 or b.add_milli < 0
	seconds = secs
	var aname: String = a.name if a != null else str(b.ability_id)
	tooltip_text = "%s%s\n%s" % [aname, "" if seconds < 0 else "  (%ds left)" % seconds,
		a.description if a != null else b.type]
	queue_redraw()


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	draw_rect(r, Color(0.04, 0.03, 0.02, 0.9))
	if texture != null:
		draw_texture_rect(texture, r.grow(-2), false)
	if left < 1.0:
		# Time gone: a dark wedge growing clockwise from 12 o'clock.
		var c := size / 2.0
		var pts := PackedVector2Array([c])
		for i in 17:
			pts.append(c + Vector2.from_angle(-PI / 2 + TAU * (1.0 - left) * i / 16.0) * size.x)
		var cut := Geometry2D.intersect_polygons(pts, PackedVector2Array([Vector2.ZERO, Vector2(size.x, 0), size, Vector2(0, size.y)]))
		for poly in cut:
			draw_colored_polygon(poly, Color(0, 0, 0, 0.55))
	draw_rect(r, BAD if harmful else GOOD, false, 2.0)
	var t := "∞" if seconds < 0 else str(seconds)
	var font := get_theme_default_font()
	var at := Vector2(size.x - 2 - font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x, size.y - 2)
	draw_string_outline(font, at, t, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, 3, Color(0, 0, 0, 0.9))
	draw_string(font, at, t, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color.WHITE)
