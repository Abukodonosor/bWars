## Day/night dial for the top bar: a half-sky disc where the sun crosses
## the upper arc by day and the moon by night, from world.day_progress()
## (0 = sunrise) and world.day_phase(). Display only.
extends Control

const SKY_DAY := Color("6fb3e0")
const SKY_NIGHT := Color("1b2140")
const GROUND := Color("3a2a1a")
const SUN := Color("ffd34a")
const MOON := Color("e6e9f2")
const RIM := Color("e8a33a")

var progress := 0.0
var phase := "day"


func _ready() -> void:
	custom_minimum_size = Vector2(34, 34)
	mouse_filter = Control.MOUSE_FILTER_PASS


func set_state(p: float, ph: String, tip: String) -> void:
	if is_equal_approx(p, progress) and ph == phase and tip == tooltip_text:
		return
	progress = p
	phase = ph
	tooltip_text = tip
	queue_redraw()


func _draw() -> void:
	var c := size / 2.0
	var r := minf(size.x, size.y) / 2.0 - 2.0
	var sky := SKY_NIGHT if phase == "night" else SKY_DAY
	if phase == "dusk" or phase == "dawn":
		sky = SKY_DAY.lerp(SKY_NIGHT, 0.5)
	draw_circle(c, r, GROUND)
	# Upper half: the sky the sun or moon travels through.
	var arc := PackedVector2Array([c])
	for i in 17:
		arc.append(c + Vector2.from_angle(PI + PI * i / 16.0) * r)
	draw_colored_polygon(arc, sky)
	draw_line(c - Vector2(r, 0), c + Vector2(r, 0), RIM.darkened(0.3), 1.0)
	# Sun from the left horizon over the top in the first half of the cycle,
	# the moon the same way in the second half.
	var t := fposmod(progress, 1.0)
	var sun_angle := PI + t * TAU
	var body := c + Vector2.from_angle(sun_angle) * r * 0.62
	var moon := c + Vector2.from_angle(sun_angle + PI) * r * 0.62
	if body.y <= c.y + 1.0:
		draw_circle(body, r * 0.3, SUN)
	if moon.y <= c.y + 1.0:
		draw_circle(moon, r * 0.26, MOON)
		draw_circle(moon + Vector2(r * 0.1, -r * 0.06), r * 0.2, sky)
	draw_arc(c, r, 0, TAU, 32, RIM, 1.5, true)
