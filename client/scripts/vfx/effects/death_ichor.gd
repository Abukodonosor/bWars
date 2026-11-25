## Unit death: puffs of ichor (faction blood colour) bursting from the body,
## droplets spattering and a dark splat left on the ground for a moment.
extends "res://scripts/vfx/vfx_effect.gd"

var _puffs: GPUParticles3D
var _drops: GPUParticles3D
var _splat: MeshInstance3D


func _build() -> void:
	_puffs = Kit.particles({"amount": 8, "lifetime": 0.9, "dir": Vector3.UP, "spread": 70.0,
		"vel": [0.6, 1.6], "gravity": Vector3(0, 0.4, 0), "damping": 1.5, "scale": [0.8, 1.6],
		"size": 0.45, "additive": false, "sphere": 0.3}, particle_mul)
	add_child(_puffs)
	_drops = Kit.particles({"amount": 20, "lifetime": 0.6, "dir": Vector3.UP, "spread": 65.0,
		"vel": [1.5, 3.5], "gravity": Vector3(0, -9.0, 0), "size": 0.1, "additive": false,
		"sphere": 0.2, "shrink": true}, particle_mul)
	add_child(_drops)
	_splat = Kit.ground(Kit.Pattern.MIST, Color.WHITE, 0.75, 0.1)
	add_child(_splat)


func _start(_ctx: Dictionary) -> void:
	_puffs.position.y = 0.35
	_drops.position.y = 0.3
	Kit.emit(_puffs, Color(color.r, color.g, color.b, 0.7))
	Kit.emit(_drops, color.darkened(0.2))
	Kit.set_color(_splat, Color(color.r * 0.6, color.g * 0.6, color.b * 0.6, 0.9))


func _update(_delta: float) -> void:
	var t := progress()
	var s := radius * (1.0 + 1.2 * minf(t * 4.0, 1.0))
	_splat.scale = Vector3(s, 1, s)
	Kit.set_fade(_splat, (1.0 - t * t) * 0.8)
