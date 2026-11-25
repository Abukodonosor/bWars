## WC3's idle-peasant button, under the hero avatars: a worker glyph (or
## Agent O's icon when the library has one) with a count badge, pulsing
## while anyone is idle and hidden at zero. Click: the next idle worker
## (and the camera follows); double-click or Shift+click: all of them.
extends Control

const StatLines = preload("stat_lines.gd")
const Tooltip = preload("tooltip.gd")

signal select_next
signal select_all

const SIZE := Vector2(66, 56)

var count := 0
## Unit id whose icon to show (species aware: the player's worker type).
var worker_type := "ant_worker"
var hotkey := "F8"
var _icon: Texture2D
var _phase := 0.0


func _ready() -> void:
	custom_minimum_size = SIZE
	mouse_filter = Control.MOUSE_FILTER_STOP
	tooltip_text = " "
	visible = false


func set_count(n: int, unit_type: String) -> void:
	count = n
	if unit_type != worker_type or _icon == null:
		worker_type = unit_type
		_icon = StatLines.icon(worker_type)
	visible = n > 0
	queue_redraw()


func _process(delta: float) -> void:
	if visible:
		_phase = fmod(_phase + delta * 1.4, 1.0)
		queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if event.double_click or event.shift_pressed:
			select_all.emit()
		else:
			select_next.emit()
		accept_event()


func _make_custom_tooltip(_for_text: String) -> Object:
	return Tooltip.build({"title": "Idle workers: %d" % count, "key": hotkey,
		"lines": ["Click: next idle worker (camera follows).", "Double-click or Shift+click: select all of them."]})


func _draw() -> void:
	var font := get_theme_default_font()
	var glow := 0.35 + 0.35 * sin(_phase * TAU)
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.07, 0.05, 0.03, 0.9))
	draw_rect(Rect2(Vector2.ONE, size - Vector2.ONE * 2), Color(1.0, 0.83, 0.29, 0.5 + glow), false, 2.0)
	var c := Vector2(size.x / 2.0, size.y / 2.0 - 2)
	if _icon != null:
		draw_texture_rect(_icon, Rect2(c - Vector2(18, 18), Vector2(36, 36)), false)
	else:
		# Fallback glyph: a little worker (head, body, pick).
		draw_circle(c + Vector2(0, -8), 6.0, Color("d9c7a0"))
		draw_circle(c + Vector2(0, 5), 9.0, Color("b08a5a"))
		draw_line(c + Vector2(6, 2), c + Vector2(15, -10), Color("9a6a3a"), 2.5)
		draw_line(c + Vector2(11, -13), c + Vector2(19, -7), Color("dfe6ee"), 3.0)
	# Count badge, bottom-right; F-key top-left.
	var badge := str(count)
	var w := maxf(18.0, font.get_string_size(badge, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x + 8.0)
	draw_rect(Rect2(size.x - w - 2, size.y - 18, w, 16), Color(0.55, 0.38, 0.0, 0.95))
	draw_string(font, Vector2(size.x - w - 2, size.y - 5), badge, HORIZONTAL_ALIGNMENT_CENTER, w, 13, Color("ffe68a"))
	draw_rect(Rect2(1, 1, 22, 14), Color(0, 0, 0, 0.6))
	draw_string(font, Vector2(1, 12), hotkey, HORIZONTAL_ALIGNMENT_CENTER, 22, 10, Color("e8a33a"))
