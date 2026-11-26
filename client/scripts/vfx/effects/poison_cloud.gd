## Lingering cloud on the ground: poison (purple), formic acid mist (green),
## heal zone (green-gold). Swirling noise disc plus slow rolling puffs; fades
## in, holds for the duration, fades out.
extends "res://scripts/vfx/vfx_effect.gd"

const FADE_IN := 0.35

var _cloud: MeshInstance3D
var _puffs: GPUParticles3D


func _build() -> void:
	_cloud = Kit.ground(Kit.Pattern.MIST, Color.WHITE, 0.88, 0.08)
	add_child(_cloud)
	_puffs = Kit.particles({"amount": 18, "lifetime": 1.6, "one_shot": false, "sphere": 1.0,
		"dir": Vector3.UP, "spread": 25.0, "vel": [0.1, 0.4], "gravity": Vector3(0, 0.15, 0),
		"scale": [0.8, 1.6], "size": 0.7, "additive": false, "flat": 1.0}, particle_mul)
	add_child(_puffs)
	fade_out = maxf(fade_out, 0.6)


func _start(_ctx: Dictionary) -> void:
	Kit.set_color(_cloud, color)
	_cloud.scale = Vector3(radius, 1, radius)
	(_puffs.process_material as ParticleProcessMaterial).emission_sphere_radius = radius * 0.75
	if age >= 0.0:
		_on_delay_done()


func _on_delay_done() -> void:
	Kit.stream(_puffs, Color(color.r, color.g, color.b, 0.35))


func _update(_delta: float) -> void:
	var f := minf(age / FADE_IN, 1.0) * life_fade()
	Kit.set_fade(_cloud, f * 0.85)
	if life_fade() < 1.0:
		_puffs.emitting = false
