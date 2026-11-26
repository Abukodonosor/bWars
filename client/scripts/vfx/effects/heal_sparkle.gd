## Heal received: green-gold sparkles rising around the unit and a few
## plus signs floating up and fading.
extends "res://scripts/vfx/vfx_effect.gd"

const PLUSES := 3
const GOLD := Color("ffd95a")

var _sparkles: GPUParticles3D
var _plus: Array[MeshInstance3D] = []


func _build() -> void:
	_sparkles = Kit.particles({"amount": 18, "lifetime": 0.9, "sphere": 0.5, "dir": Vector3.UP,
		"spread": 15.0, "vel": [0.6, 1.4], "gravity": Vector3(0, 0.4, 0), "size": 0.1,
		"shrink": true}, particle_mul)
	add_child(_sparkles)
	for i in PLUSES if particle_mul >= 0.5 else 1:
		var p := Kit.billboard(Kit.Shape.PLUS, Color.WHITE)
		add_child(p)
		_plus.append(p)


func _start(_ctx: Dictionary) -> void:
	(_sparkles.process_material as ParticleProcessMaterial).emission_sphere_radius = radius
	Kit.emit(_sparkles, color.lerp(GOLD, 0.3))
	for i in _plus.size():
		Kit.set_color(_plus[i], color if i % 2 == 0 else GOLD)


func _update(_delta: float) -> void:
	for i in _plus.size():
		var t := clampf(progress() * 1.3 - i * 0.15, 0.0, 1.0)
		var side := (float(i) - (_plus.size() - 1) * 0.5) * radius * 0.9
		_plus[i].position = Vector3(side, 0.8 + t * 1.3, 0.0)
		_plus[i].scale = Vector3.ONE * (0.28 + 0.1 * sin(t * PI))
		Kit.set_fade(_plus[i], sin(t * PI))
