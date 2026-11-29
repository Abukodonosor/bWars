## A few slow green fireflies over the main menu (additive, flickering),
## one CPUParticles2D with a procedural soft dot, capped at 30. Nothing at
## all on the Low graphics tier (render_settings.gd), so the menu stays
## cheap on weak machines.
extends Node2D

const RenderSettings = preload("res://scripts/render_settings.gd")

## Never more than this many on screen.
const MAX_FLIES := 26

var _flies: CPUParticles2D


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
	_flies = _emitter(_dot(), MAX_FLIES, 11.0, Vector2(0, -3), Vector2(0.08, 0.2))
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_flies.material = add
	_flies.color = Color(0.62, 1.0, 0.55, 0.8)
	_flies.color_ramp = _ramp([0.0, 0.2, 0.35, 0.55, 0.75, 1.0], [0.0, 0.9, 0.35, 0.85, 0.5, 0.0])
	_flies.hue_variation_min = -0.03
	_flies.hue_variation_max = 0.05


## Fills `rect` (call on every resize).
func fit(rect: Rect2) -> void:
	if _flies != null:
		_flies.position = rect.get_center() + Vector2(0, rect.size.y * 0.15)
		_flies.emission_rect_extents = rect.size * Vector2(0.5, 0.35)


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
	p.initial_velocity_min = 2.0
	p.initial_velocity_max = 9.0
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
