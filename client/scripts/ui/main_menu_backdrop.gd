## The main menu's forest floor at night, drawn procedurally (no art files):
## a dark gradient sky with a moon haze, then three silhouette layers far to
## near (giant grass blades, mushrooms with faint glowing spots, stones)
## with fog between them. Layers are Node2Ds that shift a little against
## the mouse (parallax) and sway in a cheap vertex shader; their geometry
## is rebuilt only on resize, from fixed seeds, so it looks the same on
## every start. Particles live in main_menu_particles.gd.
extends Control

const SKY := [Color("04060a"), Color("0a1512"), Color("1f2210"), Color("0b0c07")]
const DEPTHS := [0.25, 0.55, 1.0]
const INKS := [Color("13211a"), Color("0b150e"), Color("040705")]
const PARALLAX := 34.0
## Extra room each side so a shifted layer never shows its edge.
const BLEED := 60.0
const SWAY := "shader_type canvas_item;
uniform float base_y = 720.0;
uniform float amount = 6.0;
uniform float speed = 0.7;
void vertex() {
	float h = clamp((base_y - VERTEX.y) / base_y, 0.0, 1.0);
	VERTEX.x += sin(TIME * speed + VERTEX.x * 0.013) * amount * h * h;
}"


class Layer extends Node2D:
	var shapes: Array = []
	var glow: Array = []

	func _draw() -> void:
		for s: Dictionary in shapes:
			if s.has("colors"):
				draw_polygon(s["pts"], s["colors"])
			else:
				draw_colored_polygon(s["pts"], s["color"])
		for g: Array in glow:
			draw_circle(g[0], g[1] * 2.6, Color(g[2], 0.08))
			draw_circle(g[0], g[1], Color(g[2], 0.55))


var _layers: Array[Layer] = []
var _look := Vector2.ZERO
var _built_for := Vector2.ZERO


func _ready() -> void:
	name = "Backdrop"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for i in DEPTHS.size():
		var l := Layer.new()
		var mat := ShaderMaterial.new()
		var sh := Shader.new()
		sh.code = SWAY
		mat.shader = sh
		mat.set_shader_parameter("amount", 2.0 + 4.0 * DEPTHS[i])
		mat.set_shader_parameter("speed", 0.5 + 0.4 * i)
		l.material = mat
		add_child(l)
		_layers.append(l)
	resized.connect(_rebuild)
	_rebuild()


func _process(delta: float) -> void:
	if not is_visible_in_tree() or size.x <= 0:
		return
	var m := get_local_mouse_position() / size - Vector2(0.5, 0.5)
	_look = _look.lerp(m.clamp(Vector2(-0.5, -0.5), Vector2(0.5, 0.5)), 1.0 - exp(-3.0 * delta))
	for i in _layers.size():
		_layers[i].position = -_look * PARALLAX * DEPTHS[i] * Vector2(1.0, 0.4)


func _draw() -> void:
	var w := size.x
	var h := size.y
	var ys := [0.0, h * 0.45, h * 0.72, h]
	for i in 3:
		draw_polygon(PackedVector2Array([Vector2(0, ys[i]), Vector2(w, ys[i]), Vector2(w, ys[i + 1]), Vector2(0, ys[i + 1])]),
			PackedColorArray([SKY[i], SKY[i], SKY[i + 1], SKY[i + 1]]))
	var moon := Vector2(w * 0.68, h * 0.24)
	for k in 6:
		draw_circle(moon, h * (0.05 + 0.07 * k), Color(0.95, 0.86, 0.55, 0.045 - 0.006 * k))
	draw_circle(moon, h * 0.035, Color(1.0, 0.95, 0.78, 0.55))


func _rebuild() -> void:
	if size.x <= 0 or size.is_equal_approx(_built_for):
		return
	_built_for = size
	queue_redraw()
	for i in _layers.size():
		var l := _layers[i]
		(l.material as ShaderMaterial).set_shader_parameter("base_y", size.y)
		l.shapes.clear()
		l.glow.clear()
		var rng := RandomNumberGenerator.new()
		rng.seed = 1301 + i * 77
		_fog(l, size.y * (0.55 + 0.12 * i), i)
		_grass(l, rng, i)
		if i >= 1:
			_mushrooms(l, rng, i)
		_stones(l, rng, i)
		l.queue_redraw()


## A soft horizontal fog strip behind the layer.
func _fog(l: Layer, y: float, i: int) -> void:
	var c := Color(0.55, 0.6, 0.45, 0.05 + 0.02 * i)
	var clear := Color(c, 0.0)
	var x0 := -BLEED
	var x1 := size.x + BLEED
	var th := size.y * 0.12
	l.shapes.append({"pts": PackedVector2Array([Vector2(x0, y - th), Vector2(x1, y - th), Vector2(x1, y), Vector2(x0, y)]),
		"colors": PackedColorArray([clear, clear, c, c])})
	l.shapes.append({"pts": PackedVector2Array([Vector2(x0, y), Vector2(x1, y), Vector2(x1, y + th), Vector2(x0, y + th)]),
		"colors": PackedColorArray([c, c, clear, clear])})


## Tapered, bent blades from the ground line; nearer layers fewer and taller.
func _grass(l: Layer, rng: RandomNumberGenerator, i: int) -> void:
	var ground := size.y + 10.0
	var count: int = [46, 26, 12][i]
	var tall: float = [0.55, 0.75, 1.05][i]
	var ink: Color = INKS[i]
	for k in count:
		var x := -BLEED + (size.x + BLEED * 2.0) * (k + rng.randf()) / count
		if i == 2 and x > size.x * 0.18 and x < size.x * 0.82:
			continue   # the near layer only frames the edges
		var hgt: float = size.y * tall * rng.randf_range(0.45, 1.0)
		var wid := size.y * rng.randf_range(0.012, 0.03) * (1.0 + i * 0.6)
		var bend := rng.randf_range(-0.35, 0.35) * hgt
		var pts := PackedVector2Array()
		var steps := 8
		for s in steps:
			var t := float(s) / steps
			pts.append(Vector2(x - wid * (1.0 - t) + bend * t * t, ground - hgt * t))
		pts.append(Vector2(x + bend, ground - hgt))
		for s in range(steps - 1, -1, -1):
			var t := float(s) / steps
			pts.append(Vector2(x + wid * (1.0 - t) + bend * t * t, ground - hgt * t))
		l.shapes.append({"pts": pts, "color": ink.lightened(rng.randf_range(0.0, 0.06))})


func _mushrooms(l: Layer, rng: RandomNumberGenerator, i: int) -> void:
	var ground := size.y + 6.0
	var ink: Color = INKS[i]
	for k in (5 if i == 1 else 3):
		var x: float = size.x * ([0.08, 0.22, 0.82, 0.93, 0.6][k] if i == 1 else [0.04, 0.9, 0.97][k])
		var hgt := size.y * rng.randf_range(0.12, 0.22) * (1.0 + 0.5 * (i - 1))
		var r := hgt * rng.randf_range(0.45, 0.7)
		var stem := r * 0.22
		l.shapes.append({"pts": PackedVector2Array([Vector2(x - stem, ground), Vector2(x - stem * 0.7, ground - hgt),
			Vector2(x + stem * 0.7, ground - hgt), Vector2(x + stem, ground)]), "color": ink.lightened(0.04)})
		var cap := PackedVector2Array()
		for s in 17:
			var a := PI + PI * s / 16.0
			cap.append(Vector2(x + cos(a) * r, ground - hgt + sin(a) * r * 0.55))
		l.shapes.append({"pts": cap, "color": ink.lightened(0.07)})
		var spot := Color("9dff8a") if k % 2 == 0 else Color("ffd27a")
		for s in 4:
			var a := PI + PI * rng.randf_range(0.15, 0.85)
			var d := rng.randf_range(0.3, 0.8)
			l.glow.append([Vector2(x + cos(a) * r * d, ground - hgt + sin(a) * r * 0.55 * d), r * 0.05, spot])


func _stones(l: Layer, rng: RandomNumberGenerator, i: int) -> void:
	var ground := size.y + 8.0
	for k in [5, 4, 3][i]:
		var x := -BLEED + (size.x + BLEED * 2.0) * rng.randf()
		var r := size.y * rng.randf_range(0.03, 0.07) * (1.0 + i * 0.7)
		var pts := PackedVector2Array()
		for s in 12:
			var a := PI + PI * s / 11.0
			pts.append(Vector2(x + cos(a) * r * rng.randf_range(0.85, 1.15), ground + sin(a) * r * 0.7))
		l.shapes.append({"pts": pts, "color": (INKS[i] as Color).lightened(0.03)})
