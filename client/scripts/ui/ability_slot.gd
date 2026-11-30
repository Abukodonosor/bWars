## One drawn spell button of the ability bar (ability_bar.gd): icon or gem,
## hotkey top-left, what it does as a tag top-right (card_tags.gd), mana
## cost, rank pips, cooldown sweep of the best caster, a ready-caster badge
## ("7/12") for groups bottom-left, autocast / toggle state. With no
## ability it draws a barely visible placeholder, so the strip keeps a tidy
## grid. Each spell sits in a rounded frame with a glow in its school colour.
extends Button

const IconLibrary = preload("res://scripts/ui/icon_library.gd")
const CardTags = preload("card_tags.gd")

const AMBER := Color("e8a33a")
const INK := Color("f2dcae")
const MANA := Color("4a8cff")
const DIM := Color("5e5140")

var ability_id := ""
## What the spell does, as a short tag top-right (card_tags.gd).
var tag := ""
var hotkey := ""
var glyph := ""
var color := Color.WHITE
var rank := 0
var max_rank := 1
var mana_cost := 0
var cooldown_frac := 0.0
var cooldown_secs := 0.0
var autocast_on := false
var can_autocast := false
var toggled_on := false
var passive := false
var low_mana := false
## > 0: a hero unlock not owned yet (or a choice not taken); drawn greyed with its level.
var locked_level := 0
## Group casting: casters ready now / casters that know it (0 = no badge).
var ready_count := 0
var caster_count := 0
var _phase := 0.0
var _frame_box: StyleBoxFlat


func _ready() -> void:
	focus_mode = Control.FOCUS_NONE
	theme_type_variation = &"CommandButton"
	mouse_filter = Control.MOUSE_FILTER_STOP


func _process(delta: float) -> void:
	if autocast_on:
		_phase = fmod(_phase + delta * 1.5, 1.0)
		queue_redraw()


func _draw() -> void:
	if ability_id.is_empty():
		# Placeholder: barely there, so real spells stand out.
		draw_rect(Rect2(Vector2.ONE * 4, size - Vector2.ONE * 8), Color(INK, 0.035), false, 1.0)
		return
	var font := get_theme_default_font()
	var learned := rank > 0
	_draw_frame(learned)
	var c := size / 2.0 + Vector2(0, -2)
	var r := minf(size.x, size.y) * 0.34
	# Icon: a faceted gem in the ability's colour with its initials.
	var gem := color if learned else color.darkened(0.7)
	var pts := PackedVector2Array()
	for i in 6:
		pts.append(c + Vector2.from_angle(TAU * i / 6.0 - PI / 2) * r)
	draw_colored_polygon(pts, gem.darkened(0.35))
	var inner := PackedVector2Array()
	for p in pts:
		inner.append(c + (p - c) * 0.72)
	draw_colored_polygon(inner, gem)
	draw_polyline(pts + PackedVector2Array([pts[0]]), Color(0, 0, 0, 0.6), 1.5, true)
	draw_string(font, c + Vector2(-r, 5), glyph, HORIZONTAL_ALIGNMENT_CENTER, r * 2, 14,
		Color(0.08, 0.05, 0.02) if learned else DIM)
	# Generated icon art covers the gem when the set has this ability (icon_library.gd).
	if IconLibrary.has_icon(ability_id):
		draw_texture_rect(IconLibrary.icon_sized(ability_id, "abilities", "normal" if learned else "disabled",
			int(icon_rect().size.x)), icon_rect(), false)
	if passive:
		draw_arc(c, r + 4.0, 0, TAU, 32, Color(INK, 0.35), 1.0, true)
	_draw_cooldown(font, learned)
	# Rank pips along the bottom.
	for i in max_rank:
		var x := size.x / 2 + (i - (max_rank - 1) / 2.0) * 8.0
		draw_rect(Rect2(x - 2.5, size.y - 7, 5, 4), AMBER if i < rank else Color(0, 0, 0, 0.6))
	if mana_cost > 0:
		# Energy / mana cost, bottom-right on a dark backing.
		var mt := str(mana_cost)
		var mw := font.get_string_size(mt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 6.0
		draw_rect(Rect2(size.x - mw - 3, size.y - 19, mw, 14), Color(0, 0, 0, 0.7))
		draw_string(font, Vector2(size.x - mw - 3, size.y - 8), mt, HORIZONTAL_ALIGNMENT_CENTER, mw, 12,
			MANA.lightened(0.3) if not low_mana else Color("e8473a"))
	if not hotkey.is_empty():
		draw_rect(Rect2(3, 3, 15, 15), Color(0, 0, 0, 0.7))
		draw_string(font, Vector2(3, 15), hotkey, HORIZONTAL_ALIGNMENT_CENTER, 15, 13, AMBER if learned else DIM)
	CardTags.draw(self, tag, icon_rect(), 18.0 if not hotkey.is_empty() else 0.0, not learned)
	if caster_count > 1:
		# Ready casters, bottom-left (the tag pill has the top-right).
		var badge := "%d/%d" % [ready_count, caster_count]
		var w := 8.0 + 6.5 * badge.length()
		draw_rect(Rect2(3, size.y - 19, w, 14), Color(0, 0, 0, 0.7))
		draw_string(font, Vector2(3, size.y - 8), badge, HORIZONTAL_ALIGNMENT_CENTER, w, 11,
			Color("9fe08a") if ready_count > 0 else Color("e8473a"))
	if locked_level > 0:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.55))
		draw_string(font, Vector2(0, size.y / 2 + 6), "Lv %d" % locked_level, HORIZONTAL_ALIGNMENT_CENTER,
			size.x, 15, Color("c8b080"))
	if toggled_on:
		draw_rect(Rect2(Vector2.ONE * 1.5, size - Vector2.ONE * 3), Color("4dff5e"), false, 3.0)
	if autocast_on:
		# Marching gold border, WC3's autocast swirl.
		var per := 2.0 * (size.x + size.y)
		for k in 8:
			draw_circle(_perimeter(fmod((k / 8.0 + _phase), 1.0) * per), 3.0, Color("ffd34a"))
	elif can_autocast and learned:
		draw_rect(Rect2(Vector2.ONE, size - Vector2.ONE * 2), Color(AMBER, 0.45), false, 1.0)


## Rounded frame in the spell's school colour; a soft glow of it once learned.
func _draw_frame(learned: bool) -> void:
	if _frame_box == null:
		_frame_box = StyleBoxFlat.new()
		_frame_box.set_corner_radius_all(7)
		_frame_box.set_border_width_all(2)
		_frame_box.bg_color = Color(0.06, 0.045, 0.03, 0.92)
	_frame_box.border_color = color.lightened(0.1) if learned else Color(DIM, 0.9)
	_frame_box.shadow_color = Color(color, 0.5) if learned else Color(0, 0, 0, 0.0)
	_frame_box.shadow_size = 6 if learned else 0
	draw_style_box(_frame_box, Rect2(Vector2.ZERO, size))


## A dark wedge shrinking clockwise from 12 o'clock, with the seconds left.
func _draw_cooldown(font: Font, learned: bool) -> void:
	if cooldown_frac <= 0.0:
		if low_mana and learned:
			draw_rect(Rect2(Vector2.ZERO, size), Color(0.1, 0.2, 0.6, 0.45))
		return
	var wedge := PackedVector2Array([size / 2.0])
	var steps := 32
	for i in steps + 1:
		var ang := -PI / 2 + TAU * (1.0 - cooldown_frac) + TAU * cooldown_frac * i / steps
		wedge.append(size / 2.0 + Vector2.from_angle(ang) * size.length())
	var clipped := Geometry2D.intersect_polygons(wedge,
		PackedVector2Array([Vector2.ZERO, Vector2(size.x, 0), size, Vector2(0, size.y)]))
	for poly in clipped:
		draw_colored_polygon(poly, Color(0, 0, 0, 0.62))
	var secs := "%d" % ceili(cooldown_secs) if cooldown_secs >= 1.0 else "%.1f" % cooldown_secs
	draw_string(font, Vector2(0, size.y / 2 + 7), secs, HORIZONTAL_ALIGNMENT_CENTER, size.x, 18, INK)


## WC3-style tooltip (tooltip.gd), hotkey in gold.
func _make_custom_tooltip(for_text: String) -> Object:
	return preload("tooltip.gd").from_text(for_text, hotkey)


func _perimeter(t: float) -> Vector2:
	var w := size.x - 4
	var h := size.y - 4
	if t < w:
		return Vector2(2 + t, 2)
	t -= w
	if t < h:
		return Vector2(2 + w, 2 + t)
	t -= h
	if t < w:
		return Vector2(2 + w - t, 2 + h)
	return Vector2(2, 2 + h - (t - w))


## The icon art's square; the tag pill sits in its top-right corner.
func icon_rect() -> Rect2:
	var side := minf(size.x, size.y) - 4.0
	return Rect2((size - Vector2(side, side)) / 2.0, Vector2(side, side))
