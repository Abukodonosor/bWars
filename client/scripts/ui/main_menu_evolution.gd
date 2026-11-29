## The menu's evolution strip: five small silhouettes, larva, pupa,
## worker, warrior and horned elite, seen from above and linked by thin
## glowing arrows. They appear one after another, each with a short
## green-violet mutation flash, hold, then fade and the loop starts again.
## Each body is one smooth symmetric polygon built from a width profile
## (head, thorax, abdomen), in dark gold with a light rim; legs, antennae,
## mandibles and horns are lines of one weight.
extends Control

const Art = preload("res://scripts/ui/main_menu_art.gd")

const FILL := Color("3a2a10")
const RIM := Color(1.0, 0.82, 0.45, 0.75)
const FLASH := Color("8fe0a0")
const ARROW := Color(0.55, 0.95, 0.65, 0.6)
const STEP := 1.4
const LOOP := 11.0
const LINE := 1.5

## Per stage: scale, body profile [y, half width] top to bottom, then
## mirrored limbs as point lists (right side; x >= 0).
const STAGES := [
	{"scale": 0.55, "profile": [[-0.45, 0.0], [-0.4, 0.1], [-0.2, 0.16], [0.1, 0.17], [0.35, 0.12], [0.47, 0.0]],
		"bands": [-0.22, 0.0, 0.2], "limbs": []},
	{"scale": 0.7, "profile": [[-0.5, 0.0], [-0.38, 0.1], [-0.1, 0.17], [0.2, 0.15], [0.42, 0.08], [0.5, 0.0]],
		"bands": [-0.15, 0.12], "limbs": []},
	{"scale": 0.8, "profile": [[-0.42, 0.0], [-0.38, 0.06], [-0.3, 0.075], [-0.22, 0.03], [-0.15, 0.06], [-0.05, 0.05],
		[0.0, 0.025], [0.1, 0.11], [0.28, 0.12], [0.42, 0.06], [0.47, 0.0]], "bands": [],
		"limbs": [[[0.03, -0.4], [0.09, -0.48], [0.16, -0.5]], [[0.05, -0.15], [0.17, -0.22], [0.21, -0.3]],
			[[0.05, -0.09], [0.19, -0.09], [0.25, -0.04]], [[0.04, -0.04], [0.15, 0.04], [0.19, 0.14]]]},
	{"scale": 0.92, "profile": [[-0.4, 0.0], [-0.37, 0.08], [-0.28, 0.1], [-0.2, 0.04], [-0.14, 0.07], [-0.04, 0.06],
		[0.0, 0.03], [0.1, 0.12], [0.3, 0.13], [0.43, 0.06], [0.48, 0.0]], "bands": [],
		"limbs": [[[0.03, -0.39], [0.11, -0.48], [0.05, -0.53]], [[0.06, -0.14], [0.2, -0.22], [0.25, -0.32]],
			[[0.06, -0.08], [0.22, -0.08], [0.29, -0.02]], [[0.05, -0.03], [0.18, 0.06], [0.23, 0.17]]]},
	{"scale": 1.0, "profile": [[-0.4, 0.0], [-0.36, 0.09], [-0.27, 0.11], [-0.19, 0.045], [-0.13, 0.08], [-0.03, 0.07],
		[0.01, 0.035], [0.1, 0.14], [0.3, 0.15], [0.44, 0.07], [0.49, 0.0]], "bands": [0.2],
		"limbs": [[[0.03, -0.39], [0.12, -0.48], [0.06, -0.54]], [[0.07, -0.33], [0.15, -0.42], [0.16, -0.52]],
			[[0.07, -0.13], [0.22, -0.21], [0.28, -0.32]], [[0.07, -0.07], [0.24, -0.07], [0.31, 0.0]],
			[[0.06, -0.02], [0.2, 0.07], [0.25, 0.19]]]},
]

var _time := 0.0
var _glow: Texture2D
var _bodies: Array[PackedVector2Array] = []


func _ready() -> void:
	name = "Evolution"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(420, 64)
	_glow = Art.soft_dot(Color(1, 1, 1, 0.9))
	for st: Dictionary in STAGES:
		_bodies.append(body(st["profile"]))


func _process(delta: float) -> void:
	_time = fmod(_time + delta, LOOP)
	if is_visible_in_tree():
		queue_redraw()


## A closed symmetric outline from a [y, half width] profile, smoothed
## with Catmull-Rom between the profile points (unit space).
static func body(profile: Array) -> PackedVector2Array:
	var right := PackedVector2Array()
	for i in profile.size() - 1:
		var p0: Array = profile[maxi(i - 1, 0)]
		var p1: Array = profile[i]
		var p2: Array = profile[i + 1]
		var p3: Array = profile[mini(i + 2, profile.size() - 1)]
		for k in 6:
			var t := k / 6.0
			var y := lerpf(p1[0], p2[0], t)
			# Never pinched to the axis inside (a degenerate polygon).
			var w := 0.0 if i == 0 and k == 0 else maxf(0.012, _catmull(p0[1], p1[1], p2[1], p3[1], t))
			right.append(Vector2(w, y))
	var last: Array = profile[-1]
	right.append(Vector2(0.0, last[0]))
	var pts := right.duplicate()
	for i in range(right.size() - 2, 0, -1):
		pts.append(Vector2(-right[i].x, right[i].y))
	return pts


static func _catmull(a: float, b: float, c: float, d: float, t: float) -> float:
	return 0.5 * (2.0 * b + (c - a) * t + (2.0 * a - 5.0 * b + 4.0 * c - d) * t * t + (3.0 * b - a - 3.0 * c + d) * t * t * t)


## 0..1: how far stage `i` has appeared at this point of the loop.
func reveal(i: int) -> float:
	var fade_out := 1.0 - smoothstep(LOOP - 1.2, LOOP - 0.2, _time)
	return smoothstep(i * STEP, i * STEP + 0.6, _time) * fade_out


func _draw() -> void:
	var n := STAGES.size()
	var cell := size.x / n
	var h := size.y * 0.92
	for i in n:
		var c := Vector2(cell * (i + 0.5), size.y / 2.0)
		var a := reveal(i)
		if i > 0:
			_arrow(Vector2(c.x - cell + h * 0.32, c.y), Vector2(c.x - h * 0.32, c.y), reveal(i - 1) * a)
		var since := _time - i * STEP
		if since > 0.0 and since < 0.9:
			var f := sin(since / 0.9 * PI)
			var r := h * (0.4 + 0.3 * f)
			draw_texture_rect(_glow, Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0), false,
				Color(FLASH.lerp(Color("a07ae0"), since), 0.5 * f))
		if a > 0.01:
			_figure(i, c, h * STAGES[i]["scale"], a)


func _figure(i: int, c: Vector2, s: float, a: float) -> void:
	var st: Dictionary = STAGES[i]
	var rim := Color(RIM, RIM.a * a)
	for limb: Array in st["limbs"]:
		for side: float in [-1.0, 1.0]:
			var pts := PackedVector2Array()
			for p: Array in limb:
				pts.append(c + Vector2(p[0] * side, p[1]) * s)
			draw_polyline(pts, rim, LINE, true)
	var outline := PackedVector2Array()
	for p: Vector2 in _bodies[i]:
		outline.append(c + p * s)
	draw_colored_polygon(outline, Color(FILL, a))
	outline.append(outline[0])
	draw_polyline(outline, rim, LINE, true)
	for y: float in st["bands"]:
		var w := _width_at(st["profile"], y) * s * 0.85
		draw_line(c + Vector2(-w, y * s), c + Vector2(w, y * s), Color(rim, rim.a * 0.6), LINE, true)


## The profile's half width at `y`, linear between points (bands only).
static func _width_at(profile: Array, y: float) -> float:
	for i in profile.size() - 1:
		if y >= profile[i][0] and y <= profile[i + 1][0]:
			return lerpf(profile[i][1], profile[i + 1][1], inverse_lerp(profile[i][0], profile[i + 1][0], y))
	return 0.0


func _arrow(from: Vector2, to: Vector2, a: float) -> void:
	if a <= 0.01 or to.x - from.x < 8.0:
		return
	var col := Color(ARROW, ARROW.a * a)
	draw_line(from, to, col, LINE, true)
	draw_polyline(PackedVector2Array([to + Vector2(-5, -4), to, to + Vector2(-5, 4)]), col, LINE, true)
