## Spell release on the caster (self buffs, egg sacs): a quick bright pop,
## a ring snapping out and a light flash.
extends "res://scripts/vfx/vfx_effect.gd"

var _pop: MeshInstance3D
var _ring: MeshInstance3D
var _light: OmniLight3D


func _build() -> void:
	_pop = Kit.billboard(Kit.Shape.GLOW, Color.WHITE)
	_pop.position.y = 0.8
	add_child(_pop)
	_ring = Kit.ground(Kit.Pattern.RING, Color.WHITE, 0.9, 0.08)
	add_child(_ring)
	_light = make_light(Color.WHITE, 2.0, 4.0)


func _start(_ctx: Dictionary) -> void:
	Kit.set_color(_pop, color.lightened(0.3))
	Kit.set_color(_ring, color)
	if _light != null:
		_light.light_color = color
		_light.visible = true


func _update(_delta: float) -> void:
	var t := progress()
	_pop.scale = Vector3.ONE * radius * (1.0 + 1.5 * t)
	Kit.set_fade(_pop, 1.0 - t)
	var s := radius * (0.8 + 2.2 * t)
	_ring.scale = Vector3(s, 1, s)
	Kit.set_fade(_ring, 1.0 - t)
	if _light != null:
		_light.light_energy = 2.0 * (1.0 - t)
