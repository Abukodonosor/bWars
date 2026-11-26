## Fire ember: an orange glowing coal shedding rising embers, light flicker.
extends "res://scripts/vfx/vfx_trail.gd"

var _coal: MeshInstance3D
var _embers: GPUParticles3D
var _smoke: GPUParticles3D
var _light: OmniLight3D


func _build() -> void:
	_coal = Kit.billboard(Kit.Shape.GLOW, Color.WHITE)
	_coal.scale = Vector3.ONE * 0.55
	add_child(_coal)
	_embers = Kit.particles({"amount": 32, "lifetime": 0.7, "one_shot": false, "dir": Vector3.UP,
		"spread": 50.0, "vel": [0.4, 1.4], "gravity": Vector3(0, 1.5, 0), "scale": [0.4, 1.0],
		"size": 0.09, "sphere": 0.1, "shrink": true}, particle_mul)
	add_child(_embers)
	_smoke = Kit.particles({"amount": 10, "lifetime": 0.9, "one_shot": false, "dir": Vector3.UP,
		"spread": 20.0, "vel": [0.2, 0.5], "gravity": Vector3(0, 0.6, 0), "scale": [0.8, 1.4],
		"size": 0.35, "additive": false}, particle_mul)
	add_child(_smoke)
	_light = make_light(Color.WHITE, 1.2, 3.0)


func _begin(_ctx: Dictionary) -> void:
	Kit.set_color(_coal, color)
	Kit.set_fade(_coal, 1.0)
	_coal.visible = true
	Kit.stream(_embers, color.lightened(0.2))
	Kit.stream(_smoke, Color(0.25, 0.2, 0.18, 0.45))
	if _light != null:
		_light.light_color = color
		_light.visible = true


func _on_land() -> void:
	_coal.visible = false
	_embers.emitting = false
	_smoke.emitting = false
	if _light != null:
		_light.visible = false


func _tick_trail(_delta: float) -> void:
	var flicker := 0.85 + 0.15 * sin(age * 41.0) * sin(age * 17.0)
	_coal.scale = Vector3.ONE * 0.55 * flicker
	if _light != null and _light.visible:
		_light.light_energy = 1.2 * flicker
