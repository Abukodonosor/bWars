## Small, fast spark hit (stings, chitin strikes, fizzled shots).
extends "res://scripts/vfx/vfx_effect.gd"

var _sparks: GPUParticles3D
var _flash: MeshInstance3D


func _build() -> void:
	_sparks = Kit.particles({"amount": 14, "lifetime": 0.3, "spread": 180.0, "vel": [2.0, 4.5],
		"gravity": Vector3(0, -6.0, 0), "damping": 4.0, "scale": [0.4, 1.0], "size": 0.08,
		"shrink": true}, particle_mul)
	add_child(_sparks)
	_flash = Kit.billboard(Kit.Shape.STAR, Color.WHITE)
	add_child(_flash)


func _start(_ctx: Dictionary) -> void:
	Kit.emit(_sparks, color)
	Kit.set_color(_flash, color.lightened(0.5))


func _update(_delta: float) -> void:
	var t := progress()
	_flash.scale = Vector3.ONE * (0.5 + 0.4 * t)
	Kit.set_fade(_flash, 1.0 - t)
	Kit.set_param(_flash, Kit.SPIN, t * 2.0)
