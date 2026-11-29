## The procedural menu's foreground: three silhouette layers along the
## bottom (grass blades, mushrooms, rocks) in progressively darker tones,
## far to near, with a thin mist band between the far and middle layers.
## Smooth flat polygons, no outlines, no shader. Each layer shifts a little
## against the mouse (parallax). Geometry is rebuilt only on resize, from
## fixed seeds, so the scene looks the same on every start.
extends Control

const DEPTHS := [0.25, 0.55, 1.0]
const INKS := [Color("0f1b1b"), Color("081011"), Color("020505")]
const MIST := Color(0.55, 0.62, 0.58, 0.07)
const PARALLAX := 28.0
## Extra room each side so a shifted layer never shows its edge.
const BLEED := 50.0


class Layer extends Node2D:
	var shapes: Array[PackedVector2Array] = []
	var colors: Array[Color] = []
	## Mist band: x0, x1, middle y, half thickness (empty for none).
	var mist: Array = []
	var mist_color := Color.TRANSPARENT

	func _draw() -> void:
		if not mist.is_empty():
			var x0: float = mist[0]
			var x1: float = mist[1]
			var y: float = mist[2]
			var th: float = mist[3]
			var c := mist_color
			var clear := Color(c, 0.0)
			for side: float in [-1.0, 1.0]:
				draw_polygon(PackedVector2Array([Vector2(x0, y), Vector2(x1, y), Vector2(x1, y + th * side), Vector2(x0, y + th * side)]),
					PackedColorArray([c, c, clear, clear]))
		for i in shapes.size():
			draw_colored_polygon(shapes[i], colors[i])


var _layers: Array[Layer] = []
var _look := Vector2.ZERO
var _built_for := Vector2.ZERO


func _ready() -> void:
	name = "Scenery"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for i in DEPTHS.size():
		var l := Layer.new()
		add_child(l)
		_layers.append(l)
	resized.connect(_rebuild)
	_rebuild()


func _process(delta: float) -> void:
	if not is_visible_in_tree() or size.x <= 0:
		return
	var m := (get_local_mouse_position() / size - Vector2(0.5, 0.5)).clamp(Vector2(-0.5, -0.5), Vector2(0.5, 0.5))
	_look = _look.lerp(m, 1.0 - exp(-2.5 * delta))
	for i in _layers.size():
		_layers[i].position = -_look * PARALLAX * DEPTHS[i] * Vector2(1.0, 0.3)


func _rebuild() -> void:
	if size.x <= 0 or size.is_equal_approx(_built_for):
		return
	_built_for = size
	for i in _layers.size():
		var l := _layers[i]
		l.shapes.clear()
		l.colors.clear()
		l.mist = [-BLEED, size.x + BLEED, size.y * 0.8, size.y * 0.06] if i == 1 else []
		l.mist_color = MIST
		var rng := RandomNumberGenerator.new()
		rng.seed = 1301 + i * 77
		_grass(l, rng, i)
		_mushrooms(l, rng, i)
		_rocks(l, rng, i)
		l.queue_redraw()


func _add(l: Layer, pts: PackedVector2Array, i: int, lift: float) -> void:
	l.shapes.append(pts)
	l.colors.append((INKS[i] as Color).lightened(lift))


## Tapered, gently bent blades; nearer layers fewer and taller, and the
## near layer only frames the edges so the middle stays calm.
func _grass(l: Layer, rng: RandomNumberGenerator, i: int) -> void:
	var ground := size.y + 6.0
	var count: int = [40, 22, 10][i]
	var tall: float = [0.22, 0.34, 0.5][i]
	for k in count:
		var x := -BLEED + (size.x + BLEED * 2.0) * (k + rng.randf()) / count
		if i == 2 and x > size.x * 0.15 and x < size.x * 0.85:
			continue
		var hgt := size.y * tall * rng.randf_range(0.45, 1.0)
		var wid := size.y * rng.randf_range(0.007, 0.016) * (1.0 + i * 0.5)
		var bend := rng.randf_range(-0.3, 0.3) * hgt
		var left := PackedVector2Array()
		var right := PackedVector2Array()
		for s in 9:
			var t := s / 8.0
			var cx := x + bend * t * t
			left.append(Vector2(cx - wid * (1.0 - t), ground - hgt * t))
			right.append(Vector2(cx + wid * (1.0 - t), ground - hgt * t))
		right.reverse()
		left.append_array(right.slice(1))
		_add(l, left, i, rng.randf_range(0.0, 0.03))


func _mushrooms(l: Layer, rng: RandomNumberGenerator, i: int) -> void:
	var spots: Array = [[0.3, 0.7], [0.1, 0.2, 0.86], [0.04, 0.95]][i]
	var ground := size.y + 4.0
	for fx: float in spots:
		var x := size.x * fx
		var hgt := size.y * rng.randf_range(0.07, 0.12) * (1.0 + 0.45 * i)
		var r := hgt * rng.randf_range(0.5, 0.75)
		var stem := r * 0.2
		_add(l, PackedVector2Array([Vector2(x - stem, ground), Vector2(x - stem * 0.75, ground - hgt),
			Vector2(x + stem * 0.75, ground - hgt), Vector2(x + stem, ground)]), i, 0.02)
		var cap := PackedVector2Array()
		for s in 21:
			var a := PI + PI * s / 20.0
			cap.append(Vector2(x + cos(a) * r, ground - hgt + 2.0 + sin(a) * r * 0.5))
		_add(l, cap, i, 0.035)


func _rocks(l: Layer, rng: RandomNumberGenerator, i: int) -> void:
	var ground := size.y + 6.0
	for k in [4, 3, 2][i]:
		var x := -BLEED + (size.x + BLEED * 2.0) * rng.randf()
		if i == 2:
			x = size.x * (0.02 + 0.96 * k)
		var r := size.y * rng.randf_range(0.025, 0.05) * (1.0 + i * 0.6)
		var lean := rng.randf_range(-0.2, 0.2)
		var pts := PackedVector2Array()
		for s in 15:
			var a := PI + PI * s / 14.0
			var bump := 1.0 + 0.06 * sin(a * 3.0 + k)
			pts.append(Vector2(x + cos(a) * r * bump + lean * r * (1.0 + sin(a)), ground + sin(a) * r * 0.65 * bump))
		_add(l, pts, i, 0.025)
