## Hero aura: a dashed circle on the ground at the aura radius following the
## hero, with a soft inner tint and a few motes walking the rim.
extends "res://scripts/vfx/vfx_effect.gd"

const MOTES := 4
const FADE_IN := 0.5

var _circle: MeshInstance3D
var _motes: Array[MeshInstance3D] = []


func _build() -> void:
	_circle = Kit.ground(Kit.Pattern.AURA, Color.WHITE, 0.95, 0.025)
	add_child(_circle)
	var n := MOTES if lights_enabled or particle_mul >= 0.5 else 2
	for i in n:
		var m := Kit.billboard(Kit.Shape.GLOW, Color.WHITE)
		m.scale = Vector3.ONE * 0.3
		add_child(m)
		_motes.append(m)


func _start(_ctx: Dictionary) -> void:
	Kit.set_color(_circle, Color(color.r, color.g, color.b, 0.55))
	_circle.scale = Vector3(radius, 1, radius)
	for m in _motes:
		Kit.set_color(m, color)


func _update(_delta: float) -> void:
	var f := minf(age / FADE_IN, 1.0) * life_fade()
	Kit.set_fade(_circle, f)
	_circle.rotation.y = age * 0.15
	var r := radius * 0.95
	for i in _motes.size():
		var a := age * 0.6 + float(i) / _motes.size() * TAU
		_motes[i].position = Vector3(cos(a) * r, 0.25 + 0.1 * sin(age * 3.0 + i), sin(a) * r)
		Kit.set_fade(_motes[i], f * 0.8)
