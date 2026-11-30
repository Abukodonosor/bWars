## One buff / debuff on the dashboard: its icon (icon_library buff ids),
## a green rim for help and red for harm, and the seconds left in the
## corner ("∞" while a toggle holds it). Reused: set() only rewrites data.
extends Control

const IconLibrary = preload("icon_library.gd")

const SIDE := 24.0
const GOOD := Color("4fd64a")
const BAD := Color("e8473a")

var texture: Texture2D
var harmful := false
var seconds := -1


func _init() -> void:
	custom_minimum_size = Vector2(SIDE, SIDE)
	mouse_filter = Control.MOUSE_FILTER_PASS


## b: an ability_state Buff; a: its AbilityDef (or null).
func show_buff(b, a, tick_rate: int) -> void:
	var delta: int = b.mul_delta + b.add_milli
	texture = IconLibrary.icon(IconLibrary.buff_icon_id(b.type, b.stat, delta, b.ability_id), "buffs")
	harmful = b.type in ["dot", "stun", "root"] or b.mul_delta < 0 or b.add_milli < 0
	seconds = -1 if b.ticks_left < 0 else ceili(float(b.ticks_left) / tick_rate)
	var aname: String = a.name if a != null else str(b.ability_id)
	tooltip_text = "%s%s\n%s" % [aname, "" if seconds < 0 else "  (%ds left)" % seconds,
		a.description if a != null else b.type]
	queue_redraw()


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	draw_rect(r, Color(0.04, 0.03, 0.02, 0.9))
	if texture != null:
		draw_texture_rect(texture, r.grow(-2), false)
	draw_rect(r, BAD if harmful else GOOD, false, 2.0)
	var t := "∞" if seconds < 0 else str(seconds)
	var font := get_theme_default_font()
	var at := Vector2(size.x - 2 - font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x, size.y - 2)
	draw_string_outline(font, at, t, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, 3, Color(0, 0, 0, 0.9))
	draw_string(font, at, t, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color.WHITE)
