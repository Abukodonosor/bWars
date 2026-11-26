## Impact splash: droplets thrown out and falling, a flash and a small ground
## ring. Acid / poison drip down; with table "rise" (embers, silk puffs) the
## bits float up instead.
extends "res://scripts/vfx/vfx_effect.gd"

var _drops: GPUParticles3D
var _flash: MeshInstance3D
var _ring: MeshInstance3D
var _light: OmniLight3D


func _build() -> void:
	var rise := bool(params.get("rise", false))
	_drops = Kit.particles({"amount": 22, "lifetime": 0.6, "dir": Vector3.UP, "spread": 70.0,
		"vel": [1.5, 3.5] if not rise else [0.6, 1.8],
		"gravity": Vector3(0, -9.0, 0) if not rise else Vector3(0, 1.2, 0),
		"scale": [0.5, 1.2], "size": 0.14, "additive": rise, "sphere": 0.1, "shrink": true}, particle_mul)
	add_child(_drops)
	_flash = Kit.billboard(Kit.Shape.GLOW, Color.WHITE)
	add_child(_flash)
	_ring = Kit.ground(Kit.Pattern.RING, Color.WHITE, 0.8, 0.12)
	add_child(_ring)
	_light = make_light(Color.WHITE, 1.5, 3.0)


func _start(_ctx: Dictionary) -> void:
	Kit.emit(_drops, color)
	Kit.set_color(_flash, color.lightened(0.3))
	Kit.set_color(_ring, color)
	# Splashes sit where the projectile hit; the ring goes to the ground below.
	_ring.position.y = Kit.GROUND_LIFT + local_ground()
	if _light != null:
		_light.light_color = color
		_light.visible = true


func _update(_delta: float) -> void:
	var t := progress()
	var s := radius * (0.6 + 1.2 * t)
	_flash.scale = Vector3.ONE * radius * (1.4 - t)
	Kit.set_fade(_flash, maxf(1.0 - t * 2.5, 0.0))
	_ring.scale = Vector3(s, 1, s)
	Kit.set_fade(_ring, (1.0 - t) * life_fade())
	if _light != null:
		_light.light_energy = 1.5 * maxf(1.0 - t * 3.0, 0.0)

