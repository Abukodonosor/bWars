## Hero level up (and revive, in its own colour): a golden column of light
## shooting up from the hero, sparks rising inside it, a ring on the ground
## and a warm light pulse. Follows the hero.
extends "res://scripts/vfx/vfx_effect.gd"

const HEIGHT := 7.0

var _column: MeshInstance3D
var _core: MeshInstance3D
var _ring: MeshInstance3D
var _sparks: GPUParticles3D
var _light: OmniLight3D


func _build() -> void:
	_column = Kit.beam(0.7, 0.9, HEIGHT, Color.WHITE)
	add_child(_column)
	_core = Kit.beam(0.25, 0.35, HEIGHT, Color.WHITE)
	Kit.set_param(_core, &"scroll", 3.0)
	add_child(_core)
	_ring = Kit.ground(Kit.Pattern.AURA, Color.WHITE, 0.9, 0.06)
	add_child(_ring)
	_sparks = Kit.particles({"amount": 60, "lifetime": 1.2, "one_shot": false, "sphere": 0.6,
		"dir": Vector3.UP, "spread": 6.0, "vel": [3.0, 6.0], "gravity": Vector3(0, 1.0, 0),
		"size": 0.12, "flat": 1.0, "shrink": true}, particle_mul)
	add_child(_sparks)
	_light = make_light(Color.WHITE, 0.0, 6.0)


func _start(_ctx: Dictionary) -> void:
	Kit.set_color(_column, color)
	Kit.set_color(_core, color.lightened(0.5))
	Kit.set_color(_ring, color)
	var r := maxf(radius, 0.5) * 2.4
	_ring.scale = Vector3(r, 1, r)
	Kit.stream(_sparks, color.lightened(0.2))
	if _light != null:
		_light.light_color = color
		_light.visible = true


func _update(_delta: float) -> void:
	var shoot := minf(age / 0.25, 1.0)
	var f := life_fade()
	# Grow upward from the ground: the beam mesh is centred on its node.
	_column.scale = Vector3(1.0, maxf(shoot, 0.01), 1.0)
	_core.scale = _column.scale
	_column.position.y = HEIGHT * 0.5 * shoot
	_core.position.y = _column.position.y
	Kit.set_fade(_column, 0.8 * f)
	Kit.set_fade(_core, f)
	Kit.set_fade(_ring, f * (0.6 + 0.4 * sin(age * 8.0)))
	if f < 1.0:
		_sparks.emitting = false
	if _light != null:
		_light.light_energy = 3.0 * shoot * f
