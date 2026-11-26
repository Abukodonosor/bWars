## Summon / egg hatch: a wet splash of goo droplets, a splat ring and a glow.
## Table "small" makes a quieter version (eggs being laid).
extends "res://scripts/vfx/vfx_effect.gd"

var _goo: GPUParticles3D
var _splat: MeshInstance3D
var _glow: MeshInstance3D
var _size := 1.0


func _build() -> void:
	_size = 0.55 if bool(params.get("small", false)) else 1.0
	_goo = Kit.particles({"amount": int(26 * _size), "lifetime": 0.7, "dir": Vector3.UP, "spread": 55.0,
		"vel": [2.0 * _size, 4.0 * _size], "gravity": Vector3(0, -9.0, 0), "scale": [0.6, 1.3],
		"size": 0.15 * _size, "additive": false, "sphere": 0.2, "shrink": true}, particle_mul)
	add_child(_goo)
	_splat = Kit.ground(Kit.Pattern.MIST, Color.WHITE, 0.7, 0.1)
	add_child(_splat)
	_glow = Kit.billboard(Kit.Shape.GLOW, Color.WHITE)
	_glow.position.y = 0.4
	add_child(_glow)


func _start(_ctx: Dictionary) -> void:
	Kit.emit(_goo, color)
	Kit.set_color(_splat, color)
	Kit.set_color(_glow, color.lightened(0.3))


func _update(_delta: float) -> void:
	var t := progress()
	var s := maxf(radius, 0.5) * _size * (0.8 + 1.4 * minf(t * 3.0, 1.0))
	_splat.scale = Vector3(s, 1, s)
	Kit.set_fade(_splat, 1.0 - t)
	_glow.scale = Vector3.ONE * _size * (1.6 - t)
	Kit.set_fade(_glow, maxf(1.0 - t * 2.5, 0.0))
