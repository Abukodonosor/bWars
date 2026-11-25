## Dust kicked up by dashes, knockbacks and burrowing: a low brown puff
## spreading over the ground.
extends "res://scripts/vfx/vfx_effect.gd"

var _dust: GPUParticles3D


func _build() -> void:
	_dust = Kit.particles({"amount": 14, "lifetime": 0.8, "dir": Vector3(1, 0, 0), "spread": 180.0,
		"flat": 1.0, "vel": [1.0, 2.2], "damping": 2.5, "gravity": Vector3(0, 0.3, 0),
		"scale": [0.8, 1.6], "size": 0.4, "additive": false, "sphere": 0.3}, particle_mul)
	_dust.position.y = 0.15
	add_child(_dust)


func _start(_ctx: Dictionary) -> void:
	var pm := _dust.process_material as ParticleProcessMaterial
	pm.emission_sphere_radius = maxf(radius, 0.3)
	Kit.emit(_dust, Color(color.r, color.g, color.b, 0.6))
