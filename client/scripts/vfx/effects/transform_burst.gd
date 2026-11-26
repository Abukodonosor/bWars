## Hero transformation: a blinding flash, a shockwave ring racing out over
## the ground, a wall of light expanding with it, chitin debris thrown out
## and a strong light. The model swap happens under the flash.
extends "res://scripts/vfx/vfx_effect.gd"

const WAVE_RADIUS := 6.0

var _flash: MeshInstance3D
var _wave: MeshInstance3D
var _wall: MeshInstance3D
var _debris: GPUParticles3D
var _motes: GPUParticles3D
var _light: OmniLight3D


func _build() -> void:
	_flash = Kit.billboard(Kit.Shape.GLOW, Color.WHITE)
	_flash.position.y = 1.0
	add_child(_flash)
	_wave = Kit.ground(Kit.Pattern.RING, Color.WHITE, 0.9, 0.05)
	add_child(_wave)
	_wall = Kit.beam(1.0, 1.0, 1.2, Color.WHITE)
	Kit.set_param(_wall, &"streaks", 2.0)
	add_child(_wall)
	_debris = Kit.particles({"amount": 40, "lifetime": 1.0, "dir": Vector3.UP, "spread": 60.0,
		"vel": [3.0, 7.0], "gravity": Vector3(0, -9.0, 0), "scale": [0.6, 1.4], "size": 0.16,
		"additive": false, "sphere": 0.4}, particle_mul)
	add_child(_debris)
	_motes = Kit.particles({"amount": 50, "lifetime": 1.2, "dir": Vector3(1, 0, 0), "spread": 180.0,
		"flat": 1.0, "vel": [4.0, 8.0], "damping": 4.0, "gravity": Vector3(0, 1.0, 0), "size": 0.12,
		"shrink": true}, particle_mul)
	_motes.position.y = 0.6
	add_child(_motes)
	_light = make_light(Color.WHITE, 0.0, 9.0)


func _start(_ctx: Dictionary) -> void:
	Kit.set_color(_flash, color.lightened(0.6))
	Kit.set_color(_wave, color)
	Kit.set_color(_wall, color)
	Kit.emit(_debris, color.darkened(0.4))
	Kit.emit(_motes, color)
	if _light != null:
		_light.light_color = color
		_light.visible = true


func _update(_delta: float) -> void:
	var t := progress()
	var out := 1.0 - pow(1.0 - minf(t * 1.4, 1.0), 3.0)
	var r := maxf(WAVE_RADIUS * out, 0.05)
	_wave.scale = Vector3(r, 1, r)
	Kit.set_fade(_wave, 1.0 - t)
	_wall.scale = Vector3(r * 0.8, 1.0 - t * 0.7, r * 0.8)
	_wall.position.y = 0.6 * _wall.scale.y
	Kit.set_fade(_wall, maxf(0.8 - t * 1.2, 0.0))
	_flash.scale = Vector3.ONE * (3.5 * (1.0 - t) + 0.5)
	Kit.set_fade(_flash, maxf(1.0 - t * 2.2, 0.0))
	if _light != null:
		_light.light_energy = 6.0 * maxf(1.0 - t * 1.8, 0.0)
