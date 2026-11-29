## A main menu button in dark chitin and gold with a small procedural icon
## (play, demo, sandbox, tree, options, quit). On hover or when the menu's
## keyboard selection is on it (main_menu.gd owns Up / Down / Enter; the
## button itself never takes focus, like every HUD button) the label
## slides right, a gold accent bar and glow fade in, and the hover sound
## hook fires; a press fires the click hook. The rect never
## moves (only its content), so containers and the layout test see a
## steady button.
##
##   var b := MainButton.make("PLAY", "play", open_play, "Pick a map...", true, audio)
extends Button

const GOLD := Color("ffcf5a")
const TEXT := Color("f2dcae")
const SLIDE := 12.0
const PAD := 64.0

var kind := ""
var audio: Node
## Keyboard selection from the menu (set_selected).
var selected := false
var _hot := 0.0
var _boxes: Array[StyleBoxFlat] = []


static func make(t: String, icon_kind: String, on_press: Callable, tip := "", primary := false, sound: Node = null) -> Button:
	var b: Button = load("res://scripts/ui/main_menu_button.gd").new()
	b.name = t.replace(" ", "")
	b.text = t
	b.kind = icon_kind
	b.audio = sound
	b.tooltip_text = tip
	b.custom_minimum_size = Vector2(360, 64 if primary else 52)
	b.add_theme_font_size_override("font_size", 30 if primary else 22)
	b.pressed.connect(on_press)
	return b


func _ready() -> void:
	focus_mode = Control.FOCUS_NONE
	alignment = HORIZONTAL_ALIGNMENT_LEFT
	size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var primary := text == "PLAY"
	_style("normal", Color(0.075, 0.052, 0.03, 0.9), Color("8a6a2a") if primary else Color("5a4320"), 2 if primary else 1)
	_style("hover", Color(0.16, 0.11, 0.05, 0.95), GOLD, 2, true)
	_style("pressed", Color(0.24, 0.16, 0.07, 0.98), GOLD, 3, true)
	_style("focus", Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0)
	_style("disabled", Color(0.06, 0.05, 0.04, 0.7), Color("3a2e1e"), 1)
	add_theme_color_override("font_color", GOLD if primary else TEXT)
	add_theme_color_override("font_hover_color", Color("fff0c0"))
	add_theme_color_override("font_pressed_color", GOLD)
	add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	add_theme_constant_override("outline_size", 4)
	mouse_entered.connect(_sound_hover)
	pressed.connect(func() -> void:
		if audio != null:
			audio.click())


func _style(slot: String, bg: Color, border: Color, width: int, glow := false) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(width)
	sb.border_width_left = maxi(width, 1) + (2 if slot != "focus" else 0)
	sb.set_corner_radius_all(6)
	sb.corner_detail = 6
	sb.content_margin_left = PAD
	sb.content_margin_right = 18
	if glow:
		sb.shadow_color = Color(GOLD, 0.28)
		sb.shadow_size = 10
	add_theme_stylebox_override(slot, sb)
	_boxes.append(sb)


func set_selected(on: bool) -> void:
	if on and not selected:
		_sound_hover()
	selected = on
	queue_redraw()


func _sound_hover() -> void:
	if audio != null and is_visible_in_tree():
		audio.hover()


func _process(delta: float) -> void:
	var want := 1.0 if (is_hovered() or selected) and not disabled else 0.0
	if is_equal_approx(_hot, want):
		return
	_hot = move_toward(_hot, want, delta * 6.0)
	for sb in _boxes:
		sb.content_margin_left = PAD + SLIDE * _hot
	queue_redraw()


func _draw() -> void:
	if selected and not is_hovered():
		# The keyboard selection reads like hover: glow frame over the normal box.
		var f := StyleBoxFlat.new()
		f.draw_center = false
		f.border_color = Color(GOLD, 0.8 * _hot)
		f.set_border_width_all(2)
		f.set_corner_radius_all(6)
		f.shadow_color = Color(GOLD, 0.22 * _hot)
		f.shadow_size = 10
		draw_style_box(f, Rect2(Vector2.ZERO, size))
	if _hot > 0.01:
		draw_rect(Rect2(Vector2(3, 8), Vector2(4, size.y - 16)), Color(GOLD, _hot))
	var c := Vector2(30 + SLIDE * 0.5 * _hot, size.y / 2.0)
	_icon(c, 11.0, GOLD.lerp(Color("fff0c0"), _hot) if text == "PLAY" or _hot > 0.0 else Color("c8a868"))


func _icon(c: Vector2, r: float, col: Color) -> void:
	match kind:
		"play":
			draw_colored_polygon(PackedVector2Array([c + Vector2(-r * 0.6, -r), c + Vector2(r, 0), c + Vector2(-r * 0.6, r)]), col)
		"demo":
			var eye := PackedVector2Array()
			for i in 17:
				var a := TAU * i / 16.0
				eye.append(c + Vector2(cos(a) * r, sin(a) * r * 0.55))
			draw_polyline(eye, col, 2.0, true)
			draw_circle(c, r * 0.35, col)
		"sandbox":
			var s := r * 0.8
			draw_rect(Rect2(c - Vector2(s, s * 0.6), Vector2(s * 1.6, s * 1.6)), col, false, 2.0)
			draw_line(c + Vector2(-s, -s * 0.6), c + Vector2(-s * 0.4, -s * 1.1), col, 2.0, true)
			draw_line(c + Vector2(s * 0.6, -s * 0.6), c + Vector2(s * 1.2, -s * 1.1), col, 2.0, true)
			draw_line(c + Vector2(-s * 0.4, -s * 1.1), c + Vector2(s * 1.2, -s * 1.1), col, 2.0, true)
		"tree":
			var a := c + Vector2(-r, 0)
			var b := c + Vector2(r * 0.8, -r * 0.7)
			var d := c + Vector2(r * 0.8, r * 0.7)
			draw_line(a, b, col, 2.0, true)
			draw_line(a, d, col, 2.0, true)
			for p in [a, b, d]:
				draw_circle(p, r * 0.32, col)
		"options":
			for i in 8:
				var ang := TAU * i / 8.0
				draw_line(c + Vector2(cos(ang), sin(ang)) * r * 0.55, c + Vector2(cos(ang), sin(ang)) * r, col, 3.0, true)
			draw_arc(c, r * 0.6, 0, TAU, 20, col, 2.5, true)
			draw_circle(c, r * 0.22, col)
		"quit":
			draw_arc(c, r * 0.8, -PI / 2.0 + 0.6, PI * 1.5 - 0.6, 20, col, 2.5, true)
			draw_line(c + Vector2(0, -r), c + Vector2(0, -r * 0.1), col, 2.5, true)
