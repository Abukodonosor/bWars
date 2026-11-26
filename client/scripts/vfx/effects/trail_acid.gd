## Spit blob with dripping goo: acid (green), poison (purple), heal glob.
## Head: glowing blob that wobbles; trail: droplets that fall with gravity.
extends "res://scripts/vfx/vfx_trail.gd"

var _blob: MeshInstance3D
var _core: MeshInstance3D
var _drips: GPUParticles3D
var _light: OmniLight3D


func _build() -> void:
	_blob = Kit.billboard(Kit.Shape.GLOW, Color.WHITE)
	_blob.scale = Vector3.ONE * 0.6
	add_child(_blob)
	_core = Kit.billboard(Kit.Shape.GLOW, Color(1, 1, 1, 0.8))
	_core.scale = Vector3.ONE * 0.22
	add_child(_core)
	_drips = Kit.particles({"amount": 28, "lifetime": 0.55, "one_shot": false, "dir": Vector3.DOWN,
		"spread": 35.0, "vel": [0.2, 0.9], "gravity": Vector3(0, -9.0, 0), "scale": [0.5, 1.1],
		"size": 0.13, "additive": false, "sphere": 0.08, "shrink": true}, particle_mul)
	add_child(_drips)
	_light = make_light(Color.WHITE, 0.9, 2.5)


func _begin(_ctx: Dictionary) -> void:
	Kit.set_color(_blob, color)
	Kit.set_fade(_blob, 1.0)
	Kit.set_fade(_core, 1.0)
	_blob.visible = true
	_core.visible = true
	Kit.stream(_drips, color)
	if _light != null:
		_light.light_color = color
		_light.visible = true


func _on_land() -> void:
	_blob.visible = false
	_core.visible = false
	_drips.emitting = false
	if _light != null:
		_light.visible = false


func _tick_trail(_delta: float) -> void:
	var w := 1.0 + 0.12 * sin(age * 32.0)
	_blob.scale = Vector3(0.6 * w, 0.6 / w, 0.6)
