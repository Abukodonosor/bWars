## Spell wind-up on the caster: a glowing sigil disc under its feet, motes
## rising around it and a light gathering at chest height, all growing over
## the cast time. Released (fades) on ability_cast or cancel.
extends "res://scripts/vfx/vfx_effect.gd"

var _disc: MeshInstance3D
var _orb: MeshInstance3D
var _motes: GPUParticles3D
var _light: OmniLight3D


func _build() -> void:
	_disc = Kit.ground(Kit.Pattern.AURA, Color.WHITE, 0.8, 0.05)
	add_child(_disc)
	_orb = Kit.billboard(Kit.Shape.GLOW, Color.WHITE)
	_orb.position.y = 0.9
	add_child(_orb)
	_motes = Kit.particles({"amount": 24, "lifetime": 0.7, "one_shot": false, "ring": 0.6,
		"dir": Vector3.UP, "spread": 8.0, "vel": [0.8, 1.6], "gravity": Vector3(0, 0.5, 0),
		"size": 0.09, "shrink": true}, particle_mul)
	add_child(_motes)
	_light = make_light(Color.WHITE, 0.0, 3.0)


func _start(_ctx: Dictionary) -> void:
	Kit.set_color(_disc, color)
	Kit.set_color(_orb, color.lightened(0.25))
	var r := maxf(radius, 0.4) * 1.6
	_disc.scale = Vector3(r, 1, r)
	var pm := _motes.process_material as ParticleProcessMaterial
	pm.emission_ring_radius = r * 0.7
	pm.emission_ring_inner_radius = r * 0.6
	Kit.stream(_motes, color)
	if _light != null:
		_light.light_color = color
		_light.visible = true


func _update(_delta: float) -> void:
	var grow := minf(age / maxf(lifetime - fade_out, 0.1), 1.0)
	var f := life_fade()
	Kit.set_fade(_disc, (0.4 + 0.6 * grow) * f)
	_disc.rotation.y = age * 1.5
	_orb.scale = Vector3.ONE * (0.25 + 0.55 * grow) * (0.9 + 0.1 * sin(age * 18.0))
	Kit.set_fade(_orb, grow * f)
	if f < 1.0:
		_motes.emitting = false
	if _light != null:
		_light.light_energy = 1.6 * grow * f
