## Drifting fireflies (additive, flickering) and slow pale spores over the
## main menu's forest, as two CPUParticles2D with a procedural soft dot.
## Nothing at all on the Low graphics tier (render_settings.gd), so the
## menu stays cheap on weak machines.
extends Node2D

const RenderSettings = preload("res://scripts/render_settings.gd")

var _flies: CPUParticles2D
var _spores: CPUParticles2D


## True when the player picked Low, or Auto settled on Low last time.
static func low_tier() -> bool:
	var env := OS.get_environment("BUGWARS_QUALITY").to_lower()
	if not env.is_empty():
		return env == "low"
	var s := RenderSettings.load_settings()
	return s.quality == "low" or (s.quality == "auto" and s.auto_level == "low")


func _ready() -> void:
	name = "Particles"
	if low_tier():
		return
	var dot := _dot()
	_flies = _emitter(dot, 38, 9.0, Vector2(0, -5), Vector2(0.18, 0.45))
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_flies.material = add
	_flies.color = Color(1.0, 0.9, 0.45)
	_flies.color_ramp = _ramp([0.0, 0.15, 0.3, 0.45, 0.6, 0.78, 1.0], [0.0, 1.0, 0.25, 0.95, 0.35, 1.0, 0.0])
	_flies.hue_variation_min = -0.04
	_flies.hue_variation_max = 0.06
	_spores = _emitter(dot, 64, 16.0, Vector2(5, -2), Vector2(0.06, 0.16))
	_spores.color = Color(0.92, 0.9, 0.78, 0.4)
	_spores.color_ramp = _ramp([0.0, 0.2, 0.8, 1.0], [0.0, 1.0, 1.0, 0.0])
	_spores.angular_velocity_min = -20.0
	_spores.angular_velocity_max = 20.0


## Fills `rect` (call on every resize).
func fit(rect: Rect2) -> void:
	for p: CPUParticles2D in [_flies, _spores]:
		if p != null:
			p.position = rect.get_center()
			p.emission_rect_extents = rect.size / 2.0


func _emitter(tex: Texture2D, amount: int, life: float, gravity: Vector2, sizes: Vector2) -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.texture = tex
	p.amount = amount
	p.lifetime = life
	p.preprocess = life
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.emission_rect_extents = Vector2(640, 360)
	p.direction = Vector2(0, -1)
	p.spread = 180.0
	p.gravity = gravity
	p.initial_velocity_min = 3.0
	p.initial_velocity_max = 14.0
	p.scale_amount_min = sizes.x
	p.scale_amount_max = sizes.y
	p.local_coords = false
	add_child(p)
	return p


static func _ramp(at: Array, alpha: Array) -> Gradient:
	var g := Gradient.new()
	var offs := PackedFloat32Array()
	var cols := PackedColorArray()
	for i in at.size():
		offs.append(at[i])
		cols.append(Color(1, 1, 1, alpha[i]))
	g.offsets = offs
	g.colors = cols
	return g


## A 64 px soft round dot.
static func _dot() -> Texture2D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.25, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.55), Color(1, 1, 1, 0)])
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 64
	t.height = 64
	return t
