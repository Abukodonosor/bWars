## Sting burst: a flat nova of sparks flying out to the radius plus a ring.
extends "res://scripts/vfx/vfx_effect.gd"

var _sparks: GPUParticles3D
var _ring: MeshInstance3D
var _flash: MeshInstance3D
var _light: OmniLight3D


func _build() -> void:
	_sparks = Kit.particles({"amount": 48, "lifetime": 0.45, "dir": Vector3(1, 0, 0), "spread": 180.0,
		"flat": 1.0, "vel": [5.0, 7.0], "gravity": Vector3.ZERO, "damping": 6.0, "size": 0.1,
		"shrink": true}, particle_mul)
	_sparks.position.y = 0.5
	add_child(_sparks)
	_ring = Kit.ground(Kit.Pattern.RING, Color.WHITE, 0.9, 0.05)
	add_child(_ring)
	_flash = Kit.billboard(Kit.Shape.STAR, Color.WHITE)
	_flash.position.y = 0.6
	add_child(_flash)
	_light = make_light(Color.WHITE, 2.0, 4.0)


func _start(_ctx: Dictionary) -> void:
	Kit.set_color(_ring, color)
	Kit.set_color(_flash, color.lightened(0.4))
	var pm := _sparks.process_material as ParticleProcessMaterial
	pm.initial_velocity_min = radius * 1.8
	pm.initial_velocity_max = radius * 2.4
	if _light != null:
		_light.light_color = color
		_light.visible = true
	if age >= 0.0:
		_on_delay_done()


func _on_delay_done() -> void:
	Kit.emit(_sparks, color)


func _update(_delta: float) -> void:
	var t := progress()
	var s := maxf(radius * minf(t * 2.0, 1.0), 0.01)
	_ring.scale = Vector3(s, 1, s)
	Kit.set_fade(_ring, 1.0 - t)
	_flash.scale = Vector3.ONE * (1.6 - t)
	Kit.set_fade(_flash, maxf(1.0 - t * 3.0, 0.0))
	if _light != null:
		_light.light_energy = 2.0 * maxf(1.0 - t * 2.5, 0.0)
