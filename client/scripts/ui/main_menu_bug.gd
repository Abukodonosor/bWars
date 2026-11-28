## A large armoured alien-bug head in silhouette for the main menu, drawn
## procedurally and facing left (toward the buttons): a plated carapace
## with amber rim light, swaying antennae, slowly working mandibles and two
## compound eyes with a pulsing green glow. The whole head breathes (a
## slow scale and bob). Scales to its rect; never takes the mouse. Lines
## are drawn without antialiasing: under the unit-space transform the AA
## feather would scale with the head.
extends Control

const SHELL := Color("0b0806")
const PLATE := Color("16100b")
const RIM := Color(0.98, 0.66, 0.24, 0.55)
const EYE := Color("9dff5a")

var _t := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	_t += delta
	if is_visible_in_tree():
		queue_redraw()


func _draw() -> void:
	var s := minf(size.x, size.y) * 0.5
	if s <= 4.0:
		return
	var breath := sin(_t * 1.1)
	var center := size / 2.0 + Vector2(s * 0.08, s * 0.05 + breath * s * 0.012)
	draw_set_transform(center, -0.06 + breath * 0.008, Vector2(s, s * (1.0 + breath * 0.015)))
	_antenna(Vector2(-0.12, -0.42), Vector2(-0.75, -0.98), 0.0)
	_antenna(Vector2(0.08, -0.46), Vector2(-0.1, -1.05), 1.7)
	_mandible(Vector2(-0.48, 0.12), Vector2(-0.95, 0.42), -1.0, breath)
	_mandible(Vector2(-0.42, 0.3), Vector2(-0.8, 0.66), 1.0, breath)
	_thorax()
	var head := _blob(Vector2(0.05, -0.02), Vector2(0.62, 0.5), 0.1, 3)
	draw_colored_polygon(head, SHELL)
	_plates()
	head.append(head[0])
	draw_polyline(head.slice(20, 41), RIM, 0.014)
	_eye(Vector2(-0.3, -0.1), Vector2(0.15, 0.11), 1.0)
	_eye(Vector2(-0.02, -0.24), Vector2(0.09, 0.07), 0.7)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## A lumpy ellipse: radius wobbles `amt` with `lobes` bumps.
static func _blob(c: Vector2, r: Vector2, amt: float, lobes: int, n: int = 40) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in n:
		var a := TAU * i / n
		var k := 1.0 + amt * cos(lobes * a)
		pts.append(c + Vector2(cos(a) * r.x, sin(a) * r.y) * k)
	return pts


func _thorax() -> void:
	for i in 3:
		var c := Vector2(0.62 + i * 0.3, 0.32 + i * 0.16)
		var p := _blob(c, Vector2(0.3 - i * 0.03, 0.26 - i * 0.02), 0.04, 2, 28)
		draw_colored_polygon(p, SHELL.lightened(0.02 * i))
		draw_arc(c, 0.27 - i * 0.03, -2.6, -1.0, 12, Color(RIM, 0.35), 0.01)


## Ridged plates across the carapace with a faint rim on each ridge.
func _plates() -> void:
	for i in 4:
		var c := Vector2(0.35 - i * 0.02, -0.02)
		var r := 0.55 - i * 0.12
		draw_arc(c, r, PI * 0.72, PI * 1.38, 18, PLATE.lightened(0.05), 0.05)
		draw_arc(c, r + 0.025, PI * 0.74, PI * 1.36, 18, Color(RIM, 0.22), 0.008)
	var crest := PackedVector2Array([Vector2(-0.05, -0.5), Vector2(0.12, -0.62), Vector2(0.3, -0.48)])
	draw_polyline(crest, Color(RIM, 0.5), 0.02)


func _antenna(root: Vector2, tip: Vector2, phase: float) -> void:
	var sway := Vector2(sin(_t * 0.9 + phase), cos(_t * 0.7 + phase)) * 0.05
	var ctrl := root.lerp(tip, 0.5) + Vector2(0.18, -0.05)
	var pts := PackedVector2Array()
	for i in 13:
		var t := i / 12.0
		var p := root.lerp(ctrl, t).lerp(ctrl.lerp(tip + sway, t), t)
		pts.append(p)
	draw_polyline(pts, SHELL, 0.03)
	draw_polyline(pts, Color(RIM, 0.3), 0.008)
	for i in range(2, 13, 3):
		draw_circle(pts[i], 0.022, SHELL)
	draw_circle(pts[12], 0.03, SHELL)


## A curved, tapering mandible; `side` -1 upper, 1 lower; opens with breath.
func _mandible(root: Vector2, tip: Vector2, side: float, breath: float) -> void:
	var open := tip + Vector2(0, side * 0.04 * (0.5 + 0.5 * breath))
	var ctrl := root.lerp(open, 0.5) + Vector2(0.05, -side * 0.18)
	var outer := PackedVector2Array()
	var inner := PackedVector2Array()
	for i in 11:
		var t := i / 10.0
		var p := root.lerp(ctrl, t).lerp(ctrl.lerp(open, t), t)
		var w := 0.07 * (1.0 - t) + 0.004
		outer.append(p + Vector2(0, -w))
		inner.append(p + Vector2(0, w))
	inner.reverse()
	var poly := outer + inner
	draw_colored_polygon(poly, SHELL)
	draw_polyline(outer, Color(RIM, 0.4), 0.008)


func _eye(c: Vector2, r: Vector2, strength: float) -> void:
	var pulse := 0.7 + 0.3 * sin(_t * 1.6 + c.x * 5.0)
	for k in 5:
		var g := 1.0 + 0.5 * (k + 1)
		draw_colored_polygon(_blob(c, r * g, 0.0, 1, 24), Color(EYE, 0.05 * pulse * strength))
	draw_colored_polygon(_blob(c, r, 0.0, 1, 24), EYE.darkened(0.55))
	draw_colored_polygon(_blob(c + Vector2(-r.x * 0.08, -r.y * 0.1), r * 0.78, 0.0, 1, 24), Color(EYE, 0.6 + 0.4 * pulse))
	# Facets: a few darker dots on the lens, and a hard highlight.
	for i in 6:
		var a := TAU * i / 6.0 + 0.3
		draw_circle(c + Vector2(cos(a) * r.x, sin(a) * r.y) * 0.5, r.y * 0.08, Color(0, 0.15, 0, 0.35))
	draw_circle(c + Vector2(-r.x * 0.35, -r.y * 0.4), r.y * 0.16, Color(1, 1, 1, 0.75))
