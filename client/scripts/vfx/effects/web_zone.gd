## Web field: a silk web (spokes + threads) spun out to the radius, holding
## for the spell duration with a few floating silk motes.
extends "res://scripts/vfx/vfx_effect.gd"

const SPIN_IN := 0.3

var _web: MeshInstance3D
var _motes: GPUParticles3D


func _build() -> void:
	_web = Kit.ground(Kit.Pattern.WEB, Color.WHITE, 0.95, 0.03)
	add_child(_web)
	_motes = Kit.particles({"amount": 12, "lifetime": 2.0, "one_shot": false, "sphere": 1.0,
		"dir": Vector3.UP, "spread": 40.0, "vel": [0.05, 0.25], "gravity": Vector3(0, 0.05, 0),
		"size": 0.08, "flat": 1.0}, particle_mul)
	add_child(_motes)
	fade_out = maxf(fade_out, 0.8)


func _start(_ctx: Dictionary) -> void:
	Kit.set_color(_web, Color(color.r, color.g, color.b, 0.8))
	(_motes.process_material as ParticleProcessMaterial).emission_sphere_radius = radius * 0.8
	_web.scale = Vector3(0.01, 1, 0.01)
	if age >= 0.0:
		_on_delay_done()


func _on_delay_done() -> void:
	Kit.stream(_motes, color)


func _update(_delta: float) -> void:
	var spin := minf(age / SPIN_IN, 1.0)
	var s := radius * (1.0 - pow(1.0 - spin, 3.0))
	_web.scale = Vector3(maxf(s, 0.01), 1, maxf(s, 0.01))
	_web.rotation.y = (1.0 - spin) * 1.2
	Kit.set_fade(_web, life_fade())
	if life_fade() < 1.0:
		_motes.emitting = false
