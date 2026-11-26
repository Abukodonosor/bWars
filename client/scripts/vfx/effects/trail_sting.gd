## Sting / dart spark: a hot white-yellow point leaving a short spark streak.
extends "res://scripts/vfx/vfx_trail.gd"

var _head: MeshInstance3D
var _sparks: GPUParticles3D


func _build() -> void:
	_head = Kit.billboard(Kit.Shape.GLOW, Color.WHITE)
	_head.scale = Vector3.ONE * 0.4
	add_child(_head)
	_sparks = Kit.particles({"amount": 24, "lifetime": 0.22, "one_shot": false, "spread": 180.0,
		"vel": [0.1, 0.5], "gravity": Vector3.ZERO, "scale": [0.4, 1.0], "size": 0.09,
		"shrink": true}, particle_mul)
	add_child(_sparks)


func _begin(_ctx: Dictionary) -> void:
	Kit.set_color(_head, color.lightened(0.4))
	Kit.set_fade(_head, 1.0)
	_head.visible = true
	Kit.stream(_sparks, color)


func _on_land() -> void:
	_head.visible = false
	_sparks.emitting = false


func _tick_trail(_delta: float) -> void:
	_head.scale = Vector3.ONE * (0.35 + 0.08 * sin(age * 50.0))
