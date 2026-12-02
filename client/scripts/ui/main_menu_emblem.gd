## The emblem beside the title: the game's mutation motif. A gold double
## helix (two smooth strands with thin rungs, turning very slowly) that
## narrows into a faceted green-violet mutagen crystal; the crystal's
## radioactive glow swells softly every few seconds. Flat shapes with a
## thin dark outline, drawn in local units so it scales with the control.
extends Control

const Art = preload("res://scripts/ui/main_menu_art.gd")

const GOLD := Color("e9b84a")
const GOLD_BACK := Color("7d5a1e")
const OUTLINE := Color(0.06, 0.035, 0.01, 0.9)
const GREEN := Color("63e08a")
const VIOLET := Color("8c5ad8")
const PULSE_SECONDS := 3.5
const TURNS := 1.6
const SAMPLES := 48

var _time := 0.0
var _glow: Texture2D


func _ready() -> void:
	name = "Emblem"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(84, 150)
	_glow = Art.soft_dot(Color(1, 1, 1, 0.9), 128)


func _process(delta: float) -> void:
	_time += delta
	if is_visible_in_tree():
		queue_redraw()


## 0 most of the time, rising smoothly to 1 once per PULSE_SECONDS.
func pulse() -> float:
	var p := fmod(_time, PULSE_SECONDS) / PULSE_SECONDS
	return pow(sin(p * PI), 6.0)


func _draw() -> void:
	var s := minf(size.x / 84.0, size.y / 150.0)
	var o := Vector2(size.x / 2.0, (size.y - 150.0 * s) / 2.0)
	var top := 6.0 * s
	var neck := 96.0 * s
	var amp := 20.0 * s
	var phase := _time * 0.35
	# Strand points and their depth (+1 front, -1 back).
	var strands: Array = [[], []]
	var depth: Array = [[], []]
	for i in SAMPLES + 1:
		var t := float(i) / SAMPLES
		var y := lerpf(top, neck, t)
		var taper := 1.0 - smoothstep(0.7, 1.0, t)
		for k in 2:
			var a := phase + t * TURNS * TAU + k * PI
			strands[k].append(o + Vector2(sin(a) * amp * taper, y))
			depth[k].append(cos(a))
	_draw_strands(strands, depth, false, s)
	_draw_rungs(strands, depth, s)
	_draw_strands(strands, depth, true, s)
	_draw_crystal(o + Vector2(0, neck + 26.0 * s), s)


func _draw_strands(strands: Array, depth: Array, front: bool, s: float) -> void:
	var w := 4.2 * s
	for k in 2:
		var pts: Array = strands[k]
		for i in SAMPLES:
			var d: float = (depth[k][i] + depth[k][i + 1]) * 0.5
			if (d >= 0.0) != front:
				continue
			var seg := PackedVector2Array([pts[i], pts[i + 1]])
			draw_polyline(seg, OUTLINE, w + 2.0 * s, true)
			draw_polyline(seg, GOLD.lerp(GOLD_BACK, 0.5 - d * 0.5) if front else GOLD_BACK, w, true)


func _draw_rungs(strands: Array, _depth: Array, s: float) -> void:
	for i in range(3, SAMPLES - 6, 4):
		var a: Vector2 = strands[0][i]
		var b: Vector2 = strands[1][i]
		if absf(a.x - b.x) < 6.0 * s:
			continue
		draw_line(a, b, Color(GOLD_BACK, 0.9), 1.6 * s, true)


## A long hexagonal crystal seen from the side: six facets in shades
## between green and violet, a thin gold outline and a pulsing glow.
func _draw_crystal(c: Vector2, s: float) -> void:
	var p := pulse()
	var r := 46.0 * s * (1.0 + 0.25 * p)
	var glow := GREEN.lerp(VIOLET, 0.35)
	draw_texture_rect(_glow, Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0), false, Color(glow, 0.22 + 0.3 * p))
	var h := 26.0 * s
	var w := 13.0 * s
	var tip := c + Vector2(0, -h)
	var foot := c + Vector2(0, h)
	var ul := c + Vector2(-w, -h * 0.45)
	var ur := c + Vector2(w, -h * 0.45)
	var ll := c + Vector2(-w, h * 0.45)
	var lr := c + Vector2(w, h * 0.45)
	var ridge_t := c + Vector2(w * 0.2, -h * 0.5)
	var ridge_b := c + Vector2(w * 0.2, h * 0.5)
	var lift := 0.25 * p
	var facets := [
		[[tip, ul, ridge_t], GREEN.darkened(0.15)],
		[[tip, ridge_t, ur], GREEN.lerp(VIOLET, 0.3).lightened(0.1)],
		[[ul, ll, ridge_b, ridge_t], GREEN.darkened(0.35)],
		[[ridge_t, ridge_b, lr, ur], GREEN.lerp(VIOLET, 0.55)],
		[[ll, foot, ridge_b], VIOLET.darkened(0.3)],
		[[ridge_b, foot, lr], VIOLET.darkened(0.1)],
	]
	for f: Array in facets:
		draw_colored_polygon(PackedVector2Array(f[0]), (f[1] as Color).lightened(lift))
	var rim := PackedVector2Array([tip, ur, lr, foot, ll, ul, tip])
	draw_polyline(rim, OUTLINE, 3.2 * s, true)
	draw_polyline(rim, GOLD, 1.6 * s, true)
	draw_line(ridge_t, ridge_b, Color(1, 1, 1, 0.25 + 0.3 * p), 1.0 * s, true)
