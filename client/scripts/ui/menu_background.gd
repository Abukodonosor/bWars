## Menu backdrop: a dark forest-floor gradient, soft vignette, a slow night
## tint and fireflies drifting on sine paths. Pure 2D drawing, no assets;
## the fireflies live in unit coordinates, so any window size works.
extends Control

## How many fireflies drift across the screen.
var fireflies := 42
var _flies: Array[Dictionary] = []
var _time := 0.0
var _tint: ColorRect
## Top layer the fireflies are drawn on (over the gradients).
var _layer: Control


func _ready() -> void:
	name = "Background"
	# In the tree already: offsets must follow the anchors, or size stays 0.
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Opaque base: nothing behind the window may ever show through.
	var base := ColorRect.new()
	base.color = Color("0c0805")
	base.set_anchors_preset(Control.PRESET_FULL_RECT)
	base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(base)
	add_child(_gradient_rect(_floor_gradient(), GradientTexture2D.FILL_LINEAR))
	add_child(_gradient_rect(_vignette(), GradientTexture2D.FILL_RADIAL))
	_tint = ColorRect.new()
	_tint.set_anchors_preset(Control.PRESET_FULL_RECT)
	_tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tint.color = Color(0.05, 0.08, 0.25, 0.0)
	add_child(_tint)
	_layer = Control.new()
	_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.draw.connect(_draw_flies)
	add_child(_layer)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in fireflies:
		_flies.append({"p": Vector2(rng.randf(), rng.randf()), "v": Vector2(rng.randf_range(-0.012, 0.012),
			rng.randf_range(-0.018, -0.004)), "phase": rng.randf() * TAU, "r": rng.randf_range(1.5, 3.5),
			"wobble": rng.randf_range(0.004, 0.015)})


func _gradient_rect(g: Gradient, fill: int) -> TextureRect:
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill = fill as GradientTexture2D.Fill
	tex.width = 256
	tex.height = 256
	if fill == GradientTexture2D.FILL_RADIAL:
		tex.fill_from = Vector2(0.5, 0.45)
		tex.fill_to = Vector2(1.15, 1.1)
	else:
		tex.fill_from = Vector2(0.5, 0.0)
		tex.fill_to = Vector2(0.5, 1.0)
	var r := TextureRect.new()
	r.texture = tex
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_SCALE
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


static func _floor_gradient() -> Gradient:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.45, 0.8, 1.0])
	g.colors = PackedColorArray([Color("0a0f0a"), Color("15180c"), Color("1e160b"), Color("0c0805")])
	return g


static func _vignette() -> Gradient:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	g.colors = PackedColorArray([Color(0, 0, 0, 0), Color(0, 0, 0, 0.25), Color(0, 0, 0, 0.85)])
	return g


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_time += delta
	# A slow dusk-to-night breath, about a minute per cycle.
	_tint.color.a = 0.12 + 0.1 * sin(_time * TAU / 60.0)
	for f in _flies:
		var p: Vector2 = f["p"] + (f["v"] as Vector2) * delta
		p.x += sin(_time * 0.7 + f["phase"]) * f["wobble"] * delta
		if p.y < -0.05:
			p = Vector2(randf(), 1.05)
		p.x = fposmod(p.x, 1.0)
		f["p"] = p
	_layer.queue_redraw()


func _draw_flies() -> void:
	var s := _layer.size
	for f in _flies:
		var glow := 0.5 + 0.5 * sin(_time * 1.8 + f["phase"])
		var at := (f["p"] as Vector2) * s
		var r: float = f["r"]
		_layer.draw_circle(at, r * 4.0, Color(0.9, 0.85, 0.3, 0.05 * glow))
		_layer.draw_circle(at, r * 2.0, Color(1.0, 0.9, 0.4, 0.15 * glow))
		_layer.draw_circle(at, r, Color(1.0, 0.95, 0.6, 0.4 + 0.5 * glow))
