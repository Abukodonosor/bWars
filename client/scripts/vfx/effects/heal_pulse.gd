## Heal mist pulse: a green-gold mist disc that blooms to the heal radius,
## a gold rim, and sparkles drifting up from the area.
extends "res://scripts/vfx/vfx_effect.gd"

const GOLD := Color("ffd95a")

var _mist: MeshInstance3D
var _rim: MeshInstance3D
var _sparkles: GPUParticles3D
var _light: OmniLight3D


func _build() -> void:
	_mist = Kit.ground(Kit.Pattern.MIST, Color.WHITE, 0.85, 0.1)
	add_child(_mist)
	_rim = Kit.ground(Kit.Pattern.RING, GOLD, 0.9, 0.05)
	add_child(_rim)
	_sparkles = Kit.particles({"amount": 36, "lifetime": 0.9, "sphere": 1.0, "dir": Vector3.UP,
		"spread": 10.0, "vel": [0.8, 1.8], "gravity": Vector3(0, 0.5, 0), "size": 0.12,
		"flat": 1.0, "shrink": true}, particle_mul)
	add_child(_sparkles)
	_light = make_light(Color.WHITE, 1.0, 4.0)


func _start(_ctx: Dictionary) -> void:
	Kit.set_color(_mist, color)
	var pm := _sparkles.process_material as ParticleProcessMaterial
	pm.emission_sphere_radius = radius * 0.8
	if _light != null:
		_light.light_color = color
		_light.omni_range = radius * 1.6
		_light.visible = true
	if age >= 0.0:
		_on_delay_done()


func _on_delay_done() -> void:
	Kit.emit(_sparkles, color.lerp(GOLD, 0.35))


func _update(_delta: float) -> void:
	var t := progress()
	var bloom := 1.0 - pow(1.0 - minf(t * 2.0, 1.0), 2.0)
	var s := radius * (0.3 + 0.7 * bloom)
	_mist.scale = Vector3(s, 1, s)
	_rim.scale = Vector3(s, 1, s)
	var f := sin(minf(t, 1.0) * PI)
	Kit.set_fade(_mist, f)
	Kit.set_fade(_rim, f * 0.8)
	if _light != null:
		_light.light_energy = 1.0 * f
